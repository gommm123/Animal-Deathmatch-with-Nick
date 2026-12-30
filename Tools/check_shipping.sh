#!/usr/bin/env bash
# Tests the packaged Shipping game itself. It keeps no log, so each run writes its results to a file.
cd "$(dirname "$0")/.."
X=Packaged/Shipping/Windows/AnimalDeathmatch_UE5/Binaries/Win64/AnimalDeathmatch-Win64-Shipping.exe
R="$LOCALAPPDATA/AnimalDeathmatch_UE5/Saved"; rm -f "$R"/ship_*.txt
run() { timeout ${LIMIT:-112} $X -AnimalTest=$2 -ResultName=ship_$1 "${@:3}" -windowed -ResX=960 -ResY=540 -nosound -unattended > /dev/null 2>&1; }
run menus menus & run crocodile stand+walk+special_tail+special_roll -Left=crocodile -Right=tiger & run gorilla stand+walk+rear+special_grab -Left=gorilla -Right=bear &
run bear look+xray & run hug special_hug -Left=bear -Right=gorilla & wait
run kangaroo stand+box_kick+box_hook -Left=kangaroo -Right=bear & run direwolf stand+run_ -Left=direwolf -Right=bear & run control fight_claw -Left=gorilla -Right=tiger & wait # Must fail: a gorilla has no claws.
run lion stand+hook_hold+hook_haul+hook_struggle -Left=lion -Right=bear & run hippo stand+bulk_charge+bulk_bite+bulk_sweep -Left=hippo -Right=bear & wait
run titanis stand+beak_hook+beak_kick+beak_pull -Left=titanis -Right=bear & run eagle stand+fly_rhythm+fly_dive+fly_weak+fly_rake -Left=eagle -Right=direwolf & run rolled fly_rolled -Left=eagle -Right=crocodile & wait
for n in menus crocodile gorilla bear hug kangaroo direwolf lion hippo titanis eagle rolled control; do printf "%-10s %s\n" $n "$(tail -1 "$R/ship_$n.txt" 2>&1)"; grep FAIL "$R/ship_$n.txt" | cut -c1-200; done
