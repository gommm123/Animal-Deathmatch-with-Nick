#!/usr/bin/env bash
# art.sh <label> [animal...]: re-sculpts and photographs animals side by side,
# into screenshots/<label>_<animal>.png. NOBAKE=1 only photographs.
cd "$(dirname "$0")/.." || exit 1
label="$1"; shift
[ $# = 0 ] && set -- bear gorilla tiger crocodile
one() {
	if [ -z "$NOBAKE" ]; then
		out=$(LIMIT=80 bash tools/run_test.sh bake "$1" 2>&1)
		echo "$out" | grep -E "volumes|ERROR|at:" | head -8
		echo "$out" | grep -q "saved OK" || return 1
	fi
	bash tools/shot.sh turntable "$label" "$1" | head -c 900
}
for a in "$@"; do one "$a" & done; wait
