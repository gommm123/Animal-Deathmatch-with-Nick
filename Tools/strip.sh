#!/usr/bin/env bash
# A CPU fight as a sheet of stills, one every so many frames (30 a second):
#   bash Tools/strip.sh out.png 12 10 60 24 -Left=direwolf -Right=bear       seconds, step, first frame, how many
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
O=$1; S=$2; EVERY=$3; FROM=$4; N=$5; shift 5
W=Saved/Screenshots/WindowsEditor; rm -f $W/MovieFrame*
timeout 112 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game \
	-AnimalTest=${TEST:-film} -FilmLength=$S "$@" -DUMPMOVIE -windowed -ResX=800 -ResY=450 -nosound -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="strip.log" > /dev/null 2>&1
L=(); for k in $(seq 0 $((N-1))); do f=$(ls $W/MovieFrame* 2>/dev/null | sed -n "$((FROM + k * EVERY))p"); [ -n "$f" ] && L+=("$f"); done
python Tools/sheet.py "$O" 6 400 0.0,0.05,1.0,0.86 "${L[@]}"; ls $W/MovieFrame* | wc -l; rm -f $W/MovieFrame*
