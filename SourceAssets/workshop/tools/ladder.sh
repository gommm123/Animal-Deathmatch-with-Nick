#!/usr/bin/env bash
# ladder.sh <levels e.g. 12> <fights per process> "<trait=value,..>" animal...
# Mirror matches, sides swapped every fight; prints wins of the higher level.
cd "$(dirname "$0")/.." || exit 1
l="$1"; n="$2"; t="$3"; shift 3; D="$(mktemp -d)"
mkdir "$D/p" && cp -r project.godot icon.svg icon.svg.import .godot scripts scenes data tests tools models shaders "$D/p" 2>/dev/null; cd "$D/p" || exit 1
for a in "$@"; do bash tools/run_test.sh sim_fight "$a" "$a" "${SEED:-1}" "$n" "sw$l" "$t" > "$D/$a" 2>&1 & done; wait
r=""; for a in "$@"; do r="$r $a $(grep -c 'HI win' "$D/$a")/$(grep -c '^HI' "$D/$a")"; done
printf "%-28s total %s of %s  |%s\n" "[${t:-as is}]" "$(cat $(printf "$D/%s " "$@") | grep -c 'HI win')" "$(cat $(printf "$D/%s " "$@") | grep -c '^HI')" "$r"
grep -h -m1 "SCRIPT ERROR" $(printf "$D/%s " "$@")
exit 0
