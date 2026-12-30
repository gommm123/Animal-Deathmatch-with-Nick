#!/usr/bin/env bash
# Tries out ways for the hardest CPU to think, each over 16 fights:
#   bash Tools/compare_cpu.sh 1 "" "Rest:0.3" "Guard:0.5+Sidestep:0.3"     (first argument: which dice)
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
SEED=$1; shift; i=0
for t in "$@"; do i=$((i+1))
	"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/L_TestArena -game \
		-AnimalTest=cpu_apex -Seed=$SEED ${t:+-AITrait=$t} -nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="cmp_$i.log" > /dev/null 2>&1 &
done
wait; i=0
for t in "$@"; do i=$((i+1)); echo "[${t:-as it is}] $(grep -oE "cpu_apex_(cub|brute): the better one won [0-9]+ of [0-9]+" "Saved/Logs/cmp_$i.log" | sed 's/: the better one won//; s/cpu_apex_//' | tr '\n' ' ')"; done
