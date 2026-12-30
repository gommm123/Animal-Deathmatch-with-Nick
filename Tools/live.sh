#!/usr/bin/env bash
# Plays bouts live in a window, as a player sees them, and prints frames a second.
#   MAP=L_TestArena bash Tools/live.sh menus [more options, e.g. -Left=tiger -Right=gorilla -Weather=4]
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
W=$1; shift
timeout 112 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_Jungle} -game -AnimalTest=$W "$@" \
	-windowed -ResX=1920 -ResY=1080 -nosound -ShotLabel=${LABEL:-l_} -ExecCmds="DisableAllScreenMessages" -unattended -nosplash -log=live.log > /dev/null 2>&1
grep -E "PASS|FAIL|RESULT|live," Saved/Logs/live.log | grep -vE "PASS.*(sane|camera)" | cut -c40-230
