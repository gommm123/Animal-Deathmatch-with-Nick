#!/usr/bin/env bash
# Runs the same bouts several times at once, to tell a real change from luck:
#   bash Tools/repeat.sh hurt_walk 3
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
for i in $(seq 1 "${2:-3}"); do
	"/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" \
		/Game/AnimalDeathmatch/Environments/L_TestArena -game -AnimalTest="$1" -nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="repeat_$i.log" > /dev/null 2>&1 &
done
wait
for i in $(seq 1 "${2:-3}"); do echo "-- run $i"; grep -E "LogAnimal: .*(PASS|FAIL|INFO)" "Saved/Logs/repeat_$i.log" | grep -v "sane\|camera" | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//'; done
