#!/bin/bash
# Compiles the HLSL shaders to SPIR-V with Microsoft's dxc (an x86-64 Linux program: runs in an amd64 container).
# dxc is downloaded once into tools/dxc/ (sha256 checked).   usage: tools/shaders.sh <mdk-sdl checkout>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$1
URL=https://github.com/microsoft/DirectXShaderCompiler/releases/download/v1.9.2609/linux_dxc_2026_09_28.x86_x64.tar.gz
SHA=96faadc7f5c282d2ffda49804beb4c3ee38127bc252b723234e3c5cdf7aa39a1
if [ ! -x "$HERE/tools/dxc/bin/dxc" ]; then
    mkdir -p "$HERE/tools/dxc" && curl -sL "$URL" -o "$HERE/tools/dxc.tgz"
    echo "$SHA  $HERE/tools/dxc.tgz" | shasum -a 256 -c - && tar xzf "$HERE/tools/dxc.tgz" -C "$HERE/tools/dxc" && rm "$HERE/tools/dxc.tgz"
fi
mkdir -p "$HERE/shaders-spv"
docker run --rm --platform linux/amd64 -v "$HERE/tools/dxc":/dxc:ro -v "$SRC/shaders":/sh:ro -v "$HERE/shaders-spv":/out fedora:43 bash -c '
  export LD_LIBRARY_PATH=/dxc/lib
  for f in /sh/*.hlsl; do n=$(basename $f .hlsl); for st in vs ps; do /dxc/bin/dxc -nologo -spirv -T ${st}_6_0 -E ${st}_main -Fo /out/$n.$st.spv $f; done; done; ls /out | wc -l'
