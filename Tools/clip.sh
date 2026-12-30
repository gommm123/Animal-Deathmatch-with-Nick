#!/usr/bin/env bash
# Measures clipping of the visible skin: poses, falls and a CPU fight.
#   bash Tools/clip.sh "gorilla tiger" [clip_pose+clip_fall]     each fights the next one in the list below
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
declare -A FOE=([bear]=gorilla [gorilla]=tiger [tiger]=crocodile [crocodile]=bear [kangaroo]=gorilla [direwolf]=bear [lion]=hippo [hippo]=lion [titanis]=gorilla [eagle]=direwolf)
n=0; for a in ${1:-bear gorilla tiger crocodile}; do
	timeout 200 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/L_TestArena -game -AnimalTest=${2:-clip} -Left=$a -Right=${FOE[$a]} \
		-nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="clip_$a.log" > /dev/null 2>&1 &
	n=$((n+1)); [ $((n % 3)) = 0 ] && wait
done; wait
for a in ${1:-bear gorilla tiger crocodile}; do echo "== $a"; grep -E "INFO|FAIL|Fatal|Assert" Saved/Logs/clip_$a.log | grep -v "camera" | sed -E 's/^.*(INFO|FAIL)/\1/' | cut -c1-900; done
