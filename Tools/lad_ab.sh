#!/usr/bin/env bash
# One CPU level against another under different options:  bash Tools/lad_ab.sh cpu_apex_brute direwolf "0 1" "" "-WPluck=0.6"
cd "$(dirname "$0")/.."; export MSYS_NO_PATHCONV=1
B=$1 A=$2 SEEDS=$3; shift 3; n=0; rm -f Saved/Logs/lab_*.log
for o in "$@"; do k=$((k+1)); for s in $SEEDS; do
	timeout 280 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game \
		-AnimalTest=$B -Left=$A -Right=$A -Seed=$s $o -nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="lab_${k}_$s.log" > /dev/null 2>&1 &
	n=$((n+1)); [ $((n % 6)) = 0 ] && wait
done; done; wait
k=0; for o in "$@"; do k=$((k+1)); echo "[$o] $(cat Saved/Logs/lab_${k}_*.log | grep -o 'won [0-9]* of [0-9]*' | awk '{a+=$2;b+=$4}END{print a" of "b}')"; done
