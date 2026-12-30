#!/usr/bin/env bash
# benchmark.sh <iteration>: renders the fixed visual benchmark for two pairs.
cd "$(dirname "$0")/.." || exit 1
bash tools/shot.sh benchmark gorilla bear "$1a" & bash tools/shot.sh benchmark crocodile tiger "$1b" & wait
