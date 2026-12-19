#!/usr/bin/env bash
# Runs every self-checking headless test scene. Fails if any scene fails, hangs or hits a script error.
set -uo pipefail
GODOT="${GODOT:-godot}"
OUT="${OUT:-ci-logs}"
mkdir -p "$OUT"
SCENES="${SCENES:-test tutorial reload replay title_tut title_touch tracker tractor story newrocks launch_prompt power_zero drag_from_rock reload_cargo}"
fail=0
rows=""
for s in $SCENES; do
  [ -f "tests/$s.tscn" ] || continue
  log="$OUT/$s.log"
  start=$(date +%s)
  timeout 300 "$GODOT" --headless --path . "res://tests/$s.tscn" --fixed-fps 60 > "$log" 2>&1
  code=$?
  secs=$(( $(date +%s) - start ))
  verdict=$(bash tests/ci/judge.sh "$log" "$code")
  errs=$(grep -cE "^ERROR:|^WARNING:" "$log" || true)
  echo "== $s: $verdict (${secs}s, $errs engine errors/warnings)"
  if [[ "$verdict" != PASS* ]]; then
    fail=1
    echo "::error title=Test $s::$verdict"
    grep -nE "SCRIPT ERROR|Parse Error|^FAIL|^BOT FAIL|^ERROR:" -A3 "$log" | head -60
  fi
  rows+="| $s | $verdict | ${secs}s | $errs |"$'\n'
done
echo "== Engine errors and warnings across all scenes (count, message):"
for f in "$OUT"/*.log; do grep -E "^(ERROR|WARNING):" -A1 "$f" | grep -v "^--" | paste - - | sed "s|^|$(basename "$f" .log): |"; done | grep -vE "leaked at exit|still in use at exit" | sort | uniq -c | sort -rn | head -30
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  { echo "### Scripted tests"; echo; echo "| Scene | Result | Time | Engine errors/warnings |"; echo "|---|---|---|---|"; printf "%s" "$rows"; } >> "$GITHUB_STEP_SUMMARY"
fi
exit $fail
