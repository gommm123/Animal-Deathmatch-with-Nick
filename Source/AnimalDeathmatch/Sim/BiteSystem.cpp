#include "Sim/BiteSystem.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"

namespace
{
	/** Further than this from the front of the mouth, and the hold is somewhere else in it, cm. */
	constexpr float LooseHold = 12.f;
	/** Flesh tears because the rest of the body stays behind. Of somebody who goes round with it, this much. */
	constexpr float GoesAlong = 0.45f;
}

float FBiteSystem::JawOpenRatio() const
{
	return FMath::Clamp(Animal->Jaw->Angle / Animal->Jaw->Hi, 0.f, 1.f);
}

FVector FBiteSystem::MouthPoint(float Back) const
{
	const FVector At = Animal->Species->Mouth - FVector(Back, 0, 0);
	if (Animal->Species->SolidJaw <= 0.f)
	{
		return Animal->Head->ToWorld(At);
	}
	const FVector Hinge = Animal->Head->ToLocal(Animal->Jaw->Child->Frame.GetLocation());
	return Animal->Head->ToWorld(Hinge + FQuat(FVector::RightVector, FMath::Max(0.f, Animal->Jaw->Angle) * 0.5f).RotateVector(At - Hinge));
}

FAnimalBody* FBiteSystem::TargetInMouth(float Slack) const
{
	if (!Animal->Opponent)
	{
		return nullptr;
	}
	const FVector M0 = MouthPoint();
	const FVector M1 = MouthPoint(Animal->Species->MouthLength + 0.1f);
	FAnimalBody* Best = nullptr;
	double BestGap = Animal->Species->MouthRadius + Slack;
	for (FAnimalBody& B : Animal->Opponent->Bodies)
	{
		if (B.Part->Group == EAnimalGroup::Jaw || FVector::DistSquared(B.Frame.GetLocation(), M0) > 40000.0)
		{
			continue;
		}
		for (const FAnimalShape& S : B.Part->Shapes)
		{
			if (S.Tag == EAnimalShapeTag::Claw)
			{
				continue;
			}
			FVector P0, P1;
			FMath::SegmentDistToSegmentSafe(M0, M1, B.ToWorld(S.From), B.ToWorld(S.To), P0, P1);
			const double Gap = FVector::Dist(P0, P1) - S.Radius;
			if (Gap < BestGap)
			{
				BestGap = Gap;
				Best = &B;
			}
		}
	}
	return Best;
}

FAnimalBody* FBiteSystem::Pinched() const
{
	if (Animal->Species->SolidJaw <= 0.f || Animal->Jaw->Velocity() > 0.5f)
	{
		return nullptr;
	}
	for (const FBodyContact& C : Animal->Jaw->Child->Contacts)
	{
		if (!C.Other || C.Other->Animal == Animal || C.Other->Part->Group == EAnimalGroup::Jaw)
		{
			continue;
		}
		// Against the inside of the jaw, not the chin, and under the palate.
		const bool bInside = (C.Normal | Animal->Jaw->Child->Up()) < 0.35;
		const FVector In = Animal->Head->ToLocal(C.Position);
		if (bInside && In.X > 10.0 && In.X < Animal->Species->Mouth.X + 34.0 && C.Other->DistanceTo(MouthPoint()) < Animal->Species->MouthRadius)
		{
			return C.Other;
		}
	}
	return nullptr;
}

void FBiteSystem::Step(float Dt)
{
	constexpr float OpenEnough = 0.45f;
	Cooldown = FMath::Max(0.f, Cooldown - Dt);
	if (!bRolling)
	{
		RollFuel = FMath::Min(1.f, RollFuel + Dt * 0.16f);
		bWinded &= RollFuel <= 0.45f;
	}
	const bool bOpening = Animal->Command(EAnimalAction::JawOpen) > 0.1f;
	if (Gripped)
	{
		HoldOn(Dt, bOpening);
		return;
	}
	if (!Animal->Health.IsConscious() || !Animal->bControlEnabled)
	{
		bArmed = false;
		return;
	}
	const float Ratio = JawOpenRatio();
	if (Ratio > OpenEnough && bOpening)
	{
		bArmed = true;
		PeakCloseSpeed = 0.f;
	}
	if (!bArmed || bOpening)
	{
		return;
	}
	PeakCloseSpeed = FMath::Max(PeakCloseSpeed, -Animal->Jaw->Velocity());
	// Something thick stops the jaws long before they meet: that is a bite as well.
	FAnimalBody* Thick = Pinched();
	if (Ratio > 0.42f && !Thick)
	{
		return;
	}
	// Teeth meet here.
	bArmed = false;
	if (Cooldown > 0.f)
	{
		return;
	}
	FAnimalBody* Victim = Thick ? Thick : TargetInMouth();
	if (!Victim)
	{
		Cooldown = 0.3f;
		Animal->Emit(EFightEvent::BiteMissed, MouthPoint());
		return;
	}
	Cooldown = 0.45f;
	Gripped = Victim;
	HoldTime = 0.f;
	Grip = 1.f;
	Crush = 0.f;
	Rolled = LastWrench = 0.f;
	GripBack = 0.f;
	FVector Hold = MouthPoint();
	if (Victim->DistanceTo(Hold) > LooseHold && Lightness(*Victim->Animal) > 0.f)
	{
		// A long mouth has closed on it further back: that is where the teeth are in it, not at the tip of the snout. For the heavy ones that lever is part of how a crocodile fights, and stays.
		const FVector M0 = Hold, M1 = MouthPoint(Animal->Species->MouthLength + 0.1f);
		double Near = 1e9;
		for (const FAnimalShape& S : Victim->Part->Shapes)
		{
			FVector P0, P1;
			FMath::SegmentDistToSegmentSafe(M0, M1, Victim->ToWorld(S.From), Victim->ToWorld(S.To), P0, P1);
			const double Gap = FVector::Dist(P0, P1) - S.Radius;
			if (Gap < Near)
			{
				Near = Gap;
				GripBack = FVector::Dist(P0, M0);
				// In its flesh; the jaws draw it the rest of the way in.
				Hold = P1 + (P0 - P1).GetClampedToMaxSize(S.Radius + LooseHold * 0.5);
			}
		}
	}
	GripLocal = Victim->ToLocal(Hold);
	// Something thick in the way takes the speed out of a big jaw, not the force.
	const float Speed = FMath::Clamp(PeakCloseSpeed / 9.f, Animal->Species->SolidJaw > 0.f ? 0.85f : 0.35f, 1.3f);
	Animal->Combat->Bite(*Animal, *Victim, Hold, 7.f * Speed * Animal->Species->BitePower * FMath::Lerp(0.14f, 1.f, Animal->Jaw->Power));
	// Biting down on a broken jaw is its own punishment.
	FZoneInjury& Z = Animal->Jaw->Child->Injury.Main();
	if (Z.Stage() >= EInjuryStage::Moderate)
	{
		Z.Trauma = FMath::Min(100.f, Z.Trauma + 3.f);
		Animal->Jaw->Numb = 0.12f;
	}
}

float FBiteSystem::HoldGap() const
{
	return Gripped ? FMath::Max(FVector::Dist(MouthPoint(GripBack), Gripped->ToWorld(GripLocal)), Gripped->DistanceTo(MouthPoint(GripBack))) : 0.f;
}

void FBiteSystem::Jolt(const FAnimalBody& Struck, float Force)
{
	const EAnimalGroup G = Struck.Part->Group;
	if (Gripped && (G == EAnimalGroup::Head || G == EAnimalGroup::Jaw || G == EAnimalGroup::Neck))
	{
		Grip -= Force * 0.022f / Animal->Species->JawGrip;
	}
}

/** A neck that cannot hold its own head cannot haul on anything either. */
float FBiteSystem::Haul() const
{
	return FMath::Lerp(0.22f, 1.f, Animal->Neck->Hold);
}

/** While the teeth are in, head and victim are tied by a stiff, breakable spring. */
void FBiteSystem::HoldOn(float Dt, bool bOpening)
{
	HoldTime += Dt;
	const UAnimalSpecies& S = *Animal->Species;
	const FVector From = MouthPoint(GripBack);
	const FVector To = Gripped->ToWorld(GripLocal);
	const float Gap = FVector::Dist(From, To);
	if (bOpening || HoldTime > S.JawHoldTime || !Animal->Health.IsConscious() || Gripped->Animal->Health.bDead)
	{
		Release();
		return;
	}
	// Thrashing and being hauled about both work the teeth loose.
	const float Power = FMath::Max(Animal->Jaw->Power, 0.12f) * FMath::Lerp(0.6f, 1.f, Haul());
	Grip -= Dt * (0.08f + Gripped->Animal->Struggle * 0.7f + FMath::Max(0.f, Gap * 0.01f - 0.2f) * (bRolling ? 0.4f : 2.f)) / (S.JawGrip * Power);
	if (Grip <= 0.f)
	{
		Release(); // Shaken off cleanly: fighting free is never a mistake.
		return;
	}
	if (Gap > (bRolling ? 110.f : 85.f))
	{
		Release(true);
		return;
	}
	FAnimalBody::Tie(*Animal->Head, From, *Gripped, To, bRolling ? 1500.f : 700.f, bRolling ? 45.f : 28.f, S.JawForce * (bRolling ? 2.f : 1.f) * Haul());
	if (const float Light = S.RollPower > 0.f ? Lightness(*Gripped->Animal) : 0.f; Light > 0.f)
	{
		// A leg that weighs a kilo cannot haul the bird on the end of it: jaws like these have all of it.
		const FVector Pull = ((From - To) * 130.f * Light * Haul()).GetClampedToMaxSize(2600.0);
		for (FAnimalBody& B : Gripped->Animal->Bodies) { B.AddForce(Pull * B.Part->Mass); }
		Animal->Head->AddForceAt(-Pull * Gripped->Animal->Species->TotalMass(), From);
	}
	if (Animal->Gait.Drive < -0.3f && S.JawGrip > 2.f) // Being hauled backward by a crocodile.
	{
		Gripped->Animal->Balance.Shake(Dt * 5.f);
	}
	Crush += Dt;
	if (S.CrushPower > 0.f && Crush >= 0.5f)
	{
		Crush = 0.f;
		Animal->Combat->Grind(*Animal, *Gripped, From, 3.2f * S.CrushPower * Power, false);
	}
	if (S.RollPower > 0.f && Gripped)
	{
		Roll(Dt, From);
	}
}

/** Death roll: torso and tail keys, while clamped on, spin the whole body about its
    own spine. The victim is not moved by script; it is dragged and twisted by the
    part that is in the teeth. */
void FBiteSystem::Roll(float Dt, const FVector& At)
{
	constexpr float RollSpeed = 9.f;
	const float Drive = FMath::Clamp(Animal->Command(EAnimalAction::TorsoDown) - Animal->Command(EAnimalAction::TorsoUp)
		+ 0.6f * (Animal->Command(EAnimalAction::TailDown) - Animal->Command(EAnimalAction::TailUp)), -1.25f, 1.25f);
	if (FMath::Abs(Drive) < 0.3f || bWinded)
	{
		EndRoll();
		return;
	}
	if (!bRolling)
	{
		bRolling = true;
		RollTime = 0.f;
		Animal->Emit(EFightEvent::RollStarted, At);
	}
	RollFuel -= Dt * 0.36f;
	if (RollFuel <= 0.f)
	{
		bWinded = true;
		EndRoll();
		return;
	}
	RollTime += Dt;
	const float Strength = Animal->Species->RollPower * Animal->Health.Muscle() * FMath::Lerp(0.4f, 1.f, Haul());
	// The spine from hips to snout is the axle.
	const FVector Axis = (Animal->Head->Frame.GetLocation() - Animal->Trunk[0]->Frame.GetLocation()).GetSafeNormal();
	float Spin = 0.f;
	for (const FAnimalBody* B : Animal->Trunk)
	{
		Spin += (B->W | Axis) / Animal->Trunk.Num();
	}
	Rolled += Spin * Dt;
	const float Accel = FMath::Clamp((RollSpeed * Drive - Spin) * 9.f, -70.f, 70.f) * Strength;
	for (FAnimalBody& B : Animal->Bodies)
	{
		if (!B.IsLimb() && B.Part->Group != EAnimalGroup::Jaw)
		{
			// Each link turns about the shared axle, wherever it sits on it.
			B.AddTorque(Axis * Accel * (B.Part->Inertia + B.Part->Mass * 300.f));
		}
	}
	FAnimalSim& Foe = *Gripped->Animal;
	Foe.Balance.Shake(Dt * 9.f);
	if (RollTime > 0.12f && (FMath::Abs(Spin) > 2.2f || Lightness(Foe) > 0.3f)) // The first jerk takes its feet away. Something heavy has to be turned for that; a bird does not.
	{
		Foe.Balance.KnockDown(Foe.Balance.IsStanding() || Foe.Flight.IsAloft()); // One fall, however long it lasts.
	}
	// Clamped teeth turn what they hold; the head feels the same in reverse.
	const float Wring = FMath::Clamp((Spin - float(Gripped->W | Axis)) * Gripped->Part->Inertia * 26.f, -900000.f, 900000.f) * Strength;
	Gripped->AddTorque(Axis * Wring);
	Animal->Head->AddTorque(-Axis * Wring);
	Whirl(Foe, Axis, Spin, Strength);
	if (FMath::Abs(Rolled - LastWrench) > UE_PI)
	{
		LastWrench = Rolled;
		Animal->Combat->Grind(*Animal, *Gripped, At, 4.6f * Strength * FMath::Clamp(FMath::Abs(Spin) / 7.f, 0.4f, 1.3f) * FMath::Lerp(1.f, GoesAlong, Lightness(Foe)), true);
	}
}

float FBiteSystem::Lightness(const FAnimalSim& Foe) const
{
	return 1.f - FMath::SmoothStep(0.25f, 0.6f, Foe.Species->TotalMass() / Animal->Species->TotalMass());
}

void FBiteSystem::Whirl(FAnimalSim& Foe, const FVector& Axis, float Spin, float Strength)
{
	const float Light = Lightness(Foe);
	if (Light <= 0.f)
	{
		return; // Too much of them to swing: they are twisted by what is held, as ever.
	}
	const FVector Hub = MouthPoint(GripBack);
	const FVector HubV = Animal->Head->VelocityAt(Hub);
	const float K = 9.f * Light * Strength;
	FVector Push = FVector::ZeroVector, Turn = FVector::ZeroVector;
	for (FAnimalBody& B : Foe.Bodies)
	{
		const FVector Arm = B.Com - Hub;
		const FVector Go = FVector::VectorPlaneProject(HubV + (Axis * Spin ^ Arm) - B.V, Axis);
		const FVector F = (Go * K).GetClampedToMaxSize(4200.0) * B.Part->Mass;
		const FVector T = Axis * (Spin - float(B.W | Axis)) * B.Part->Inertia * K;
		B.AddForce(F);
		B.AddTorque(T);
		Push -= F;
		Turn -= T + (Arm ^ F);
	}
	// And all of it hangs on the neck that does the swinging.
	Animal->Head->AddForceAt(Push, Hub);
	for (FAnimalBody* B : Animal->Trunk) { B->AddTorque(Axis * (Turn | Axis) / Animal->Trunk.Num()); }
}

void FBiteSystem::EndRoll()
{
	if (!bRolling)
	{
		return;
	}
	bRolling = false;
	if (Animal->Balance.IsStanding() && Animal->Balance.TiltError() > 0.7f)
	{
		Animal->Balance.KnockDown();
		Animal->Balance.DownTimer = 0.15f; // Used to it.
	}
}

void FBiteSystem::Release(bool bTorn)
{
	if (!Gripped)
	{
		return;
	}
	FAnimalBody* Victim = Gripped;
	Gripped = nullptr;
	Cooldown = 0.35f;
	EndRoll();
	if (bTorn)
	{
		Animal->Combat->TearFree(*Animal, *Victim, MouthPoint());
	}
}
