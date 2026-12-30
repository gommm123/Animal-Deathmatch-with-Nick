#include "Sim/AnimalInjury.h"
#include "Data/AnimalSpecies.h"

namespace
{
	constexpr int32 MaxWounds = 14;

	float ByBreak(EFracture F, float Whole, float Broken, float Shattered)
	{
		return F == EFracture::None ? Whole : F == EFracture::Broken ? Broken : Shattered;
	}
}

float FZoneInjury::Severity() const
{
	return FMath::Clamp(ByBreak(Fracture, 0.f, 48.f, 84.f) + Trauma * 0.34f + Cuts * 0.30f + Flesh * 0.92f + Stress * 0.14f, 0.f, 100.f);
}

EInjuryStage FZoneInjury::Stage() const
{
	const float S = Severity();
	for (int32 i = 4; i > 0; --i)
	{
		if (S >= InjurySteps[i])
		{
			return static_cast<EInjuryStage>(i);
		}
	}
	return EInjuryStage::Fine;
}

float FZoneInjury::Force() const
{
	float F = 1.f - 0.90f * FMath::Pow(Flesh * 0.01f, 1.15f);
	F *= (1.f - 0.32f * Trauma * 0.01f) * (1.f - 0.16f * Cuts * 0.01f) * (1.f - 0.16f * Stress * 0.01f);
	F *= bCore ? ByBreak(Fracture, 1.f, 0.62f, 0.36f) : ByBreak(Fracture, 1.f, 0.27f, 0.05f);
	return FMath::Max(F, 0.01f);
}

float FZoneInjury::Pace() const
{
	return (1.f - 0.45f * Cuts * 0.01f) * (1.f - 0.28f * Trauma * 0.01f) * (1.f - 0.40f * Flesh * 0.01f) * ByBreak(Fracture, 1.f, 0.62f, 0.45f);
}

float FZoneInjury::Reach() const
{
	const float Kept = bCore ? ByBreak(Fracture, 1.f, 0.80f, 0.60f) : ByBreak(Fracture, 1.f, 0.52f, 0.22f);
	return (1.f - 0.38f * Trauma * 0.01f) * (1.f - 0.18f * Cuts * 0.01f) * (1.f - 0.34f * Flesh * 0.01f) * Kept;
}

float FZoneInjury::Laxity() const
{
	return bCore ? 0.f : FMath::Max(ByBreak(Fracture, 0.f, 0.5f, 1.f), Flesh * 0.0025f);
}

float FZoneInjury::Shake() const
{
	return FMath::Clamp(Flesh * 0.0065f + Stress * 0.0012f + ByBreak(Fracture, 0.f, 0.35f, 0.18f), 0.f, 1.f);
}

float FZoneInjury::Lag() const
{
	return FMath::Clamp(Flesh * 0.0075f + Cuts * 0.0025f + ByBreak(Fracture, 0.f, 0.22f, 0.45f), 0.f, 1.f);
}

void FInjuryState::Setup(const FAnimalPart& Part)
{
	Zones.Reset();
	for (const FAnimalRegion& R : Part.Regions)
	{
		FZoneInjury& Z = Zones.AddDefaulted_GetRef();
		Z.Id = R.Id;
		Z.Bone = R.BoneFactor;
		Z.bCore = R.bCore;
	}
	if (Zones.IsEmpty())
	{
		Zones.AddDefaulted_GetRef().Id = Part.Bone;
	}
}

float FInjuryState::Sum(float FZoneInjury::*Member) const
{
	float S = 0.f;
	for (const FZoneInjury& Z : Zones)
	{
		S += Z.*Member;
	}
	return FMath::Min(S, 100.f);
}

EFracture FInjuryState::WorstFracture() const
{
	EFracture Worst = EFracture::None;
	for (const FZoneInjury& Z : Zones)
	{
		Worst = FMath::Max(Worst, Z.Fracture);
	}
	return Worst;
}

float FInjuryState::Total() const
{
	return FMath::Clamp(Trauma() + Cuts() * 0.7f + Flesh() * 0.7f, 0.f, 100.f);
}

bool FInjuryState::IsFatal() const
{
	return Trauma() >= 100.f || Trauma() + Cuts() * 0.6f + Flesh() * 0.6f >= 165.f;
}

float FInjuryState::Strength() const
{
	float S = 1.f;
	for (const FZoneInjury& Z : Zones)
	{
		S *= Z.Force();
	}
	return S;
}

void FInjuryState::AddWound(EWoundKind Kind, const FVector& Position, const FVector& Into, float Size)
{
	Wounds.Add({ Kind, Position, Into, Size });
	if (Wounds.Num() > MaxWounds)
	{
		// Drop the oldest bruise first; cuts and cracks tell the story.
		const int32 Bruise = Wounds.IndexOfByPredicate([](const FWoundMark& W) { return W.Kind == EWoundKind::Bruise; });
		Wounds.RemoveAt(FMath::Max(Bruise, 0));
	}
}
