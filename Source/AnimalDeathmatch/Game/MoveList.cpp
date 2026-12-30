#include "Game/MoveList.h"
#include "Data/AnimalSpecies.h"
#include "Sim/AnimalActions.h"

namespace
{
	struct FLine { const TCHAR* Keys; const TCHAR* What; };

	const FLine Bite = { TEXT("HOLD {jaw_open}, LET GO"), TEXT("Bite and clamp on. Aim with the neck and head keys.") };
	const FLine Swing = { TEXT("{shoulder_l_up} {shoulder_l_down}   {shoulder_r_up} {shoulder_r_down}"), TEXT("Raise an arm, then swing it down. Your weight goes in behind it.") };
	const FLine Overhand = { TEXT("{torso_up}, THEN SWING"), TEXT("Rear up first: a blow from above breaks bones.") };
	const FLine Leap = { TEXT("HOLD {leap}, LET GO"), TEXT("Leap at them. Holding the key away from them springs you clear.") };
	const FLine Steps = { TEXT("{step_in} {step_out}"), TEXT("Step round them, out of the line of the blow.") };
	const FLine Trouble = { TEXT("ANY KEYS, FAST"), TEXT("Held or knocked down: struggle to get free, or up.") };

	/** The four or five things that make it this animal come first. */
	TArray<FLine> LinesOf(const FName Id)
	{
		if (Id == TEXT("gorilla")) { return { Swing, Overhand, { TEXT("HOLD {grab}"), TEXT("Hold on with both hands. Then bite, or press them down.") }, Bite, Leap, Steps, Trouble }; }
		if (Id == TEXT("tiger")) { return { { TEXT("HOLD {leap}, LET GO"), TEXT("Pounce: the longer you hold, the further. {torso_down} keeps it low.") }, { TEXT("HOLD {grab}"), TEXT("Hang on with the claws, then bite.") }, Swing, Bite, { TEXT("{tail_up} {tail_down}"), TEXT("Swing the tail.") }, Steps, Trouble }; }
		if (Id == TEXT("crocodile")) { return { Bite, { TEXT("CLAMPED: HOLD {torso_down}"), TEXT("Death roll. It tears what you hold, until your breath runs out.") }, { TEXT("CLAMPED: WALK BACK"), TEXT("Haul them off their feet.") }, { TEXT("{tail_up} {tail_down}"), TEXT("Sweep their legs away with the tail.") }, Leap, Steps, Trouble }; }
		if (Id == TEXT("kangaroo")) { return { { TEXT("{shoulder_l_up}   {shoulder_r_up}"), TEXT("Punch. The left is quick, the right is heavy.") }, { TEXT("WITH {elbow_l_up} OR {elbow_r_up}"), TEXT("Turns the punch into a hook.") }, { TEXT("HOLD {grab}, LET GO"), TEXT("Rock back on the tail and kick with both feet. A miss leaves you open.") }, { TEXT("{step_in} {step_out}"), TEXT("Slip a blow to either side.") }, { TEXT("{torso_up} {torso_down}"), TEXT("Sway back, or duck.") }, Leap, Trouble }; }
		if (Id == TEXT("direwolf")) { return { { TEXT("{hip_l_up} {hip_r_up}, {shoulder_l_up} {shoulder_r_up}"), TEXT("Feet reach forward: hind pair, then front pair.") }, { TEXT("{hip_l_down} {hip_r_down}, {shoulder_l_down} {shoulder_r_down}"), TEXT("The same feet push. Reach, then push: that is how it runs.") }, { TEXT("{step_in} {step_out}"), TEXT("Steer while running.") }, { TEXT("BOTH KEYS OF EVERY FOOT"), TEXT("Dig in and brake. One side only: swing round.") }, { TEXT("HOLD {jaw_open}, LET GO"), TEXT("Bite. The same place again tears deeper: it kills by bleeding.") }, Leap, Trouble }; }
		if (Id == TEXT("lion")) { return { { TEXT("HOLD {grab}"), TEXT("Reach out and hook in the claws. Out of reach it closes on air.") }, { TEXT("HOOKED: WALK BACK"), TEXT("Haul them off balance.") }, { TEXT("HOOKED: {torso_up} + FORWARD"), TEXT("Climb on and throw them down.") }, Bite, Swing, Leap, Trouble }; }
		if (Id == TEXT("hippo")) { return { { TEXT("HOLD {jaw_open}, LET GO"), TEXT("Open the mouth, and shut it on somebody.") }, { TEXT("IN YOUR MOUTH: HOLD {grab}"), TEXT("Shake them.") }, { TEXT("{grab}, WITH {step_in} OR {step_out}"), TEXT("Swing the head from that side.") }, { TEXT("HOLD {leap}, LET GO"), TEXT("Charge. It cannot turn, and a miss leaves you sliding.") }, { TEXT("{torso_up} DURING A CHARGE"), TEXT("Throw your whole body on top of them.") }, { TEXT("{torso_up}, THEN {torso_down}"), TEXT("Stamp with both forefeet.") }, Trouble }; }
		if (Id == TEXT("titanis")) { return { { TEXT("HOLD {grab}, LET GO"), TEXT("Draw the beak back and strike.") }, { TEXT("WITH {torso_up}  {torso_down}  {step_in} {step_out}"), TEXT("Thrust, chop straight down, or sweep from that side.") }, { TEXT("HOOKED: HOLD {grab}, WALK BACK"), TEXT("Drag them off their feet.") }, { TEXT("HOLD {tail_up}, LET GO"), TEXT("Kick.") }, { TEXT("{tail_down}"), TEXT("Stamp on whoever is down.") }, { TEXT("HOLD {leap}, LET GO"), TEXT("Rush. A miss leaves you open.") }, Trouble }; }
		if (Id == TEXT("eagle")) { return { { TEXT("{leap}, THEN {leap} EACH BEAT"), TEXT("Spring up and beat the wings: press when they are at the top.") }, { TEXT("{torso_down}   {torso_up}"), TEXT("In the air: dive, and pull out.") }, { TEXT("HOLD {grab}"), TEXT("Talons out, and shut on what they touch.") }, { TEXT("HOLDING: {leap} OR {torso_down}"), TEXT("Lift light ones, or tear. Let go to drop them.") }, { TEXT("{tail_up}"), TEXT("Beat them with the wings.") }, { TEXT("{tail_down}"), TEXT("On the ground: rake with both feet.") }, Trouble }; }
		return { Swing, Overhand, { TEXT("HOLD {grab}"), TEXT("Bear hug: rear up, close both arms, and crush. Closing on air leaves you open.") }, Bite, Leap, Steps, Trouble };
	}
}

TArray<FMove> MovesOf(const UAnimalSpecies& Species, const UAnimalSettings& Settings, EKeyProfile Profile)
{
	TArray<FMove> Out;
	for (const FLine& L : LinesOf(Species.Id))
	{
		FMove& M = Out.Add_GetRef({ L.Keys, L.What });
		for (int32 i = 0; i < NumAnimalActions; ++i)
		{
			const FString Name = FString::Printf(TEXT("{%s}"), AnimalActionInfo(i).Name);
			if (M.Keys.Contains(Name) || M.What.Contains(Name))
			{
				const FString Key = UAnimalSettings::Label(Settings.KeyFor(Profile, i));
				M.Keys.ReplaceInline(*Name, *Key);
				M.What.ReplaceInline(*Name, *Key);
			}
		}
	}
	return Out;
}
