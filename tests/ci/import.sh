#!/usr/bin/env bash
# First open of a fresh checkout: lets Godot import every asset so scenes can load headless.
set -uo pipefail
GODOT="${GODOT:-godot}"
mkdir -p ci-logs
timeout 600 "$GODOT" --headless --path . --import > ci-logs/import.log 2>&1
code=$?
tail -n 20 ci-logs/import.log
if grep -qE "SCRIPT ERROR|Parse Error" ci-logs/import.log; then
  echo "::error::Script errors while importing the project (see ci-logs/import.log)"
  grep -E "SCRIPT ERROR|Parse Error" -A2 ci-logs/import.log | head -40
  exit 1
fi
if [ ! -d .godot/imported ]; then
  echo "::error::Import didn't produce .godot/imported (exit $code)"
  exit 1
fi
exit 0
