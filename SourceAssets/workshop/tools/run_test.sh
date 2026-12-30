#!/usr/bin/env bash
# run_test.sh <script name without .gd> [args...]
# Headless, faster than real time, and never allowed to hang.
cd "$(dirname "$0")/.." || exit 1
s="$1"; shift
timeout -k 3 "${LIMIT:-55}" bash tools/godot.sh --headless --fixed-fps 120 --path . --script res://tests/run.gd -- "$s" "$@" 2>&1 | grep -vE '^\s*$|^Godot Engine' | head -c 12000
exit "${PIPESTATUS[0]}"
