#!/bin/bash
# Builds a native mdk-sdl (macOS or Linux) in work/host, only to make the HD textures (--upscale-textures): it never opens a
# window. Needs cmake, ninja and a C++20 compiler (Xcode's clang, or clang/gcc 13+); the shaders are the SPIR-V in shaders-spv/
# (run ./build.sh shaders once). The result is not for playing: its shaders for Metal and Direct3D are not made.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SRC=${MDK_SRC:-$HERE/upstream}
B=$HERE/work/host
rm -rf "$B/src" && mkdir -p "$B/src"
rsync -a --exclude .git --exclude 'third_party/sdl-bin' --exclude android --exclude docs --exclude tests "$SRC/" "$B/src/"
[ -f "$HERE/shaders-spv/palette.vs.spv" ] || { echo "run ./build.sh shaders first" >&2; exit 1; }
mkdir -p "$B/src/ps5-spv" && cp "$HERE"/shaders-spv/*.spv "$B/src/ps5-spv/"
python3 - "$HERE/ps5/CMakeLists.ps5.txt" "$B/src/CMakeLists.txt" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
# SDL: its own defaults on macOS, static; no tests
s = re.sub(r"foreach\(opt SDL_SHARED.*?\nendforeach\(\)\n", "", s, count=1, flags=re.S)
s = re.sub(r"foreach\(opt SDL_STATIC.*?\nendforeach\(\)\n", "", s, count=1, flags=re.S)
s = re.sub(r"set\(SDL_(PTHREADS_SEM|UNIX_CONSOLE_BUILD|OPENXR)[^\n]*\n", "", s)
s = s.replace("add_subdirectory(${TP}/SDL", 'set(SDL_SHARED OFF CACHE BOOL "" FORCE)\nset(SDL_STATIC ON CACHE BOOL "" FORCE)\nset(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)\nset(SDL_INSTALL OFF CACHE BOOL "" FORCE)\nadd_subdirectory(${TP}/SDL', 1)
s = s.replace("mdk_layer(mdk_app app)\ntarget_link_libraries(mdk_app PUBLIC mdk_game)\n",
              "add_executable(mdk-sdl src/app/Program.cpp)\ntarget_compile_options(mdk-sdl PRIVATE ${MDK_FLAGS} -w)\ntarget_link_libraries(mdk-sdl PRIVATE mdk_game)\n")
open(sys.argv[2], "w").write(s)
PY
EXTRA=(); [ "$(uname)" = Darwin ] || EXTRA+=(-DSDL_UNIX_CONSOLE_BUILD=ON)   # no X11 or Wayland needed
cmake -S "$B/src" -B "$B/build" -G Ninja -DCMAKE_BUILD_TYPE=Release ${EXTRA[@]+"${EXTRA[@]}"} > "$B/configure.log" 2>&1 || { tail -30 "$B/configure.log"; exit 1; }
cmake --build "$B/build" > "$B/build.log" 2>&1 || { grep -E "error|FAILED" "$B/build.log" | head -30; exit 1; }
ls -la "$B/build/mdk-sdl"
