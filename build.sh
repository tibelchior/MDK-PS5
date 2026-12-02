#!/bin/bash
# Builds MDK for the PS5 from the pinned mdk-sdl source and your own game files.
#   ./build.sh toolchain   the PS5 toolchain (RADV, SDK, link and signing tool) into a Docker volume; 1-2 hours the first time
#   ./build.sh shaders     compile the HLSL shaders to SPIR-V (dxc, x86-64 container; once)
#   ./build.sh sources     sync the source into the build volume and apply the patches
#   ./build.sh compile     cross-compile SDL3 and the game as static libraries
#   ./build.sh title       link the signed title into dist/
#   ./build.sh package     copy the game files (and hd-textures/, if you made them) into the title
#   ./build.sh all         shaders, toolchain, compile, title, package (the whole build)
# Options: GAME_DIR=<your MDK folder: the one with TRAVERSE, MISC, FALL3D, STREAM; default ./game-files>
#          BUILD_VOLUME=<name> (default dirt2ps5-build-data, shared with the other PS5 ports of this stack; a new name builds its own toolchain)
#          MDK_SRC=<an mdk-sdl checkout instead of ./upstream>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/tools/pins.env"
STEP=${1:-compile}
IMAGE=dirt2ps5-build VOLUME=${BUILD_VOLUME:-dirt2ps5-build-data} NAME=mdkps5
die() { echo "error: $*" >&2; exit 1; }
docker info > /dev/null 2>&1 || die "Docker is not running."
SRC=${MDK_SRC:-$HERE/upstream}
if [ ! -d "$SRC/.git" ]; then
    git clone -q "${MDK_SRC_CLONE:-$MDK_SDL_REPO}" "$SRC"
fi
git -C "$SRC" cat-file -e "$MDK_SDL_COMMIT^{commit}" 2>/dev/null || git -C "$SRC" fetch -q origin
git -C "$SRC" -c advice.detachedHead=false checkout -q "$MDK_SDL_COMMIT"
if [ "$STEP" = shaders ]; then exec bash "$HERE/tools/shaders.sh" "$SRC"; fi
[ "$STEP" = all ] && bash "$HERE/tools/shaders.sh" "$SRC"
docker image inspect "$IMAGE" > /dev/null 2>&1 || docker build -q -t "$IMAGE" "$HERE/docker" > /dev/null
docker rm -f "$NAME" > /dev/null 2>&1 || true
mkdir -p "$HERE/dist"
docker run -d --name "$NAME" -v "$VOLUME":/build -v "$HERE":/work -v "$SRC":/mdksrc:ro "$IMAGE" sleep infinity > /dev/null
trap 'docker rm -f "$NAME" > /dev/null 2>&1 || true' EXIT
run() { docker exec -e VOL=/build "$NAME" bash "/work/tools/container/$1.sh"; }
package() {
    OUT=$HERE/dist/$TITLE_ID; GAME=${GAME_DIR:-$HERE/game-files}
    [ -f "$OUT/eboot.bin" ] || die "no title yet: run ./build.sh title first"
    [ -d "$GAME" ] || die "no game files: put your MDK folder in ./game-files or set GAME_DIR (see the README)"
    echo "== game files into $OUT/MDK"
    mkdir -p "$OUT/MDK" "$OUT/data"
    local found=0
    for d in FALL3D MISC STREAM TRAVERSE; do   # whatever the case of the folder names
        src=$(find "$GAME" -maxdepth 1 -type d -iname "$d" | head -1)
        [ -n "$src" ] || continue
        found=$((found + 1)); rsync -a --exclude '.DS_Store' "$src/" "$OUT/MDK/$d/"
    done
    [ "$found" = 4 ] || die "$GAME lacks FALL3D, MISC, STREAM or TRAVERSE (found $found of 4)"
    # HD textures made by tools/make-hd-textures.sh (optional; never part of a release)
    if [ -d "$HERE/hd-textures/mods/hd-textures" ]; then
        echo "== HD textures mod"; mkdir -p "$OUT/data/mods"
        rsync -a --delete "$HERE/hd-textures/mods/hd-textures/" "$OUT/data/mods/hd-textures/"
    else
        rm -rf "$OUT/data/mods/hd-textures"
    fi
    echo "Done: $OUT  ->  copy to /data/homebrew/$TITLE_ID on the console"
}
case $STEP in
    toolchain) run toolchain ;;
    sources) run toolchain; run sources ;;
    compile) run toolchain; run sources; run sdl3_game ;;
    title) run toolchain; run sources; run sdl3_game; run title ;;
    all) run toolchain; run sources; run sdl3_game; run title; package ;;
    package) package ;;
    *) die "unknown step '$STEP' (toolchain, shaders, sources, compile, title, package, all)" ;;
esac
