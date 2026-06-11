package main

// Procedural terrain over the infinite grid: every hex's terrain is a pure
// function of its coordinates, so nothing is ever generated or stored.

Terrain :: enum {
    Plain,
    Rough, // passable, double movement cost
    Rock,  // impassable
}

PLAYER_HQ_HEX :: Hex{-10, 0}
ENEMY_HQ_HEX :: Hex{10, 0}
HQ_CLEAR_RADIUS :: 3

terrain_hash :: proc(h: Hex) -> u64 {
    x := u64(u32(h.q)) * 0x9E3779B97F4A7C15
    y := u64(u32(h.r)) * 0xC2B2AE3D27D4EB4F
    v := x ~ y
    v ~= v >> 33
    v *= 0xFF51AFD7ED558CCD
    v ~= v >> 33
    v *= 0xC4CEB9FE1A85EC53
    v ~= v >> 33
    return v
}

terrain_hash01 :: proc(h: Hex) -> f32 {
    return f32(terrain_hash(h) & 0xFFFFFF) / f32(0xFFFFFF)
}

terrain_at :: proc(h: Hex) -> Terrain {
    // Keep both base areas buildable and open.
    if hex_distance(h, PLAYER_HQ_HEX) <= HQ_CLEAR_RADIUS ||
       hex_distance(h, ENEMY_HQ_HEX) <= HQ_CLEAR_RADIUS {
        return .Plain
    }
    v := terrain_hash01(h)
    if v < 0.10 {
        return .Rock
    }
    if v < 0.24 {
        return .Rough
    }
    return .Plain
}

is_passable :: proc(h: Hex) -> bool {
    return terrain_at(h) != .Rock
}

move_cost :: proc(h: Hex) -> f32 {
    switch terrain_at(h) {
    case .Plain:
        return 1
    case .Rough:
        return 2
    case .Rock:
        return 1e9
    }
    return 1
}
