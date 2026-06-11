package main

import rl "vendor:raylib"

Input :: struct {
    dragging:   bool,
    drag_start: rl.Vector2, // screen space
}

CAMERA_PAN_SPEED :: 600.0
ZOOM_MIN :: 0.3
ZOOM_MAX :: 2.5

update_camera :: proc(cam: ^rl.Camera2D, dt: f32) {
    pan := CAMERA_PAN_SPEED * dt / cam.zoom
    if rl.IsKeyDown(.W) || rl.IsKeyDown(.UP) {
        cam.target.y -= pan
    }
    if rl.IsKeyDown(.S) || rl.IsKeyDown(.DOWN) {
        cam.target.y += pan
    }
    if rl.IsKeyDown(.A) || rl.IsKeyDown(.LEFT) {
        cam.target.x -= pan
    }
    if rl.IsKeyDown(.D) || rl.IsKeyDown(.RIGHT) {
        cam.target.x += pan
    }
    if rl.IsMouseButtonDown(.MIDDLE) {
        delta := rl.GetMouseDelta()
        cam.target -= delta / cam.zoom
    }
    wheel := rl.GetMouseWheelMove()
    if wheel != 0 {
        // Zoom towards the cursor.
        before := rl.GetScreenToWorld2D(rl.GetMousePosition(), cam^)
        cam.zoom = clamp(cam.zoom * (1 + wheel * 0.1), ZOOM_MIN, ZOOM_MAX)
        after := rl.GetScreenToWorld2D(rl.GetMousePosition(), cam^)
        cam.target += before - after
    }
}

update_input :: proc(g: ^Game, in_state: ^Input, cam: ^rl.Camera2D, dt: f32) {
    update_camera(cam, dt)

    if rl.IsKeyPressed(.H) {
        cam.target = hex_to_world(PLAYER_HQ_HEX)
    }
    if g.over {
        if rl.IsKeyPressed(.R) {
            game_restart(g)
        }
        return
    }

    // Production hotkeys.
    if rl.IsKeyPressed(.ONE) {
        spawn_tank(g, 0, .Scout, PLAYER_HQ_HEX)
    }
    if rl.IsKeyPressed(.TWO) {
        spawn_tank(g, 0, .Light, PLAYER_HQ_HEX)
    }
    if rl.IsKeyPressed(.THREE) {
        spawn_tank(g, 0, .Heavy, PLAYER_HQ_HEX)
    }
    if rl.IsKeyPressed(.FOUR) {
        spawn_tank(g, 0, .Artillery, PLAYER_HQ_HEX)
    }

    mouse := rl.GetMousePosition()
    world := rl.GetScreenToWorld2D(mouse, cam^)

    // Left mouse: click or drag-box selection.
    if rl.IsMouseButtonPressed(.LEFT) {
        in_state.dragging = true
        in_state.drag_start = mouse
    }
    if rl.IsMouseButtonReleased(.LEFT) && in_state.dragging {
        in_state.dragging = false
        additive := rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
        if rl.Vector2Distance(mouse, in_state.drag_start) < 6 {
            select_click(g, world, additive)
        } else {
            a := rl.GetScreenToWorld2D(in_state.drag_start, cam^)
            select_box(g, a, world, additive)
        }
    }

    // Right mouse: move / attack orders for the selection.
    if rl.IsMouseButtonPressed(.RIGHT) {
        issue_order(g, world)
    }
}

select_click :: proc(g: ^Game, world: rl.Vector2, additive: bool) {
    if !additive {
        for &t in g.tanks {
            t.selected = false
        }
    }
    best: ^Tank
    best_d := f32(16)
    for &t in g.tanks {
        if t.team != 0 {
            continue
        }
        d := rl.Vector2Distance(t.pos, world) - TANK_STATS[t.class].radius
        if d < best_d {
            best_d = d
            best = &t
        }
    }
    if best != nil {
        best.selected = true
    }
}

select_box :: proc(g: ^Game, a, b: rl.Vector2, additive: bool) {
    lo := rl.Vector2{min(a.x, b.x), min(a.y, b.y)}
    hi := rl.Vector2{max(a.x, b.x), max(a.y, b.y)}
    if !additive {
        for &t in g.tanks {
            t.selected = false
        }
    }
    for &t in g.tanks {
        if t.team != 0 {
            continue
        }
        if t.pos.x >= lo.x && t.pos.x <= hi.x && t.pos.y >= lo.y && t.pos.y <= hi.y {
            t.selected = true
        }
    }
}

issue_order :: proc(g: ^Game, world: rl.Vector2) {
    selection := make([dynamic]^Tank, context.temp_allocator)
    selected_tanks(g, &selection)
    if len(selection) == 0 {
        return
    }
    enemy := pick_enemy(g, world)
    if enemy.kind != .None {
        for t in selection {
            order_attack_target(g, t, enemy)
        }
        return
    }
    goal := world_to_hex(world)
    dests := group_destinations(len(selection), goal)
    for t, i in selection {
        order_attack_move(t, dests[i])
    }
}
