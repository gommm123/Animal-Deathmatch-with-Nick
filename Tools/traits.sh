#!/usr/bin/env bash
# What in the hardest CPU's head helps or hurts one animal: its ladder fight under changed traits, 24 fights each.
#   bash Tools/traits.sh hippo cpu_apex_brute "" "Guard:0.5" "Poise:0+Abort:0"
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
A=$1; B=$2; shift 2; i=0; n=0
for t in "$@"; do i=$((i+1)); for s in ${DICE:-1 2 3}; do
	timeout 280 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/L_Jungle -game \
		-AnimalTest=$B -Left=$A -Right=$A -Seed=$s ${t:+-AITrait=$t} -nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="tr_${i}_$s.log" > /dev/null 2>&1 &
	n=$((n+1)); [ $((n % 6)) = 0 ] && wait
done; done; wait; i=0
for t in "$@"; do i=$((i+1)); echo "[${t:-as it is}] $(for s in ${DICE:-1 2 3}; do grep -oE "won [0-9]+ of [0-9]+" Saved/Logs/tr_${i}_$s.log | tail -1; done | awk '{w+=$2; n+=$4} END {print w " of " n}')"; done
