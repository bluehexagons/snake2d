"""Bash tooling failure contracts; standard library only, no engine required."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BASH = os.environ.get("BASH_BIN", "bash")


def write_fixture(path, text):
    # Native Python translates newlines on Windows; Bash fixtures require LF.
    with path.open("w", encoding="utf-8", newline="\n") as stream:
        stream.write(text)


class RunnerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="snake tooling café %fixture% ")
        self.addCleanup(self.temp.cleanup)
        self.project = Path(self.temp.name)
        for name in ("build.sh", "bump_patch.sh", "test.sh"):
            shutil.copy2(ROOT / name, self.project / name)
        shutil.copytree(ROOT / "scripts", self.project / "scripts")
        (self.project / "tests").mkdir()
        write_fixture(self.project / "tests/source-suites.txt", "fixture_test.gd|Fixture passed.\n")
        self.engine = self.project / "fake engine"
        write_fixture(self.engine, '''#!/bin/bash
case "${FIXTURE_MODE:-pass}" in
    fail) echo 'fixture failed' >&2; exit 7;;
    error) echo 'SCRIPT ERROR: fixture' >&2; exit 0;;
    hang) sleep 30; exit;;
    early) exit 0;;
esac
while (( $# )); do
    case "$1" in
        --import)
            if [[ " $* " == *' --quit '* ]]; then
                echo 'Import must finish before the editor exits' >&2
                exit 9
            fi;;
        --script)
            if [[ "$2" != res://tests/fixture_test.gd ]]; then
                exit 9
            elif [[ "${FIXTURE_MODE:-}" == crlf ]]; then
                printf 'Fixture passed.\\r\\n'
            else
                echo 'Fixture passed.'
            fi;;
        --scene)
            if [[ "${FIXTURE_MODE:-}" == crlf ]]; then
                printf 'Smoke test passed.\\r\\n'
            else
                echo 'Smoke test passed.'
            fi;;
        --export-release)
            if [[ "${FIXTURE_MODE:-}" != missing-output ]]; then
                printf '#!/bin/bash\\nexit 0\\n' > "$3"
                chmod +x "$3"
                if [[ "${FIXTURE_MODE:-}" != missing-companions ]]; then
                    case "$2" in
                        Web) files=(index.js index.wasm index.pck index.audio.worklet.js index.audio.position.worklet.js
                                    index.png index.icon.png index.apple-touch-icon.png);;
                        *) files=(snake.pck);;
                    esac
                    for file in "${files[@]}"; do
                        if [[ "$file" != "${FIXTURE_MISSING_FILE:-}" ]]; then
                            echo 'companion' > "${3%/*}/$file"
                        fi
                    done
                fi
            fi
            exit 0;;
    esac
    shift
done
''')
        self.engine.chmod(0o755)
        self.env = os.environ.copy()
        for key in ("GODOT_BIN", "GODOT", "GODOT4", "BASALTWATER_GODOT_EXE", "GODOT_TIMEOUT_SECONDS"):
            self.env.pop(key, None)
        self.env["GODOT_BIN"] = str(self.engine)

    def run_script(self, script="test.sh", mode="source", **env):
        args = [BASH, str(self.project / script)]
        if mode is not None:
            args.append(mode)
        return subprocess.run(args,
                              env=self.env | env, cwd=self.project,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, encoding="utf-8", timeout=12)

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.project, text=True, timeout=12).strip()

    def test_source_success(self):
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_source_reads_last_suite_without_newline(self):
        write_fixture(self.project / "tests/source-suites.txt", "missing_test.gd|Missing passed.")
        result = self.run_script()
        self.assertEqual(result.returncode, 9, result.stdout)

    def test_source_rejects_malformed_suite_lines(self):
        for line in ("|Fixture passed.", "fixture_test.gd|", "fixture_test.gd|Fixture|passed."):
            with self.subTest(line=line):
                write_fixture(self.project / "tests/source-suites.txt", line + "\n")
                result = self.run_script()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Invalid source suite", result.stdout)

    def test_crlf_catalog_and_markers(self):
        (self.project / "tests/source-suites.txt").write_bytes(b"fixture_test.gd|Fixture passed.\r\n")
        result = self.run_script(FIXTURE_MODE="crlf")
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_empty_catalog_cannot_pass_with_only_the_smoke_scene(self):
        write_fixture(self.project / "tests/source-suites.txt", "\n\n")
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("No source suites were registered", result.stdout)

    def test_failure_contracts(self):
        for mode, message in (("fail", "fixture failed"), ("error", "SCRIPT ERROR"),
                              ("early", "before reporting")):
            with self.subTest(mode=mode):
                result = self.run_script(FIXTURE_MODE=mode)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stdout)

    def test_deadline(self):
        result = self.run_script(FIXTURE_MODE="hang", GODOT_TIMEOUT_SECONDS="1")
        self.assertEqual(result.returncode, 124)
        self.assertIn("deadline 1 seconds", result.stdout)

    def test_invalid_deadline(self):
        for value in ("0", "-1", "abc", "3601", "9999999999999999999"):
            with self.subTest(value=value):
                result = self.run_script(GODOT_TIMEOUT_SECONDS=value)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("integer from 1 to 3600", result.stdout)

    def test_basaltwater_engine_discovery(self):
        self.env.pop("GODOT_BIN")
        result = self.run_script(BASALTWATER_GODOT_EXE=str(self.engine))
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_explicit_missing_engine_does_not_fall_back(self):
        result = self.run_script(GODOT_BIN=str(self.project / "missing"))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Explicit GODOT_BIN", result.stdout)

    def test_build_output_required(self):
        self.assertEqual(self.run_script("build.sh", "linux").returncode, 0)
        result = self.run_script("build.sh", "linux", FIXTURE_MODE="missing-output")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Expected export output", result.stdout)

    def test_build_checks_fresh_companions_before_replacing_output(self):
        for platform, relative in (("web", "html/index.html"), ("windows", "win64/snake.exe"),
                                   ("linux", "linux64/snake.x86_64")):
            with self.subTest(platform=platform):
                built = self.run_script("build.sh", platform)
                self.assertEqual(built.returncode, 0, built.stdout)
                primary = self.project / "out" / relative
                self.assertTrue((self.project / "out/.gdignore").is_file())
                primary.write_text("previous export")
                result = self.run_script("build.sh", platform, FIXTURE_MODE="missing-companions")
                self.assertNotEqual(result.returncode, 0)
                missing = "index.js" if platform == "web" else "snake.pck"
                self.assertIn(f"Expected export output was not created: {missing}", result.stdout)
                self.assertEqual(primary.read_text(), "previous export")
                self.assertFalse(list(primary.parent.glob(".export.*")))

    def test_web_build_requires_new_icons_and_splash(self):
        built = self.run_script("build.sh", "web")
        self.assertEqual(built.returncode, 0, built.stdout)
        web = self.project / "out/html"
        (web / "index.html").write_text("previous export")
        for name in ("index.png", "index.icon.png", "index.apple-touch-icon.png"):
            with self.subTest(name=name):
                result = self.run_script("build.sh", "web", FIXTURE_MISSING_FILE=name)
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn(f"Expected export output was not created: {name}", result.stdout)
                self.assertEqual((web / "index.html").read_text(), "previous export")

    def test_export_runs_outside_checkout_without_editor(self):
        export = self.project / "out/linux64/snake.x86_64"
        export.parent.mkdir(parents=True)
        (self.project / "project.godot").touch()
        write_fixture(export, '''#!/bin/bash
[[ ! -e project.godot ]] || exit 9
[[ "$XDG_DATA_HOME" == "$PWD/data" ]] || exit 10
[[ "$XDG_DATA_HOME" != "$FIXTURE_PLAYER_DATA" ]] || exit 11
mkdir -p "$XDG_DATA_HOME"
echo 'disposable settings' > "$XDG_DATA_HOME/settings.cfg"
''')
        export.chmod(0o755)
        player_data = self.project / "player data"
        player_data.mkdir()
        sentinel = player_data / "settings.cfg"
        sentinel.write_text("player settings")
        self.assertEqual(self.run_script(mode="linux-export", GODOT_BIN="/missing",
                                         XDG_DATA_HOME=str(player_data),
                                         FIXTURE_PLAYER_DATA=str(player_data)).returncode, 0)
        self.assertEqual(sentinel.read_text(), "player settings")
        write_fixture(export, '#!/bin/bash\necho "ERROR: missing package" >&2\nexit 0\n')
        self.assertNotEqual(self.run_script(mode="linux-export").returncode, 0)

    @unittest.skipUnless(shutil.which("zip"), "release packaging requires zip")
    def test_web_archive_check_needs_its_driver_and_reports_failure(self):
        missing = self.run_script(mode="web-archive")
        self.assertNotEqual(0, missing.returncode)
        self.assertIn("npm ci --prefix tests/web", missing.stdout)

        (self.project / "tests/web/node_modules").mkdir(parents=True)
        tools = self.project / "tools"
        tools.mkdir()
        node = tools / "node"
        write_fixture(node, '#!/bin/bash\nprintf "%s\\n" "$@"\nexit "${FIXTURE_NODE_STATUS:-0}"\n')
        node.chmod(0o755)
        path = f"{tools}{os.pathsep}{os.environ['PATH']}"
        passed = self.run_script(mode="web-archive", PATH=path)
        self.assertEqual(0, passed.returncode, passed.stdout)
        self.assertRegex(passed.stdout, r"tests/web/check\.mjs\narchive\n.*dist/snake-web\.zip\n")
        failed = self.run_script(mode="web-archive", PATH=path, FIXTURE_NODE_STATUS="1")
        self.assertNotEqual(0, failed.returncode)

    def test_release_archives_include_only_runtime_files_and_licenses(self):
        licenses = ("LICENSE", "AveriaSansLibre-Regular OFL.txt", "licenses/GODOT_LICENSE.txt",
                    "licenses/GODOT_COPYRIGHT.txt")
        for name in licenses:
            destination = self.project / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, destination)

        result = self.run_script("build.sh", "all")
        self.assertEqual(result.returncode, 0, result.stdout)
        web = self.project / "out/html"
        write_fixture(web / "local-notes.txt", "fixture\n")

        result = self.run_script("scripts/package-release.sh", None)
        self.assertEqual(result.returncode, 0, result.stdout)
        expected = {
            "web": {"index.html", "index.js", "index.wasm", "index.pck", "index.png", "index.icon.png",
                    "index.apple-touch-icon.png", "index.audio.worklet.js", "index.audio.position.worklet.js"},
            "windows": {"snake.exe", "snake.pck"},
            "linux": {"snake.x86_64", "snake.pck"},
        }
        previous = {}
        for platform, files in expected.items():
            archive = self.project / f"dist/snake-{platform}.zip"
            previous[archive] = archive.read_bytes()
            with zipfile.ZipFile(archive) as package:
                self.assertEqual(set(package.namelist()), files | {Path(name).name for name in licenses})
                for name in licenses:
                    self.assertEqual(package.read(Path(name).name), (ROOT / name).read_bytes())

        (web / "index.icon.png").unlink()
        result = self.run_script("scripts/package-release.sh", None)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("out/html/index.icon.png", result.stdout)
        for archive, content in previous.items():
            self.assertEqual(archive.read_bytes(), content)

    def test_rejected_release_push_can_retry_the_same_commit_and_tag(self):
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Snake fixture")
        self.git("config", "user.email", "snake-fixture@example.invalid")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "tag.gpgsign", "false")
        self.git("config", "core.hooksPath", ".git/hooks")
        self.git("init", "--bare", "-q", "remote.git")
        self.git("--git-dir=remote.git", "config", "core.hooksPath", "hooks")
        write_fixture(self.project / ".gitignore", "/remote.git/\n")
        write_fixture(self.project / "project.godot", 'config/version="1.2.3"\n')
        self.git("add", ".")
        self.git("commit", "-qm", "Release fixture")
        self.git("remote", "add", "origin", "remote.git")
        self.git("push", "-qu", "origin", "main")
        old_head = self.git("rev-parse", "HEAD")
        hook = self.project / "remote.git/hooks/pre-receive"
        write_fixture(hook, "#!/bin/bash\nexit 1\n")
        hook.chmod(0o755)
        result = self.run_script("bump_patch.sh", None)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        release_head = self.git("rev-parse", "HEAD")
        self.assertNotEqual(release_head, old_head)
        self.assertEqual(self.git("rev-parse", "v1.2.4"), release_head)
        self.assertEqual(self.git("--git-dir=remote.git", "rev-parse", "refs/heads/main"), old_head)
        retry = ("git push --atomic origin "
                 f"{release_head}:refs/heads/main refs/tags/v1.2.4")
        self.assertIn(retry, result.stdout)
        hook.unlink()
        self.git(*retry.split()[1:])
        self.assertEqual(self.git("--git-dir=remote.git", "rev-parse", "refs/heads/main"), release_head)
        self.assertEqual(self.git("--git-dir=remote.git", "rev-parse", "refs/tags/v1.2.4"), release_head)


if __name__ == "__main__":
    unittest.main()
