#!/bin/bash

set -euo pipefail

# Automated build script for Snake 2D Game
# Exports the game using predefined export presets

# Set the project directory to the current script's directory
PROJECT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
echo "Building project in: $PROJECT_DIR"

source "$PROJECT_DIR/scripts/godot-common.sh"
GODOT_BIN="$(resolve_godot_bin)"
echo "Using Godot executable: $GODOT_BIN"

export_build() (
    local preset_name="$1"
    local output_path="$2"
    shift 2
    local output_dir staging filename
    output_dir="$(dirname "$output_path")"

    echo "Exporting ${preset_name} version..."
    mkdir -p "$output_dir"
    # Published images and other generated assets stay out of editor imports.
    touch "$PROJECT_DIR/out/.gdignore"
    # An earlier build must not mask a missing file in this invocation.
    staging="$(mktemp -d "$output_dir/.export.XXXXXX")"
    trap 'rm -rf -- "$staging"' EXIT
    run_and_check_logs "" "$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "$preset_name" "$staging/${output_path##*/}"

    for filename in "${output_path##*/}" "$@"; do
        if [[ ! -f "$staging/$filename" || ! -s "$staging/$filename" ]]; then
            echo "Error: Expected export output was not created: $filename" >&2
            return 1
        fi
    done
    mv -f -- "$staging"/* "$output_dir/"
)

export_web() {
    export_build "Web" "$PROJECT_DIR/out/html/index.html" index.js index.wasm index.pck \
        index.audio.worklet.js index.audio.position.worklet.js \
        index.png index.icon.png index.apple-touch-icon.png
}

export_windows() {
    export_build "Windows Desktop" "$PROJECT_DIR/out/win64/snake.exe" snake.pck
}

export_linux() {
    export_build "Linux" "$PROJECT_DIR/out/linux64/snake.x86_64" snake.pck
}

# Function to show usage
show_usage() {
    echo "Usage: $0 [platform]"
    echo "Platforms: all, web, windows, linux"
    echo "If no platform is specified, builds all platforms"
}

# Determine which platforms to build
PLATFORM=${1:-all}

case "$PLATFORM" in
    web|Web)
        export_web
        ;;
    windows|Windows\ Desktop)
        export_windows
        ;;
    linux|Linux)
        export_linux
        ;;
    all)
        echo "Exporting all platforms..."
        export_web
        export_windows
        export_linux
        ;;
    *)
        echo "Error: Unknown platform '$PLATFORM'"
        show_usage
        exit 1
        ;;
esac

echo "Build process completed!"
