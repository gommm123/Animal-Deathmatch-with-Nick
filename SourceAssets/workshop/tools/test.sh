#!/usr/bin/env bash
# Full test run: compile gate, then every suite in two parallel waves.
# V=1 also lists the passing checks.
cd "$(dirname "$0")/.." || exit 1
bash tools/check.sh || exit 1
D="$(mktemp -d)"; bad=0; export LIMIT="${LIMIT:-75}"
run() { bash tools/run_test.sh "$@" > "$D/$1.${2:-all}" 2>&1; }
run test_physics crocodile_stays & run test_physics crocodile_mirror & run test_physics others & run test_combat & run test_injury & run test_flow & run test_visuals & run test_brutality & wait
run test_physics joint & run test_physics walks & run test_physics falls & run test_physics recovers_from & run test_physics circling & run test_physics torso & run test_moves tiger_ & run test_moves croc_ & run test_moves shared_ & wait
for t in neck_break one_foot two_feet bites_ruin shoulder_spoils; do run test_impairment $t & done; wait
for t in leg_spoils kinds_of bones_go regions_and a_wreck; do run test_impairment $t & done; wait
# Needs a real screen: later matches in one sitting must light up as cleanly as
# the first. Opens a small window for half a minute.
LIMIT=60 RES=960x540 bash tools/shot.sh loads suite 3 none 26 > "$D/reloads.window" 2>&1
pass=0
for f in "$D"/*; do
	echo "== $(basename "$f")  $(grep -E '^Results' "$f")"
	grep -E "FAIL|SCRIPT ERROR|ABORTED|   at: .*res://" "$f" | cut -c1-240 | head -20
	grep -Eq '^Results: [1-9][0-9]* passed, 0 failed' "$f" || bad=1
	pass=$((pass + $(grep -c "^  ok" "$f")))
	[ "${V:-0}" = 1 ] && grep "  ok" "$f"
done
echo "total passed: $pass"
exit $bad
