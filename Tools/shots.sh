#!/usr/bin/env bash
# Plays bouts in a real window and saves pictures to Saved/Shots.
#   bash Tools/shots.sh stand+walk [label] [console commands]
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" \
	/Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game -AnimalTest="$1" -windowed -ResX=1920 -ResY=1080 -nosound -benchmark -UseFixedTimeStep -FPS=60 -ShotLabel="${2:-s_}" $TUNE -ExecCmds="DisableAllScreenMessages${3:+,$3}" -unattended -nosplash -log="shots$2.log" > /dev/null 2>&1
echo "exit $?"; grep -E "INFO.*camera" "Saved/Logs/shots$2.log" | cut -c60-
