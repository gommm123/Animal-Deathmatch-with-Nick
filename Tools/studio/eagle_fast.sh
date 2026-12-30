#!/usr/bin/env bash
# Sculpt to finished source files, the slow parts side by side: bash Tools/eagle_fast.sh [skin|bones|both]
cd "$(dirname "$0")/../SourceAssets/workshop"; W="$PWD/../../Saved/Export"; mkdir -p "$W"; WW=$(cygpath -m "$W"); a=eagle; N=Eagle
bash tools/check.sh || exit 1
for k in $([ "${1:-both}" = both ] && echo skin bones || echo $1); do LIMIT=150 bash tools/run_test.sh bake $a $k & done; wait
LIMIT=150 bash tools/run_test.sh ../ue5_migration/tools/export_characters $a "$WW" | tail -1
D=ue5_migration/assets/characters/$a; mkdir -p ../$a
( LIMIT=110 bash tools/shot.sh ../ue5_migration/tools/export_textures $a "$WW" | tail -1; cp $D/T_${N}_{BC,N,ORM,Masks}.png ../$a/ ) &
cp $D/SK_$N.glb ../$a/SK_${N}_sculpted.glb; cp $D/SK_${N}_Bones.glb ../$a/; cp $D/Hair_${N}_strands.obj ../$a/
cd ../..; Tools/fix_skin/fix_skin.exe SourceAssets/$a/SK_${N}_sculpted.glb SourceAssets/$a/SK_$N.glb | tail -1 && python Tools/sew.py SourceAssets/$a/SK_$N.glb
python Tools/make_fur.py $N & python Tools/make_feathers.py $N & wait
