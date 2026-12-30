#!/usr/bin/env bash
# The same bouts under different options, three games at a time:  bash Tools/ab.sh "paw+long" gorilla "" "-LimbSoft=5" ...
cd "$(dirname "$0")/.."; export MSYS_NO_PATHCONV=1
W="$1" A="$2"; shift 2; rm -f Saved/Logs/ab_*.log; n=0
for o in "$@"; do n=$((n+1)); printf '%s\t%s\n' $n "$o"; done | xargs -P 3 -d '\n' -I{} bash -c 'n=$(cut -f1 <<<"$1"); o=$(cut -f2 <<<"$1"); timeout 110 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_Jungle} -game -AnimalTest='"$W"' -Left='"$A"' -Right=${FOE:-'"$A"'} $o -nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="ab_$n.log" >/dev/null 2>&1' _ {}
n=0; for o in "$@"; do n=$((n+1)); echo "== [$o]"; grep -E "LogAnimal: .*(PASS|FAIL|RESULT)|Fatal|Assertion" Saved/Logs/ab_$n.log | sed -E 's/.*Display: //' | grep -E "${SHOW:-FAIL|attached|apart|RESULT|Fatal}" | cut -c1-200; done
