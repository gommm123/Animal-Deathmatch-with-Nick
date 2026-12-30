#!/usr/bin/env bash
# Compile gate: run this first and chain with && so nothing slow runs on a broken build.
cd "$(dirname "$0")/.." || exit 1
# New class_name files are only visible after an import pass.
if [ ! -f .godot/global_script_class_cache.cfg ] || [ -n "$(find scripts tests -name "*.gd" -newer .godot/global_script_class_cache.cfg -print -quit)" ]; then
	timeout -k 3 40 bash tools/godot.sh --headless --path . --import >/dev/null 2>&1; touch .godot/global_script_class_cache.cfg
fi
o="$(LIMIT=25 bash tools/run_test.sh compile)"
if echo "$o" | grep -q "Compile: .* 0 bad"; then echo "$o" | tail -1; exit 0; fi
echo "$o" | grep -A1 -E "Parse Error|^FAIL" | head -40; exit 1
