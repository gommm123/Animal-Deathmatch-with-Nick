#!/usr/bin/env bash
# Plays the scripted physics bouts and prints PASS / FAIL.
#   bash Tools/test.sh              everything, eight groups side by side
#   bash Tools/test.sh stand+walk   only bouts whose names start with these
# No window, and faster than real time: the physics step is the same 1/120 s.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
UE="/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
run() {
	"$UE" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game -AnimalTest="$1" \
		-nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=${FPS:-60} -unattended -nosplash -log="test_$2.log" > /dev/null 2>&1
	local code=$?
	grep -E "LogAnimal: .*(PASS|FAIL|INFO|TEST|Error|cannot)|Fatal error|Assertion failed|Ensure condition failed" "Saved/Logs/test_$2.log" | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//' > "Saved/Logs/test_$2.txt"
	echo "exit $code" >> "Saved/Logs/test_$2.txt"
}
if [ -n "$2" ]; then # Several groups at once: bash Tools/test.sh cpu_apex_cub cpu_brute
	for g in "$@"; do run "$g" "g_$g" & done; wait
	for g in "$@"; do cat "Saved/Logs/test_g_$g.txt"; done
elif [ -n "$1" ]; then
	run "$1" one; cat Saved/Logs/test_one.txt
else
	run "stand+walk+sidestep+rear+hand+leap+shove+nudge" move & run "joint+hurt" joints & run "neck+swing+paw+foot+jaw+fight+long+keys" fight &
	run "cpu_apex_cub" cpu1 & run "cpu_brute_b+cpu_brute_n" cpu2 & run "cpu_brute_c" cpu4 & run "cpu_apex_brute" cpu3 & run "look+xray+match" looks &
	wait
	cat Saved/Logs/test_{move,joints,fight,cpu1,cpu2,cpu3,cpu4,looks}.txt
	echo "== $(cat Saved/Logs/test_{move,joints,fight,cpu1,cpu2,cpu3,cpu4,looks}.txt | grep -c '^PASS') passed, $(cat Saved/Logs/test_{move,joints,fight,cpu1,cpu2,cpu3,cpu4,looks}.txt | grep -c '^FAIL') failed"
fi
