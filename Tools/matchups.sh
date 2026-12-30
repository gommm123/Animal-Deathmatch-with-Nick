#!/usr/bin/env bash
# Every animal against every other, best CPU on both sides, four fights a pair. 55 pairs.
#   bash Tools/matchups.sh [dice]
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
S="${1:-0}"; ALL=(bear gorilla tiger crocodile kangaroo direwolf lion hippo titanis eagle); n=0
rm -f Saved/Logs/duel_[0-9]*.log
one() { # number, left, right
	timeout 170 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_TestArena} -game \
		-AnimalTest=duel -Left=$2 -Right=$3 -Seed=$S -nullrhi -nosound $TUNE -benchmark -UseFixedTimeStep -FPS=30 -unattended -nosplash -log="duel_$1.log" > /dev/null 2>&1
}
export -f one; export S TUNE MAP
for i in $(seq 0 $((${#ALL[@]} - 1))); do for j in $(seq $i $((${#ALL[@]} - 1))); do
	L=${ALL[$i]}; R=${ALL[$j]}
	[ -n "$FOCUS" ] && [[ " $FOCUS " != *" $L "* && " $FOCUS " != *" $R "* ]] && continue # FOCUS="kangaroo direwolf": only their fights.
	[ $(( (i + j + S) % 2 )) = 1 ] && { T=$L; L=$R; R=$T; } # Neither side is always on the left.
	echo "$n $L $R"; n=$((n+1))
done; done | xargs -P ${JOBS:-5} -L1 bash -c 'one $0 $1 $2' # JOBS=8 when there is memory for it: about 0.9 GB each.
cat Saved/Logs/duel_[0-9].log Saved/Logs/duel_[0-9][0-9].log 2>/dev/null | grep -E "DUEL|FAIL|Fatal|Assert" | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//' > Saved/Logs/duels.txt
grep -E "FAIL|Fatal|Assert" Saved/Logs/duels.txt | cut -c1-160
python - <<'P'
import re, collections
w, g, t, c = collections.Counter(), collections.Counter(), [], collections.Counter()
pair = collections.defaultdict(list)
for l in open("Saved/Logs/duels.txt"):
    m = re.search(r"DUEL (\w+) (\w+) winner (\w+) after (\d+) s, (.*)", l)
    if not m: continue
    a, b, win = m[1], m[2], m[3]
    t.append(int(m[4])); c[m[5].strip()] += 1
    if a != b:
        g[a] += 1; g[b] += 1; w[win] += 1; pair[tuple(sorted((a, b)))].append(win)
print("wins:", ", ".join("%s %d of %d" % (k, w[k], g[k]) for k in sorted(g)))
for k, v in sorted(pair.items()): print("  %s v %s: %s" % (k[0], k[1], " ".join(v)))
print("length: %d to %d s, average %.0f; ends: %s" % (min(t), max(t), sum(t) / len(t), dict(c)))
P
