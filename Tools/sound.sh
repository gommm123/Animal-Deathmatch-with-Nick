#!/usr/bin/env bash
# Records what the game sounds like, without a sound from the speakers, and measures it.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
rm -f Saved/Sound/sound_*.wav
"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/L_Jungle -game -AnimalTest=sound $TUNE \
	-nullrhi -DeterministicAudio -UseFixedTimeStep -FPS=30 -unattended -nosplash -log=sound.log > /dev/null 2>&1
echo "exit $?"
python Tools/measure_sound.py
