# Shared by the steps that run inside the build container.
set -euo pipefail
source /work/tools/pins.env
VOL=${VOL:-/build}                       # the Docker volume: toolchain (shared with the other ports), trees, outputs
VK=$VOL/PS5_Vulkan
TREE=${TREE:-$VOL/tree-mdk}              # patched copy of the mdk-sdl source
OUT=${OUT:-$VOL/game-mdk}                # build trees and the finished title
export LLVM_CONFIG=/usr/bin/llvm-config
export PS5_OUT=$OUT PS5_SDK_DIR=$VK/.deps/native/ps5-payload-sdk
clone_at() {  # url dir commit
    [ -d "$2/.git" ] || git clone -q "$1" "$2"
    git -C "$2" cat-file -e "$3^{commit}" 2>/dev/null || git -C "$2" fetch -q origin
    git -C "$2" checkout -q --detach "$3"
}
log() { printf '\n== %s\n' "$*"; }
install_crt() {
    [ "$(uname -m)" = x86_64 ] && return 0
    local lib=$VOL/crt-x86/libclang_rt.builtins-x86_64.a d
    [ -f "$lib" ] || { echo "missing $lib: the toolchain volume lacks crt-x86" >&2; exit 1; }
    d=$(clang --print-resource-dir)/lib/linux
    mkdir -p "$d" && cp "$lib" "$d/"
}
