#!/bin/bash
set -e
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://tests/run_tests.gd
