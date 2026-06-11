# TankG

A PvP RTS where players command a variety of tanks on an infinite
hexagonal grid. Written in [Odin](https://odin-lang.org/) with raylib.

Online PvP is planned; for now an AI commander plays the second seat
under the exact same rules. See `feature/game-spec.md` for the full
design.

## How to play

- **Goal:** destroy the enemy HQ (red, to the east) before it destroys
  yours.
- **Select** your tanks with left-click or a drag box (Shift adds to the
  selection).
- **Order** them with right-click: attack-move to a hex, or focus an
  enemy under the cursor.
- **Build** tanks at your HQ with hotkeys — `1` Scout, `2` Light,
  `3` Heavy, `4` Artillery. Credits tick in over time.
- **Camera:** WASD / arrows / middle-mouse drag to pan, wheel to zoom,
  `H` to jump home.
- `R` restarts after a game ends.

The grid is infinite — terrain (rough patches and impassable rocks) is
generated deterministically from the hex coordinates, so flanking routes
exist in every direction.

## Building

Requires the [Odin compiler](https://odin-lang.org/docs/install/)
(raylib ships with it as a vendor library).

```sh
./build.sh        # builds into build/
./run.sh          # build & run
```

`build.fish` / `run.fish` and `build.bat` / `run.bat` do the same on
fish shells and Windows.

### Headless smoke test

```sh
odin build src -strict-style -vet -define:SMOKE=true -define:SMOKE_FRAMES=600 -out:smoke_test
./smoke_test      # runs 600 frames, writes smoke.png, exits
```

## Code layout

| File                  | Contents                                          |
|-----------------------|---------------------------------------------------|
| `src/hex.odin`        | axial hex math, hex↔world transforms, rings       |
| `src/terrain.odin`    | deterministic infinite terrain                    |
| `src/pathfinding.odin`| budgeted A* over the infinite grid                |
| `src/tank.odin`       | tank classes/stats, orders, combat, shells        |
| `src/game.odin`       | game state, economy, win conditions               |
| `src/ai.odin`         | the AI commander (build, waves, defense)          |
| `src/input.odin`      | camera + RTS mouse/keyboard controls              |
| `src/render.odin`     | grid, units, UI                                   |
| `src/main.odin`       | window + main loop                                |
