#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

/**
 * What an animal does with sheer weight, where Charge and HeadSwing are set. The Leap key
 * loads a charge and lets it go; Torso up during one throws the body up and down on top of
 * them. The Grab key swings the head, or shakes whatever is in the mouth. Forces, joint
 * targets and mass behind a contact only: nothing here decides that anything was hit, and
 * a charge that meets nobody has to be stopped again.
 */
class ANIMALDEATHMATCH_API FBulkController
{
public:
	enum class ECharge : uint8 { None, Loading, Running, Slamming, Spent };

	ECharge Charge = ECharge::None;
	/** 0..1: how far the charge has been loaded. */
	float Load = 0.f;
	/** This charge has already gone into somebody. */
	bool bLanded = false;
	/** When the last one was let go, and when the last one met nobody. */
	float LastCharge = -100.f;
	float MissedAt = -100.f;
	/** Breath for shaking, 0..1. */
	float ShakeFuel = 1.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	void PoseJoints();
	bool CanCharge() const;
	bool CanSwing() const;
	bool IsCharging() const { return Charge == ECharge::Running || Charge == ECharge::Slamming; }
	bool IsLoading() const { return Charge == ECharge::Loading; }
	bool IsSpent() const { return Charge == ECharge::Spent; }
	bool IsShaking() const { return bShaking; }
	bool IsSweeping() const { return Swing == ESwing::Going; }
	bool IsStomping() const { return Stomping > 0.f && Raised <= 0.f; }
	bool IsRaised() const { return Raised > 0.f; }
	bool IsSlamming() const { return Charge == ECharge::Slamming; }
	bool IsWinding() const { return Swing == ESwing::Wound; }
	/** Extra torso pitch it wants, radians. */
	float Pitch() const;
	/** How much of its ordinary turning it has left right now. */
	float TurnShare() const;
	/** How many times faster than a walk the legs go round; 0 leaves them alone. */
	float LegPace() const;
	/** Something of this body has struck the opponent this hard. */
	void Struck(const FAnimalBody& With, float Force);
	/** 1 for the first real blow of a charge or swing, less for whatever arrives with it. */
	float ShareLeft(const FAnimalBody& With, float Force) const;

private:
	enum class ESwing : uint8 { None, Wound, Going, Back };

	FAnimalSim* Animal = nullptr;
	float Time = 0.f;
	float Power = 0.f;
	FVector Way = FVector::ForwardVector;
	ESwing Swing = ESwing::None;
	float SwingTime = 0.f;
	/** Which side the head was drawn back to: 1 its right. */
	float SwingSide = 1.f;
	float SwingRest = 0.f;
	bool bSwingHit = false;
	/** The hardest thing this charge or swing has landed so far. */
	float Hardest = 0.f;
	/** The same for coming down on the forefeet. */
	float Trodden = 0.f;
	bool bShaking = false;
	bool bWinded = false;
	float ShakeClock = 0.f;
	float ShakeWay = 1.f;
	/** Rearing on purpose: the front feet are off the ground, and coming down they carry it all. */
	float Raised = 0.f;
	float Stomping = 0.f;

	void StepCharge(float Dt);
	void StepSwing(float Dt);
	void StepShake(float Dt);
	void Finish(bool bMissed);
	float HeadAcross() const;
	bool Near() const;
};
