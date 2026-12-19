#!/usr/bin/env bash
# Downloads the official Godot build named by GODOT_VERSION (once; CI caches ~/godot) and exports GODOT.
set -euo pipefail
VER="${GODOT_VERSION:-4.8-stable}"
DIR="${GODOT_DIR:-$HOME/godot}"
BIN="$DIR/Godot_v${VER}_linux.x86_64"
if [ ! -x "$BIN" ]; then
  mkdir -p "$DIR"
  curl -fsSL --retry 3 -o "$DIR/godot.zip" \
    "https://github.com/godotengine/godot/releases/download/${VER}/Godot_v${VER}_linux.x86_64.zip"
  unzip -o -q "$DIR/godot.zip" -d "$DIR"
  rm -f "$DIR/godot.zip"
  chmod +x "$BIN"
fi
"$BIN" --version
if [ -n "${GITHUB_ENV:-}" ]; then echo "GODOT=$BIN" >> "$GITHUB_ENV"; fi
