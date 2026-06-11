# TankG — PvP RTS Game Specification

A player-vs-player real-time strategy game where players command a variety
of tanks on an **infinite hexagonal grid**.

## Vision
- Top-down RTS with basic geometric graphics.
- Infinite, procedurally terrained hex battlefield — no map edges.
- A variety of tank classes with distinct roles.
- PvP at its core; online multiplayer comes later, an AI commander stands
  in for the second player until then.

## The Grid
- Pointy-top hexagons, axial coordinates, unbounded in every direction.
- Terrain is a pure function of hex coordinates (deterministic hash), so
  the world is never generated or stored:
  - **Plain** — normal movement.
  - **Rough** — passable, but movement is slowed.
  - **Rock** — impassable; pathfinding routes around it.
- The area around each HQ is always clear.

## Tank Classes
| Class     | Role                  | HP  | Speed | Range | Damage | Cost |
|-----------|-----------------------|-----|-------|-------|--------|------|
| Scout     | cheap, fast harasser  | 55  | fast  | short | low    | 60   |
| Light     | versatile mainline    | 120 | med   | med   | med    | 120  |
| Heavy     | slow breakthrough     | 330 | slow  | med   | high   | 260  |
| Artillery | long-range area siege | 85  | slow  | long  | splash | 220  |

## Economy & Production
- Each commander earns a steady credit income and starts with a small
  reserve plus an escort force.
- Tanks are produced at the HQ (hotkeys 1–4) and spawn on the nearest
  free hex.

## Controls (RTS)
- Left mouse: click or drag-box to select your tanks (Shift adds).
- Right mouse: attack-move to a hex, or attack a specific enemy under
  the cursor.
- WASD / arrows / middle-mouse drag: pan camera; mouse wheel: zoom;
  H: jump to your HQ.

## Combat
- Tanks auto-engage enemies that come within aggro range; attack-moving
  groups fight whatever they meet on the way.
- Idle and attack-moving tanks only chase a short distance, so they
  can't be kited away from their post.
- Artillery shells deal splash damage in an area.

## Win Condition
- Each side has an HQ. Destroy the enemy HQ to win.

## Current Opponent: AI Commander
Until online PvP lands, an AI commander plays the second seat under the
same rules (same income, costs, and spawn rules). It builds a mixed army,
attacks in growing waves, and defends its base when threatened.

## [not implemented yet] Online PvP
- Hosted or peer-to-peer sessions; two human commanders.
- The game state is already kept strictly separated per team to make a
  future lockstep/state-sync netcode layer straightforward.
