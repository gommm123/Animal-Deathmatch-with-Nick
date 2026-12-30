#!/usr/bin/env bash
# bake.sh [animal...]: re-sculpts skins after editing scripts/model/*_model.gd or a spec.
cd "$(dirname "$0")/.." || exit 1
[ $# = 0 ] && set -- bear gorilla tiger crocodile
for a in "$@"; do LIMIT="${LIMIT:-170}" bash tools/run_test.sh bake "$a" & done; wait
