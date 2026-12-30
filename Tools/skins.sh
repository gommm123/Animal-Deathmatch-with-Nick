#!/usr/bin/env bash
# From sculpted mesh to finished asset: repairs the skin, sews up cracks, remakes the fur, imports both, fits the
# collision and puts the materials back.  bash Tools/skins.sh Gorilla Tiger
cd "$(dirname "$0")/.."
[ -f Tools/fix_skin/fix_skin.exe ] && [ Tools/fix_skin/fix_skin.exe -nt Tools/fix_skin/fix_skin.cpp ] || cmd //c "$(cygpath -w "$PWD/Tools/fix_skin/build.bat")" | grep -E "error"
for a in ${@:-Bear Gorilla Tiger Crocodile Kangaroo Direwolf Lion Hippo Titanis Eagle}; do l=${a,,}
	Tools/fix_skin/fix_skin.exe SourceAssets/$l/SK_${a}_sculpted.glb SourceAssets/$l/SK_$a.glb && python Tools/sew.py SourceAssets/$l/SK_$a.glb | grep -E "sewn|added"
	[ -s SourceAssets/$l/Hair_${a}_strands.obj ] && { python Tools/make_fur.py $a & }
	[ $a = Eagle ] && { python Tools/make_feathers.py $a & }
done; wait
N="$*"; N=${N:-Bear Gorilla Tiger Crocodile Kangaroo Direwolf Lion Hippo Titanis Eagle}
ONLY=${ONLY-mesh} ANIMALS=${N// /,} bash Tools/ue.sh -run=pythonscript -script=C:/Users/chanc/AnimalDeathmatch_UE5/Tools/import_animals.py
grep -E "LogPython: (Error|IMPORTED SK)" Saved/Logs/tool.log | cut -c30-120
bash Tools/rigs.sh ${N,,}; REFRESH=${N// /,} bash Tools/looks.sh | tail -1
