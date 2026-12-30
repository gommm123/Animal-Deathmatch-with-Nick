#!/usr/bin/env bash
# The body tests for other animals than the bear, side by side:
#   bash Tools/test_animal.sh "stand+walk" gorilla tiger crocodile
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
WHAT="$1"; shift
for a in "$@"; do
	timeout 110 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game \
		-AnimalTest="$WHAT" -Left=$a -Right=${FOE:-$a} -nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="an_$a.log" > /dev/null 2>&1 &
done; wait
for a in "$@"; do echo "== $a"; grep -E "LogAnimal: .*(PASS|FAIL|INFO|TEST RESULT|Error|cannot)|Fatal error|Assertion failed" "Saved/Logs/an_$a.log" | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//' | grep -vE "INFO.*camera|PASS.*(sane|camera|stays attached)" | cut -c1-${WIDE:-190}; done
