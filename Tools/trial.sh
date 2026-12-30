#!/usr/bin/env bash
# One animal's own trials against several opponents side by side:  bash Tools/trial.sh box kangaroo "bear gorilla"
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
for f in ${3:-bear}; do timeout 150 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game \
	-AnimalTest=$1 -Left=$2 -Right=$f -nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="trial_$2_$f.log" > /dev/null 2>&1 & done; wait
for f in ${3:-bear}; do echo "== $2 v $f"; grep -E "LogAnimal: .*(PASS|FAIL|INFO|RESULT)|Fatal|Assertion" Saved/Logs/trial_$2_$f.log | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//' | grep -vE "INFO.*camera|(PASS|FAIL).*(sane|camera)" | cut -c1-${WIDE:-260}; done
