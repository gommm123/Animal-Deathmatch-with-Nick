#!/usr/bin/env bash
# roster.sh [fights per pair] [opt]: every species against every other, six
# parallel workers, then wins per animal. Snapshot-safe like duel.sh.
cd "$(dirname "$0")/.." || exit 1
o="$(LIMIT="${LIMIT:-80}" V=0 bash tools/duel.sh "${2:-lv22}" "${1:-2}" bear:gorilla tiger:bear bear:crocodile gorilla:tiger crocodile:gorilla tiger:crocodile)"
echo "$o"
echo "$o" | awk '{split($1,p,":"); b=$4; n=$6; w[p[2]]+=b; w[p[1]]+=n-b; t[p[1]]+=n; t[p[2]]+=n} END {for (k in t) printf "%-10s %d of %d\n", k, w[k], t[k]}'
