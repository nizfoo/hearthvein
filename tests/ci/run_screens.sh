#!/usr/bin/env bash
# Run under a display (xvfb-run). Plays short bot runs on several screen shapes and keeps screenshots of key
# moments, plus the hand-made screenshot scenes, for a visual review. Output: ci-shots/<shape>/*.png
set -uo pipefail
GODOT="${GODOT:-godot}"
ROOT="$PWD/${SHOTS_ROOT:-ci-shots}"
export OUT=ci-logs/screens
mkdir -p "$ROOT" "$OUT"
fail=0
for res in 390x844 360x800 375x667 1280x720; do
  SHOTS="$ROOT/$res" bash tests/ci/run_bot.sh player late 7 2.5 --resolution "$res" || fail=1
done
SHOTS="$ROOT/first-run" bash tests/ci/run_bot.sh player fresh 8 2 --resolution 390x844 || fail=1
rm -f /tmp/hv_*.png /tmp/story_*.png
mkdir -p "$ROOT/scenes"
for s in shot_title shot_menu shot_tx shot_drill shot_world; do
  [ -f "tests/$s.tscn" ] || continue
  timeout 180 "$GODOT" --path . --resolution 390x844 "res://tests/$s.tscn" > "$OUT/$s.log" 2>&1 || echo "$s exited with $?"
done
cp /tmp/*.png "$ROOT/scenes/" 2>/dev/null || true
find "$ROOT" -name '*.png' | wc -l | xargs echo "screenshots:"
exit $fail
