#!/bin/bash
# Packs the built title into dist/MDK-PS5-v<version>.zip: the title only, with none of the game's files and no HD textures.
#   tools/package-release.sh 1.0.0
# Run ./build.sh title first (./build.sh package is not needed). The zip holds one folder, PPSA99802:
#   eboot.bin, sce_sys/, sce_module/, MDK/ (empty, with a note on what to put there), data/ (empty)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
source "$HERE/tools/pins.env"
VERSION=${1:?usage: tools/package-release.sh <version>}
SRC=$HERE/dist/$TITLE_ID
[ -f "$SRC/eboot.bin" ] || { echo "error: no title: run ./build.sh title first" >&2; exit 1; }
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
T=$STAGE/$TITLE_ID
mkdir -p "$T/MDK" "$T/data"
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
find "$STAGE" -name .DS_Store -delete
OUT=$HERE/dist/MDK-PS5-v$VERSION.zip
rm -f "$OUT"
(cd "$STAGE" && zip -qr "$OUT" "$TITLE_ID")
echo "wrote $OUT ($(du -h "$OUT" | cut -f1))"
unzip -l "$OUT" | tail -n +4
