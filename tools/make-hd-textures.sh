#!/bin/bash
# Makes the optional HD textures for your own copy of the game, on your computer (not on the console: the upscaler
# needs a desktop GPU). The result is hd-textures/mods/hd-textures/; ./build.sh package puts it into the title, and the
# title then plays with the enhanced look and the textures switched on.
#
#   tools/make-hd-textures.sh <your MDK folder> [--hd-model=general|anime] [--hd-scale=2|4] [--levels=3,7]
#
# What it does: builds a desktop mdk-sdl from the pinned source (tools/host/build-host.sh: macOS, or Linux with cmake, ninja and
# a C++ compiler), then runs its --upscale-textures. The game downloads Real-ESRGAN (v0.2.5.0 from GitHub, about 45 MB, its
# SHA-256 checked) into hd-textures/tools/ and runs it on the GPU through Vulkan (MoltenVK on a Mac). All six levels take
# about 10 minutes on an Apple M4 Pro, 275 MB for the default 2x. Run it again and it keeps what is current.
# On Windows, or without this script: run the upstream mdk-sdl release's `mdk-sdl --upscale-textures` (Options, Mods, "Make HD
# textures" does the same) and copy its mods/hd-textures folder to hd-textures/mods/hd-textures here.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
GAME=${1:?usage: tools/make-hd-textures.sh <your MDK folder> [--hd-model=general|anime] [--hd-scale=2|4] [--levels=3,7]}
shift
[ -f "$HERE/work/host/build/mdk-sdl" ] || "$HERE/tools/host/build-host.sh"
OPTS=()
for a in "$@"; do
    case $a in
        --levels=*) OPTS+=("--upscale-textures=${a#--levels=}") ;;
        *) OPTS+=("$a") ;;
    esac
done
[[ " ${OPTS[*]} " == *"--upscale-textures"* ]] || OPTS+=("--upscale-textures")
mkdir -p "$HERE/hd-textures"
MDK_DATA_DIR=$GAME MDK_USER_DIR=$HERE/hd-textures "$HERE/work/host/build/mdk-sdl" "${OPTS[@]}"
echo "done: $HERE/hd-textures/mods/hd-textures  ->  ./build.sh package"
