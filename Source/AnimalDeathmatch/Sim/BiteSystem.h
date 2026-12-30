#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

/**
 * Teeth. Nothing happens until the jaw has really been opened, really has an
 * opponent's body part between its teeth, and really swings shut. After that the
 * bite is a breakable hold that can drag and, for animals built for it, crush.
 */
class ANIMALDEATHMATCH_API FBiteSystem
{
public:
	FAnimalBody* Gripped = nullptr;
	float HoldTime = 0.f;
	/** 1 = locked on, 0 = shaken off. */
	float Grip = 1.f;
	/** The death roll, for animals built for it. */
	bool bRolling = false;
	/** Breath left for rolling, 0..1. */
	float RollFuel = 1.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	void Release(bool bTorn = false);
	float JawOpenRatio() const;
	/** Between the teeth: on the palate for most, halfway down the gape for jaws that open like a gate. */
	FVector MouthPoint(float Back = 0.f) const;
	/** The opposing part currently between the teeth, nearest first. */
	FAnimalBody* TargetInMouth(float Slack = 0.f) const;
	/** Where in the mouth the hold is, and how far what it holds has come away from there. */
	float HoldGap() const;
	/** A blow to the head that holds on works the teeth loose. */
	void Jolt(const FAnimalBody& Struck, float Force);
	/** Open wide enough that letting go would bite. */
	bool IsArmed() const { return bArmed; }

private:
	FAnimalSim* Animal = nullptr;
	/** True once the jaw has opened wide enough to be worth closing. */
	bool bArmed = false;
	float Cooldown = 0.f;
	float PeakCloseSpeed = 0.f;
	float Crush = 0.f;
	FVector GripLocal = FVector::ZeroVector;
	/** How far behind the front of the mouth the hold is. */
	float GripBack = 0.f;

	/** Turned about the spine in this roll, radians; and at the last wrench. */
	float Rolled = 0.f;
	float LastWrench = 0.f;
	float RollTime = 0.f;
	bool bWinded = false;

	void HoldOn(float Dt, bool bOpening);
	void Roll(float Dt, const FVector& At);
	void EndRoll();
	/** 1 for somebody small beside the one who bites, 0 for anybody of a size to hold against it. */
	float Lightness(const FAnimalSim& Foe) const;
	/** Somebody light goes round with the one who has them, all of them, not only the leg that is held. */
	void Whirl(FAnimalSim& Foe, const FVector& Axis, float Spin, float Strength);
	float Haul() const;
	/** Solid jaws: whoever the lower teeth are really up against while the upper ones are over it. */
	FAnimalBody* Pinched() const;
};
