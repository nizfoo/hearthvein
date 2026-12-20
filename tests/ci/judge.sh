#!/usr/bin/env bash
# judge.sh <log> <exit code>: prints PASS or FAIL with a reason, and the notable lines of the log.
log="$1"; code="$2"
reasons=()
[ "$code" = "124" ] && reasons+=("timed out")
[ "$code" != "0" ] && [ "$code" != "124" ] && reasons+=("exit code $code")
grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" "$log" && reasons+=("script errors")
grep -qE "^(FAIL|BOT FAIL)" "$log" && reasons+=("failed checks")
if [ ${#reasons[@]} -eq 0 ]; then echo "PASS"; else echo "FAIL ($(IFS=', '; echo "${reasons[*]}"))"; fi
