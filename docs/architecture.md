# Architecture

snake2d uses explicit scene composition: every runtime service and controller is owned by the main scene, and there are no Autoload singletons.

## Owned scene tree

```text
Main
├── Services
│   ├── AudioService
│   ├── HighScoreStore
│   └── SettingsService
├── GameSession
├── UIStateManager
├── GameLayer
│   └── GameViewport (CenterContainer)
│       └── GameWorld
│           ├── Gameplay
│           ├── SnakeInputAdapter
│           ├── PlayArea
│           └── SnakeCamera
├── UILayer (ResponsiveUILayer)
│   ├── MainMenu
│   ├── LayoutMenu
│   ├── OptionsMenu
│   ├── HighScoresMenu
│   ├── CreditsScreen
│   ├── PauseMenu
│   ├── ControlsTutorial
│   ├── HUDScoreLabel
│   ├── HUDModeLabel
│   ├── GameplayPauseButton
│   ├── GameOverPanel
│   └── SaveNotice
└── DebugLayer
    └── DebugOverlay
```

`Main` is the composition root. It injects authored dependencies after every child has entered the tree. A component receives only services it actually uses: `Gameplay` receives rules and audio, `OptionsMenu` receives settings, and `GameSession` receives gameplay and high-score storage.

## Runtime flow

```text
device event
  → SnakeInputAdapter
  → Gameplay.request_direction(Vector2i)
  → SnakeGame / SnakeState validation
  → SnakeGame.step()
  → Gameplay scene and audio updates
  → GameSession score or round transition
  → Main maps application state to UIStateManager presentation
```

The layers have deliberately different responsibilities:

| Layer | Responsibility | Godot dependency |
| --- | --- | --- |
| `SnakeState`, `GridBoard`, `BoardRoutes`, `WallShapes`, `SnakeGame` | Grid rules, modes, collision, growth, food, obstacles, score, timing | `RefCounted`, value types, RNG |
| `Gameplay` | Model ticking, scenes, interpolation, pooling, gameplay audio | `Node2D` and scene tree |
| `GameSession` | Application state, pause ownership, round lifecycle, high scores | `Node` and `SceneTree.paused` |
| `UIStateManager` | Visibility, focus, and transitions between UI panels | `Control`, signals, tweens |
| Services | Audio playback, settings, and persistence | Explicitly owned nodes |

## State and pause ownership

`GameSession.State` is the single application-state machine:

```text
MAIN_MENU → PLAYING ⇄ PAUSED
                ↓
             GAME_OVER
                ↓
             MAIN_MENU
```

Only `GameSession` writes `SceneTree.paused`. `Main`, services, session state, and UI inherit an always-processing mode so menus continue to work while paused. `GameWorld` explicitly uses the pausable process mode, which stops gameplay, input, and camera callbacks without per-node pause checks.

`Main` connects its owning window's focus loss to `GameSession.pause_round()`.
It does the same when the controller in use disconnects.
Alt-Tab and minimizing freeze an active round, and the gameplay HUD routes its
pointer and touch Pause button to the same session method. Pausing clears
pending touch gestures through the input-adapter state transition. After
returning to the window, the player can resume from the menu or use a pause
shortcut. The project ignores gamepads while unfocused, since the system sends
their input to every window and Start would otherwise resume the round.
During a round, `Main` handles the Pause action before focused controls receive
input because Space also selects menu items. Options can open over a paused
round, where Space selects as usual and Back returns to the pause menu.
Resuming holds the snake for `Gameplay.RESUME_HOLD_SECONDS`. Any direction input
ends the hold.
The first-move hint lives in the responsive UI layer so its text stays readable
as the board scales. `Main` selects the hint and menu prompts from the active
input device and hides the first-move hint when gameplay accepts a direction.
Touch drags require a tracked press: a late drag after pause, cancellation or
scene changes cannot recreate a cleared gesture. Input modality changes from
joypad motion only when it activates a mapped navigation/gameplay action, so
neutral axes and stick drift do not hide a mouse-controlled cursor.

Menus, pause, results and the first-move screen use Godot's low processor mode
to skip redraws when the scene is static. The ready screen keeps its camera
centered until the first move. Resizing still updates the framing directly.
Desktop idle loops run roughly every 16 ms. Web keeps browser frame scheduling
with no added sleep. Moving rounds restore camera tracking and use normal
frame pacing unless the native 30 FPS limit is enabled.

`GameSession` initializes the model and views before publishing `PLAYING`, so a state observer can inspect the new round immediately. Reconfiguration disconnects the previous gameplay dependency. Removing the session releases `SceneTree.paused`, which would otherwise survive the removed main scene.

`GameSession` commits its game-over state before emitting round notifications. Ordinary signal connections run synchronously, so observers must see the completed state; otherwise a listener can end the same round twice or have its own menu transition overwritten. Starting an already active round, including a paused one, is a no-op.

Returning to the menu from an active round records its score first, and closing
the window does the same. A round that ends normally was already recorded.
Pausing also writes the score so far, in case the game never comes back. On Web
that write happens after every meal instead of only at a pause, because a hidden
page stops before Godot copies the file to IndexedDB. The unfinished score goes
only to the file. The tables in memory gain one entry per round, so the final
score replaces it.

High Scores reads a snapshot from `GameSession` each time it opens.

`UIStateManager` presents the screens selected by `Main`. It immediately
hides the outgoing panel and turns off its processing, recursive mouse input
and recursive focus. Only the incoming panel fades, with its layout and hit
targets fixed. Reduced Motion completes that fade immediately. A focus target
may be any `Control`, and returning from a main-menu screen restores focus
to the button that opened it. See the [Control input inheritance reference](https://docs.godotengine.org/en/stable/classes/class_control.html#class-control-property-mouse-behavior-recursive).

On Web, `Main` copies the current `UIStateManager` state name to the page as
`data-snake-screen` on the root element. The browser check in `tests/web/` reads
it to follow a round, because a canvas exposes no elements. The game never reads
it back.

## Coordinates and timing

The model uses `Vector2i` cells. Presentation converts cells to pixel positions using `GameRules.cell_size`. Keeping that conversion at the adapter boundary prevents interpolation or camera motion from affecting collision rules.

`SnakeCamera` zooms so the entire playable grid fits below the HUD, and it only
pans within the space left over. All three world sizes fit in every window the
layout test covers, down to 320 by 568 and 844 by 390. A board that would need
less than half its authored size scrolls to its edges instead, unless Reduced
Motion is on. Resizing recalculates the framing and pan limits, including while
the game is paused.

`Gameplay` uses a bounded accumulator in `_physics_process`. It can catch up after a long frame without allowing an unbounded spiral of simulation work. `SnakeGame` advances only through `step()`, and interpolation changes only the displayed node positions. `Gameplay` tracks its transient eaten-food views explicitly, so cleanup cannot delete unrelated siblings. Food views cancel their spawn tween before starting consumption.

`SnakeState` keeps one follow-up direction behind the next turn. It validates
each input against the last accepted heading and consumes one turn per tick.
The head arrow shows the direction that will apply on the next tick. Accepted
turns stay queued during pause, while the input adapter clears active gestures.
Each stick axis submits one direction per deflection. It must pass a lower
release threshold before the same direction can be submitted again.

At each movement tick, the body settles into its occupied grid cells. Only
the head and the old tail cell animate between ticks. Each `SnakeSegment` has a
thin edge on every side that does not lead to the next piece of the body, so
runs that touch still show which way the snake goes. Food is a round berry with
a bright spot. Its shape matters because red food and a green snake look almost
the same to players with the common forms of color blindness.

Gameplay settles the snake into its final cells before the session pauses the
world. A collision marks the impact cell and the results panel names the cause.
`Main` keeps the gameplay screen up for `RESULTS_DELAY` before showing the
results. The player sees how the round ended, and because no menu is active yet,
a late turn, pause or tap cannot press a results button. Repeats from a key held
since the round are ignored there too.
Completing the reachable board keeps the snake's live colors and displays a
completion heading. If the board starts with no room for food, the results
screen still shows it. The play area renders underneath both the food and
its consumption animation.

`ResponsiveUILayer` compensates only when the project's canvas stretch would
shrink the UI below its authored pixel size (CSS pixels on Web, accounting for
device pixel density). It sizes full-screen menu controls
in the compensated coordinate space and reports the HUD inset to the camera in
game viewport units. The HUD mode label wraps beside the score. The font uses
distance-field rendering to stay crisp when canvas and viewport scales differ.

Each `ModeButton` on the main menu starts its mode with one press and shows
that mode's best score at the saved world size. For Obstacles that is also the
best at the saved difficulty.
`Main` rolls a new seed when the player picks Obstacles
and returns focus to the last mode played.

`WorldSizeSelector` is the picker on the main menu, the layout screen and High
Scores. The first two change the saved size through `Main`, and `Main` shows a
change on both. High Scores only uses its picker to choose a list.

`LayoutMenu` is the only screen that edits a seed or the Obstacles difficulty. It
builds its preview with
`ObstaclePatternGenerator`, the same call `SnakeGame` makes, so the preview
always matches the round. The menu reports a new difficulty and `Main` saves it
through `SettingsService`. A round keeps the difficulty and world size it started
with, so Retry and New Layout use those. `WorldSeed` owns the seed rules. New seeds have five
digits so players can share them, and no digit comes twice in a row. Typed and pasted text keeps its first nine
digits before integer conversion, so oversized input cannot overflow. Clearing
the field keeps the previous seed. A controller changes one digit at a time. The Web preset enables Godot's
virtual keyboard support, and the field requests a numeric keypad. The HUD shows
the difficulty. The seed and the world size appear only on the pause and results
screens.

The pickers open when the button is released. In a
short window the list covers its own button, and opening on the press would let
the same click choose an item.

Each menu is a `ScrollContainer` with a centering `Content` child and its authored
panel. Short windows scroll vertically and follow keyboard/controller focus;
buttons and seed/volume controls have 44-unit minimum heights. The main title
wraps on narrow screens. `ModeButton` grows with its wrapped description. Keep new panels in this layout so input coordinates,
focus scrolling and board scaling remain independent.

`ResponsiveMenuLayout` arranges each panel's authored `Primary` and `Actions`
groups side by side when there are at least 720 UI units of width. The main
menu, layout screen and Options use columns at that width, while the other panels also
require an aspect ratio of at least 2:1. Each panel has a target width that
fits within the view. The same nodes and focus paths
survive reflow, retaining the seed and keyboard focus. Before
resizing a menu root, `ResponsiveUILayer` updates its layout using the new
available size so a stale wide-panel minimum cannot prevent portrait resizing.

Full-screen controls grow toward their bottom/right edges so asynchronous
minimum-size changes from wrapped text cannot move the menu origin on resize.

Options confirmations are embedded `Window` nodes, so they explicitly use the
menu's theme and scale. Their text wraps, their buttons retain 44-unit heights,
and placement uses the embedded viewport's coordinates rather than mixing them
with physical screen dimensions. `OptionsMenu` retains its active confirmation
and recalculates that layout when the menu resizes, including while the dialog
is open.

## Data and randomness

`GameRules` is an Inspector-editable `Resource` assigned to `Main`. Board dimensions, score values, tick timing, and camera tuning can be changed without editing scripts.

`columns` and `rows` describe the Normal world. `GameRules.for_world()` returns the
same rules with the board of another world size, so the model, preview, grid and
camera need no separate notion of size. `Gameplay` picks the rules when a round
starts and emits `board_prepared`, and `Main` fits the grid, background and camera
to that board.

`SnakeGame` receives a `RandomNumberGenerator`. Normal play randomizes it; tests supply a seed. Tail colors are a deterministic presentation gradient and do not consume model randomness. Obstacle mode also sends the board size, selected difficulty and world seed through `ObstaclePatternGenerator`. That generator has its own random numbers, so the same three values always produce the same walls regardless of food placement.

`ObstaclePatternGenerator.LEVELS` describes each difficulty: how much of the
board becomes wall, how many clear cells separate two walls, how long walls are,
and which shapes and arrangements may appear.

| Difficulty | Clear cells between walls: Small, Normal, Large | Shapes | Arrangements |
| --- | --- | --- | --- |
| Easy | 2, 3, 4 | Straight walls | Scatter, Ring, Band, Clearing |
| Normal | 2, 2, 3 | Adds elbows | Adds Gates |
| Hard | 1, 2, 3 | Adds tees, steps and cups | Adds Winding |
| Expert | 1, 1, 1 | Straight walls, elbows and cups | Rooms, Halls |

The numbers in `LEVELS` belong to the Normal world, and the generator scales them
to the board:

- The amount of wall follows the side of the board and not its area. Walls are
  lines, and the way to the next meal is as long as the board is wide. With the
  same share of wall everywhere, Hard was gentle in a Small world and harsh in a
  Large one. Wall never covers more than 18% of a board.
- Wall lengths, the space between walls, the size of rooms and the number of halls
  follow the side. The number of rooms follows the area.
- Openings keep their width, because the snake does too.
- Easy and Normal leave at least two clear cells in every world size. A snake cannot
  turn around in a passage one cell wide.
- Three cells around the start stay free. In a Small world a wall may stand one cell
  closer, but not straight ahead, or no room would fit beside the start.

An arrangement gives a layout its overall shape. Ring, Band and Clearing keep part
of the board open. Gates and Winding start with long walls that have openings.
Rooms places closed rooms with doorways in different sides. Halls divides the
whole board, largest hall first, and gives every hall at least two doorways. Loose
walls then fill what is left. For each one the generator lists every spot where it
fits and picks one at random. It stops when the board has enough wall, or when 24
walls in a row found no place.

No two walls in a layout share an outline, even turned or mirrored, because
repeated or mirrored walls made different seeds look alike. There are two
exceptions. In Halls, doorways cut the long walls into straight pieces, and those
may match. Custom boards from 1,200 cells up need more walls than there are shapes,
so they may repeat an outline. The three world sizes are smaller than that.

Every arrangement aims for its level's amount of wall, which keeps two layouts of
one difficulty comparable. `BoardRoutes` rejects a layout when closing any single
free cell would cut off part of the board, so there are always two ways out. The
generator uses only whole numbers, because rounding can differ between devices.

Random walls can line up into a sign or a crude drawing that nobody intended. The
generator works against that in two steps:

- It avoids the parts such shapes are made of. The stem of a tee stands off the
  middle of its bar, a cup is no deeper than it is wide, and a layout has at most
  one zigzag for each way of bending.
- `WallShapes` checks the layout each time a wall goes in, including how separate
  walls line up. It refuses walls that run out from one spot and all bend the same
  way, and a line that stands on a short matching foot.

A refused wall is left out and the generator tries another one. The long walls of
Gates, Winding and Halls are checked together and start over. Every seed therefore
still builds walls, including one a player types, and it builds the same walls
everywhere. The rules describe plain geometry in every size, turn and mirror image,
so they refuse many harmless walls as well. They lower the odds and cannot
recognize everything a person might see. Describe a new case in the same neutral
terms. Keep names and pictures of unwanted shapes out of the code, tests and docs.

When an arrangement does not fit after several tries, the generator falls back to
the level's first one and asks for less wall each time. Even a narrow custom board
then gets some walls, unless it is too small for any.
Tests pin the walls of a few seeds because players share them. A change to the
generator that fails those tests changes shared layouts and belongs in the
release notes.

`ScoreTable` names the score lists: one per mode, and one per difficulty in
Obstacles, each once per world size. Normal difficulty keeps the `obstacles` key
and the Normal world keeps every key that earlier versions wrote, so their scores
stay visible. Those versions ignore the added keys.

Pitfall mode adds a blocked cell at the cadence shown on its menu button. A pit
never appears in the row or column ahead of the snake, which follows a queued
turn. It also has to leave two ways out of every free cell, by the same
`BoardRoutes` rule as the walls, and the pits together have to pass `WallShapes`.
Among the cells that qualify, the model first tries those outside a safety radius
around the snake, built by expanding Manhattan-distance rings. When no cell
qualifies, the board has no room and that pit is left out.

On wall-free boards, food placement samples the column-ordered free-cell list
directly. With walls, a flood fill stores blocked and visited flags in a
`PackedByteArray`. It treats the moving body as traversable and walls as
permanent. This keeps food out of sealed areas. A second pass closes every cell
with fewer than two ways in, because the snake cannot turn around there. Dead
ends hold food only when no other cell is free. A long body can still block
every route to a meal. Both paths preserve candidate order for
seeded randomness. `FILLED_BOARD` means the reachable region has no free food
cell. Terminal steps retain their original outcome and reject new directions.

## Persistence and audio

`HighScoreStore` owns the versioned, per-mode high-score file. It migrates old array-only and v1 saves into the Classic table and fails closed on malformed or unsupported data.
It checks the serialized record's length before decoding, so truncated writes
produce empty tables without engine errors or rewriting the damaged file.
The session saves the tables only when a score changes a ranking or the player
explicitly clears the scores.

Both save services write and verify a temporary file beside the destination
before replacing it. On Windows, the current file moves to a recovery path during
replacement. If the game stops between the two moves, the next load reads that
recovery file, and a truncated current file falls back to it too. A successful
save retires it. The settings and score file formats remain readable by earlier
versions.

Each service owns a `TrackedSave`, which records one of three outcomes. `NONE`
covers saved data and a first launch, where no file exists. `UNREADABLE` means
files exist but none could be read, including saves from a newer version. The
service then keeps its defaults and leaves the file alone. The next save moves
that file to `<name>.unreadable` as it publishes the replacement. `NOT_SAVED`
means the latest data is only in memory, either because a write failed or
because the browser blocks persistent storage (`OS.is_userfs_persistent()`).
Godot reports a later IndexedDB sync failure, such as a full quota, only in the
browser console, so the game cannot mention it.

`SaveNotice` turns those outcomes into one line below the menus.
`ResponsiveUILayer` shortens the menus by its height so it never covers a
control, and a round hides it. An unreadable save is mentioned until the first
round starts. A failed save stays visible in menus until a save succeeds. `Main`
retries the failed data when the player returns to the menu or quits.

`SettingsService` owns a versioned `ConfigFile`, migrates the old two-byte settings file, validates field types and finite volume values before applying them, and applies mute, effects volume, fullscreen, reduced motion, and gameplay-grid visibility. `GameplayGrid` draws its interior boundaries from `GameRules`, keeping the guide aligned when the board or cell size changes.

`SettingsService` saves the optional 30 FPS limit alongside the other display
settings. On desktop, `Main` applies it only while the snake is moving and
respects any lower launch-time cap. Menus and the first-move screen use the
launch-time frame limit and on-demand rendering. The model continues ticking
at the rate established by `GameRules`.

`AudioService` owns procedural synthesis and playback. It renders smooth
attack and release envelopes and phase-continuous sweeps. Food uses a rising
chime with brighter overtones. Collision uses a short descending buzz with
fewer harmonics than a saw wave. Both cues decay through the sweep. Harmonics
taper out as they approach Nyquist. The bounded PCM cache keys on waveform,
quantized pitch endpoints and exact sample count. Custom tone requests have
a one-second duration limit to bound render work and PCM allocation.

Playback applies cue gain, per-category attenuation, and overall effects
volume at the silent onset of each cached stream. Movement, food pickups,
collisions, and menu sounds have separate saved levels. Older saves default
each category to 100%. Setting a category to 0% skips its new cues entirely.
In-flight cues finish at their starting gain, avoiding an
abrupt gain step in Web sample playback. Muting blocks new cues immediately.
Voices route directly to Master on native and Web. The PCM peak and per-voice gain
limits leave at least 2 dB of sample headroom even with every voice active.
A reserved voice keeps the death sound available when all general voices are
busy. The service drops overflow and merges repeated requests for each menu
sound while a matching cue is already playing.

On exit, the service stops accepting cues and gives the mixer a 200 ms
wall-clock window to fade and release stopped voices. A monotonic deadline
keeps a long frame from shortening that window.

Audio startup prewarms the four fixed cues. Short movement tones follow
normalized game-speed progress from `GameRules` and enter the cache when their
speed bucket is first played. Faster movement uses shorter, quieter taps to
balance the denser rhythm. A tap already in progress covers additional
catch-up ticks, and food pickups use the food cue alone. New movement taps
start 5 dB quieter while a pickup or collision is playing. The gain is set at
the tap's onset, so the service can leave playing waveforms at a steady gain
and needs no per-frame audio update.

Settings migration writes the new format only after validating a complete
legacy record. Invalid or truncated legacy files retain defaults without
creating a new config, so a repaired legacy file can be migrated on the next load.

Display mode changes are separate from applying audio, motion and grid settings.
`SettingsService` observes the real display mode while rendered, saving and
emitting `settings_changed` only when fullscreen state differs. This keeps the
Options label and persistence synchronized with browser Escape or compositor
changes. Web startup adopts the actual mode instead of restoring fullscreen
without the fresh input gesture browsers require; native startup still applies
the saved display preference.
Godot's built-in Alt+Enter shortcut toggles from the mode its `Window` last saw.
The service reads and sets the mode through that `Window`, not `DisplayServer`,
so Options and the shortcut always start from the same state.
Minimization preserves the last visible fullscreen preference: it is a temporary
window state, not an exit from fullscreen. Observing a real windowed/fullscreen
mode after restoration still synchronizes and saves normally.

## Verification

The source suite covers these boundaries:

- Model specifications cover movement, collisions, growth, deterministic food, board completion, and timing.
- Service tests cover session idempotency and synchronous signal listeners, persistence, migration, malformed settings, and procedural PCM generation.
- Save notice tests cover a quiet first launch, unreadable files, failed writes
  and layout. The interruption test kills a second process partway through real
  saves and checks that a complete save remains.
- UI tests cover focus ownership, inactive-panel input, interrupted transitions,
  narrow/short/ultrawide layout at 1×/1.35×/2× density, breakpoint transitions,
  retained seed/focus across reflow, dialog size/centering,
  target sizes, scaled pointer hit testing, arrow-key access to every main-menu
  button, seed entry and keyboard pause/resume with frozen ticks and interpolation.
- The smoke scene instantiates `Main`, starts a round through its public API, and verifies the composed world reaches a playable state.

The source suite also runs a scripted Classic round from the menu through
pause, wall collision and retry. A native rendering run can retain milestone
captures and assertion results. See the [Basaltwater playtest recipe](basaltwater.md#repeatable-classic-playtest).

`tests/web/check.mjs` plays the packaged Web archive in Chrome before a release
is published. `tests/web/live.mjs` plays the live builds the same way after
deployment. See [building and releasing](build-and-release.md#check-the-live-builds).

Run all source checks with `./test.sh source`. Each suite must print its explicit success marker as well as exit without errors; reaching the smoke scene frame limit is not success. Persistence tests and the composed scene use per-process disposable save paths, injected before configuration runs.

On Windows, `test.ps1 source` runs the same suite catalog. Its native process
runner waits for GUI exports, checks captured errors and exit codes, and bounds
each engine process with a deadline. `test.ps1 all` additionally builds and
starts the Windows export outside the checkout.
The runner sets the child working directory explicitly, because PowerShell's
location can differ from the process-wide directory. Export smoke data/logs use
temporary child-only `APPDATA` (Windows) or `XDG_DATA_HOME` (Linux) overrides;
packaged startup requires no installed editor and cannot migrate player saves.
