#!/usr/bin/env bash
# Own helper: everything from clay to studio pictures. bash Tools/eagle_all.sh skin|both shots...
cd "$(dirname "$0")/.."; k=$1; shift
bash Tools/eagle_fast.sh $k 2>&1 | grep -E "ring|vert|ERR|rror|triangles"
bash Tools/eagle_round.sh "$@"
