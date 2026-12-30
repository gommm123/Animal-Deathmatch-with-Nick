#pragma once

#include "CoreMinimal.h"
#include "Data/AnimalSpecies.h"

class FAnimalSim;
struct FAnimalBody;

enum class EDefeatCause : uint8 { None, BledOut, Knockout, FatalInjury, Crippled };

/**
 * Whole-body condition: blood, brain and breath. Damage to parts lives in each
 * body's FInjuryState; this reads all of it and decides what still works. None of
 * it is ever shown as a number or a bar.
 */
class ANIMALDEATHMATCH_API FAnimalHealth
{
public:
	float Blood = 100.f;
	float Consciousness = 100.f;
	/** 0..1.5: how scrambled the brain is right now. */
	float Concussion = 0.f;
	/** Never heals. Drives how long each knockout lasts. */
	float HeadTrauma = 0.f;
	int32 Knockouts = 0;
	bool bDead = false;
	/** The round is over and this one has won it: nothing finishes it off any more. */
	bool bSafe = false;
	EDefeatCause Cause = EDefeatCause::None;
	int32 FatalPart = INDEX_NONE;

	void Setup(FAnimalSim* InAnimal);
	void Step(float Dt);

	bool IsConscious() const { return !bOut && !bDead; }
	float BloodRatio() const;
	/** Seconds spent out cold this time; 0 when awake. */
	float KnockoutTime() const { return bOut && !bDead ? KoElapsed : 0.f; }
	float Dizziness() const { return FMath::Clamp(Concussion, 0.f, 1.f); }
	/** 0..1: nothing below a light knock, everything after a real one. */
	float Reeling() const { return FMath::SmoothStep(0.25f, 1.05f, Concussion); }
	/** Global multiplier on every motor. */
	float Muscle() const;
	/** 0..1: how much weight one limb can take. */
	float Bearing(EAnimalGroup Group, EAnimalSide Side) const;
	/** 0..1: how well the hind legs can carry the body. */
	float LegSupport() const;
	void RattleBrain(float Force);
	/** Vital parts that are completely destroyed end it on the spot. */
	void CheckFatal(FAnimalBody& Body);
	void Die(EDefeatCause Why);

private:
	FAnimalSim* Animal = nullptr;
	bool bOut = false;
	float KoElapsed = 0.f;
	float KoLength = 0.f;
	float CrippledTime = 0.f;

	int32 BrokenLimbs() const;
};
