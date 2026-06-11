package main

import "core:math/rand"
import rl "vendor:raylib"

// The AI commander plays by the same rules as the human: same income, same
// tank costs, same spawn rules. It builds a mixed force and attacks in
// waves that grow over time.

AIState :: struct {
    build_t:   f32,
    wave_t:    f32,
    wave_size: int, // tanks required before launching the next wave
}

AI_TEAM :: 1
AI_FIRST_WAVE_DELAY :: 40.0
AI_WAVE_INTERVAL :: 45.0
AI_DEFEND_RADIUS_HEX :: 11

ai_init :: proc() -> AIState {
    return AIState{build_t = 2, wave_t = AI_FIRST_WAVE_DELAY, wave_size = 4}
}

ai_update :: proc(g: ^Game, dt: f32) {
    ai := &g.ai
    ai.build_t -= dt
    ai.wave_t -= dt

    if ai.build_t <= 0 {
        ai.build_t = rand.float32_range(1.2, 2.6)
        class := ai_pick_class(g)
        spawn_tank(g, AI_TEAM, class, ENEMY_HQ_HEX)
    }

    ai_defend(g)

    if ai.wave_t <= 0 {
        idle := ai_idle_count(g)
        if idle >= ai.wave_size {
            ai_launch_wave(g)
            ai.wave_size += 1
            ai.wave_t = AI_WAVE_INTERVAL
        } else {
            // Not enough tanks yet; check again shortly.
            ai.wave_t = 5
        }
    }
}

// Composition shifts heavier as the game goes on.
ai_pick_class :: proc(g: ^Game) -> TankClass {
    roll := rand.float32()
    late := g.time > 120
    if late {
        switch {
        case roll < 0.20:
            return .Scout
        case roll < 0.45:
            return .Light
        case roll < 0.80:
            return .Heavy
        case:
            return .Artillery
        }
    }
    switch {
    case roll < 0.35:
        return .Scout
    case roll < 0.80:
        return .Light
    case roll < 0.95:
        return .Heavy
    case:
        return .Artillery
    }
}

ai_idle_count :: proc(g: ^Game) -> int {
    n := 0
    for &t in g.tanks {
        if t.team == AI_TEAM && t.order == .Idle {
            n += 1
        }
    }
    return n
}

ai_launch_wave :: proc(g: ^Game) {
    wave := make([dynamic]^Tank, context.temp_allocator)
    for &t in g.tanks {
        if t.team == AI_TEAM && t.order == .Idle {
            append(&wave, &t)
        }
    }
    dests := group_destinations(len(wave), g.hqs[0].hex)
    for t, i in wave {
        order_attack_move(t, dests[i])
    }
}

// If the player pushes towards the AI base, idle defenders meet them.
ai_defend :: proc(g: ^Game) {
    hq_pos := hex_to_world(ENEMY_HQ_HEX)
    threat: ^Tank
    threat_d := f32(AI_DEFEND_RADIUS_HEX) * HEX_WIDTH
    for &t in g.tanks {
        if t.team != 0 {
            continue
        }
        d := rl.Vector2Distance(t.pos, hq_pos)
        if d < threat_d {
            threat_d = d
            threat = &t
        }
    }
    if threat == nil {
        return
    }
    for &t in g.tanks {
        if t.team == AI_TEAM && t.order == .Idle && t.target.kind == .None {
            order_attack_target(g, &t, TargetRef{.Tank, threat.id})
        }
    }
}
