#!/usr/bin/env bash
# Compiles the editor build of the game. Usage: bash Tools/build.sh
UE="/c/Users/chanc/Epic Games/UE_5.9"
"$UE/Engine/Binaries/ThirdParty/DotNet/10.0/win-x64/dotnet.exe" "$UE/Engine/Binaries/DotNET/UnrealBuildTool/UnrealBuildTool.dll" AnimalDeathmatchEditor Win64 Development -Project="C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" -WaitMutex -NoHotReloadFromIDE "$@" 2>&1 | grep -vE "^\s*$|Determining|Parsing headers"
