#!/usr/bin/env bash
# From the sculpting scripts to SourceAssets/<animal>: bakes, unwraps, paints and copies one or more animals.
#   bash Tools/export_animal.sh lion hippo        WHAT=skin leaves the skeleton as it was
cd "$(dirname "$0")/../SourceAssets/workshop"
W="$PWD/../../Saved/Export"; mkdir -p "$W"; WW=$(cygpath -m "$W")
bash tools/check.sh || exit 1
one() { a=$1; N=${a^}
	LIMIT=150 bash tools/run_test.sh bake $a $WHAT
	LIMIT=150 bash tools/run_test.sh ../ue5_migration/tools/export_characters $a "$WW" | tail -1
	LIMIT=110 bash tools/shot.sh ../ue5_migration/tools/export_textures $a "$WW" | tail -1
	mkdir -p ../$a; D=ue5_migration/assets/characters/$a
	cp $D/T_${N}_{BC,N,ORM,Masks}.png ../$a/; cp $D/SK_$N.glb ../$a/SK_${N}_sculpted.glb; cp $D/SK_${N}_Bones.glb ../$a/
	[ -s $D/Hair_${N}_strands.obj ] && cp $D/Hair_${N}_strands.obj ../$a/; echo "$a exported"; }
for a in "$@"; do one $a & done
LIMIT=110 bash tools/run_test.sh ../ue5_migration/tools/export_rest animals | grep ERROR
wait; for a in "$@"; do cp ue5_migration/data/$a.json ../data/; done
