#!/usr/bin/env bash
# Finds Godot and forwards every argument. Override with GODOT=/path/to/godot.
G="${GODOT:-}"
for c in "$HOME/Downloads/Godot_v4.8-stable_win64.exe/godot_v4.8-stable_win64.exe.exe" "$(command -v godot 2>/dev/null)"; do
	[ -z "$G" ] && [ -x "$c" ] && G="$c"
done
[ -z "$G" ] && { echo "Godot 4.8 not found; set GODOT=" >&2; exit 1; }
exec "$G" "$@"
