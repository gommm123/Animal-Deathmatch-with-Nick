#!/usr/bin/env bash
# Runs the editor's command-line program on this project: bash Tools/ue.sh <arguments>
# The log goes to Saved/Logs/$LOGNAME.log (default "tool").
export MSYS_NO_PATHCONV=1
"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" "$@" -unattended -nosplash -nop4 -log="${LOGNAME_UE:-tool}.log" > /dev/null 2>&1
echo "exit $?"
