#!/usr/bin/env bash
# Rebuilds species and Physics Assets from SourceAssets/data: bash Tools/rigs.sh [animals]
cd "$(dirname "$0")/.."
for a in ${@:-bear gorilla tiger crocodile kangaroo direwolf lion hippo titanis eagle}; do LOGNAME_UE=rig_$a bash Tools/ue.sh -run=BuildAnimal -animal=$a -mesh=/Game/AnimalDeathmatch/Characters/${a^}/SK_${a^}/SkeletalMeshes/SK_${a^}.SK_${a^} & n=$((n+1)); [ $((n % 3)) = 0 ] && wait; sleep 1; done; wait
