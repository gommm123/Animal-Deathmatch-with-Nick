#!/usr/bin/env bash
# attrition.sh [fights per pair] [seed]: every pairing, CPU against CPU. How
# long they last, who wins, and how broken everyone is. V=1 lists the injuries.
cd "$(dirname "$0")/.." || exit 1
D="$(mktemp -d)"; n="${1:-4}"; s="${2:-100}"; i=0
for p in "bear gorilla" "bear tiger" "bear crocodile" "gorilla tiger" "gorilla crocodile" "tiger crocodile"; do
	i=$((i + 1)); LIMIT="${LIMIT:-280}" bash tools/run_test.sh attrition $p "$n" "$s" > "$D/$i" 2>&1 &
done; wait
[ "${V:-0}" = 1 ] && cat "$D"/* || grep -h " v \|hurt most" "$D"/*
grep -h "SCRIPT ERROR\|ERROR: The\|at: .*res://" "$D"/* | sort | uniq -c | head
