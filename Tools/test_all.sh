#!/usr/bin/env bash
# Everything, in the jungle, four games at a time: about four minutes. Prints totals and every failure.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
D=Saved/Logs/all; rm -rf $D; mkdir -p $D
job() { # name, bouts, options
	local n=$1 b=$2; shift 2
	timeout 560 "/c/Users/chanc/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "C:/Users/chanc/AnimalDeathmatch_UE5/AnimalDeathmatch_UE5.uproject" /Game/AnimalDeathmatch/Environments/${MAP:-L_Jungle} -game -AnimalTest=$b "$@" \
		-nullrhi -nosound -benchmark -UseFixedTimeStep -FPS=60 -unattended -nosplash -log="all_$n.log" > /dev/null 2>&1
	{ grep -E "LogAnimal: .*(PASS|FAIL|RESULT)|Fatal error|Assertion failed" "Saved/Logs/all_$n.log" | sed -E 's/^\[[^]]*\]\[[^]]*\]LogAnimal: (Display: )?//'; } > $D/$n.txt
	grep -q "TEST RESULT" $D/$n.txt || echo "FAIL [$n] did not finish" >> $D/$n.txt
}
export -f job; export D
{
	for a in titanis eagle hippo lion gorilla tiger crocodile bear kangaroo direwolf; do echo "body_$a stand+walk+sidestep+rear+hand+leap+shove+nudge+joint+hurt+neck+swing+jaw+long -Left=$a -Right=$a"; done
	for a in titanis eagle hippo lion gorilla tiger crocodile bear kangaroo direwolf; do echo "paws_$a paw+foot -Left=$a -Right=$a"; done
	for f in bear gorilla tiger; do echo "box_$f box_ -Left=kangaroo -Right=$f"; done; echo "run run_+foot_hind+foot_front+foot_dodge+foot_pivot+hunt -Left=direwolf -Right=bear"
	for f in bear gorilla kangaroo; do echo "hook_$f hook_ -Left=lion -Right=$f"; echo "bulk_$f bulk_ -Left=hippo -Right=$f"; done
	for f in bear gorilla tiger; do echo "beak_$f beak_ -Left=titanis -Right=$f"; done; echo "fly fly_rhythm+fly_held+fly_nothing+fly_turn+fly_dive+fly_land+fly_one+fly_no_+fly_tired+fly_knock -Left=eagle -Right=bear"
	for f in kangaroo direwolf gorilla; do echo "fly_$f fly_carry+fly_weak+fly_drop+fly_shake+fly_slam+fly_buffet+fly_rake -Left=eagle -Right=$f"; done
	echo "fight_bear fight+keys -Left=bear -Right=bear"; echo "look look+xray"; echo "match menus+match"; echo "match2 match -Left=crocodile -Right=gorilla"
	echo "grab_gorilla special_grab -Left=gorilla -Right=bear"; echo "hug_gorilla special_hug -Left=bear -Right=gorilla"; echo "hug_tiger special_hug -Left=bear -Right=tiger"; echo "grab_tiger special_grab+special_tail -Left=tiger -Right=bear"; echo "roll special_tail+special_roll -Left=crocodile -Right=bear"; echo "fly_rolled fly_rolled -Left=eagle -Right=crocodile"
} | xargs -P 4 -I{} bash -c 'job {}'
for f in $D/*.txt; do printf "%-16s %4d passed %3d failed\n" $(basename $f .txt) $(grep -c ^PASS $f) $(grep -cE "^FAIL|Fatal|Assertion" $f); done
grep -hE "^FAIL|Fatal|Assertion" $D/*.txt | grep -Ff Tools/known_failures.txt | sed 's/^/known  /' | cut -c1-200
grep -hE "^FAIL|Fatal|Assertion" $D/*.txt | grep -vFf Tools/known_failures.txt | sed 's/^/NEW    /' | cut -c1-300
for f in $D/*.txt; do grep -qE "^PASS" $f || echo "NEW    $(basename $f .txt) tested nothing at all"; done
grep -lE "Ensure condition failed|LogAnimal: Error" $(ls Saved/Logs/all_*.log | grep -v backup) 2>/dev/null | sed 's/^/NEW    an ensure or an error in /'
echo "== $(cat $D/*.txt | grep -c ^PASS) passed, $(cat $D/*.txt | grep -cE '^FAIL|Fatal|Assertion') failed"
