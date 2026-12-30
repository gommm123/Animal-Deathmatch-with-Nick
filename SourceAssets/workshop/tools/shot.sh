#!/usr/bin/env bash
# shot.sh <script> [args]: runs a rendering test in a small muted window.
cd "$(dirname "$0")/.." || exit 1
s="$1"; shift
timeout -k 3 "${LIMIT:-25}" bash tools/godot.sh --audio-driver Dummy --position 40,40 --resolution "${RES:-1600x900}" --path . --script res://tests/run.gd -- "$s" "$@" --no-save 2>&1 | grep -vE '^\s*$|^Godot Engine|^Vulkan|^D3D12' | head -c 6000
