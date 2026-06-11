package main

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

BG_COLOR :: rl.Color{24, 26, 30, 255}
GRID_COLOR :: rl.Color{45, 50, 58, 255}
ROUGH_COLOR :: rl.Color{38, 42, 38, 255}
ROCK_COLOR :: rl.Color{58, 56, 52, 255}
ROCK_EDGE_COLOR :: rl.Color{80, 76, 68, 255}

TEAM_COLORS := [2]rl.Color{{70, 190, 140, 255}, {215, 85, 70, 255}}
TEAM_DARK := [2]rl.Color{{40, 110, 82, 255}, {130, 50, 42, 255}}

draw_world :: proc(g: ^Game, cam: rl.Camera2D) {
    draw_grid(cam)
    for &hq in g.hqs {
        if hq.hp > 0 {
            draw_hq(&hq)
        }
    }
    for &t in g.tanks {
        draw_tank(&t)
    }
    for &s in g.shells {
        color := s.splash > 0 ? rl.Color{255, 200, 90, 255} : rl.Color{240, 235, 210, 255}
        rl.DrawCircleV(s.pos, s.splash > 0 ? 4 : 2.5, color)
    }
}

// Draws only the hexes intersecting the camera view; the grid itself is
// unbounded.
draw_grid :: proc(cam: rl.Camera2D) {
    top_left := rl.GetScreenToWorld2D({0, 0}, cam)
    w := f32(rl.GetScreenWidth())
    h := f32(rl.GetScreenHeight())
    bottom_right := rl.GetScreenToWorld2D({w, h}, cam)

    r_min := i32(math.floor(top_left.y / (1.5 * HEX_SIZE))) - 1
    r_max := i32(math.ceil(bottom_right.y / (1.5 * HEX_SIZE))) + 1
    for r in r_min ..= r_max {
        q_min := i32(math.floor((top_left.x / HEX_SIZE - SQRT3 / 2 * f32(r)) / SQRT3)) - 1
        q_max := i32(math.ceil((bottom_right.x / HEX_SIZE - SQRT3 / 2 * f32(r)) / SQRT3)) + 1
        for q in q_min ..= q_max {
            hex := Hex{q, r}
            switch terrain_at(hex) {
            case .Plain:
                draw_hex_outline(hex, GRID_COLOR, 1)
            case .Rough:
                draw_hex_filled(hex, ROUGH_COLOR)
                draw_hex_outline(hex, GRID_COLOR, 1)
            case .Rock:
                draw_hex_filled(hex, ROCK_COLOR)
                draw_hex_outline(hex, ROCK_EDGE_COLOR, 2)
            }
        }
    }
}

draw_hq :: proc(hq: ^HQ) {
    center := hex_to_world(hq.hex)
    draw_hex_filled(hq.hex, TEAM_DARK[hq.team])
    draw_hex_outline(hq.hex, TEAM_COLORS[hq.team], 3)
    rl.DrawCircleV(center, 10, TEAM_COLORS[hq.team])
    if hq.hp < hq.max_hp {
        draw_health_bar(center + {0, -HEX_SIZE - 10}, 56, hq.hp / hq.max_hp)
    }
}

draw_tank :: proc(t: ^Tank) {
    stats := TANK_STATS[t.class]
    body := TEAM_COLORS[t.team]
    deg := t.heading * 180 / math.PI

    if t.selected {
        rl.DrawCircleLinesV(t.pos, stats.radius + 5, rl.Color{255, 255, 255, 180})
    }

    // Hull: proportions vary by class so the variety reads at a glance.
    length := stats.radius * 2.2
    width := stats.radius * 1.6
    rl.DrawRectanglePro(
        rl.Rectangle{t.pos.x, t.pos.y, length, width},
        {length / 2, width / 2},
        deg,
        body,
    )

    // Turret and barrel.
    barrel_len := t.class == .Artillery ? stats.radius + 16 : stats.radius + 8
    tip := t.pos + rl.Vector2{math.cos(t.turret), math.sin(t.turret)} * barrel_len
    rl.DrawLineEx(t.pos, tip, t.class == .Heavy ? 5 : 3, TEAM_DARK[t.team])
    rl.DrawCircleV(t.pos, stats.radius * 0.55, TEAM_DARK[t.team])

    if t.hp < stats.max_hp {
        draw_health_bar(t.pos + {0, -stats.radius - 10}, 28, t.hp / stats.max_hp)
    }
}

draw_health_bar :: proc(center: rl.Vector2, width, frac: f32) {
    f := clamp(frac, 0, 1)
    x := center.x - width / 2
    rl.DrawRectangleRec(rl.Rectangle{x, center.y, width, 4}, rl.Color{0, 0, 0, 170})
    color := f > 0.5 ? rl.Color{110, 220, 110, 255} : f > 0.25 ? rl.Color{235, 200, 80, 255} : rl.Color{230, 80, 70, 255}
    rl.DrawRectangleRec(rl.Rectangle{x, center.y, width * f, 4}, color)
}

draw_ui :: proc(g: ^Game, in_state: ^Input) {
    w := rl.GetScreenWidth()
    h := rl.GetScreenHeight()

    // Selection box while dragging.
    if in_state.dragging {
        mouse := rl.GetMousePosition()
        lo := rl.Vector2{min(mouse.x, in_state.drag_start.x), min(mouse.y, in_state.drag_start.y)}
        size := rl.Vector2{abs(mouse.x - in_state.drag_start.x), abs(mouse.y - in_state.drag_start.y)}
        rl.DrawRectangleRec(rl.Rectangle{lo.x, lo.y, size.x, size.y}, rl.Color{120, 200, 160, 40})
        rl.DrawRectangleLinesEx(rl.Rectangle{lo.x, lo.y, size.x, size.y}, 1, rl.Color{120, 200, 160, 200})
    }

    rl.DrawRectangle(0, 0, w, 58, rl.Color{14, 15, 18, 220})
    credits := fmt.ctprintf("Credits: %d", int(g.credits[0]))
    rl.DrawText(credits, 14, 8, 22, rl.Color{240, 220, 120, 255})

    build := fmt.ctprintf(
        "[1] Scout %d   [2] Light %d   [3] Heavy %d   [4] Artillery %d",
        TANK_STATS[.Scout].cost,
        TANK_STATS[.Light].cost,
        TANK_STATS[.Heavy].cost,
        TANK_STATS[.Artillery].cost,
    )
    rl.DrawText(build, 14, 36, 16, rl.LIGHTGRAY)

    n_sel := 0
    for &t in g.tanks {
        if t.team == 0 && t.selected {
            n_sel += 1
        }
    }
    if n_sel > 0 {
        rl.DrawText(fmt.ctprintf("%d selected", n_sel), w - 130, 8, 20, rl.WHITE)
    }

    help: cstring = "LMB select   RMB move/attack   WASD/MMB pan   Wheel zoom   H home"
    rl.DrawText(help, 14, h - 26, 16, rl.GRAY)

    if g.over {
        rl.DrawRectangle(0, 0, w, h, rl.Color{0, 0, 0, 140})
        msg: cstring = g.winner == 0 ? "VICTORY" : "DEFEAT"
        color := g.winner == 0 ? rl.Color{120, 230, 150, 255} : rl.Color{230, 90, 80, 255}
        tw := rl.MeasureText(msg, 64)
        rl.DrawText(msg, (w - tw) / 2, h / 2 - 60, 64, color)
        sub: cstring = "Press R to restart"
        sw := rl.MeasureText(sub, 24)
        rl.DrawText(sub, (w - sw) / 2, h / 2 + 20, 24, rl.RAYWHITE)
    }
}
