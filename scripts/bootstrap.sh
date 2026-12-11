#!/usr/bin/env bash
# Generates the Xcode project and opens it. Run from the repo root.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodegen >/dev/null; then
  echo "Installing XcodeGen with Homebrew…"
  brew install xcodegen
fi
xcodegen generate
open Windowsill.xcodeproj
