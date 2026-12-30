# Building and releasing

See [CONTRIBUTING.md](../CONTRIBUTING.md) for setup, source checks, and project conventions.

## Build exports

The game can be built for different platforms using the provided build script.
Basaltwater on Debian is the reference development environment; its
[shared standards and skills](https://github.com/bluehexagons/basaltwater/blob/main/docs/agents/project-standards.md)
provide environment support. Native Godot workflows remain available with manual
setup, including on CachyOS and Windows 11. POSIX scripts use Bash; native
Windows has PowerShell entry points and the editor's export presets. A Windows export
from Linux still needs native Windows runtime testing.

### Requirements

- Godot Engine (version 4.8) and matching export templates installed
- The Godot executable available in your PATH
- Bash and GNU coreutils (`timeout`) for the Bash scripts
- The build script auto-detects `godot`, `godot4`, and the `GODOT`/`GODOT4` paths exported by `setup-godot`

### Usage
```bash
# Build all platforms (Web, Windows, Linux)
./build.sh

# Build a specific platform
./build.sh web
./build.sh windows
./build.sh linux
```

The exported files will be placed in the `out/` directory after the launcher
and its required companion files pass validation. The presets exclude source
tests and the Basaltwater playtest manifest from player builds. Bash commands enforce
a 120-second deadline per engine process; set `GODOT_TIMEOUT_SECONDS` (1–3600)
for a deliberate override. A timed-out process group receives TERM, then KILL
if it has not exited within five seconds. Engine discovery honors `GODOT_BIN`
first, then `GODOT`, `GODOT4`, `BASALTWATER_GODOT_EXE`, `godot`, and `godot4`.
A missing explicit `GODOT_BIN` fails instead of selecting another engine.

See [Basaltwater integration](basaltwater.md) for optional CachyOS checks.
The Linux export smoke runs from an empty temporary directory, isolates Godot's
data through `XDG_DATA_HOME`, and requires no installed editor.

### Stage release archives

On Linux with `zip` installed, run these commands from the same checkout:

```bash
./build.sh all
./test.sh linux-export
./scripts/package-release.sh
```

The last command writes `dist/snake-web.zip`, `dist/snake-windows.zip`, and
`dist/snake-linux.zip`. Each archive contains the required game files and the
game, font, and Godot licenses at its root. Use the exports from the current
build. CI and the release workflow run the same packager, then start the
Windows archive on a separate Windows runner. Update the two upstream files in
`licenses/` when changing the Godot version pin. They currently match the
[Godot 4.8 source used for the export templates](https://github.com/godotengine/godot/tree/6b1d9928d).

### Play the Web archive

`./test.sh web-archive` extracts `dist/snake-web.zip`, serves it on loopback and
plays it in Google Chrome. It needs `unzip`, Node.js 22 or later, Chrome and the
pinned browser driver:

```bash
npm ci --prefix tests/web
./test.sh web-archive
```

The check starts Classic, steers into a wall, plays again, pauses and returns
to the menu. It then turns sound off, waits for that setting to reach the
browser's storage, and reloads the page. Failed requests, script errors and a
blank canvas stop it. Set `CHROME_BIN` to use another Chromium build. Set
`SNAKE_WEB_EVIDENCE` to a directory to keep the browser log and a screenshot
when it fails.

### Serving the Web build

For the managed development snapshot, follow the
[Basaltwater preview instructions](basaltwater.md#refresh-an-existing-web-preview).

Serve the Web export files together over HTTPS, or use localhost for testing.
Set the WASM response type to `application/wasm` and enable HTTP
compression for it. The engine file measured 32.0 MB uncompressed and 9.6 MB
with gzip. A compressed release ZIP only reduces the download of the archive.

For example, NGINX can serve a precompressed companion generated with
`gzip -6 -kf out/html/index.wasm`. Enable `gzip_static on` and `gzip_vary on`
for the game location, and regenerate the companion whenever the WASM changes.
On a managed static host, use its HTTP compression instead. Check the deployed
URL with `curl --compressed -sI https://example.com/snake/index.wasm` and confirm
`Content-Type: application/wasm` and a `Content-Encoding` such as `gzip` or `br`.
[NGINX precompressed file documentation](https://nginx.org/en/docs/http/ngx_http_gzip_static_module.html)

### Native Windows

Run from PowerShell with the matching standard Godot engine. Basaltwater's
optional `-Godot` selection supplies the engine; matching export templates
remain a project prerequisite. These commands also work without Basaltwater:

```powershell
godot --headless --version
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\test.ps1 source
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 windows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\test.ps1 windows-export
```

`test.ps1 all` runs those source/build/export checks together. The source suite
needs no export templates. `build.ps1` accepts `web`, `windows`, `linux`, or
`all`, defaulting to Windows; it uses the same presets/output paths as Bash.
The export smoke needs no installed editor and starts the packaged executable
in a fresh temporary directory, with a child-only `APPDATA` override for Godot's
saves and logs. Source files cannot mask missing package data, and startup
cannot migrate player settings. The runner waits for GUI
executables explicitly and enforces a 120-second deadline per engine process,
including process-tree cleanup on timeout. Use `-TimeoutSeconds N` for a
deliberate per-command budget. It establishes headless
startup, not controller, graphics or audio quality; use the
[manual interaction checklist](manual-testing.md).

For an extracted Windows ZIP, pass its executable explicitly:
`test.ps1 windows-export -WindowsExportPath 'C:\release candidate\snake.exe'`.
CI tests the Linux-built archive on Windows as well as building natively.

Set `$env:GODOT_BIN = 'C:\path to Godot\Godot_v4.8-stable_win64_console.exe'`
to choose a specific engine. Resolution honors that explicit selection first,
then `GODOT`, `GODOT4`, Basaltwater's `BASALTWATER_GODOT_EXE`, and commands on
PATH. A missing explicit `GODOT_BIN` fails instead of using another version.
Use an actual `.exe`, not a batch shim, for native process supervision.
The native scripts prefer the real executable over a `.cmd` launcher so
literal percent signs in project paths survive argument forwarding. For Git
Bash with a Basaltwater launcher, set `GODOT_BIN` to the real executable too;
Bash does not discover `godot.cmd` as `godot`.

## Testing from the CLI

Run the source suite in headless mode:

```bash
./test.sh source
```

For the built Linux export, run:

```bash
./build.sh linux
./test.sh linux-export
```

`test.sh all` runs both paths end to end. `test.sh web-archive` plays a
[packaged Web archive](#play-the-web-archive). The source suite includes model,
service, input, layout, window lifecycle and scripted Classic playtest checks.
It ends with a smoke test that composes the main scene and starts a playable
round. Tests that use saved data inject disposable paths. Bash and PowerShell
share `tests/source-suites.txt` and require each suite to exit successfully and
print its success marker.

## GitHub Actions CI

CI runs on pushes to `main` and when a maintainer with write access manually
dispatches it from a trusted branch. Run the source suite locally for pull
requests. Keep the repository's fork workflow policy set to require approval
for all external contributors. GitHub evaluates pull request workflows from the
proposed merge, so a fork can propose its own workflow triggers.

## Releasing

Releases are created from a clean, up-to-date `main` branch:

```bash
./bump_patch.sh
```

The helper runs the source test suite, increments `application/config/version`,
creates the version commit and matching `v*` tag, then atomically pushes both.
The GitHub release workflow checks the tagged version against `project.godot`,
then tests and exports the Web, Windows, and Linux builds before publishing.
If the push fails, the helper prints the command to retry the same commit and tag.

Publication waits for two checks of the archives themselves. A separate Windows
runner extracts and starts the Windows archive without an installed editor, and
a Linux runner [plays the Web archive](#play-the-web-archive) in Chrome. The
tested archives are retained as one immutable build artifact. The publish job downloads and signs GitHub
build provenance for those ZIPs, then attaches the same files to the release.
CI uses the same flat archive layout and package checks.

After the release is published, the workflow deploys the same Web archive to
[GitHub Pages](https://bluehexagons.github.io/snake2d/). It finishes by checking
that the live page serves the released files, then playing them there.

### Check the live builds

itch.io uploads wait for your approval, so the release run cannot check them.
After an upload finishes, run:

```bash
gh workflow run live-web.yml --field hosts='["itch"]'
```

[`live-web.yml`](../.github/workflows/live-web.yml) downloads the Web archive
from the latest release, compares it with the files the host serves and plays
the live page with the check that shipped in that release, since menus change
between versions. It also runs daily for both hosts. The daily run skips itch.io
until a release is three days old, which leaves time to approve the upload. A
run you start by hand never skips it. The first line of a failure says whether
the files differ or the game did not work.
To check from a local machine:

```bash
gh release download --pattern snake-web.zip --dir dist --clobber
node tests/web/check.mjs live https://bluehexagons.itch.io/a-simple-snake-game dist/snake-web.zip
```

Releases before 1.3.15 do not report their current screen to the page. The live
check confirms that those start and draw the menu, and says so.

Verify a ZIP from a release that includes signed provenance with GitHub CLI:

```bash
gh attestation verify snake-web.zip --repo bluehexagons/snake2d \
  --signer-workflow bluehexagons/snake2d/.github/workflows/release.yml
```

For publishing the release archives to itch.io, follow the
[Basaltwater publishing workflow](basaltwater.md#publish-a-github-release-to-itchio).
