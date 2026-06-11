package main

import "core:math"
import rl "vendor:raylib"

// Pointy-top hexagons, axial coordinates. The grid is infinite: hexes are
// never stored, everything (terrain, bounds) is derived from coordinates.

HEX_SIZE :: 36.0
SQRT3 :: 1.7320508075688772
HEX_WIDTH :: HEX_SIZE * SQRT3

Hex :: struct {
    q, r: i32,
}

HEX_DIRS :: [6]Hex{{1, 0}, {1, -1}, {0, -1}, {-1, 0}, {-1, 1}, {0, 1}}

hex_add :: proc(a, b: Hex) -> Hex {
    return Hex{a.q + b.q, a.r + b.r}
}

hex_scale :: proc(h: Hex, k: i32) -> Hex {
    return Hex{h.q * k, h.r * k}
}

hex_distance :: proc(a, b: Hex) -> i32 {
    dq := a.q - b.q
    dr := a.r - b.r
    return (abs(dq) + abs(dr) + abs(dq + dr)) / 2
}

hex_to_world :: proc(h: Hex) -> rl.Vector2 {
    x := HEX_SIZE * (SQRT3 * f32(h.q) + SQRT3 / 2 * f32(h.r))
    y := HEX_SIZE * (1.5 * f32(h.r))
    return rl.Vector2{x, y}
}

world_to_hex :: proc(p: rl.Vector2) -> Hex {
    qf := (SQRT3 / 3 * p.x - 1.0 / 3 * p.y) / HEX_SIZE
    rf := (2.0 / 3 * p.y) / HEX_SIZE
    return hex_round(qf, rf)
}

hex_round :: proc(qf, rf: f32) -> Hex {
    x := qf
    z := rf
    y := -x - z
    rx := math.round(x)
    ry := math.round(y)
    rz := math.round(z)
    dx := abs(rx - x)
    dy := abs(ry - y)
    dz := abs(rz - z)
    if dx > dy && dx > dz {
        rx = -ry - rz
    } else if dy > dz {
        ry = -rx - rz
    } else {
        rz = -rx - ry
    }
    return Hex{i32(rx), i32(rz)}
}

hex_corner :: proc(center: rl.Vector2, i: int) -> rl.Vector2 {
    angle := math.to_radians(f32(60 * i - 30))
    return rl.Vector2{
        center.x + HEX_SIZE * math.cos(angle),
        center.y + HEX_SIZE * math.sin(angle),
    }
}

draw_hex_outline :: proc(h: Hex, color: rl.Color, thickness: f32) {
    center := hex_to_world(h)
    for i in 0 ..< 6 {
        a := hex_corner(center, i)
        b := hex_corner(center, (i + 1) % 6)
        rl.DrawLineEx(a, b, thickness, color)
    }
}

draw_hex_filled :: proc(h: Hex, color: rl.Color) {
    center := hex_to_world(h)
    for i in 0 ..< 6 {
        a := hex_corner(center, i)
        b := hex_corner(center, (i + 1) % 6)
        rl.DrawTriangle(center, b, a, color)
    }
}

// Appends the ring of hexes at exactly `radius` around `center`.
hex_ring :: proc(center: Hex, radius: i32, out: ^[dynamic]Hex) {
    if radius == 0 {
        append(out, center)
        return
    }
    dirs := HEX_DIRS
    h := hex_add(center, hex_scale(dirs[4], radius))
    for d in 0 ..< 6 {
        for _ in 0 ..< radius {
            append(out, h)
            h = hex_add(h, dirs[d])
        }
    }
}

// Hexes within `radius` of `center`, ordered closest ring first.
hex_spiral :: proc(center: Hex, radius: i32, allocator := context.allocator) -> [dynamic]Hex {
    out := make([dynamic]Hex, allocator)
    for rad in 0 ..= radius {
        hex_ring(center, rad, &out)
    }
    return out
}
