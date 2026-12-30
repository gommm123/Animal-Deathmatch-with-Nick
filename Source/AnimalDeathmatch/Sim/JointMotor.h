#pragma once

#include "CoreMinimal.h"
#include "Data/AnimalSpecies.h"

struct FAnimalBody;
struct FAnimalTuning;

namespace Chaos
{
	class FJointConstraintPhysicsProxy;
}

/**
 * Muscle for one joint. The engine's own constraint does the work: each step its
 * motor is given a speed to reach and a torque it may not exceed. The bend axis
 * follows the player; spines, necks, tails and shoulders also swing sideways.
 * Angles are radians from the resting stance, + being nose-down / swung-back.
 */
class ANIMALDEATHMATCH_API FJointMotor
{
public:
	static constexpr float Gain = 15.f;

	FAnimalBody* Child = nullptr;
	FAnimalBody* Parent = nullptr;
	/** The segment this one carries, for shoulders and hips. */
	FAnimalBody* Beyond = nullptr;
	Chaos::FJointConstraintPhysicsProxy* Proxy = nullptr;

	float Lo = 0.f;
	float Hi = 0.f;
	/** -1 for a hock, which folds the other way: all angles here are then the other way round too, so that + is always folded. */
	float Sense = 1.f;
	/** Where the muscle is trying to go, and how hard (0..1). */
	float Target = 0.f;
	float Effort = 0.f;
	/** Sideways aim for flexible joints, + to the animal's right. */
	float SideTarget = 0.f;
	/** The same for tilting it over, for necks: + to the right. */
	float RollTarget = 0.f;
	/** Everything it has and more, for the length of a kick. 1 is ordinary. */
	float Surge = 1.f;
	/** How late it eases off on the way to its target: 1 is a posture, 5 is a blow. */
	float Snap = 1.f;
	/** True while a player or AI is directly driving this joint. */
	bool bDriven = false;
	/** The foot at the end of this limb has something to push against. */
	bool bPlanted = false;
	/** Share of full speed used when lifting an arm. */
	float RaisePace = 1.f;
	/** Share of full strength actually available last step. */
	float Power = 1.f;

	/** What is wrong with this joint, from the regions on either side of it. */
	float Hold = 1.f;    // share of its strength
	float Pace = 1.f;    // share of its speed
	float Reach = 1.f;   // share of its range it can be driven through
	float Laxity = 0.f;  // how loosely it hangs
	float Shake = 0.f;   // trembling under effort
	float Lag = 0.f;     // how late it answers
	/** Seconds of helplessness left from a fresh blow. */
	float Numb = 0.f;

	/** Current angles: bend, sideways, twist of the spine. */
	float Angle = 0.f;
	float Side = 0.f;
	float Roll = 0.f;

	void Setup(FAnimalBody* InChild, FAnimalBody* InParent);
	bool IsFlexible() const { return YawRange > 0.f || RollRange > 0.f; }
	/** Refreshes the angles from the bodies. */
	void Measure();
	/** Bend speed, rad/s, + nose-down. */
	float Velocity() const;
	/** Each joint fails by its own anatomy. */
	void Diagnose();
	void Step(float Dt, const FAnimalTuning& Tuning, float Muscle, float Clock);
	/** How far the two halves of the joint have been pulled apart, cm. */
	float Separation() const;

	/** The joint's frames in the two parts' own spaces, for a given middle of the
	    range. The engine only has limits that are the same both ways, so the parent
	    side is turned until the middle of the animal's range is its zero. */
	static FQuat ChildFrame();
	static FQuat ParentFrame(const FQuat& RestInParent, float Middle);

private:
	float YawRange = 0.f;
	float RollRange = 0.f;
	float Aim = 0.f;
	float Seed = 0.f;
	/** Range as the engine sees it, whichever way this joint counts. */
	float RawLo = 0.f;
	float RawHi = 0.f;
	/** Limits as last given to the engine, loosened by injury. */
	float LowNow = 0.f;
	float HighNow = 0.f;
	float LaxSet = -1.f;
	FQuat RestInParent = FQuat::Identity;
	FVector AttachInParent = FVector::ZeroVector;
};
