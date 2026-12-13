#!/usr/bin/env bash
# Builds Windowsill's DMG with a styled install window (background, arrow, icon layout).
# Usage: scripts/make-dmg.sh <path/to/Windowsill.app> <output.dmg>
# Needs macOS (AppKit draws the background; hdiutil builds the image).
set -euo pipefail
APP="$1"
OUT="$2"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Background at 1x and 2x, combined into one Retina-aware TIFF.
swift "$ROOT/packaging/dmg/make-background.swift" "$ROOT/packaging/dmg/backdrop.png" "$WORK/background.png" 1
swift "$ROOT/packaging/dmg/make-background.swift" "$ROOT/packaging/dmg/backdrop@2x.png" "$WORK/background@2x.png" 2
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/background.tiff"

# dmgbuild writes the Finder layout (.DS_Store) directly, without scripting Finder, so it works on CI.
python3 -m venv "$WORK/venv"
"$WORK/venv/bin/pip" install --quiet --require-hashes --no-deps --only-binary=:all: -r "$ROOT/packaging/dmg/requirements.txt"
rm -f "$OUT"
"$WORK/venv/bin/dmgbuild" -s "$ROOT/packaging/dmg/settings.py" \
  -D app="$APP" -D background="$WORK/background.tiff" \
  -D volume_icon="$ROOT/packaging/dmg/VolumeIcon.icns" "Windowsill" "$OUT"
echo "Built $OUT"
