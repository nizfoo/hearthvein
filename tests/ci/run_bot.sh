#!/usr/bin/env bash
# run_bot.sh <style> <profile> <seed> <minutes> [extra godot args...]
# Runs the playtest bot once and judges it. Screenshots: set SHOTS=<folder> and run under a display.
set -uo pipefail
GODOT="${GODOT:-godot}"
OUT="${OUT:-ci-logs}"
style="$1"; profile="$2"; seed="$3"; minutes="$4"; shift 4
mkdir -p "$OUT"
name="bot_${style}_${profile}_s${seed}"
log="$OUT/$name.log"
mode=(--headless)
extra=()
if [ -n "${SHOTS:-}" ]; then mode=(); extra=("shots=$SHOTS"); mkdir -p "$SHOTS"; fi
limit=$(python3 -c "print(int(${minutes} * 60 * 3 + 300))")
timeout "$limit" "$GODOT" "${mode[@]}" --path . "$@" res://tests/playbot.tscn --fixed-fps 60 -- \
  "style=$style" "profile=$profile" "seed=$seed" "minutes=$minutes" "${extra[@]}" > "$log" 2>&1
code=$?
verdict=$(bash tests/ci/judge.sh "$log" "$code")
echo "== $name: $verdict"
grep -E "^BOT (FAIL|WARN|REPORT|RESULT)" "$log" | head -80
if grep -qE "^(ERROR|WARNING):" "$log"; then
  echo "-- engine errors and warnings (count, message):"
  grep -E "^(ERROR|WARNING):" -A1 "$log" | grep -v "^--" | paste - - | sort | uniq -c | sort -rn | head -20
fi
if grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
  echo "-- script errors (first 10, with context):"
  grep -nE "SCRIPT ERROR|Parse Error" -A3 "$log" | head -50
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Bot $style / $profile / seed $seed: $verdict"
    echo
    echo "Replay: \`godot --headless --path . res://tests/playbot.tscn --fixed-fps 60 -- style=$style profile=$profile seed=$seed minutes=$minutes\`"
    echo
    echo '```'
    grep -E "^BOT (FAIL|REPORT|RESULT)" "$log" | head -60
    grep -E "SCRIPT ERROR" -A2 "$log" | sort | uniq -c | sort -rn | head -15
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi
if [[ "$verdict" != PASS* ]]; then
  echo "::error title=Bot $style/$profile/seed $seed::$verdict"
  exit 1
fi
exit 0
