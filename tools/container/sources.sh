#!/bin/bash
# Copies the pinned mdk-sdl source into the volume and applies the PS5 patches (idempotent: always starts from a clean copy).
source "$(dirname "$0")/common.sh"
log "mdk-sdl sources"
mkdir -p "$TREE" "$OUT"
rsync -a --delete --exclude .git --exclude 'third_party/sdl-bin' --exclude android --exclude docs --exclude tests /mdksrc/ "$TREE/"
python3 /work/ps5/patches/apply.py "$TREE"
cp /work/ps5/CMakeLists.ps5.txt "$TREE/CMakeLists.txt"
ls /work/shaders-spv/*.spv > /dev/null 2>&1 || { echo "no SPIR-V in shaders-spv/: run ./build.sh shaders first" >&2; exit 1; }
mkdir -p "$TREE/ps5-spv" && cp /work/shaders-spv/*.spv "$TREE/ps5-spv/"
