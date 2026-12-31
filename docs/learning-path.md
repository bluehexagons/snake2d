# Godot learning path

This project is intended to be read from ownership outward: begin with the main scene, follow one state transition into gameplay, then study the pure rules beneath the scene adapter.

## 1. Scenes, nodes, and composition

Start with `scenes/main/main.tscn` and `scenes/main/main.gd`.

- Observe how authored children appear in the editor before the game runs.
- Put a breakpoint in `Main._ready()` and inspect the typed `@onready` references.
- Notice that `Main` wires dependencies and signals but does not implement Snake rules.
- Change a UI theme value or move a panel in the editor and observe that no gameplay code changes.

Read `docs/architecture.md` alongside the scene tree.

## 2. Resources and the Inspector

Open `resources/game_rules.tres` and its `GameRules` script.

- Inspect exported categories and ranges.
- Change `initial_tick_seconds`, board dimensions, or camera weights in the Inspector.
- Compare `game_rules_slow.tres` and `game_rules_fast.tres`, then assign either preset to `Main`.
- Follow the resource from `Main` into `Gameplay` and `SnakeCamera`.
- See how `for_world()` gives a round its board. Change `small_world` and play a Small world.

This demonstrates data-driven configuration without global constants or a custom configuration framework.

## 3. Application state and pausing

Read `core/game_session.gd`, then `scenes/ui/ui_state_manager.gd`.

- Break in `GameSession._transition_to()` and start, pause, resume, lose, and return to the menu.
- Inspect `SceneTree.paused` and the process modes of `Main` and `GameWorld` in the remote scene tree.
- Compare application state in `GameSession` with panel visibility state in `UIStateManager`.
- Read the synchronous-listener cases in `tests/game_session_test.gd`: changing state before emitting a notification prevents duplicate round completion.
- Follow the window's `focus_exited` signal from `Main` into the session's pause API.
  `tests/window_lifecycle_test.gd` checks that losing focus freezes the round,
  clears old touch gestures, and waits for an explicit resume.

The important distinction is that session state owns behavior; UI state owns presentation.

## 4. Input actions and device translation

Read the input actions in `project.godot`, followed by `TouchGesture`, `SnakeInputAdapter`, and `SnakeState.request_direction()`.

- Keyboard, gamepad, mouse, tap, and drag all become a cardinal `Vector2i`.
- A touch remains undecided until release makes it a tap or physical screen motion crosses the swipe threshold.
- `InputEventScreenDrag.screen_relative` keeps swipe motion independent of viewport content stretching.
- `Main` enables the gameplay adapter when `GameSession` enters the playing
  state. Menu navigation uses the UI's own focus handling.
- The adapter does not reject reversals or rapid turns; the model does.
- Observe how `_unhandled_input()` lets UI controls consume events before gameplay.
- Only a tracked press can produce a touch drag; pause/cancellation must not
  allow an orphan drag to recreate a gesture. Neutral joystick motion likewise
  does not indicate that the player has switched away from the mouse.

Change `drag_threshold_window_ratio` and `minimum_drag_threshold_pixels` in the Inspector to see how touch interpretation changes independently of the rules. Compare the pure gesture tests with the node-level coordinate conversion in the adapter.

## 5. Deterministic game rules

Read the model in this order:

1. `models/grid_board.gd`
2. `models/snake_state.gd`
3. `models/snake_game.gd`
4. `models/board_routes.gd` and `models/wall_shapes.gd`
5. `models/world_seed.gd` and `models/obstacle_pattern_generator.gd`
6. `tests/snake_game_test.gd`, `tests/obstacle_pattern_test.gd` and
   `tests/wall_shapes_test.gd`

Set a breakpoint in `SnakeGame.step()` and inspect one movement tick. The model uses cells rather than pixels and has no scene-node references. The tests show why entering the departing tail cell is legal and how two quick turns are applied on consecutive ticks.

Follow `_place_pit()` to see how the model expands Manhattan-distance rings
around the snake once per placement and checks that a pit leaves a way around it.
`_choose_food_cell()` checks reachability only when walls are present. Both use
ordered candidate lists so a fixed seed continues to pick the same cells.

`ObstaclePatternGenerator.LEVELS` holds the numbers behind each Obstacles
difficulty. Change one, open **Difficulty and layout** and shuffle to see its
effect. Compare `BoardRoutes.has_two_ways_everywhere()` with the slower check in
`tests/test_routes.gd`, which closes every free cell in turn.

## 6. Physics ticks and visual interpolation

Read `Gameplay._physics_process()`, `advance_one_tick()`, and `_apply_visual_interpolation()`.

- The bounded accumulator advances deterministic grid ticks.
- The head and departing tail interpolate between ticks. The other body
  segments snap into their grid cells and reuse pooled `SnakeSegment` nodes.
- Segment colors follow a deterministic gradient along the body.
- `Main._update_render_policy()` enables on-demand rendering while the board
  is waiting for the first move, paused or behind a menu. Follow that method
  to see how the native 30 FPS limit changes frame pacing during movement.

In a debug build, press F1 to open the teaching overlay. Pause and press F2 to advance one model tick at a time.

## 7. Custom drawing and reusable scenes

Compare three presentation techniques:

- `SnakeView` composes an authored `SnakeSegment` scene.
- Body segments instantiate and pool that same scene at runtime.
- `FoodView._draw()` renders rounded geometry procedurally and animates its drawing state with tweens.

These examples share a model boundary while demonstrating different Godot rendering workflows.

## 8. Signals and UI boundaries

Read one menu controller, such as `MainMenu`, and follow its request signal into `Main`.

- Menus expose intent such as `start_requested`; they do not reach into session state.
- `ModeButton` is a small authored scene reused for each mode. Its preview is
  the same `BoardPreview` control that `LayoutMenu` fills with real walls.
- `Main` connects generic click/focus sounds at the composition boundary.
- `UIStateManager` registers panels and default focus targets without knowing game rules.

Use the debugger's Signals view to inspect connections at runtime. The options volume slider is also a useful example of why focus restoration should run only when no `Control` owns focus.

## 9. Camera2D

Read `scenes/main/snake_camera.gd`.

The camera combines look-ahead, board-center pull, food attraction, and weighted snake center. The weights come from `GameRules`, making the behavior easy to tune in the Inspector.

`fit_to_viewport()` decides how much of that movement you see. It zooms until the
whole board fits and limits panning to the space left over. Compare a Small and a
Large world in a wide window.

## 10. Procedural audio and buses

Read `services/audio_service.gd` and `tests/audio_synth_test.gd`.

- Tones are rendered into PCM data in `AudioStreamWAV`.
- Attack and release envelopes make every complete stream begin and end at zero amplitude.
- Linear frequency sweeps integrate frequency over time so their waveform phase remains continuous. Harmonic amplitudes taper as they approach Nyquist.
- The pickup chime and collision buzz use different partial balances and
  decay over the course of each sweep. Compare their active RMS levels and
  durations when tuning the two cues.
- A single gain for each rendered waveform caps its PCM peak without reshaping it. Cue and settings gain are applied at playback onset so the cache can reuse a tone at different volumes. Active cues keep their gain until they finish.
- Movement pitch follows `GameRules.speed_progress_for_length()`. Its eased, quantized curve stays low early and reaches its high register near maximum speed. Each speed bucket is rendered on first use.
- The player pool never cuts an active waveform; it drops overflow and reserves one critical voice for death.
- New movement taps start quieter while a pickup or collision plays. This
  ducking uses the tap's playback gain and leaves its cached PCM reusable.
- Per-voice gain limits keep the combined output below clipping, including in Web sample playback.
- Settings are injected from `SettingsService`; audio does not load files itself.

## 11. Persistence and settings

Read `HighScoreStore`, `SettingsService`, `TrackedSave`, and `tests/persistence_test.gd`.

Trace fullscreen separately from other settings: a browser or compositor can
change display mode outside the Options menu, and Web startup needs a fresh
user gesture before entering fullscreen. The settings service observes that
runtime state and notifies the menu without reapplying display mode when volume
or grid settings change.

- High scores use a versioned variant document with legacy support.
- Settings use sectioned `ConfigFile` data and migrate the old format.
- The options menu calls `SettingsService` and refreshes its controls when
  `settings_changed` fires. The volume slider updates without emitting a
  second change signal.
- Minimizing a fullscreen window must preserve its saved preference until a
  real visible mode change can be observed.
- Reduced Motion skips panel fades and fits the whole board in the viewport.
  The native frame limit is a separate setting for moving rounds.
- Treat deserialized values as untrusted types: a `ConfigFile` can parse successfully while containing an array where a boolean belongs. Follow the malformed-settings tests.
- Follow a failed write from `SaveFile.write()` through `TrackedSave.problem` to
  the line `SaveNotice` shows. Compare how `TrackedSave.read()` treats a missing
  file and one it cannot read.
- Run `tests/save_interruption_test.gd` to see a second process stopped partway
  through a save.
- Notice how `TestFiles` and injected legacy/save paths isolate tests from player data before `Main._ready()` runs.

## 12. Headless tests and exports

Read `test.sh`, the files under `tests/`, and `export_presets.cfg`.

Run:

```bash
./test.sh source
./build.sh linux
./test.sh linux-export
```

The tagged release workflow runs the same source checks before building
exports. The [repeatable Classic playtest](basaltwater.md#repeatable-classic-playtest) can
also run with native rendering and retain captures of its stages. Read
`ResponsiveUILayer` and `tests/ui_layout_test.gd` to see how menu coordinates
compensate for viewport stretch while the board retains its scale. The layout
suite checks narrow portrait, short landscape, ultrawide windows, focus scrolling
and engine-routed pointer/keyboard events with disposable settings and score
files. Follow `ResponsiveMenuLayout` to see how two authored groups switch
between vertical and horizontal arrangements without recreating controls or
losing seed input and focus. Its breakpoint uses the compensated menu size.
`tests/menu_input_test.gd` covers keyboard and controller seed entry, pasted
text and oversized values.
