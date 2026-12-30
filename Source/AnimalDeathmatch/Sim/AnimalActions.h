#pragma once

#include "CoreMinimal.h"

/**
 * The full vocabulary of things a player, or the CPU, can ask a body to do.
 * Every limb joint has its own pair of actions; nothing is merged.
 */
enum class EAnimalAction : uint8
{
	ShoulderLUp, ShoulderLDown, ElbowLUp, ElbowLDown,
	ShoulderRUp, ShoulderRDown, ElbowRUp, ElbowRDown,
	HipLUp, HipLDown, KneeLUp, KneeLDown,
	HipRUp, HipRDown, KneeRUp, KneeRDown,
	NeckUp, NeckDown, HeadUp, HeadDown, JawOpen,
	/** Everything above drives exactly one joint; everything below is the body. */
	TorsoUp, TorsoDown, WalkLeft, WalkRight, TailUp, TailDown,
	Leap, Grab, Turn, StepIn, StepOut,
	Count
};

constexpr int32 NumAnimalActions = static_cast<int32>(EAnimalAction::Count);
constexpr int32 NumJointActions = static_cast<int32>(EAnimalAction::TorsoUp);

struct FAnimalActionInfo
{
	const TCHAR* Name;
	const TCHAR* Label;
	/** The joint it drives, by the bone that joint carries. Null for body actions. */
	const TCHAR* Bone;
	/** -1 bends toward nose-up / limb forward, +1 toward nose-down / limb back. */
	float Direction;
	/** Default keys: one player, and the two halves of a shared keyboard. */
	const TCHAR* SoloKey;
	const TCHAR* P1Key;
	const TCHAR* P2Key;
};

/** Names, wording and keys are the Godot game's own. */
inline const FAnimalActionInfo& AnimalActionInfo(int32 Index)
{
	static const FAnimalActionInfo Table[NumAnimalActions] = {
		{ TEXT("shoulder_l_up"), TEXT("Left shoulder: raise"), TEXT("upper_arm_l"), -1.f, TEXT("Q"), TEXT("One"), TEXT("NumPadSeven") },
		{ TEXT("shoulder_l_down"), TEXT("Left shoulder: swing down"), TEXT("upper_arm_l"), 1.f, TEXT("A"), TEXT("Q"), TEXT("NumPadFour") },
		{ TEXT("elbow_l_up"), TEXT("Left elbow: curl"), TEXT("forearm_l"), -1.f, TEXT("W"), TEXT("Two"), TEXT("NumPadEight") },
		{ TEXT("elbow_l_down"), TEXT("Left elbow: extend"), TEXT("forearm_l"), 1.f, TEXT("S"), TEXT("W"), TEXT("NumPadFive") },
		{ TEXT("shoulder_r_up"), TEXT("Right shoulder: raise"), TEXT("upper_arm_r"), -1.f, TEXT("E"), TEXT("Three"), TEXT("NumPadNine") },
		{ TEXT("shoulder_r_down"), TEXT("Right shoulder: swing down"), TEXT("upper_arm_r"), 1.f, TEXT("D"), TEXT("E"), TEXT("NumPadSix") },
		{ TEXT("elbow_r_up"), TEXT("Right elbow: curl"), TEXT("forearm_r"), -1.f, TEXT("R"), TEXT("Four"), TEXT("Subtract") },
		{ TEXT("elbow_r_down"), TEXT("Right elbow: extend"), TEXT("forearm_r"), 1.f, TEXT("F"), TEXT("R"), TEXT("Add") },
		{ TEXT("hip_l_up"), TEXT("Left hip: forward"), TEXT("thigh_l"), -1.f, TEXT("U"), TEXT("A"), TEXT("NumPadOne") },
		{ TEXT("hip_l_down"), TEXT("Left hip: back"), TEXT("thigh_l"), 1.f, TEXT("J"), TEXT("Z"), TEXT("NumPadZero") },
		{ TEXT("knee_l_up"), TEXT("Left knee: bend"), TEXT("shin_l"), 1.f, TEXT("I"), TEXT("S"), TEXT("NumPadTwo") },
		{ TEXT("knee_l_down"), TEXT("Left knee: extend"), TEXT("shin_l"), -1.f, TEXT("K"), TEXT("X"), TEXT("Decimal") },
		{ TEXT("hip_r_up"), TEXT("Right hip: forward"), TEXT("thigh_r"), -1.f, TEXT("O"), TEXT("D"), TEXT("NumPadThree") },
		{ TEXT("hip_r_down"), TEXT("Right hip: back"), TEXT("thigh_r"), 1.f, TEXT("L"), TEXT("C"), TEXT("Enter") },
		{ TEXT("knee_r_up"), TEXT("Right knee: bend"), TEXT("shin_r"), 1.f, TEXT("P"), TEXT("F"), TEXT("Divide") },
		{ TEXT("knee_r_down"), TEXT("Right knee: extend"), TEXT("shin_r"), -1.f, TEXT("Semicolon"), TEXT("V"), TEXT("Multiply") },
		{ TEXT("neck_up"), TEXT("Neck: up"), TEXT("neck"), -1.f, TEXT("T"), TEXT("Five"), TEXT("Home") },
		{ TEXT("neck_down"), TEXT("Neck: down"), TEXT("neck"), 1.f, TEXT("G"), TEXT("T"), TEXT("End") },
		{ TEXT("head_up"), TEXT("Head: tilt up"), TEXT("head"), -1.f, TEXT("Y"), TEXT("Six"), TEXT("PageUp") },
		{ TEXT("head_down"), TEXT("Head: tilt down"), TEXT("head"), 1.f, TEXT("H"), TEXT("Y"), TEXT("PageDown") },
		{ TEXT("jaw_open"), TEXT("Jaw: hold to open, release to BITE"), TEXT("jaw"), 1.f, TEXT("SpaceBar"), TEXT("SpaceBar"), TEXT("Delete") },
		{ TEXT("torso_up"), TEXT("Torso: rear up"), nullptr, 0.f, TEXT("Up"), TEXT("H"), TEXT("Up") },
		{ TEXT("torso_down"), TEXT("Torso: lean down"), nullptr, 0.f, TEXT("Down"), TEXT("N"), TEXT("Down") },
		{ TEXT("walk_left"), TEXT("Shuffle left"), nullptr, 0.f, TEXT("Left"), TEXT("G"), TEXT("Left") },
		{ TEXT("walk_right"), TEXT("Shuffle right"), nullptr, 0.f, TEXT("Right"), TEXT("J"), TEXT("Right") },
		{ TEXT("tail_up"), TEXT("Tail: swing up"), nullptr, 0.f, TEXT("Z"), TEXT("Seven"), TEXT("BackSpace") },
		{ TEXT("tail_down"), TEXT("Tail: swing down"), nullptr, 0.f, TEXT("X"), TEXT("U"), TEXT("Backslash") },
		{ TEXT("leap"), TEXT("Leap: hold to crouch, release"), nullptr, 0.f, TEXT("V"), TEXT("B"), TEXT("Insert") },
		{ TEXT("grab"), TEXT("Front paws: hold on"), nullptr, 0.f, TEXT("C"), TEXT("M"), TEXT("Slash") },
		{ TEXT("turn"), TEXT("Turn around"), nullptr, 0.f, TEXT("B"), TEXT("K"), TEXT("Apostrophe") },
		{ TEXT("step_in"), TEXT("Sidestep: into the screen"), nullptr, 0.f, TEXT("N"), TEXT("Eight"), TEXT("LeftBracket") },
		{ TEXT("step_out"), TEXT("Sidestep: toward you"), nullptr, 0.f, TEXT("M"), TEXT("I"), TEXT("RightBracket") },
	};
	return Table[Index];
}

inline int32 FindAnimalAction(const FString& Name)
{
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		if (Name == AnimalActionInfo(i).Name)
		{
			return i;
		}
	}
	return INDEX_NONE;
}
