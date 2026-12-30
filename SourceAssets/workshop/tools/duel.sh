#!/usr/bin/env bash
# duel.sh <opt> <fights per pair> <a:b> [a:b ...]   runs up to 5 pairs in parallel
# from a snapshot and reports how often side B (the new CPU) wins.
cd "$(dirname "$0")/.." || exit 1
o="$1"; n="$2"; shift 2; D="$(mktemp -d)"
mkdir "$D/p" && cp -r project.godot icon.svg icon.svg.import .godot scripts scenes data tests tools models shaders "$D/p" 2>/dev/null; cd "$D/p" || exit 1
for p in "$@"; do bash tools/run_test.sh sim_fight "${p%%:*}" "${p##*:}" "${SEED:-1}" "$n" "$o" > "$D/${p/:/_}" 2>&1 & done; wait
for p in "$@"; do f="$D/${p/:/_}"; printf "%-22s B wins %s of %s   " "$p" "$(grep -cE 'WIN [a-z]+ P2' "$f")" "$(grep -c '^seed' "$f")"
	grep -oE "^seed +[0-9]+ +[0-9]+s|\([A-Z ]+\)" "$f" | sed 's/^seed *[0-9]* *//' | paste -sd' '; grep -m2 -E "SCRIPT ERROR|at: .*res" "$f"; done
[ "${V:-0}" = 1 ] && cat "$D"/[a-z]*_* | grep -vE "^ERROR|   at:"
exit 0
