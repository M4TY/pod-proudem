#!/bin/bash
set -e
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
OUT=$(mktemp)
trap 'rm -f "$OUT"' EXIT
CODE=0
"$GODOT" --headless --path . -s res://tests/run_tests.gd 2>&1 | tee "$OUT" || true
CODE=${PIPESTATUS[0]}
if grep -q "SCRIPT ERROR" "$OUT"; then
	echo "run.sh: SCRIPT ERROR found in output" >&2
	exit 1
fi
exit "$CODE"
