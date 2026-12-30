#!/bin/bash

set -euo pipefail

PROJECT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

source "$PROJECT_DIR/scripts/godot-common.sh"

run_source_smoke() {
    GODOT_BIN="$(resolve_godot_bin)"
    echo "Using Godot executable: $GODOT_BIN"
    run_and_check_logs "" "$GODOT_BIN" --headless --path "$PROJECT_DIR" --import
    local suite script marker
    local suite_pattern='^([a-z_]+_test\.gd)\|([^|]+)$'
    local ran_suite=false
    while IFS= read -r suite || [[ -n "$suite" ]]; do
        suite="${suite%$'\r'}"
        [[ -n "$suite" ]] || continue
        if [[ ! "$suite" =~ $suite_pattern ]]; then
            echo "Error: Invalid source suite: $suite" >&2
            return 1
        fi
        script="${BASH_REMATCH[1]}"
        marker="${BASH_REMATCH[2]}"
        run_and_check_logs "$marker" "$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "res://tests/$script"
        ran_suite=true
    done < "$PROJECT_DIR/tests/source-suites.txt"
    if [[ "$ran_suite" == false ]]; then
        echo "Error: No source suites were registered." >&2
        return 1
    fi
    run_and_check_logs "Smoke test passed." "$GODOT_BIN" --headless --path "$PROJECT_DIR" --scene "res://tests/smoke_test.tscn" --quit-after 300
}

run_linux_export_smoke() (
    if [[ ! -x "$PROJECT_DIR/out/linux64/snake.x86_64" ]]; then
        echo "Error: Linux export not found at out/linux64/snake.x86_64. Run ./build.sh linux first."
        return 1
    fi

    # Keep the caller's source project from masking missing package data.
    local smoke_dir
    smoke_dir="$(mktemp -d)"
    trap 'rm -rf -- "$smoke_dir"' EXIT
    cd "$smoke_dir"
    # Godot uses XDG_DATA_HOME for user:// on Linux; isolate migration and logs.
    XDG_DATA_HOME="$smoke_dir/data" run_and_check_logs "" "$PROJECT_DIR/out/linux64/snake.x86_64" --headless --quit-after 1
)

# Plays an already packaged archive, so a release tests the files it publishes.
run_web_archive_check() {
    if [[ ! -d "$PROJECT_DIR/tests/web/node_modules" ]]; then
        echo "Error: Browser driver not installed. Run: npm ci --prefix tests/web" >&2
        return 1
    fi
    node "$PROJECT_DIR/tests/web/check.mjs" archive "${1:-$PROJECT_DIR/dist/snake-web.zip}"
}

show_usage() {
    echo "Usage: $0 [source|linux-export|web-archive [ZIP]|all]"
    echo "source        Run the Godot headless smoke test against the project source"
    echo "linux-export  Run the Godot headless smoke test against the built Linux export"
    echo "web-archive   Play the packaged Web archive in Chrome (default: dist/snake-web.zip)"
    echo "all           Run the source smoke test, build the Linux export, then smoke-test it"
}

MODE="${1:-all}"

case "$MODE" in
    source)
        run_source_smoke
        ;;
    linux-export)
        run_linux_export_smoke
        ;;
    web-archive)
        run_web_archive_check "${2:-}"
        ;;
    all)
        run_source_smoke
        "$PROJECT_DIR/build.sh" linux
        run_linux_export_smoke
        ;;
    *)
        show_usage
        exit 1
        ;;
esac
