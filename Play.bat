@echo off
rem Starts the packaged game if there is one, otherwise the project through the editor program.
if exist "%~dp0Packaged\Shipping\Windows\AnimalDeathmatch.exe" (
	start "" "%~dp0Packaged\Shipping\Windows\AnimalDeathmatch.exe" -windowed -ResX=1600 -ResY=900
) else (
	start "" "%USERPROFILE%\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe" "%~dp0AnimalDeathmatch_UE5.uproject" -game -windowed -ResX=1600 -ResY=900 -nosplash
)
