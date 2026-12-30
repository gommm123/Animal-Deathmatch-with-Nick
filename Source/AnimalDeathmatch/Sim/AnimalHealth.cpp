#include "Sim/AnimalHealth.h"
#include "Sim/AnimalSim.h"

void FAnimalHealth::Setup(FAnimalSim* InAnimal)
{
	Animal = InAnimal;
	Blood = Animal->Species->Blood;
}

float FAnimalHealth::BloodRatio() const
{
	return FMath::Clamp(Blood / Animal->Species->Blood, 0.f, 1.f);
}

float FAnimalHealth::Muscle() const
{
	if (!IsConscious())
	{
		return 0.f;
	}
	float M = FMath::Lerp(0.35f, 1.f, FMath::Clamp(BloodRatio() / 0.65f, 0.f, 1.f));
	float Torso = 0.f;
	for (const FAnimalBody* B : Animal->Trunk)
	{
		Torso += B->Injury.Total() / (100.f * Animal->Trunk.Num());
	}
	M *= FMath::Lerp(1.f, 0.80f, Torso); // Wind knocked out of it; the joints do the rest.
	return M * FMath::Lerp(1.f, 0.72f, Dizziness());
}

float FAnimalHealth::Bearing(EAnimalGroup Group, EAnimalSide Side) const
{
	const FLimb& L = Animal->Limb(Group, Side);
	// The chain is as good as its worst link, and a ruined foot spoils a perfect leg.
	return FMath::Min(L.Upper->Hold, L.Lower->Hold) * FMath::Lerp(0.12f, 1.f, L.Lower->Child->Injury.Joint().Force());
}

float FAnimalHealth::LegSupport() const
{
	return FMath::Clamp((Bearing(EAnimalGroup::Leg, EAnimalSide::Left) + Bearing(EAnimalGroup::Leg, EAnimalSide::Right)) * 0.5f, 0.f, 1.f);
}

int32 FAnimalHealth::BrokenLimbs() const
{
	int32 N = 0;
	for (const FLimb& L : Animal->Limbs)
	{
		if (L.Group == EAnimalGroup::Arm && Animal->Species->Beak > 0.f) { continue; } // Stumps it never used for anything.
		const FInjuryState& U = L.Upper->Child->Injury;
		const FInjuryState& D = L.Lower->Child->Injury;
		N += U.WorstFracture() != EFracture::None || D.WorstFracture() != EFracture::None || U.IsDestroyed() || D.IsDestroyed();
	}
	return N;
}

void FAnimalHealth::RattleBrain(float Force)
{
	if (bDead)
	{
		return;
	}
	const float F = Force * Animal->Tuning.HeadTrauma / Animal->Species->Skull;
	HeadTrauma += F * 2.f;
	// An already concussed brain takes the next one harder.
	Consciousness -= F * 7.2f * (1.f + Concussion * 0.6f);
	Concussion = FMath::Min(1.5f, Concussion + F * 0.115f);
	if (Consciousness <= 0.f && !bOut)
	{
		bOut = true;
		++Knockouts;
		Consciousness = 0.f;
		KoElapsed = 0.f;
		KoLength = 1.4f + HeadTrauma * 0.045f + (Knockouts - 1) * 1.1f;
		Animal->Bite.Release();
		Animal->Paws.ReleaseAll();
		Animal->Emit(EFightEvent::KnockedOut);
	}
}

void FAnimalHealth::Step(float Dt)
{
	if (bDead)
	{
		return;
	}
	const FAnimalTuning& T = Animal->Tuning;
	float Bleed = 0.f;
	// Two wrecks cannot go on for ever. Late in a long fight a heart that has been racing for
	// minutes keeps wounds open, and broken bones and crushed flesh bleed on the inside.
	const float Weary = FMath::SmoothStep(75.f, 160.f, Animal->Clock);
	const float Clotting = T.Clotting * (1.f - 0.85f * Weary);
	Bleed += FMath::SmoothStep(140.f, 220.f, Animal->Clock) * 1.6f; // And nobody lasts four minutes.
	for (FAnimalBody& B : Animal->Bodies)
	{
		FInjuryState& I = B.Injury;
		if (Weary > 0.f)
		{
			const EFracture Worst = I.WorstFracture();
			Bleed += Weary * ((Worst == EFracture::Shattered ? 0.45f : Worst == EFracture::Broken ? 0.28f : Worst != EFracture::None ? 0.08f : 0.f) + I.Trauma() * 0.004f);
		}
		if (I.Bleeding > 0.f)
		{
			Bleed += I.Bleeding;
			// Clots slow a wound but a deep one never fully closes.
			I.Deep -= I.Deep * Clotting * 0.18f * Dt;
			I.Bleeding = FMath::Max3(I.Cuts() * 0.004f, I.Deep, I.Bleeding - I.Bleeding * Clotting * Dt);
		}
	}
	Blood -= Bleed * T.BleedRate * Dt;
	Concussion = FMath::Max(FMath::Min(0.35f, HeadTrauma * 0.004f), Concussion - T.ConcussionRecovery * Dt);
	if (Blood <= 0.f)
	{
		Blood = 0.f;
		Die(EDefeatCause::BledOut);
		return;
	}
	if (bOut)
	{
		KoElapsed += Dt;
		if (KoElapsed >= T.KnockoutCount)
		{
			Die(EDefeatCause::Knockout);
		}
		else if (KoElapsed >= KoLength)
		{
			bOut = false;
			Consciousness = FMath::Max(28.f, 62.f - HeadTrauma * 0.3f);
			Animal->Emit(EFightEvent::WokeUp);
		}
	}
	else
	{
		const float Ceiling = FMath::Clamp(100.f - HeadTrauma * 0.4f, 35.f, 100.f);
		Consciousness = FMath::FInterpConstantTo(Consciousness, Ceiling, Dt, T.ConsciousnessRecovery);
	}
	// Hurt is not beaten: it has to be unable to get anywhere for a good while.
	const int32 Broken = BrokenLimbs();
	const bool bStuck = Broken >= 4 || (Broken >= 3 && !Animal->Balance.IsStanding())
		|| (Animal->Species->Beak > 0.f && !Animal->Balance.IsStanding() && LegSupport() < 0.35f); // Two legs are all it ever had.
	CrippledTime = bStuck ? CrippledTime + Dt : FMath::Max(0.f, CrippledTime - Dt);
	if (CrippledTime > 11.f)
	{
		Die(EDefeatCause::Crippled);
	}
}

void FAnimalHealth::CheckFatal(FAnimalBody& Body)
{
	if (Body.Part->bVital && Body.Injury.IsFatal())
	{
		FatalPart = Body.Index;
		Die(EDefeatCause::FatalInjury);
	}
}

void FAnimalHealth::Die(EDefeatCause Why)
{
	if (bDead || bSafe)
	{
		return;
	}
	bDead = true;
	Cause = Why;
	Animal->Bite.Release();
	Animal->Paws.ReleaseAll();
	Animal->Emit(EFightEvent::Defeated);
}
