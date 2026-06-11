package main

import pq "core:container/priority_queue"

// A* over the infinite hex grid. The search is budgeted: if the goal is
// unreachable (or too far through a maze), we return a path to the explored
// node closest to the goal instead of hanging.

PATH_NODE_BUDGET :: 2500

PathNode :: struct {
    hex: Hex,
    f:   f32,
}

path_node_less :: proc(a, b: PathNode) -> bool {
    return a.f < b.f
}

// Returned path excludes `start`, ends at the goal (or nearest reachable
// hex). Allocated with the given allocator; caller owns it.
find_path :: proc(start, goal_in: Hex, allocator := context.allocator) -> [dynamic]Hex {
    goal := goal_in
    if !is_passable(goal) {
        goal = nearest_passable(goal, start)
    }

    came_from := make(map[Hex]Hex, context.temp_allocator)
    g_score := make(map[Hex]f32, context.temp_allocator)

    open: pq.Priority_Queue(PathNode)
    pq.init(&open, path_node_less, pq.default_swap_proc(PathNode), 64, context.temp_allocator)

    g_score[start] = 0
    pq.push(&open, PathNode{start, f32(hex_distance(start, goal))})

    best := start
    best_h := hex_distance(start, goal)
    expanded := 0
    dirs := HEX_DIRS

    for pq.len(open) > 0 {
        current := pq.pop(&open).hex
        if current == goal {
            best = goal
            break
        }
        expanded += 1
        if expanded > PATH_NODE_BUDGET {
            break
        }
        for d in dirs {
            next := hex_add(current, d)
            if !is_passable(next) {
                continue
            }
            tentative := g_score[current] + move_cost(next)
            old, seen := g_score[next]
            if seen && tentative >= old {
                continue
            }
            g_score[next] = tentative
            came_from[next] = current
            h := hex_distance(next, goal)
            if h < best_h {
                best_h = h
                best = next
            }
            pq.push(&open, PathNode{next, tentative + f32(h)})
        }
    }

    // Reconstruct from `best` back to `start`.
    path := make([dynamic]Hex, allocator)
    cur := best
    for cur != start {
        append(&path, cur)
        cur = came_from[cur]
    }
    // Reverse in place.
    for i, j := 0, len(path) - 1; i < j; i, j = i + 1, j - 1 {
        path[i], path[j] = path[j], path[i]
    }
    return path
}

// Walks outward in rings to find a passable hex, preferring ones closer to
// `from` so units stop on the near side of obstacles.
nearest_passable :: proc(h, from: Hex) -> Hex {
    if is_passable(h) {
        return h
    }
    ring := make([dynamic]Hex, context.temp_allocator)
    for radius in i32(1) ..= 6 {
        clear(&ring)
        hex_ring(h, radius, &ring)
        best := h
        best_d := max(i32)
        for c in ring {
            if !is_passable(c) {
                continue
            }
            d := hex_distance(c, from)
            if d < best_d {
                best_d = d
                best = c
            }
        }
        if best_d < max(i32) {
            return best
        }
    }
    return h
}
