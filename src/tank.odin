package main

import "core:math"
import rl "vendor:raylib"

TankClass :: enum {
    Scout,
    Light,
    Heavy,
    Artillery,
}

TankStats :: struct {
    name:        cstring,
    max_hp:      f32,
    speed:       f32, // pixels per second
    range:       f32, // in hexes
    damage:      f32,
    reload:      f32, // seconds between shots
    cost:        int,
    radius:      f32, // body radius in pixels
    shell_speed: f32,
    splash:      f32, // area damage radius in pixels (0 = single target)
}

TANK_STATS := [TankClass]TankStats {
    .Scout = {
        name = "Scout", max_hp = 55, speed = 175, range = 2.2,
        damage = 7, reload = 0.45, cost = 60, radius = 9,
        shell_speed = 520, splash = 0,
    },
    .Light = {
        name = "Light", max_hp = 120, speed = 125, range = 3.0,
        damage = 16, reload = 0.9, cost = 120, radius = 12,
        shell_speed = 480, splash = 0,
    },
    .Heavy = {
        name = "Heavy", max_hp = 330, speed = 78, range = 3.4,
        damage = 44, reload = 1.8, cost = 260, radius = 16,
        shell_speed = 440, splash = 0,
    },
    .Artillery = {
        name = "Artillery", max_hp = 85, speed = 68, range = 6.5,
        damage = 55, reload = 3.2, cost = 220, radius = 12,
        shell_speed = 240, splash = 55,
    },
}

Order :: enum {
    Idle,
    Move,         // go to destination, never engage
    AttackMove,   // go to destination, engage anything on the way
    AttackTarget, // chase and kill a specific target
}

TargetKind :: enum {
    None,
    Tank,
    HQ,
}

TargetRef :: struct {
    kind: TargetKind,
    id:   int, // tank id, or team index for HQs
}

Tank :: struct {
    id:       int,
    team:     int,
    class:    TankClass,
    hp:       f32,
    pos:      rl.Vector2,
    heading:  f32, // radians
    turret:   f32, // radians
    order:    Order,
    dest:     Hex, // destination of the current Move/AttackMove order
    target:   TargetRef,
    path:     [dynamic]Hex,
    path_idx: int,
    reload_t: f32,
    repath_t: f32,
    selected: bool,
}

Shell :: struct {
    pos:    rl.Vector2,
    aim:    rl.Vector2,
    target: TargetRef,
    team:   int,
    damage: f32,
    speed:  f32,
    splash: f32,
}

HQ :: struct {
    team:   int,
    hex:    Hex,
    hp:     f32,
    max_hp: f32,
}

HQ_MAX_HP :: 1500.0
HQ_RADIUS :: HEX_SIZE * 0.85
AGGRO_BONUS :: 95.0 // extra pixels beyond weapon range at which tanks engage
CHASE_REPATH :: 0.6

range_px :: proc(stats: TankStats) -> f32 {
    return stats.range * HEX_WIDTH
}

aggro_px :: proc(stats: TankStats) -> f32 {
    return range_px(stats) + AGGRO_BONUS
}

find_tank :: proc(g: ^Game, id: int) -> ^Tank {
    for &t in g.tanks {
        if t.id == id {
            return &t
        }
    }
    return nil
}

// Position and aliveness of whatever a TargetRef points at.
target_info :: proc(g: ^Game, ref: TargetRef) -> (pos: rl.Vector2, alive: bool) {
    switch ref.kind {
    case .None:
        return {}, false
    case .Tank:
        t := find_tank(g, ref.id)
        if t == nil {
            return {}, false
        }
        return t.pos, true
    case .HQ:
        hq := &g.hqs[ref.id]
        return hex_to_world(hq.hex), hq.hp > 0
    }
    return {}, false
}

target_hit_radius :: proc(g: ^Game, ref: TargetRef) -> f32 {
    if ref.kind == .HQ {
        return HQ_RADIUS
    }
    if ref.kind == .Tank {
        t := find_tank(g, ref.id)
        if t != nil {
            return TANK_STATS[t.class].radius
        }
    }
    return 10
}

apply_damage :: proc(g: ^Game, ref: TargetRef, dmg: f32) {
    switch ref.kind {
    case .None:
    case .Tank:
        t := find_tank(g, ref.id)
        if t != nil {
            t.hp -= dmg
        }
    case .HQ:
        g.hqs[ref.id].hp -= dmg
    }
}

clear_path :: proc(t: ^Tank) {
    clear(&t.path)
    t.path_idx = 0
}

set_path :: proc(t: ^Tank, goal: Hex) {
    delete(t.path)
    t.path = find_path(world_to_hex(t.pos), goal)
    t.path_idx = 0
}

path_done :: proc(t: ^Tank) -> bool {
    return t.path_idx >= len(t.path)
}

order_move :: proc(t: ^Tank, goal: Hex) {
    t.order = .Move
    t.dest = goal
    t.target = {}
    set_path(t, goal)
}

order_attack_move :: proc(t: ^Tank, goal: Hex) {
    t.order = .AttackMove
    t.dest = goal
    t.target = {}
    set_path(t, goal)
}

order_attack_target :: proc(g: ^Game, t: ^Tank, ref: TargetRef) {
    t.order = .AttackTarget
    t.target = ref
    tp, alive := target_info(g, ref)
    if alive {
        set_path(t, world_to_hex(tp))
        t.repath_t = CHASE_REPATH
    }
}

// Nearest enemy tank or HQ within aggro range, if any.
acquire_target :: proc(g: ^Game, t: ^Tank) -> TargetRef {
    stats := TANK_STATS[t.class]
    aggro := aggro_px(stats)
    best := TargetRef{}
    best_d := aggro
    for &other in g.tanks {
        if other.team == t.team {
            continue
        }
        d := rl.Vector2Distance(t.pos, other.pos)
        if d < best_d {
            best_d = d
            best = TargetRef{.Tank, other.id}
        }
    }
    enemy_hq := &g.hqs[1 - t.team]
    if enemy_hq.hp > 0 {
        d := rl.Vector2Distance(t.pos, hex_to_world(enemy_hq.hex)) - HQ_RADIUS
        if d < best_d {
            best = TargetRef{.HQ, enemy_hq.team}
        }
    }
    return best
}

angle_towards :: proc(current, desired, max_step: f32) -> f32 {
    diff := math.mod(desired - current + math.PI * 3, math.PI * 2) - math.PI
    if abs(diff) <= max_step {
        return desired
    }
    return current + math.sign(diff) * max_step
}

update_tank :: proc(g: ^Game, t: ^Tank, dt: f32) {
    stats := TANK_STATS[t.class]
    t.reload_t = max(0, t.reload_t - dt)
    t.repath_t = max(0, t.repath_t - dt)

    // Drop dead targets.
    if t.target.kind != .None {
        _, alive := target_info(g, t.target)
        if !alive {
            t.target = {}
            if t.order == .AttackTarget {
                t.order = .Idle
                clear_path(t)
            } else if t.order == .AttackMove {
                // Resume the interrupted march.
                set_path(t, t.dest)
            }
        }
    }

    // Idle and attack-moving tanks pick up nearby enemies on their own.
    if t.target.kind == .None && (t.order == .Idle || t.order == .AttackMove) {
        t.target = acquire_target(g, t)
    }

    engaging := false
    if t.target.kind != .None {
        tp, _ := target_info(g, t.target)
        dist := rl.Vector2Distance(t.pos, tp) - target_hit_radius(g, t.target)
        if dist <= range_px(stats) {
            engaging = true
            clear_path(t)
            desired := math.atan2(tp.y - t.pos.y, tp.x - t.pos.x)
            t.turret = angle_towards(t.turret, desired, 6 * dt)
            aimed := abs(math.mod(desired - t.turret + math.PI * 3, math.PI * 2) - math.PI) < 0.12
            if t.reload_t <= 0 && aimed {
                fire_shell(g, t, tp)
                t.reload_t = stats.reload
            }
        } else {
            // Out of range. Direct attack orders chase forever; idle and
            // attack-moving tanks only detour while the enemy stays close,
            // so they can't be kited across the map.
            if t.order == .AttackTarget || dist <= aggro_px(stats) * 1.5 {
                if t.repath_t <= 0 || path_done(t) {
                    set_path(t, world_to_hex(tp))
                    t.repath_t = CHASE_REPATH
                }
            } else {
                t.target = {}
                if t.order == .AttackMove {
                    set_path(t, t.dest)
                } else {
                    clear_path(t)
                }
            }
        }
    }

    if !engaging {
        move_along_path(t, stats, dt)
        t.turret = angle_towards(t.turret, t.heading, 4 * dt)
    }
}

move_along_path :: proc(t: ^Tank, stats: TankStats, dt: f32) {
    if path_done(t) {
        if t.order == .Move || t.order == .AttackMove {
            t.order = .Idle
        }
        return
    }
    waypoint := hex_to_world(t.path[t.path_idx])
    delta := waypoint - t.pos
    dist := rl.Vector2Length(delta)
    speed := stats.speed
    if terrain_at(world_to_hex(t.pos)) == .Rough {
        speed *= 0.6
    }
    step := speed * dt
    if dist <= max(step, 4) {
        t.pos = waypoint
        t.path_idx += 1
        return
    }
    dir := delta / dist
    t.pos += dir * step
    t.heading = angle_towards(t.heading, math.atan2(dir.y, dir.x), 5 * dt)
}

fire_shell :: proc(g: ^Game, t: ^Tank, aim: rl.Vector2) {
    stats := TANK_STATS[t.class]
    muzzle := t.pos + rl.Vector2{math.cos(t.turret), math.sin(t.turret)} * (stats.radius + 6)
    append(&g.shells, Shell{
        pos    = muzzle,
        aim    = aim,
        target = t.target,
        team   = t.team,
        damage = stats.damage,
        speed  = stats.shell_speed,
        splash = stats.splash,
    })
}

update_shells :: proc(g: ^Game, dt: f32) {
    for i := 0; i < len(g.shells); {
        s := &g.shells[i]
        // Home in on live targets; dead ones leave the shell flying to the
        // last known position.
        tp, alive := target_info(g, s.target)
        if alive {
            s.aim = tp
        }
        delta := s.aim - s.pos
        dist := rl.Vector2Length(delta)
        step := s.speed * dt
        if dist <= step {
            shell_impact(g, s)
            unordered_remove(&g.shells, i)
            continue
        }
        s.pos += delta / dist * step
        i += 1
    }
}

shell_impact :: proc(g: ^Game, s: ^Shell) {
    if s.splash > 0 {
        for &t in g.tanks {
            if t.team == s.team {
                continue
            }
            if rl.Vector2Distance(t.pos, s.aim) <= s.splash + TANK_STATS[t.class].radius {
                t.hp -= s.damage
            }
        }
        hq := &g.hqs[1 - s.team]
        if hq.hp > 0 && rl.Vector2Distance(hex_to_world(hq.hex), s.aim) <= s.splash + HQ_RADIUS {
            hq.hp -= s.damage
        }
    } else {
        _, alive := target_info(g, s.target)
        if alive {
            apply_damage(g, s.target, s.damage)
        }
    }
}

// Soft collision: push overlapping tanks apart so groups spread out
// instead of stacking on one hex center.
separate_tanks :: proc(g: ^Game) {
    for i in 0 ..< len(g.tanks) {
        for j in i + 1 ..< len(g.tanks) {
            a := &g.tanks[i]
            b := &g.tanks[j]
            min_d := TANK_STATS[a.class].radius + TANK_STATS[b.class].radius + 2
            delta := b.pos - a.pos
            d := rl.Vector2Length(delta)
            if d >= min_d || d < 0.001 {
                continue
            }
            push := delta / d * (min_d - d) * 0.5
            a.pos -= push
            b.pos += push
        }
    }
}

remove_dead_tanks :: proc(g: ^Game) {
    for i := 0; i < len(g.tanks); {
        if g.tanks[i].hp <= 0 {
            delete(g.tanks[i].path)
            unordered_remove(&g.tanks, i)
            continue
        }
        i += 1
    }
}

// Spawns a tank on the first free hex around `near`, returns false if the
// team can't afford it or there's no room.
spawn_tank :: proc(g: ^Game, team: int, class: TankClass, near: Hex) -> bool {
    stats := TANK_STATS[class]
    if g.credits[team] < f32(stats.cost) {
        return false
    }
    spots := hex_spiral(near, 4, context.temp_allocator)
    for h in spots {
        if h == near || !is_passable(h) {
            continue
        }
        if h == g.hqs[0].hex || h == g.hqs[1].hex {
            continue
        }
        center := hex_to_world(h)
        free := true
        for &t in g.tanks {
            if rl.Vector2Distance(t.pos, center) < HEX_SIZE * 0.9 {
                free = false
                break
            }
        }
        if !free {
            continue
        }
        g.credits[team] -= f32(stats.cost)
        g.next_id += 1
        append(&g.tanks, Tank{
            id      = g.next_id,
            team    = team,
            class   = class,
            hp      = stats.max_hp,
            pos     = center,
            heading = team == 0 ? 0 : math.PI,
            turret  = team == 0 ? 0 : math.PI,
        })
        return true
    }
    return false
}

// Hands each tank in `ids` its own destination hex around `goal` so groups
// fan out into a loose formation instead of fighting over one hex.
group_destinations :: proc(count: int, goal: Hex) -> [dynamic]Hex {
    out := make([dynamic]Hex, context.temp_allocator)
    spots := hex_spiral(goal, 5, context.temp_allocator)
    for h in spots {
        if len(out) >= count {
            break
        }
        if is_passable(h) {
            append(&out, h)
        }
    }
    for len(out) < count {
        append(&out, goal)
    }
    return out
}
