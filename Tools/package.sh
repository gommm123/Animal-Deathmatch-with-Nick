#!/usr/bin/env bash
# Makes a copy of the game that runs without Unreal: Packaged/<kind>/Windows/AnimalDeathmatch.exe
#   bash Tools/package.sh Development     can also run the scripted tests
#   bash Tools/package.sh Shipping skip   the one to play or share; "skip" reuses the last cook
cd "$(dirname "$0")/.."
KIND="${1:-Shipping}"
export MSYS_NO_PATHCONV=1
COOK="-cook"; [ "$2" = skip ] && COOK="-skipcook"
cmd.exe /c "C:\\Users\\chanc\\Epic Games\\UE_5.9\\Engine\\Build\\BatchFiles\\RunUAT.bat" BuildCookRun -project="C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" \
	-noP4 -utf8output -unattended -platform=Win64 -clientconfig=$KIND $COOK -build -stage -pak -iostore -archive -archivedirectory="C:/Users/chanc/AnimalDeathmatch_UE5/Packaged/$KIND" -ubtargs="-NoHotReloadFromIDE" -nocompileeditor > "Saved/Logs/package_$KIND.log" 2>&1
echo "exit $?"
grep -E "BUILD SUCCESSFUL|BUILD FAILED|Error:|error C|LogCook.*Error" "Saved/Logs/package_$KIND.log" | sort -u | head -20
du -sh "Packaged/$KIND" 2>/dev/null
