#!/usr/bin/env bash
# Installs (or updates) Windowsill in /Applications.
#
#   Latest release:      curl -fsSL https://raw.githubusercontent.com/cosmedex/Windowsill-for-Mac/main/scripts/install.sh | bash
#   A downloaded build:  bash install.sh ~/Downloads/Windowsill-1.0.0.dmg   (a .dmg, or the CI .zip)
#
# Files fetched with curl aren't quarantined, so macOS doesn't block this unsigned build. The
# download is checked against the release's SHA256SUMS before anything is installed.
set -euo pipefail

REPO="cosmedex/Windowsill-for-Mac"
DEST="/Applications/Windowsill.app"
WORK="$(mktemp -d)"
MOUNT=""
cleanup() {
  [ -n "$MOUNT" ] && hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

say() { printf '\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "Windowsill runs on macOS."

if [ $# -ge 1 ]; then
  SOURCE="$1"
  [ -f "$SOURCE" ] || fail "No such file: $SOURCE"
  case "$SOURCE" in
    *.zip)
      unzip -q -o "$SOURCE" -d "$WORK/unzipped"
      DMG="$(find "$WORK/unzipped" -name '*.dmg' | head -1)"
      [ -n "$DMG" ] || fail "No .dmg inside $SOURCE"
      ;;
    *.dmg) DMG="$SOURCE" ;;
    *) fail "Give a .dmg or .zip" ;;
  esac
  say "Installing from $(basename "$SOURCE")"
else
  say "Finding the latest Windowsill release…"
  RELEASE="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest")" \
    || fail "Couldn't reach GitHub releases."
  url_for() { printf '%s' "$RELEASE" | grep -o "\"browser_download_url\": *\"[^\"]*$1\"" | head -1 | sed 's/.*"\(https[^"]*\)"$/\1/'; }
  DMG_URL="$(url_for '\.dmg')"
  SUMS_URL="$(url_for 'SHA256SUMS')"
  [ -n "$DMG_URL" ] || fail "The latest release has no DMG."
  DMG="$WORK/$(basename "$DMG_URL")"
  say "Downloading $(basename "$DMG_URL")…"
  curl -fsSL -o "$DMG" "$DMG_URL"
  if [ -n "$SUMS_URL" ]; then
    curl -fsSL -o "$WORK/SHA256SUMS" "$SUMS_URL"
    EXPECTED="$(grep " $(basename "$DMG")$" "$WORK/SHA256SUMS" | cut -d' ' -f1)"
    ACTUAL="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"
    [ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || fail "Checksum mismatch: not installing."
    say "Checksum verified."
  fi
fi

# Quit a running copy so it can be replaced.
if pgrep -x Windowsill >/dev/null; then
  osascript -e 'quit app "Windowsill"' >/dev/null 2>&1 || true
  sleep 1
  pkill -x Windowsill 2>/dev/null || true
fi

MOUNT="$(hdiutil attach -nobrowse -readonly -noverify "$DMG" | tail -1 | cut -f3-)"
[ -d "$MOUNT/Windowsill.app" ] || fail "The DMG doesn't contain Windowsill.app."

rm -rf "$DEST"
ditto --noqtn "$MOUNT/Windowsill.app" "$DEST"
xattr -cr "$DEST" 2>/dev/null || true

say "Installed to $DEST. Starting Windowsill…"
open "$DEST"
sleep 3
if pgrep -x Windowsill >/dev/null; then
  say "Windowsill is running. Look for its icon in the menu bar."
else
  fail "Windowsill didn't start. Please open an issue with the output of: $DEST/Contents/MacOS/Windowsill"
fi
