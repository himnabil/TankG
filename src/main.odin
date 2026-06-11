package main

import rl "vendor:raylib"

SCREEN_WIDTH :: 1280
SCREEN_HEIGHT :: 720

// Build with -define:SMOKE=true to run a fixed number of frames, dump a
// screenshot, and exit. Used for automated sanity checks.
SMOKE :: #config(SMOKE, false)
SMOKE_FRAMES :: #config(SMOKE_FRAMES, 300)

main :: proc() {
    rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT})
    rl.InitWindow(SCREEN_WIDTH, SCREEN_HEIGHT, "TankG - Hex RTS")
    defer rl.CloseWindow()
    when !SMOKE {
        rl.SetTargetFPS(60)
    }

    game: Game
    game_init(&game)
    defer game_destroy(&game)

    camera := rl.Camera2D{
        target = hex_to_world(PLAYER_HQ_HEX),
        offset = {SCREEN_WIDTH / 2, SCREEN_HEIGHT / 2},
        zoom   = 1,
    }
    in_state: Input
    when SMOKE {
        frame := 0
    }

    for !rl.WindowShouldClose() {
        when SMOKE {
            frame += 1
            if frame == SMOKE_FRAMES {
                rl.TakeScreenshot("smoke.png")
            }
            if frame > SMOKE_FRAMES {
                break
            }
        }
        dt := min(rl.GetFrameTime(), 1.0 / 20.0)
        when SMOKE {
            dt = 1.0 / 60.0
        }
        camera.offset = {f32(rl.GetScreenWidth()) / 2, f32(rl.GetScreenHeight()) / 2}

        update_input(&game, &in_state, &camera, dt)
        game_update(&game, dt)

        rl.BeginDrawing()
        rl.ClearBackground(BG_COLOR)
        rl.BeginMode2D(camera)
        draw_world(&game, camera)
        rl.EndMode2D()
        draw_ui(&game, &in_state)
        rl.EndDrawing()

        free_all(context.temp_allocator)
    }
}
