#!/bin/bash
# Packs the built title into dist/MDK-PS5-v<version>.zip: the title and the licences, with none of the game's files and no HD textures.
#   tools/package-release.sh 1.0.0
# Run ./build.sh title first (./build.sh package is not needed). Needs Docker (some licence texts are copied from the
# build volume: BUILD_VOLUME and BUILD_IMAGE, defaults as for the build). The zip holds one folder, PPSA99802:
#   eboot.bin, sce_sys/, sce_module/, licenses/, MDK/ (a note on what to put there), data/ (empty)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
source "$HERE/tools/pins.env"
VERSION=${1:?usage: tools/package-release.sh <version>}
SRC=$HERE/dist/$TITLE_ID
[ -f "$SRC/eboot.bin" ] || { echo "error: no title: run ./build.sh title first" >&2; exit 1; }
TP=${MDK_SRC:-$HERE/upstream}/third_party
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
T=$STAGE/$TITLE_ID
mkdir -p "$T/MDK" "$T/data" "$T/licenses"
cp "$SRC/eboot.bin" "$T/"
cp -R "$SRC/sce_sys" "$SRC/sce_module" "$T/"
cat > "$T/MDK/PUT_THE_GAME_FILES_HERE.txt" <<'TXT'
Copy these four folders from your own copy of MDK (GOG, Steam or the CD) into this folder:

  TRAVERSE   FALL3D   STREAM   MISC

When done, this folder should look like this:

PPSA99802/MDK/
├── TRAVERSE/   (TRAVSPRT.BNI, LEVEL3 ... LEVEL8)
├── FALL3D/
├── STREAM/
└── MISC/

The game's data is looked up whatever the case of the names. Without the folders the game stops at start (data/ps5.log says why).
The optional HD textures go to PPSA99802/data/mods/hd-textures (the README says how to make them).
TXT
cp "$HERE/LICENSING.md" "$T/licenses/"
cp "$HERE/LICENSE" "$T/licenses/MDK-PS5-and-mdk-sdl-GPL-3.0.txt"
cp "$TP/SDL/LICENSE.txt" "$T/licenses/SDL3-LICENSE.txt"
cp "$TP/miniz/LICENSE" "$T/licenses/miniz-LICENSE.txt"
cp "$TP/libdeflate/COPYING" "$T/licenses/libdeflate-COPYING.txt"
sed -n '1,/\*\//p' "$TP/nlohmann/json.hpp" > "$T/licenses/nlohmann-json-header.txt"
docker run --rm -v "${BUILD_VOLUME:-dirt2ps5-build-data}":/build:ro -v "$T/licenses":/out "${BUILD_IMAGE:-dirt2ps5-build}" sh -c 'set -e
    cp /build/PS5_Vulkan/.deps/work/radv-src/licenses/MIT /out/Mesa-MIT.txt
    cp /build/PS5_Vulkan/.deps/work/radv-src/docs/license.rst /out/Mesa-license.rst
    cp /build/PS5_PayloadSDK/LICENSE /out/PS5_PayloadSDK-GPL-3.0.txt' < /dev/null
find "$STAGE" -name .DS_Store -delete
# nothing of the game's data, of the HD textures or from a run may ship
bad=$(cd "$T" && find . -type f \( -path './MDK/*' ! -name PUT_THE_GAME_FILES_HERE.txt -o -path './data/*' -o -iname '*.log' \))
[ -z "$bad" ] || { echo "error: files that must not ship:" >&2; echo "$bad" >&2; exit 1; }
OUT=$HERE/dist/MDK-PS5-v$VERSION.zip
rm -f "$OUT"
(cd "$STAGE" && zip -qr "$OUT" "$TITLE_ID")
echo "wrote $OUT ($(du -h "$OUT" | cut -f1))"
unzip -l "$OUT" | tail -n +4
