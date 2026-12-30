#pragma once

#include "CoreMinimal.h"
#include "Sim/AnimalInjury.h"

struct FAnimalPart;
struct FAnimalTuning;

/**
 * Pure combat arithmetic: contact physics in, injuries out. No bodies and no
 * effects, so every rule can be tested and retuned on its own. Speeds in cm/s.
 */
namespace AnimalDamage
{
	/** No single blow may take more than this from one part, so nobody dies in one. */
	constexpr float MaxSingleHit = 42.f;
	constexpr float MaxVitalHit = 11.f;
	constexpr float VitalShare = 0.72f;

	/** Combat force: momentum exchanged by the two masses, in thousands. */
	float ImpactForce(float AttackMass, float VictimMass, float ClosingSpeed);
	/** Already damaged flesh and bone give way more easily. */
	float Vulnerability(const FInjuryState& Injury, const FAnimalTuning& T);
	float BluntDamage(float Force, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T);
	/** Force this region's bone can take right now. */
	float BoneLimit(const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T, const FZoneInjury& Zone);
	/** The fracture this force would newly cause, or None if the bone holds. */
	EFracture FractureFrom(float Force, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T, const FZoneInjury& Zone);
	/** Blows the bone survives still crack it a little: 0..100 of the way to a break. */
	float BoneStress(float Force, const FAnimalPart& Part, const FAnimalTuning& T, const FZoneInjury& Zone);
	float SlashDepth(float Force, float ClawPower, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T);
	/** Blood per second from a fresh cut of this depth on this part. */
	float BleedFromCut(float Depth, const FAnimalPart& Part);
	float BrainShare(const FAnimalPart& Part);
}
