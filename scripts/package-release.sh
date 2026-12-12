#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
mkdir -p "$DIST_DIR"
staging="$(mktemp -d "$DIST_DIR/.package.XXXXXX")"
trap 'rm -rf -- "$staging"' EXIT

licenses=(
    "$PROJECT_DIR/LICENSE"
    "$PROJECT_DIR/AveriaSansLibre-Regular OFL.txt"
    "$PROJECT_DIR/licenses/GODOT_LICENSE.txt"
    "$PROJECT_DIR/licenses/GODOT_COPYRIGHT.txt"
)

package_export() (
    local platform="$1" export_dir="$2" file
    shift 2
    for file in "$@"; do
        if [[ ! -f "$PROJECT_DIR/$export_dir/$file" || ! -s "$PROJECT_DIR/$export_dir/$file" || -L "$PROJECT_DIR/$export_dir/$file" ]]; then
            echo "Error: Invalid or missing $export_dir/$file. Run ./build.sh $platform first." >&2
            return 1
        fi
    done
    cd "$PROJECT_DIR/$export_dir"
    zip -q -j -MM "$staging/snake-$platform.zip" "$@" "${licenses[@]}"
)

package_export web out/html index.html index.js index.wasm index.pck \
    index.audio.worklet.js index.audio.position.worklet.js \
    index.png index.icon.png index.apple-touch-icon.png
package_export windows out/win64 snake.exe snake.pck
package_export linux out/linux64 snake.x86_64 snake.pck

mv -f -- "$staging"/*.zip "$DIST_DIR/"
echo "Release archives written to $DIST_DIR"
