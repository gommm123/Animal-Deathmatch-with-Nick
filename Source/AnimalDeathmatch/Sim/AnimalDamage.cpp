#include "Sim/AnimalDamage.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"

namespace AnimalDamage
{
	float ImpactForce(float AttackMass, float VictimMass, float ClosingSpeed)
	{
		const float Reduced = AttackMass * VictimMass / FMath::Max(AttackMass + VictimMass, 0.001f);
		return Reduced * FMath::Max(ClosingSpeed, 0.f) / 1000.f;
	}

	float Vulnerability(const FInjuryState& Injury, const FAnimalTuning& T)
	{
		return 1.f + Injury.Total() / 100.f * T.InjuryVulnerability + (Injury.WorstFracture() != EFracture::None ? 0.25f : 0.f);
	}

	float BluntDamage(float Force, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T)
	{
		const float Over = FMath::Max(0.f, Force - T.MinImpactForce);
		return FMath::Min(Over * T.BluntDamage / Part.Toughness * Vulnerability(Injury, T) * (Part.bVital ? VitalShare : 1.f), Part.bVital ? MaxVitalHit : MaxSingleHit);
	}

	float BoneLimit(const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T, const FZoneInjury& Zone)
	{
		return Part.BoneStrength * Zone.Bone * T.BoneStrength * FMath::Lerp(1.f, 0.5f, Injury.Total() / 100.f) * FMath::Lerp(1.f, 0.7f, Zone.Stress / 100.f);
	}

	EFracture FractureFrom(float Force, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T, const FZoneInjury& Zone)
	{
		const float Limit = BoneLimit(Part, Injury, T, Zone);
		if (Zone.Fracture == EFracture::None)
		{
			return Force >= Limit * 1.9f ? EFracture::Shattered : Force >= Limit ? EFracture::Broken : EFracture::None;
		}
		return Zone.Fracture == EFracture::Broken && Force >= Limit * 1.15f ? EFracture::Shattered : EFracture::None;
	}

	float BoneStress(float Force, const FAnimalPart& Part, const FAnimalTuning& T, const FZoneInjury& Zone)
	{
		const float K = Force / (Part.BoneStrength * Zone.Bone * T.BoneStrength);
		return FMath::Clamp((K - 0.18f) * 46.f, 0.f, 60.f);
	}

	float SlashDepth(float Force, float ClawPower, const FAnimalPart& Part, const FInjuryState& Injury, const FAnimalTuning& T)
	{
		return (1.2f + Force * 2.9f) * ClawPower * T.ClawDamage / Part.Toughness * Vulnerability(Injury, T);
	}

	float BleedFromCut(float Depth, const FAnimalPart& Part)
	{
		float Artery = 1.f;
		switch (Part.Group)
		{
		case EAnimalGroup::Neck: Artery = 1.9f; break;
		case EAnimalGroup::Head: Artery = 1.25f; break;
		case EAnimalGroup::Arm:
		case EAnimalGroup::Leg: Artery = 0.85f; break;
		default: break;
		}
		return Depth * 0.029f * Artery;
	}

	float BrainShare(const FAnimalPart& Part)
	{
		switch (Part.Group)
		{
		case EAnimalGroup::Head: return 1.f;
		case EAnimalGroup::Jaw: return 0.7f;
		case EAnimalGroup::Neck: return 0.35f;
		default: return 0.f;
		}
	}
}
