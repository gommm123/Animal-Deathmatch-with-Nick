#!/usr/bin/env bash
# Plays bouts in the jungle in a real window and saves pictures to Saved/Shots.
#   bash Tools/jungle_shots.sh 4 stand+fight_claw [label] [more arguments] [console commands]
# The first argument is the weather: 0 changing, 1 clear, 2 mist, 3 rain, 4 storm.
# LIVE=1 runs in real time instead, and logs the frame rate.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
L=${3:-w$1_}
"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "$(pwd -W)/AnimalDeathmatch_UE5.uproject" \
	/Game/AnimalDeathmatch/Environments/L_Jungle -game -Weather=$1 -AnimalTest="$2" -windowed -ResX=1920 -ResY=1080 -nosound $([ -n "$LIVE" ] || echo "-benchmark -UseFixedTimeStep -FPS=60") -ShotLabel="$L" $4 -ExecCmds="DisableAllScreenMessages${5:+,$5}" -unattended -nosplash -log="jungle$L.log" > /dev/null 2>&1
echo "exit $?"; grep -E "INFO.*(camera|live)|PASS|FAIL|Failed to compile|error X|Fatal|Weather:" "Saved/Logs/jungle$L.log" | cut -c60-300 | sort -u | head -${LINES_MAX:-12}
