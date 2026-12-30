#!/usr/bin/env bash
# Measures speed, frame by frame, with the graphics a player has. Results in Saved/Bench.
#   bash Tools/bench.sh <label> [bouts] [more options, e.g. -Left=lion -Right=hippo -Weather=4 -BenchQuality=3]
# EXE=<packaged program> measures that one instead; W=2560 H=1440 for another size.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
L=$1; B=${2:-bench_}; shift 2
O="-AnimalTest=$B -ResultName=$L -windowed -ForceRes -ResX=${W:-1920} -ResY=${H:-1080} -nosound -unattended -nosplash"
if [ -n "$EXE" ]; then
	timeout ${LIMIT:-170} "$EXE" $O "$@" > /dev/null 2>&1; R="$LOCALAPPDATA/AnimalDeathmatch_UE5/Saved"; [[ "$EXE" == *Development* ]] && R=Packaged/Development/Windows/AnimalDeathmatch_UE5/Saved
else
	timeout ${LIMIT:-170} "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_Jungle} -game $O "$@" -ExecCmds="DisableAllScreenMessages" -log="bench_$L.log" > /dev/null 2>&1; R=Saved
fi
grep -oE "(BENCH|TRY) .*" "$R/$L.txt" | tee Saved/Bench/$L.sum
