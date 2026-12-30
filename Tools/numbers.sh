#!/usr/bin/env bash
# After changing numbers in SourceAssets/workshop/scripts/animals/*_spec.gd: writes the animal's
# data again and rebuilds its rig.  bash Tools/numbers.sh kangaroo direwolf
cd "$(dirname "$0")/.."
( cd SourceAssets/workshop && LIMIT=110 bash tools/run_test.sh ../ue5_migration/tools/export_rest animals | grep -v written )
for a in "$@"; do cp SourceAssets/workshop/ue5_migration/data/$a.json SourceAssets/data/; done
bash Tools/rigs.sh "$@" | grep -v "exit 0"
