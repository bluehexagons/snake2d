# Manual interaction checks

Headless tests verify rules and scene behavior, but cannot establish real-device input, rendered layout, or audible quality. The matrix describes the full coverage target; the limited recorded run below does not establish native-device coverage. For each run, record commit, Godot version, OS/browser, device, and pass/fail with reproduction steps.

| Area | Steps | Expected result |
| --- | --- | --- |
| Desktop keyboard | Start, turn, pause, resume, lose, restart, return to menu | Exactly one legal turn per tick; paused rounds retain their board and score |
| Focus loss | Start moving, Alt-Tab or minimize, return to the window, then resume | Focus loss pauses immediately; returning keeps the pause menu up; an old touch cannot turn after resume |
| Controller | Navigate all menus, start each mode, change a layout seed digit by digit, adjust volume, cancel and accept reset dialogs | Focus stays in the active panel; sliders and seed input remain usable |
| Controller in another window | Pause by switching to another window, then press Start, B and the D-pad there | The round stays paused and the menu selection does not move |
| Controller at rest | Move the mouse during a round with a controller connected and untouched | Neutral/deadzone/unmapped axes do not hide the mouse cursor; mapped stick movement still switches to controller input |
| World size | Pick each world size on the main menu and play every mode in it. Change the size on the layout screen, use New Layout, then reopen the game | The whole board stays in view at each size. The main menu and layout screen agree, New Layout keeps the size, and so does reopening the game. Each size has its own list in High Scores. |
| Obstacles difficulty | Open Difficulty and layout, pick each difficulty and shuffle a few times. Play one, use New Layout, then reopen the game | The walls get denser from Easy to Expert, Easy walls have no corners and only Expert builds rooms. New Layout keeps the difficulty, and so does reopening the game. Each difficulty has its own list in High Scores. |
| Pitfall pits | Play Pitfall in a Small world until about ten pits are out | A new pit never appears straight ahead of the snake, and every gap between pits has a second way out |
| Layout seeds | Open Difficulty and layout, shuffle, type a seed, paste text such as "Seed 48213", and paste an oversized number | The preview follows each change. Only digits stay, up to nine, and Play starts the previewed walls. |
| Web touch seed entry | On a phone, open Difficulty and layout, tap the Seed field, replace the seed, dismiss the keyboard and play | The numeric keyboard opens and the round builds the previewed walls. The pause menu shows the seed. |
| Fast menu changes | Open Options and immediately go back; press Start then immediately move or pause | Fading panels cannot take focus, activate buttons, or swallow gameplay input |
| Crash and results | Crash while still pressing keys, tapping or holding a direction | The crash stays in view for half a second, then the results open with the replay button selected |
| Pause and resume | Pause a fast round, change a setting in Options, go back and resume. Resume again by steering | The snake waits about half a second, or moves as soon as you steer |
| Leaving early | Score, then choose End Run. Score again and close the window mid-round | Both scores appear in High Scores |
| Closed browser tab | Score in the Web build, switch to another tab, close the game's tab and open it again. Repeat on a phone by leaving the browser | The unfinished round's score is in High Scores |
| Update from an older release | Score in the previous release's Web build, then open the new build at the same address in the same browser | The old score shows in the menu and in High Scores |
| Color vision | View a long snake beside food with a color-blindness filter | Food stands out by shape and highlight, and touching body runs stay separate |
| Controller disconnect | Turn off the controller during a round played with it | The round pauses |
| High Scores | Open a long score table, focus the list, scroll with keyboard or controller, and switch modes | Focus is visible on the list. Up and Down scroll it, Left and Right return to the mode selector or Back, and the mode picker leaves the list alone. Each table opens at rank one. |
| Native touch | Tap, swipe, cancel a touch, add a second finger, pause/resume mid-gesture | One direction per gesture; no duplicate emulated mouse turn; old gestures are cleared |
| Web pointer | Switch between touch and mouse, drag outside the canvas and release, return to the game | No stuck drag or duplicate turn; direction matches the visible snake |
| Layout | Resize while playing and in every menu; try narrow/tall and wide/short windows | Controls remain reachable and grid, food, snake, and camera stay aligned |
| Reduced Motion | Enable in Options, visit the menus and play a round on a small window | Panels appear immediately and the camera fits the full board without tracking the snake |
| 30 FPS Limit | Enable in desktop Options, play a round, pause and resume, then restart the app | Moving play uses up to 30 FPS with the same grid speed, menus and pause use the normal idle policy, and the setting survives restart. Web Options omits the setting. |
| Audio | Play at starting and maximum speed, eat, lose, pause and navigate menus quickly. Adjust Effects Volume again during the food preview, then mute and unmute. | Food and collision cues stay distinct. Fast movement and menu focus stay quiet. Active cues end without a click or sudden cut. New cues use the selected volume, and mute prevents new playback while active cues finish. |
| Audio categories | Adjust each sound slider. Set Movement to 0%, reopen the game, then play a round and navigate menus. | The sliders preview their own cues. Only the movement taps are silent after reopening. Reset Settings restores every category to 100%. |
| Save/reload | Change settings and earn scores in all modes; restart the application | Settings persist and scores remain separated by mode, Obstacles difficulty and world size |
| Blocked saves | Open the Web build with site data blocked, then finish a scoring round and change a setting. On desktop, make the save folder read-only first. | Results and Options show one line saying what will be lost. Rounds and first launches show nothing. |

Use a temporary OS account or back up saves before manually testing reset actions. Automated persistence and smoke tests already use disposable paths.

Use the [repeatable Classic playtest](basaltwater.md#repeatable-classic-playtest)
to capture the menu, pause, wall collision and retry. Use the matrix for
physical devices, actual focus changes and audible quality.

## Recorded Windows compatibility review — 2026-11-09

Revision `2562297`, standard Godot 4.7.2 stable on native Windows 11:

- `test.ps1 all` passed all nine source suites, composed-scene smoke, Windows
  release export and packaged headless startup. Git Bash source checks also
  passed. Matching official Windows templates came from an existing isolated
  self-contained editor; the archive matched its previously verified SHA-256
  digest and the template version matched the engine. Account templates were
  not replaced.
- PowerShell 5.1 and 7 script contracts passed, including a compiled GUI
  executable fixture, nonzero exits, errors on stderr with exit zero,
  deadlines, Unicode/space/literal-percent paths, and missing-editor startup.
  All eight Bash tooling contracts passed with native Windows Python and Git
  Bash. Fixtures now write LF explicitly instead of Windows-translated newlines.
- Review found that PowerShell's location did not reliably set the child CWD,
  so the earlier export check could inherit the source directory. The runner
  now sets `ProcessStartInfo.WorkingDirectory` explicitly. It also resolves
  Godot only for source/build checks, allowing export-only qualification
  without an installed editor.
- Packaged smoke now isolates Godot saves/logs with a child-only `APPDATA`
  override; the Linux runner uses `XDG_DATA_HOME`. Real Windows startup and
  legacy migration were verified inside a disposable profile. A relocated
  real Windows package passed from a path with spaces, non-ASCII text and
  literal `%TEMP%`. Removing its `.pck` produced the missing-data error and
  was rejected at a deliberately shortened three-second deadline.
- Basaltwater's supervised native rendered composition and UI layout suites
  passed without engine errors. Layout coverage includes narrow, short and
  wide windows, synthetic 1×/1.35×/2× densities, pointer hit testing, focus,
  confirmation resizing and keyboard pause/resume with frozen ticks.
- The release executable was also inspected on a 100% scale desktop using a
  disposable profile. Captures confirmed rendered main/options/gameplay,
  pause and game-over screens. Injected native pointer/keyboard input opened
  Options, toggled fullscreen on/off with the correct saved state, returned
  to the menu, started Classic, paused, and resumed into a normal game-over
  transition. The owned window closed cleanly.
- GitHub CI passed for this revision, including Linux source/build/package
  checks and Windows source/export/startup plus PowerShell 5.1/7 fixtures.

Still open: actual Windows display scales above 100% and mixed-DPI monitor
moves, physical controller/touch devices, audible quality/latency, and manual
save/reload across modes. Synthetic density cases do not establish Windows DPI
detection. Native Linux execution was not repeated on this Windows host; CI
covered the Linux export runner. The optional local cross-platform build also
reported absent Web templates; this did not block Windows qualification.
Raw logs, receipts, profiles and captures remain outside Git.

### Focus, damaged saves and release archives follow-up

Runtime revision `4049270` and package workflow revision `0d2bc49`:

- Reproduced focus loss advancing the round and retaining an unfinished touch.
  The new window lifecycle suite failed before the fix, then passed with the
  window wired to the session's pause API. It covers menu/game-over stability,
  frozen ticks and interpolation, explicit resume, and clearing old gestures.
- Reproduced engine errors from empty, header-truncated and payload-truncated
  score records. Length validation now rejects those records before decoding.
  Persistence tests include invalid payload lengths, preservation of damaged
  files during reads, and recovery by saving a complete new record.
  The Windows release executable also started without errors with a one-byte
  score file in a disposable profile; its hash remained unchanged.
- All ten source suites, composed smoke, native Windows release export and
  packaged startup passed. PowerShell 5.1/7 contracts and all eight Python/Git
  Bash tooling contracts passed. The lifecycle suite also passed as a rendered
  Basaltwater native task.
- Minimized and restored the real release executable through the native desktop
  adapter. Captures confirmed gameplay before minimizing and the pause menu
  after restoring. The restored window remained paused, then closed with exit
  zero and no engine errors. Its saves/logs used a disposable profile.
- A locally archived/extracted Windows package passed the explicit
  `-WindowsExportPath` runner from a Unicode/space/literal-percent path with a
  deliberately missing editor. Actionlint passed for the changed workflows.
  CI and release now share a Windows archive check; release publication depends
  on that check and downloads the same retained archives for publishing.
  [CI passed for `0d2bc49`](https://github.com/bluehexagons/snake2d/actions/runs/42702409798),
  including the Linux-built archive's startup on a separate Windows runner.
- A disposable two-process source probe wrote settings and distinct scores for
  all three modes, then restarted Godot and composed `Main` again. Scores, mute,
  volume, reduced motion and grid visibility reloaded correctly. This adds
  automated application-restart coverage; physical play/save/reload remains a
  separate manual check.

Actual mixed-DPI/above-100% Windows displays and physical devices remain open.
Godot's `screen_get_scale()` is not implemented on Windows, so the earlier Web
density handling cannot simply be extended by removing its platform guard.
See the [DisplayServer reference](https://docs.godotengine.org/en/stable/classes/class_displayserver.html#class-displayserver-method-screen-get-scale).

### Fullscreen, controller noise and seed bounds follow-up

Runtime revision `dd9c4a2`, native Windows Godot 4.7.2:

- A rendered fullscreen/minimize probe reproduced the saved fullscreen
  preference changing to false while minimized. The settings observer now
  preserves the last visible mode during minimization. Headless persistence
  tests cover notification/save behavior; the rendered window lifecycle suite
  enters fullscreen, minimizes, checks memory and disk, then restores windowed.
- A touch drag arriving after pause/resume or cancellation recreated a cleared
  gesture and emitted a turn. The adapter now ignores drags without a fresh
  tracked press. Regressions cover stale drag/release and a valid new swipe.
- Neutral, drifting and unmapped joystick motion previously selected controller
  input and could hide the mouse cursor. Routed engine-event tests now verify
  those events retain mouse input while mapped movement still switches modes.
- Typing twenty digits as a world seed reproduced integer-conversion engine
  errors and a negative overflowed seed. Text length/range limits and clamping
  before conversion now protect entry, launch, generation and gamepad adjustment.
  The new menu-input suite covers normal keyboard entry, twenty-digit typing,
  a thousand-character insertion through the text-edit path, zero and an
  externally assigned oversized numeric value.
- All eleven source suites and composed smoke passed through PowerShell and
  Git Bash. `test.ps1 all` also built and started the Windows release package.
  The menu-input and window-lifecycle suites both passed with native rendering,
  including actual fullscreen/minimize behavior, without engine errors.
- [CI passed for `dd9c4a2`](https://github.com/bluehexagons/snake2d/actions/runs/42705756978),
  including Linux source/exports, native Windows source/export checks and
  startup of the Linux-built Windows archive on a separate Windows runner.
- A disposable deterministic playout probe covered 300 runs across all three
  modes, with small boards, varied pit cadence and seeds including 999999999.
  Across 30,795 steps and 3,820 meals, paired models stayed deterministic and
  score, growth, body occupancy and food placement invariants held.
- A rendered native audio-bus recording probe mixed a burst of general cues
  with the reserved death cue. Its post-limiter PCM peak remained below
  clipping; recording after mute produced silent samples. This checks engine
  mixing/output and mute behavior, not speaker quality or perceived latency.

Joystick/touch events here were injected; this does not qualify physical
controllers or touch hardware. Higher/mixed display scales and audible quality
remain outside this machine's completed checks. Evidence stays outside Git.

## Recorded Windows automated qualification — 2026-10-28

Windows 11 Home (10.0.26100), standard Godot 4.7.2 stable, with the Windows
tooling and settings-migration changes committed with this record:

- PowerShell and Git Bash source suites passed, including all eight script
  suites and the composed-scene smoke. Native script failure-contract fixtures
  passed, including a deadline and paths with literal percent expressions.
- The native Windows release export passed headless startup from outside the
  checkout. Its GUI process was explicitly awaited. Removing the `.pck` caused
  a bounded failure; it was not accepted as a successful launch.
- Official 4.7.2 export templates were verified against the release SHA-256
  digest and used through an isolated self-contained editor under ignored
  `artifacts/review/windows-qualification/`, without replacing account templates.
- No rendered desktop, physical controller/touch, audible audio, or manual
  save/reload result is established by this automated run. The interaction
  matrix above remains open for those boundaries.

The local workload was repeated at commit
`d44b43bf0430fdccdc0a8799e538211487dc0193` using `test.ps1 all`:
all eight source suites, composed-scene smoke, Windows release export and
headless exported startup outside the checkout passed again. The matching
template archive still hashes to
`f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011`;
the self-contained editor kept those templates separate from account settings.
The host operator reported successful reboots. This rerun adds no manual
interaction or fresh-machine installation evidence; retain those checks above.
Use the shared
[local Windows qualification report](https://github.com/bluehexagons/basaltwater/blob/main/docs/workstations/windows-qualification.md)
to record host and workload results separately.

## Recorded audit run — 2026-09-07

Engine: Godot 4.7.2 stable. VM-local managed Playwright Chromium on Linux,
release Web export over a loopback server. Code: `0681a75` plus the session
lifecycle changes committed with this record.

- Passed: main menu rendering, starting Classic, a short arrow-key movement,
  Escape pause/resume, quitting to the menu, opening Options, and toggling
  reduced motion. Two paused-frame captures 700 ms apart were byte-identical.
- At 1280×720, the inspected menu and options controls fit the viewport.
- **Usability finding at 390×844:** Options fits, but text and button targets
  become too small because the UI follows the game's viewport scaling. This
  needs responsive UI sizing before mobile usability can be considered passed.
- No browser console errors. Four Chromium GPU `ReadPixels` performance warnings
  were reported during capture; no context loss or rendering failure occurred.
- Source suite, all three release exports, and Linux export startup passed.
  Windows was exported but not executed.
- Still unverified: native touch/cancellation, physical controllers, audible
  quality/latency, browser switching between physical mouse and touch, and
  persistence across a full browser restart.

## Recorded CachyOS automated qualification — 2026-11-09

Maintenance revision `92d55df`, standard Godot 4.7.2 stable on CachyOS:

- All eight source suites and the composed-scene headless smoke passed through
  `./test.sh all`, followed by Linux release export and packaged startup.
- `./build.sh all` produced Web, Windows and Linux release exports using the
  matching official standard templates, verified against the upstream SHA-512
  checksum and template version before installation. This resolved the initial
  missing-template failure without changing the project's engine pin.
- Linux packaged startup passed outside the checkout. Temporarily removing
  its `.pck` produced the missing-project-data error and hit the deliberately
  shortened three-second deadline; it was rejected. Restoring the package
  restored successful startup.
- All eight Bash tooling contract tests passed, including process deadlines,
  errors reported with exit zero, required markers, Basaltwater engine
  discovery and paths with spaces/non-ASCII characters. Bash syntax checks and
  Git whitespace checks passed.
- The composed-scene smoke also passed as a rendered Basaltwater native
  development task in the KDE Wayland session. The engine reported OpenGL 4.6,
  Mesa 26.2.6, Compatibility renderer and Intel Arc graphics. This checks scene
  behavior with a graphics context; no screenshot/layout review, physical input
  or audible audio qualification is established.
- Basaltwater's project prerequisite and cleanup-policy inspection succeeded.
  Generated-output cleanup preview reported incomplete open-file inspection
  for non-dumpable account processes; no cleanup was applied.

Windows was exported here but not executed. Browser execution, controller,
physical touch, audio quality and the known narrow-screen sizing issue remain
covered by the open manual interaction matrix, not this automated run.

## Responsive UI and native input follow-up — 2026-11-09

Godot 4.7.2 on CachyOS, with the responsive menu changes committed alongside
this record:

- All nine source suites and the composed-scene smoke passed. The new layout
  suite covers 320×568, 390×844, 844×390 and 1280×720. It checks panel widths,
  authored pixel scale, 44-pixel button/seed targets, focus-following scroll,
  mode popup opening, scaled pointer hits and P/Escape pause/resume. Paused
  frames retain the model tick and interpolation accumulator. All saves use
  disposable injected paths.
- The same layout suite passed with the native Compatibility renderer and
  Intel Arc OpenGL context. Rendered captures were inspected for portrait
  Options, main menu/seed, Credits, mode popup, short-landscape scrolling and
  desktop main-menu layout. Distance-field fonts resolve the blur exposed by
  independent menu scaling. Raw captures remain private and outside Git.
- A separate desktop loop through existing owner-approved KDE portal access
  verified pointer Start, keyboard movement to wall collision, P pause/resume,
  Escape pause and pointer return to menu. A disposable fixture checked that
  tick/interpolation values survive pause/resume; it did not use player saves.
- Web, Windows and Linux exports and Linux packaged startup passed after the
  changes. Exporting establishes packaging, not native Windows/browser input.

The September narrow-screen sizing finding is addressed in the native layout.
Real-phone touch/scrolling, browser rendering, physical controllers and audible
quality remain unverified by this follow-up.

## Chromium Web follow-up — 2026-11-09

Godot 4.7.2 release Web export on the CachyOS workstation, served on loopback
HTTP and exercised through T3 Code 0.1.7 preview in an isolated incognito
profile. The observed engine was Chromium 152/Electron 44, WebGL 2 Compatibility,
single-threaded WebAssembly, with device pixel ratio 1.35. This record accompanies
the Web density, dialog and resize fixes:

- Reviewed 1280×720, 390×844, 320×568 and 844×390 CSS viewports. Menus retain
  their authored CSS text/button sizes on high-DPI screens. Portrait/landscape
  changes retain the full-screen origin and panel centering after wrapped
  text changes its minimum size. Short menus are reachable through keyboard
  focus scrolling and pointer-operated scrollbars.
- Classic: pointer Start, arrow-key movement to wall collision, P pause/resume,
  game over, Play Again, Escape pause and pointer return to menu passed. Two
  paused PNG captures taken more than 30 seconds apart were byte-identical.
- Obstacles: opened the mode popup, incremented the seed through the spin
  control, started the round and verified the selected seed in the HUD;
  Escape pause and pointer return passed at 320×568.
- Options: volume, reduced motion and grid changes survived a full page reload.
  Reset Settings Cancel preserved those values; Confirm restored the defaults.
  The confirmation inherits the shared theme, wraps text, stays centered and
  keeps 44-pixel button heights. Credits and High Scores render, and the
  Credits scrollbar exposes its Back button in the short viewport.
- No application console errors or warnings were observed. Export resources
  loaded successfully. Raw browser diagnostics/captures remain outside Git.
- All nine source suites and composed-scene smoke passed; geometry checks now
  cover all four sizes at 1×, 1.35× and 2× density, including modal scale,
  centering and menu origins. The native rendered layout suite, all three
  exports and Linux packaged startup also passed.

Viewport resizing retains the desktop user agent; it does not establish phone
coverage. Physical touch, wheel/touch scrolling, canvas text entry, physical
controllers, audible audio, browser-restart persistence and Firefox/Safari
remain unverified by this run. The preview typing helper requires a DOM editable
target, so the seed check used the canvas spin buttons instead.

## Display transitions and native mixer follow-up — 2026-11-09

Further CachyOS checks found and fixed two transition defects: an open
confirmation kept its previous scale after resizing, and fullscreen state
stayed enabled after an external exit, causing unrelated settings changes to
re-enter fullscreen.

- Chromium 152: entering fullscreen through Options worked. External browser
  exit now updates the label to Off, and toggling the grid retains windowed
  mode. Reloading with a previously saved fullscreen preference starts without
  a fullscreen permission error. The original failure was reproduced with
  browser Escape; the final external-exit check used the browser's
  `document.exitFullscreen()` API because preview Escape delivery did not
  consistently leave fullscreen. Game state was not changed through that API.
- Open reset confirmations remain centered, fit the viewport and update their
  text/button scale across 390×844, 320×568 and 844×390 browser resizes. The OK
  button now has both a 44-unit width and height. Browser resources loaded
  successfully and no new application console errors or warnings appeared.
- A disposable native fixture exercised KDE fullscreen entry and an external
  return to windowed mode, checked the live Options label and saved config,
  then changed grid/volume without changing display mode. All assertions passed.
- The same native process played the death cue through the configured synth
  bus: observed peak was approximately −18.6 dB, below clipping; mute reduced
  it to approximately −200 dB. This verifies the native mixer path, not physical
  speaker output, audible quality or end-to-end latency.
- All nine source suites, composed-scene smoke, the expanded native rendered
  layout suite, Web/Windows/Linux exports and Linux packaged startup passed.
  Native verbose runs completed without script errors or ObjectDB leak warnings.

The physical-device and other-browser gaps listed above remain open.

## Horizontal menu follow-up — 2026-11-09

Godot 4.7.2 on CachyOS, with the horizontal menu changes accompanying this
record:

- All six menus use two columns at aspect ratios of at least 2:1 and 720 UI
  units of available width. Other windows retain the stacked arrangement.
  Source checks cover eight viewport shapes, including both sides of the
  breakpoint, 1280×480 and 2560×1080, at 1×/1.35×/2× density. They verify
  non-overlapping groups, short-landscape fit, focus paths, navigation and
  retention of mode, seed and seed-editor focus across resize.
- The native Compatibility-renderer suite passed with seven viewport shapes
  at all three densities. Full 2560×1080 density simulations remain headless:
  KDE constrains oversized native windows and changes their requested aspect
  ratio. Inspected native captures show all six menus fitting at 844×390,
  with the portrait main menu still stacked. The final native run exited
  without script errors or ObjectDB warnings.
- Chromium 152 through T3 preview, release Web export over loopback HTTP,
  device pixel ratio 1.35: inspected all six menus in short landscape and
  the main/pause layout at 1280×480. Selected Obstacles, resized through
  portrait and ultrawide, and confirmed the unchanged seed in the next round's
  HUD. Pointer Start, Escape pause/resume, game over and menu actions worked.
  Reset Settings Cancel and an open confirmation's portrait resize worked.
- The browser reported the full 2560×1080 CSS viewport and 3456×1458 canvas,
  but the preview screenshot cropped that large surface. Full-frame geometry
  at this size is covered by the headless suite, not a complete browser capture.
  No application console warnings/errors or failed resource requests appeared.
- All nine source suites, composed-scene smoke, Web/Windows/Linux release
  exports and Linux packaged startup passed. Windows was exported, not run.

Physical-device and other-browser coverage remains as listed above. Raw logs
and captures remain private and outside Git.

## Godot 4.8 upgrade — 2026-12-29

Godot 4.8 stable on CachyOS, revision `05fe319`:

- All source suites, the composed-scene smoke, the Bash tooling tests, the three
  release exports and Linux packaged startup passed.
- Seven suites also passed rendered with software OpenGL on a virtual X display.
  Menu captures from 4.7.2 and 4.8 were compared at every tested size and density.
  The sampled pairs share the same layout and differ only in glyph antialiasing.
- Headless Brave ran the Web export without console errors. Options and
  Alt+Enter each entered and left fullscreen, and the Options label followed.
- Still unverified: a physical gamepad in another window, audible quality, touch,
  Firefox and Safari.

## Start flow, save messages and Web gate — 2026-12-30

Godot 4.8 stable on Debian 13, revision `334d807`:

- All source suites, the composed-scene smoke and the Bash tooling tests passed.
  CI built and smoke-tested the Windows package and played the Web archive.
- Rendered captures of the start flow were reviewed at five window sizes, and
  of the save message at four. Nothing overlapped or ran off the screen.
- On a real X desktop, mouse and keyboard chose a layout, typed a seed, played,
  paused, retried the layout and rolled a new one.
- Chrome with IndexedDB blocked showed the lost-settings line in Options.
- The archive check rejected a missing pack, a truncated pack and the v1.3.14
  archive, which does not report its screen. The live check rejected a site
  serving different files.
- GitHub Pages and itch.io both served the v1.3.14 files. That release predates
  screen reporting, so only its startup was checked live.
- Still unverified: a physical controller or phone, Firefox and Safari, and the
  release workflow running from a real tag.

## Player experience review — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record:

- All source suites, the composed-scene smoke and the Bash tooling tests passed.
  The packaged Web build passed the Chrome check, which now opens Options from
  the pause menu.
- Before the change, simulated 90-meal Pitfall rounds put food in a dead end in
  42 of 200 runs, and 85 of 1,500 Obstacles layouts contained one. Afterward no
  Pitfall run did. Choosing a food cell takes under 1 ms per meal.
- Before the change, Space, Escape or a click right after a crash left the
  results. Afterward none did. On an emulated phone in Chrome, steady tapping
  through two crashes left the results open.
- A separate process closed its window mid-round with 40 points, and the next
  one read that score from disk.
- Captures of the pause, Options, crash, results and score screens were reviewed
  at four window sizes, and the main menu with and without Quit at three.
- Still unverified: a physical controller disconnecting, real phones, and how
  the pause after resuming feels at top speed to different players.

## Late game, color vision and closed tabs — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record:

- All source suites, the composed-scene smoke, the Bash tooling tests and the
  packaged Web check passed.
- A scripted player reached 157 meals in Classic, 180 in Pitfall and 130 in
  Obstacles in the composed scene without an engine error. That run predates the
  new food and body art. Shorter runs of 50 to 100 meals repeated it afterward.
- Captures at 50 and 100 meals were compared through a simulation of full
  deuteranopia. The old square food nearly matched the snake (contrast 1.06 to
  1.44). The new shape and highlight stay visible, and touching body runs stay
  separate, also at phone size.
- In desktop Chrome with a slowed copy of the game, switching tabs after one meal
  paused the round. A score saved only at that pause never reached IndexedDB. A
  score saved after the meal was already there.
- Still unverified: a real phone closing the tab, and feedback from players with
  color blindness.

## Other browsers, touch rounds and updating — 2026-12-30

A Web build of `54bfaf0` on Debian 13, before releasing 1.3.15:

- Every step of the packaged Web check also passed in Firefox 162 and in
  Playwright's WebKit 27.2 build. These runs swapped the browser in a temporary
  copy of the check. The release gate itself still plays only in Chrome.
- A scripted player steered by tapping at phone size. It reached 90 points in
  WebKit at 390×844 and 130 in Firefox at 844×390, both in unfinished rounds of
  30 seconds. Pausing and reloading the page kept both scores in High Scores.
- Swipes also steered and scored in Chrome at both sizes. Chrome drew only about
  seven frames a second here without a GPU, so those rounds were short.
- Scores from the published 1.3.14 build appeared in the menu and High Scores
  after the new build replaced it at the same address, in Chrome and WebKit.
- WebKit had no audio device here and logged that it could not start one. The
  game carried on without sound.
- Still unverified: Safari on Apple hardware, real phones, physical controllers
  and sound in WebKit.

## Obstacles difficulty — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record. A
scripted player headed for food by the shortest route and reacted late in 3% of
its steps. Its average meals per round stand in for how hard a layout is. They
compare layouts with each other and do not predict a person's score.

| Walls | Average meals | Wall cells |
| --- | --- | --- |
| None (Classic) | 37 | 0 |
| Version 1.3.15 | 26 | 8 to 42 |
| Easy | 29 | 19 to 21 |
| Normal | 26 | 31 to 35 |
| Hard | 22 | 38 to 48 |
| Expert | 15 | 42 to 71 |

- With 70 rounds on each of 41 to 77 layouts, the average differed between layouts
  by 4.6 meals (standard deviation) in 1.3.15. It now differs by 0.7 on Easy, 1.0
  on Normal, 1.4 on Hard and 1.8 on Expert.
- In 1.3.15, 521 Ribbons seeds built only 36 different boards. Now 300 seeds on
  each difficulty built 300 different boards.
- A first version of the four difficulties repeated and mirrored its walls. In most
  of its arrangements, 78% to 100% of walls had an identical one in the same
  layout. In the final version none of 1,200 layouts repeats a wall.
- Generating a layout took 6 to 14 ms on average and 93 ms at most.
- All source suites, the composed-scene smoke, the Bash tooling tests and the
  packaged Web check passed. Captures of the menus, both pickers, the pause
  screen and rounds were reviewed at desktop and phone sizes.
- In Chrome emulating a 390×844 phone, tapping chose Expert, the round had the
  previewed walls, and Expert was still chosen after a reload. A Classic score
  from the published 1.3.15 build appeared after updating to this one.
- Still unverified: how the four difficulties feel to people, and choosing one
  on a real phone or with a physical controller.

## World sizes — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record. The
scripted player from the previous record played each combination. Average meals
per round:

| Walls | Small, 17×13 | Normal, 23×18 | Large, 33×26 |
| --- | --- | --- | --- |
| None (Classic) | 26.9 | 37.8 | 55.1 |
| Pitfall | 23.0 | 32.5 | 45.7 |
| Easy | 21.9 | 30.2 | 44.7 |
| Normal | 17.5 | 25.8 | 35.4 |
| Hard | 14.6 | 21.9 | 29.1 |
| Expert | 11.8 | 15.2 | 22.5 |

- The Pitfall row first read 9.9, 11.8 and 13.5. That player never saw new pits and
  ran into them, so the row was measured again with one that does.
- Compared with an open board of the same size, the player kept 80% to 81% of its
  meals on Easy, 64% to 68% on Normal, 53% to 58% on Hard and 40% to 44% on Expert.
  With the same share of wall at every size, Hard ranged from 47% to 68%.
- Small was first 15×12. None of 104 Rooms layouts sampled there held a room, because
  the smallest one missed by a cell. At 17×13 all 104 do, and a test now looks for
  the room itself.
- Large halls vary the most between seeds, by 6.3 meals (standard deviation) over
  24 layouts. Large rooms vary by 1.3.
- 150 seeds for each size and difficulty built 150 different boards, and none
  repeats a wall. Generating one took 3 to 13 ms on average and 64 ms at most.
- All source suites, the composed-scene smoke, the Bash tooling tests and the
  packaged Web check passed. The Web check now also plays a Large world.
- The layout test found the whole board in view at each size in nine windows and
  three pixel densities. Captures of the menus, pickers and rounds were reviewed.
  On a 390×844 screen a cell is 22 pixels wide in a Small world, 16 in a Normal one
  and 11 in a Large one.
- In Chrome emulating that phone, tapping chose Large for a Classic round and Small
  for the previewed Obstacles layout, and Small was still chosen after a reload. A
  Classic score from the published 1.3.15 build appeared under Normal.
- Still unverified: how the sizes feel to people, and whether Large is comfortable
  to follow on a real phone.

## Layout and pit placement — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record. The
scripted player from the previous records, average meals per round:

| Walls | Small, 17×13 | Normal, 23×18 | Large, 33×26 |
| --- | --- | --- | --- |
| None (Classic) | 26.9 | 38.5 | 54.6 |
| Pitfall | 23.3 | 31.8 | 45.4 |
| Easy | 21.1 | 30.1 | 42.3 |
| Normal | 18.0 | 26.2 | 35.9 |
| Hard | 14.3 | 21.3 | 31.0 |
| Expert | 11.9 | 15.8 | 23.7 |

- The player kept 77% to 78% of its open-board meals on Easy, 66% to 68% on Normal,
  53% to 57% on Hard and 41% to 44% on Expert. Each average covers 19 to 106 seeds
  with 20 rounds each.
- Large halls seemed to vary between seeds by 6.9 meals (standard deviation) over 22
  layouts. That was luck. Over 74 layouts the averages varied by 4.5, and chance
  alone accounts for 4.8.
- Before the change, 40% to 50% of Pitfall rounds in a Small or Normal world with ten
  or more pits had a spot with one way out, and 3% of Small rounds had cells sealed
  off. A pit appeared straight ahead within six cells about once in seven Small
  rounds. A separate check that closes every cell in turn now finds none of these.
- Pits used to favor the top of the board. The top sixth held 27% to 28% of them and
  the bottom sixth 10% to 13%. They now spread evenly.
- Placing a pit took at most 1.3 ms for the first 40. On a Large board that is almost
  full, after about 380 pits, one took 129 ms. None of 19,874 pits in a Small world
  landed inside the safe distance.
- Up to 12% of seeds used to give up on their arrangement and scatter walls. In 200
  seeds for each size and difficulty, only 2 of 30 Small Normal Gates seeds still do.
- The largest empty square in a Large Halls layout went from 22 cells wide to 16.
- Generating a layout took 1 to 6 ms (median). The slowest of 18,000 took 38 ms when
  timed alone. Before, one in twenty took more than 25 to 40 ms on the Normal board.
- On narrow custom boards such as 40×12, Expert often built no walls. Every tested
  board from 6×20 to 100×100 now gets some. The fix changed 10 of 18,000 layouts in
  the three world sizes, by at most four wall cells.
- All source suites, the composed-scene smoke, the Bash tooling tests and the
  packaged Web check passed. 288 layouts were reviewed as pictures. In Chrome
  emulating a 390×844 phone, a Large Classic and a Small Obstacles round started
  and paused by touch without errors.
- Still unverified: how the new walls and pits feel to people.

## Unwanted shapes — 2026-12-30

Godot 4.8 stable on Debian 13, with the changes accompanying this record. Private
detectors outside this repository looked for signs and crude drawings in 36,000
layouts, 3,000 seeds for each size and difficulty. They were written separately from
the rules in `WallShapes` and first tried on examples they had to find. The number of
layouts they flagged:

| Kind | Before | After |
| --- | --- | --- |
| Four walls around one spot, all bending the same way | 2 | 0 |
| Three walls around one spot, all bending the same way | 531 | 494 |
| Two zigzags that bend the same way | 95 | 0 |
| A line on a matching foot, close match | 2,226 | 162 |
| The same, loose match | 425 | 460 |

- Every flagged layout that remains was reviewed on contact sheets, and doubtful ones
  again at a larger size. None read as a sign or a drawing. All but one of the 162 are
  plain junctions between two halls. Another 80 Hard and Expert layouts picked at
  random showed nothing the detectors had missed.
- The check refuses 18% of walls on Small Expert, 16% on Normal Expert, 9% on Small
  Hard and Large Expert, and at most 3% elsewhere. At most 1.5% of seeds fall back to
  another arrangement.
- A first version rejected the whole layout instead of the one wall. On a narrow 12×30
  board that left Expert with 46 wall cells on average instead of 60. It has 60 again.
- A layout took 3 to 10 ms on average and 120 ms at most, with three processes running
  at once.
- The amount of wall and the difficulty stayed the same. The scripted player from the
  previous records averaged 14.1, 21.2 and 30.3 meals on Hard and 11.9, 15.9 and 23.9
  on Expert in a Small, Normal and Large world. On Pitfall it averaged 23.3, 31.7 and
  45.0 with the pit check and 23.7, 31.2 and 44.7 without.
- Before the change, the pits of 8 in 1,500 Small Pitfall rounds broke a rule after 20
  pits, and 54 did after 30. Placing one of the first 40 pits now takes at most 1.6 ms.
  On a Large board that is almost full, after 337 pits, one took 289 ms.
- Taking out any one of the checks for walls, long walls, zigzags or pits makes a test
  fail.
- All source suites, the composed-scene smoke, the Bash tooling tests and the
  packaged Web check passed. In Chrome emulating a 390×844 phone, a Large Classic and
  a Small Obstacles round started by touch without errors.
- Still unverified: what other people see in the walls. The snake's own path is not
  checked, and neither are the digits of a seed that a player types. The walls from such
  a seed are.
