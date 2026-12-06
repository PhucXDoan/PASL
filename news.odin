package main



main :: proc() {



    // Raylib initializations.

    raylib.SetTraceLogLevel(.WARNING)
    raylib.SetConfigFlags({ .MSAA_4X_HINT })

    WINDOW_DIMENSION_PX :: 800

    raylib.InitWindow(
        width  = WINDOW_DIMENSION_PX,
        height = WINDOW_DIMENSION_PX,
        title  = "NEWS",
    )
    defer raylib.CloseWindow()

    raylib.SetTargetFPS(raylib.GetMonitorRefreshRate(raylib.GetCurrentMonitor()))
    raylib.SetExitKey(nil)

    random_generator_state   := rand.create(1337)
    context.random_generator  = rand.default_random_generator(&random_generator_state)



    // Assets.

    @(static)
    font : raylib.Font

    font = raylib.LoadFontEx(
        fileName       = "./SpaceMono-Bold.ttf",
        fontSize       = 100,
        codepoints     = nil,
        codepointCount = 0,
    )



    // Program state.

    program :  Program
    Program :: struct {
        view_position     : raylib.Vector2,
        view_zoom         : Spline(f32),
        word_grid_letters : [10][25]rune
    }

    DIRECTIONS :: [][2]int {
        {  1,  0 },
        {  1,  1 },
        {  0,  1 },
        {  0, -1 },
        {  1, -1 },
    }



    // Update loop.

    for !raylib.WindowShouldClose() {

        defer free_all(context.temp_allocator)

        frame_delta_time := raylib.GetFrameTime()



        // Process the user's input.

        processing_key_presses: for {

            key := raylib.GetKeyPressed()

            #partial switch key {

                case .KEY_NULL: {
                    break processing_key_presses
                }

                case .ESCAPE: {
                }

                case .A ..= .Z: {
                }

            }

        }

        if raylib.IsMouseButtonDown(.LEFT) {
            delta_pixel_space       := raylib.GetMouseDelta()
            delta_view_space        := from_pixel_to_view_space(program, delta_pixel_space, offset_origin = false)
            program.view_position.x -= delta_view_space.x
            program.view_position.y -= delta_view_space.y
        }

        program.view_zoom.target = clamp(program.view_zoom.target + 0.1 * raylib.GetMouseWheelMove(), -1, 1)
        program.view_zoom.lambda = -30
        spline_dampen(&program.view_zoom, frame_delta_time)



        // Update word grid.

        WORDS := []string {
            "PENPALS",
            "WACKY",
            "BOROUGHS",
            "HORSE",
            "BEATLES",
            "THANATOPHOBIC",
            "NONEUCLIDEAN",
            "CYLINDRICAL",
            "BOMBUSIMPATIENS",
            "VAMPIRE",
            "PORKCHOPS",
            "WONTONS",
            "BOOKS",
            "RAINBOWS",
            "TIMETRAVEL",
            "CHAINMAILLE",
            "BUBBLES",
            "ECLECTIC",
        }

        @(static)
        most_recent_update : time.Time

        @(static)
        current_placing_word_i := 0

        if time.diff(most_recent_update, time.now()) >= 250 * time.Millisecond {

            most_recent_update = time.now()

            if current_placing_word_i < len(WORDS) {

                best_delta               :  [2]int
                best_starting_coordinate :  [2]int
                best_score               := 0
                best_exists              := false

                for _ in 0 ..< 1024 {

                    delta                 := rand.choice(DIRECTIONS)
                    starting_coordinate   :  [2]int
                    starting_coordinate.x =  rand.int_max(len(program.word_grid_letters[0]))
                    starting_coordinate.y =  rand.int_max(len(program.word_grid_letters   ))
                    score                 := 0
                    valid                 := true
                    {

                        current_coordinate := starting_coordinate

                        for word_letter, word_letter_i in WORDS[current_placing_word_i] {

                            valid &&= 0 <= current_coordinate.y && current_coordinate.y < len(program.word_grid_letters)

                            if !valid {
                                break
                            }

                            current_letter := program.word_grid_letters[current_coordinate.y][current_coordinate.x]

                            valid &&= current_letter == '\x00' || current_letter == word_letter

                            if current_letter == word_letter {
                                score += 1
                            }

                            if !(0 <= current_coordinate.x + delta.x && current_coordinate.x + delta.x < len(program.word_grid_letters[0])) {
                                score += 1
                            }

                            current_coordinate    += delta
                            current_coordinate.x %%= len(program.word_grid_letters[0])

                        }

                    }

                    if valid && best_score <= score {
                        best_delta               = delta
                        best_starting_coordinate = starting_coordinate
                        best_score               = score
                        best_exists              = true
                    }

                }

                if best_exists {

                    current_coordinate := best_starting_coordinate

                    for letter, letter_i in WORDS[current_placing_word_i] {

                        program.word_grid_letters[current_coordinate.y][current_coordinate.x] = letter

                        current_coordinate    += best_delta
                        current_coordinate.x %%= len(program.word_grid_letters[0])
                        current_coordinate.y %%= len(program.word_grid_letters   )

                    }

                    current_placing_word_i += 1

                }

            } else {

                for letter_iy in 0 ..< len(program.word_grid_letters) {

                    for letter_ix in 0 ..< len(program.word_grid_letters[0]) {

                        if program.word_grid_letters[letter_iy][letter_ix] == '\x00' {

                            program.word_grid_letters[letter_iy][letter_ix] = 'A' + rune(rand.int_max(26))

                            duplicated := false

                            for word in WORDS {

                                _, _, unique := find_unique_coordinate_for_word(program, word)

                                if !unique {
                                    duplicated = true
                                    break
                                }

                            }

                            if duplicated {
                                program.word_grid_letters[letter_iy][letter_ix] = '\x00'
                            }

                        }

                    }

                }

            }

        }



        // Render.

        {

            raylib.BeginDrawing()
            defer raylib.EndDrawing()

            raylib.ClearBackground(raylib.BLACK)



            // Draw the primary grid boundary.

            primary_grid_dimensions_view_space := raylib.Vector2 {
                f32(len(program.word_grid_letters[0])) * 20,
                f32(len(program.word_grid_letters   )) * 20,
            }

            primary_grid_pixel_space := from_view_to_pixel_space(
                program,
                {
                    -primary_grid_dimensions_view_space.x / 2,
                    -primary_grid_dimensions_view_space.y / 2,
                    primary_grid_dimensions_view_space.x,
                    primary_grid_dimensions_view_space.y,
                }
            )

            raylib.DrawRectangleLinesEx(
                rec   = primary_grid_pixel_space,
                thick = 1,
                color = raylib.WHITE,
            )



            // Draw the letters.

            word_grid_color_indices :  [len(program.word_grid_letters)][len(program.word_grid_letters[0])]int
            WORD_GRID_COLOR_PALLETE := [?]raylib.Color {
                { 255, 255, 255, 255 },
                { 255, 255,   0, 255 },
                {   0, 255,   0, 255 },
                {   0, 255, 255, 255 },
                {   0,   0, 255, 255 },
            }

            for word in WORDS {

                word_start, word_direction := find_unique_coordinate_for_word(program, word) or_continue

                for word_letter, word_letter_i in word {

                    current_ix := (word_start.x + word_direction.x * word_letter_i) %% len(program.word_grid_letters[0])
                    current_iy := (word_start.y + word_direction.y * word_letter_i) %% len(program.word_grid_letters   )

                    word_grid_color_indices[current_iy][current_ix] = min(word_grid_color_indices[current_iy][current_ix] + 1, len(WORD_GRID_COLOR_PALLETE))

                }

            }

            for grid_iy in -2 ..= 2 {

                for grid_ix in -2 ..= 2 {

                    for letter_iy in 0 ..< len(program.word_grid_letters) {

                        for letter_ix in 0 ..< len(program.word_grid_letters[0]) {



                            // Draw the letter.

                            {

                                font_size := (
                                    min(
                                        primary_grid_pixel_space.width  / len(program.word_grid_letters[0]),
                                        primary_grid_pixel_space.height / len(program.word_grid_letters   ),
                                    ) * 1.4
                                )

                                letter := program.word_grid_letters[letter_iy][letter_ix]
                                text   := transmute(cstring) raw_data([]u8 {
                                    u8(program.word_grid_letters[letter_iy][letter_ix]) if letter != '\x00' else '.',
                                    '\x00',
                                })

                                spacing  := font_size / f32(font.baseSize)
                                position := raylib.Vector2 {
                                    primary_grid_pixel_space.x + ((f32(letter_ix) + 0.5) / len(program.word_grid_letters[0]) + f32(grid_ix)) * primary_grid_pixel_space.width,
                                    primary_grid_pixel_space.y + ((f32(letter_iy) + 0.5) / len(program.word_grid_letters   ) + f32(grid_iy)) * primary_grid_pixel_space.height,
                                }

                                text_measurement := raylib.MeasureTextEx(
                                    font     = font,
                                    text     = text,
                                    fontSize = font_size,
                                    spacing  = spacing,
                                )

                                raylib.DrawTextPro(
                                    font     = font,
                                    text     = text,
                                    position = position,
                                    origin   = text_measurement / 2,
                                    rotation = 0,
                                    fontSize = font_size,
                                    spacing  = spacing,
                                    tint     = (
                                        grid_ix != 0 || grid_iy != 0
                                            ? raylib.GRAY
                                            : WORD_GRID_COLOR_PALLETE[word_grid_color_indices[letter_iy][letter_ix]]
                                    )
                                )

                            }



                        }

                    }

                }

            }



            // TODO

            if current_placing_word_i < len(WORDS) {

                raylib.DrawTextPro(
                    font     = font,
                    text     = fmt.ctprintf("{}", WORDS[current_placing_word_i]),
                    position = { 20, 0 },
                    origin   = { 0, 0 },
                    rotation = 0,
                    fontSize = 64,
                    spacing  = 64 / f32(font.baseSize),
                    tint     = { 255, 0, 0, 255 },
                )

            }



        }

    }



    // Miscellaneous routines.

    from_view_to_pixel_space :: proc {
        from_view_to_pixel_space_vector,
        from_view_to_pixel_space_rectangle,
    }

    from_view_to_pixel_space_vector :: proc(program : Program, vector : raylib.Vector2) -> raylib.Vector2 {
        return (
            { WINDOW_DIMENSION_PX / 2, WINDOW_DIMENSION_PX / 2 }
            + (vector - program.view_position) * math.exp(program.view_zoom.actual)
        )
    }

    from_view_to_pixel_space_rectangle :: proc(program : Program, rectangle : raylib.Rectangle) -> raylib.Rectangle {
        top_left     := from_view_to_pixel_space_vector(program, { rectangle.x                  , rectangle.y                    })
        bottom_right := from_view_to_pixel_space_vector(program, { rectangle.x + rectangle.width, rectangle.y + rectangle.height })
        return {
            x      = top_left.x,
            y      = top_left.y,
            width  = bottom_right.x - top_left.x,
            height = bottom_right.y - top_left.y,
        }
    }

    from_pixel_to_view_space :: proc(program : Program, pixel : raylib.Vector2, offset_origin := true) -> raylib.Vector2 {

        result := pixel

        if offset_origin {
            result -= { WINDOW_DIMENSION_PX / 2, WINDOW_DIMENSION_PX / 2 }
        }

        result /= math.exp(program.view_zoom.actual)

        if offset_origin {
            result += program.view_position
        }

        return result

    }

    find_unique_coordinate_for_word :: proc(program : Program, word : string) -> (
        word_start     : [2]int,
        word_direction : [2]int,
        word_unique    : bool,
    ) {

        for start_iy in 0 ..< len(program.word_grid_letters) {

            for start_ix in 0 ..< len(program.word_grid_letters[0]) {

                for direction in DIRECTIONS {

                    valid := true

                    for word_letter, word_letter_i in word {

                        current_ix := (start_ix + direction.x * word_letter_i) %% len(program.word_grid_letters[0])
                        current_iy := (start_iy + direction.y * word_letter_i) %% len(program.word_grid_letters   )

                        if program.word_grid_letters[current_iy][current_ix] != word_letter {
                            valid = false
                            break
                        }

                    }

                    if valid {
                        return { start_ix, start_iy }, direction, true
                    }

                }

            }

        }

        return

    }

}



Spline :: struct($T : typeid) {
    actual : T,
    target : T,
    lambda : f32,
}

spline_dampen :: proc(spline : ^Spline($T), delta_time : f32) {

    when T == raylib.Color {
        interpolate :: raylib.ColorLerp
    } else {
        interpolate :: linalg.lerp
    }

    spline.actual = interpolate(
        spline.target,
        spline.actual,
        math.exp(spline.lambda * delta_time),
    )

}



import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:math/linalg"
import "core:time"
import "vendor:raylib"
