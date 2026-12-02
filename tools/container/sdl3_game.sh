#!/bin/bash
# Cross-compiles SDL3 (patched) and the game's layers as static libraries for Prospero.
source "$(dirname "$0")/common.sh"
install_crt
B=$OUT/cmake
log "configure"
cmake -S "$TREE" -B "$B" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TOOLCHAIN_FILE="$PS5_SDK_DIR/toolchain/prospero.cmake" \
    -DCMAKE_C_FLAGS="-O2 -g0" -DCMAKE_CXX_FLAGS="-O2 -g0 -fexceptions -frtti" \
    > "$OUT/configure.log" 2>&1 || { tail -50 "$OUT/configure.log"; exit 1; }
log "build"
cmake --build "$B" -- -k 0 > "$OUT/build.log" 2>&1 || { grep -E 'error|FAILED' "$OUT/build.log" | head -40; echo "see $OUT/build.log"; exit 1; }
find "$B" -name '*.a' | sort
