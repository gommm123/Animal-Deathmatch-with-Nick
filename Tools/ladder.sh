#!/usr/bin/env bash
# Every difficulty against the ones below it, each animal against its own kind, 8 fights each.
#   bash Tools/ladder.sh "bear gorilla" "cpu_brute_cub" [dice]     (all animals, all three pairs if left out)
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
n=0; L=(); S=${3:-0}
for b in ${2:-cpu_apex_cub cpu_apex_brute cpu_brute_cub}; do for a in ${1:-bear gorilla tiger crocodile}; do
	timeout 280 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_Jungle} -game \
		-AnimalTest=$b -Left=$a -Right=$a -Seed=$S -nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="lad_${a}_${b}_$S.log" > /dev/null 2>&1 &
	L+=("${a}_${b}_$S"); n=$((n+1)); [ $((n % 6)) = 0 ] && wait
done; done; wait
for l in "${L[@]}"; do F=Saved/Logs/lad_$l.log
	echo "$l: $(grep -o "won [0-9]* of [0-9]*" $F | tail -1), seconds:$(grep -oE "wins after [0-9]+" $F | grep -oE "[0-9]+" | tr '\n' ' ') $(grep -cE 'Fatal|Assertion' $F) crashes"
	grep -E "FAIL" $F | grep -v "better CPU\|nobody wins" | cut -c50-220
done
