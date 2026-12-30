#!/usr/bin/env bash
# Records a CPU match, picture and sound, to Saved/Film/<name>.mp4.
#   bash Tools/film.sh gorilla_tiger 40 -Left=gorilla -Right=tiger -Weather=4
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
N=$1; S=$2; shift 2
W=Saved/Screenshots; mkdir -p Saved/Film; rm -f $W/WindowsEditor/MovieFrame*
timeout 400 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/L_Jungle -game \
	-AnimalTest=film -FilmLength=$S "$@" -DUMPMOVIE -windowed -ResX=1280 -ResY=720 -DeterministicAudio -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="film_$N.log" > /dev/null 2>&1
grep -E "FAIL|RESULT|Fatal" "Saved/Logs/film_$N.log" | cut -c40-200
python Tools/make_film.py "$W" "Saved/Sound/film.wav" "Saved/Film/$N"
powershell -NoProfile -ExecutionPolicy Bypass -File Tools/to_mp4.ps1 "C:/Users/chanc/AnimalDeathmatch_UE5/Saved/Film/$N.avi"
ls -la Saved/Film/$N.*
