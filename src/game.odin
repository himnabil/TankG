package main

import rl "vendor:raylib"

// Team 0 is the human player, team 1 the AI commander. The state is kept
// strictly separated per team so a future online build can mirror it.

CREDIT_INCOME :: 11.0 // per second, per team
STARTING_CREDITS :: 350.0

Game :: struct {
    tanks:   [dynamic]Tank,
    shells:  [dynamic]Shell,
    hqs:     [2]HQ,
    credits: [2]f32,
    next_id: int,
    over:    bool,
    winner:  int,
    ai:      AIState,
    time:    f32,
}

game_init :: proc(g: ^Game) {
    g.tanks = make([dynamic]Tank)
    g.shells = make([dynamic]Shell)
    g.hqs[0] = HQ{team = 0, hex = PLAYER_HQ_HEX, hp = HQ_MAX_HP, max_hp = HQ_MAX_HP}
    g.hqs[1] = HQ{team = 1, hex = ENEMY_HQ_HEX, hp = HQ_MAX_HP, max_hp = HQ_MAX_HP}
    g.credits[0] = STARTING_CREDITS
    g.credits[1] = STARTING_CREDITS
    g.ai = ai_init()

    // Both commanders start with a small escort.
    starters := [3]TankClass{.Light, .Light, .Scout}
    for class in starters {
        g.credits[0] += f32(TANK_STATS[class].cost)
        g.credits[1] += f32(TANK_STATS[class].cost)
        spawn_tank(g, 0, class, PLAYER_HQ_HEX)
        spawn_tank(g, 1, class, ENEMY_HQ_HEX)
    }
}

game_destroy :: proc(g: ^Game) {
    for &t in g.tanks {
        delete(t.path)
    }
    delete(g.tanks)
    delete(g.shells)
}

game_restart :: proc(g: ^Game) {
    game_destroy(g)
    g^ = Game{}
    game_init(g)
}

game_update :: proc(g: ^Game, dt: f32) {
    if g.over {
        return
    }
    g.time += dt
    g.credits[0] += CREDIT_INCOME * dt
    g.credits[1] += CREDIT_INCOME * dt

    ai_update(g, dt)

    for &t in g.tanks {
        update_tank(g, &t, dt)
    }
    separate_tanks(g)
    update_shells(g, dt)
    remove_dead_tanks(g)

    if g.hqs[1].hp <= 0 {
        g.over = true
        g.winner = 0
    } else if g.hqs[0].hp <= 0 {
        g.over = true
        g.winner = 1
    }
    if g.over {
        clear(&g.shells)
    }
}

selected_tanks :: proc(g: ^Game, out: ^[dynamic]^Tank) {
    for &t in g.tanks {
        if t.team == 0 && t.selected {
            append(out, &t)
        }
    }
}

// Closest enemy entity under the cursor, if any.
pick_enemy :: proc(g: ^Game, world: rl.Vector2) -> TargetRef {
    best := TargetRef{}
    best_d := f32(18)
    for &t in g.tanks {
        if t.team != 1 {
            continue
        }
        d := rl.Vector2Distance(t.pos, world) - TANK_STATS[t.class].radius
        if d < best_d {
            best_d = d
            best = TargetRef{.Tank, t.id}
        }
    }
    if g.hqs[1].hp > 0 {
        d := rl.Vector2Distance(hex_to_world(g.hqs[1].hex), world) - HQ_RADIUS
        if d < best_d {
            best = TargetRef{.HQ, 1}
        }
    }
    return best
}
