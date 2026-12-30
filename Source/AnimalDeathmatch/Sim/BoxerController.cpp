#include "Sim/BoxerController.h"
#include "Sim/AnimalSim.h"

namespace
{
	constexpr float LoadTime = 0.42f;   // To rock all the way back.
	constexpr float LeastLoad = 0.35f;  // Below this it only shuffles its feet.
	constexpr float FlyTime = 0.34f;    // After the legs go out.
	constexpr float LatestSnap = 0.34f; // They go out anyway by then.
	constexpr float LegReach = 104.f;   // Hip to sole and a little more, cm.
	constexpr float DriveTime = 0.12f;  // The part of it in which the tail pushes.
	constexpr float SpentTime = 0.85f;
	constexpr float WhiffTime = 1.25f;
}

bool FBoxerController::IsBoxer() const
{
	return Animal->Species->Weave > 0.f;
}

float FBoxerController::Lean() const
{
	return Slip * FMath::DegreesToRadians(Animal->Species->Weave);
}

float FBoxerController::RockBack() const
{
	return Kick == EKick::Loading ? -0.66f * Load : Kick == EKick::Flying ? -0.88f : 0.f; // Head and shoulders out of the way of the feet.
}

float FBoxerController::Sink() const
{
	return FMath::Max(Duck * 0.55f, 0.35f * FMath::Abs(Slip));
}

void FBoxerController::Step(float Dt)
{
	if (!IsBoxer())
	{
		return;
	}
	const bool bUp = Animal->Balance.IsStanding() && Animal->Health.IsConscious();
	// A body that is hurt or dazed slips late and not as far.
	const float Quick = FMath::Lerp(0.45f, 1.f, Animal->Health.Muscle()) * FMath::Lerp(0.5f, 1.f, Animal->Health.LegSupport()) * FMath::Lerp(1.f, 0.4f, Animal->Health.Reeling());
	const float Side = bUp && Kick == EKick::None ? (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn)) * Animal->Facing() : 0.f;
	Held = FMath::Abs(Side) > 0.3f ? Held + Dt : 0.f;
	// Out fast, back a little slower; crossing from one side to the other is the weave.
	Slip = FMath::FInterpConstantTo(Slip, Side * Quick, Dt, FMath::Abs(Side) > 0.3f ? 7.5f * Quick : 4.5f);
	Duck = FMath::FInterpConstantTo(Duck, bUp && Kick == EKick::None ? Animal->Command(EAnimalAction::TorsoDown) * Quick : 0.f, Dt, 6.5f);

	// ---- feet: every slip, sway and duck-in starts with a short hard step.
	DashRest = FMath::Max(0.f, DashRest - Dt);
	const float Fwd = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
	const bool bSide = FMath::Abs(Side) > 0.3f, bBack = Animal->Command(EAnimalAction::TorsoUp) > 0.5f, bDown = Animal->Command(EAnimalAction::TorsoDown) > 0.5f;
	if (bUp && Kick == EKick::None && DashRest <= 0.f && Animal->FeetPlanted() > 0)
	{
		if (bSide && !bWasSide) { Burst(Animal->Rightward() * FMath::Sign(Side) * 480.f * Quick); }
		else if (bBack && !bWasBack) { Burst(Animal->Forward() * -530.f * Quick); }
		else if (bDown && !bWasDown && Fwd > 0.5f) { Burst(Animal->Forward() * 500.f * Quick); }
	}
	bWasSide = bSide;
	bWasBack = bBack;
	bWasDown = bDown;
	if (DashLeft > 0.f)
	{
		DashLeft -= Dt;
		const FVector Going = Dash.GetSafeNormal();
		for (FAnimalBody& B : Animal->Bodies)
		{
			const float Short = Dash.Size() - (B.V | Going);
			if (Short > 0.f) { B.AddForce(Going * FMath::Min(Short * 26.f, 5200.f) * B.Part->Mass); }
		}
	}
	// ---- how far it has to bend to reach what is in front of it
	float Low = 0.f;
	if (Animal->Opponent && bUp)
	{
		const FAnimalBody& Chest = *Animal->Trunk.Last();
		const float Theirs = FMath::Max(Animal->Opponent->Head->Com.Z, Animal->Opponent->Trunk.Last()->Com.Z);
		const bool bPunching = Animal->Command(EAnimalAction::ShoulderLUp) + Animal->Command(EAnimalAction::ShoulderRUp) > 0.5f;
		Low = bPunching ? FMath::Clamp((float(Chest.Com.Z) - Theirs - 25.f) / 90.f, 0.f, 1.f) * 0.95f : 0.f;
	}
	Stoop = FMath::FInterpConstantTo(Stoop, Low, Dt, 3.5f);

	const UAnimalSpecies& S = *Animal->Species;
	Time += Dt;
	switch (Kick)
	{
	case EKick::None:
		if (S.KickPower > 0.f && bUp && Animal->Command(EAnimalAction::Grab) > 0.5f && Animal->Balance.Footing > 0.35f && Animal->Health.LegSupport() > 0.3f && !Animal->Leap.bLeaping && !Animal->Bite.Gripped)
		{
			Kick = EKick::Loading;
			Load = 0.f;
		}
		break;
	case EKick::Loading:
		if (!bUp || !Animal->bControlEnabled || !Animal->Commands.bEnabled) // Nobody at the controls: that is not letting go of the key.
		{
			Kick = EKick::None;
			Load = 0.f;
			break;
		}
		if (Animal->Command(EAnimalAction::Grab) > 0.5f)
		{
			Load = FMath::Min(1.f, Load + Dt / LoadTime);
			break;
		}
		if (Load < LeastLoad)
		{
			Kick = EKick::None;
			Load = 0.f;
			break;
		}
		Launch();
		break;
	case EKick::Flying:
		if (Time < DriveTime)
		{
			// The tail and the back throw the hips in behind the feet.
			const FVector Push = (Way * 0.92f + FVector::UpVector * 0.25f) * Animal->Species->KickDrive * Power / DriveTime;
			for (FAnimalBody& B : Animal->Bodies)
			{
				if (B.Part->Group != EAnimalGroup::Tail)
				{
					B.AddForce(Push * B.Part->Mass);
				}
			}
		}
		if (Snapped < 0.f)
		{
			// Knees to the chest until there is something to put the feet through.
			const FVector Hip = Animal->Limbs[1].Upper->Child->Frame.GetLocation();
			double Near = 1e9;
			for (const FAnimalBody& B : Animal->Opponent ? Animal->Opponent->Bodies : Animal->Bodies)
			{
				const bool bBulk = B.IsLimb() || B.Part->Group == EAnimalGroup::Torso; // Not a nose in the way.
				if (B.Animal != Animal && (bBulk || !B.Animal->Balance.IsStanding())) { Near = FMath::Min(Near, B.DistanceTo(Hip) + (B.Part->Group == EAnimalGroup::Arm ? 25.0 : 0.0)); }
			}
			if (Near < LegReach || Time > LatestSnap) { Snapped = Time; }
		}
		if (Snapped >= 0.f && Time > Snapped + FlyTime)
		{
			Kick = EKick::Recovering;
			Time = 0.f;
			Load = 0.f;
			if (!bLanded) // All that weight went past them.
			{
				Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.32f);
				Animal->Emit(EFightEvent::Whiffed, Animal->Limbs[0].Lower->Child->Tip());
				Animal->Events->Last().Speed = 1400.f;
			}
		}
		break;
	case EKick::Recovering:
		if (Time > (bLanded ? SpentTime : WhiffTime))
		{
			Kick = EKick::None;
		}
		break;
	}
}

void FBoxerController::Burst(const FVector& Velocity)
{
	Dash = Velocity;
	DashLeft = 0.15f;
	DashRest = 0.34f;
	Animal->Balance.Footing = FMath::Max(0.12f, Animal->Balance.Footing - 0.05f); // Not for ever.
}

void FBoxerController::Launch()
{
	Kick = EKick::Flying;
	LastKick = Animal->Clock;
	Time = 0.f;
	Snapped = -1.f;
	bLanded = false;
	float Tail = 1.f; // It rocks back on it: broken, there is half as much behind the feet.
	for (const FJointMotor* T : Animal->Tail) { Tail = FMath::Min(Tail, T->Hold); }
	Power = FMath::Lerp(0.55f, 1.f, (Load - LeastLoad) / (1.f - LeastLoad)) * FMath::Lerp(0.5f, 1.f, Tail) * FMath::Lerp(0.3f, 1.f, Animal->Health.LegSupport()) * FMath::Lerp(0.6f, 1.f, Animal->Health.Muscle());
	Way = Animal->Forward();
	Animal->Emit(EFightEvent::Kicked);
}

FVector FBoxerController::MarkFor(const FJointMotor& Shoulder) const
{
	const FVector From = Shoulder.Child->Frame.GetLocation();
	const FVector Jaw = Animal->Opponent->Head->Com, Body = Animal->Opponent->Trunk.Last()->Com;
	auto Aside = [&](const FVector& At) { return FMath::Abs((At - From) | Animal->Rightward()); };
	const double Worse = Aside(Jaw) - Aside(Body);
	return FMath::Lerp(Jaw, Body, FMath::GetMappedRangeValueClamped(FVector2f(8.f, 34.f), FVector2f(0.3f, 0.95f), float(Worse)));
}

float FBoxerController::AimOf(const FJointMotor& Shoulder) const
{
	const FAnimalBody& Arm = *Shoulder.Child;
	FVector At = Arm.Frame.GetLocation() + Animal->Forward() * 100.f;
	if (Animal->Opponent)
	{
		At = MarkFor(Shoulder);
	}
	return FMath::Clamp(Animal->ShoulderAngleTo(Shoulder, At), Shoulder.Lo, -0.4f);
}

void FBoxerController::PoseJoints()
{
	if (!IsBoxer())
	{
		return;
	}
	TArray<FLimb>& Limbs = Animal->Limbs;
	if (Kick == EKick::Recovering && IsKicking())
	{
		Limbs[0].Lower->Child->Backing = Limbs[1].Lower->Child->Backing = 11.f * Power;
	}
	// ---- legs: knees bend to duck, come up to the chest to load a kick, and straighten.
	for (int32 i = 0; i < 2; ++i)
	{
		FJointMotor& Hip = *Limbs[i].Upper;
		FJointMotor& Knee = *Limbs[i].Lower;
		if (Kick == EKick::Loading || (Kick == EKick::Flying && Snapped < 0.f))
		{
			const float Fold = FMath::SmoothStep(0.15f, 0.8f, Load);
			Hip.Target = FMath::Lerp(Hip.Target, Hip.Lo * 0.55f, Fold);
			Knee.Target = FMath::Lerp(Knee.Target, Knee.Hi * 0.85f, Fold);
			Hip.Effort = Knee.Effort = 1.f;
		}
		else if (Kick == EKick::Flying)
		{
			// Feet straight out in front, at the height of whatever is standing there.
			// At the height of whatever is standing, or lying, there.
			float Rise = 0.62f;
			if (Animal->Opponent)
			{
				const float There = Animal->Opponent->Trunk.Last()->Com.Z - Hip.Child->Frame.GetLocation().Z;
				Rise = FMath::GetMappedRangeValueClamped(FVector2f(-60.f, 45.f), FVector2f(0.12f, 0.80f), There);
			}
			Hip.Target = Hip.Lo * Rise;
			Knee.Child->Backing = 17.f * Power;
			Knee.Target = Knee.Lo * 0.95f;
			Hip.Effort = Knee.Effort = 1.f;
			Hip.Surge = Knee.Surge = 1.f + 1.6f * Power;
			Hip.Snap = Knee.Snap = 5.f;
		}
		else if (Duck > 0.02f || FMath::Abs(Slip) > 0.05f)
		{
			// Ducking folds both; slipping bends the knee it leans over.
			const float Over = FMath::Max(0.f, Slip * (i == 1 ? 1.f : -1.f));
			const float Bend = FMath::Clamp(Duck + Over * 0.55f, 0.f, 1.f);
			if (!Hip.bDriven) { Hip.Target += Hip.Lo * 0.38f * Bend; }
			if (!Knee.bDriven) { Knee.Target += Knee.Hi * 0.62f * Bend; }
		}
	}
	if (Kick == EKick::Loading || Kick == EKick::Flying)
	{
		Animal->Neck->Target = Animal->Neck->Lo * 0.55f;
		Animal->Skull->Target = Animal->Skull->Hi * 0.35f; // Eyes on the target all the same.
		Animal->Neck->Effort = Animal->Skull->Effort = 1.f;
	}
	// ---- head: the neck carries the slip on, so the head goes furthest.
	Animal->Neck->RollTarget += Slip * 0.30f;
	Animal->Skull->RollTarget -= Slip * 0.14f;
	if (Duck > 0.02f && !Animal->Neck->bDriven)
	{
		Animal->Neck->Target += Animal->Neck->Hi * 0.22f * Duck; // Chin behind the fists.
	}
	// ---- hands: an arm sent out straightens behind its fist, and comes home by itself.
	float Twist = 0.f;
	for (int32 i = 2; i < 4; ++i)
	{
		FJointMotor& Shoulder = *Limbs[i].Upper;
		FJointMotor& Elbow = *Limbs[i].Lower;
		const float Right = i == 3 ? 1.f : -1.f;
		if (IsSpent())
		{
			Shoulder.Effort *= 0.5f;
			Elbow.Effort *= 0.5f;
		}
		const bool bThrown = Shoulder.bDriven && Shoulder.Target < Shoulder.Angle - 0.05f;
		if (Shoulder.bDriven && Shoulder.Target < -0.2f)
		{
			Shoulder.Target = FMath::Max(Shoulder.Target, AimOf(Shoulder));
			// The lead hand is already halfway there: less room to gather speed, so it starts sharper.
			const float Quick = i == 2 ? 1.35f : 1.f;
			Shoulder.Snap = Elbow.Snap = 4.f * Quick;
			Shoulder.Surge = Elbow.Surge = 1.35f * Quick;
			if (!Elbow.bDriven) // Curling it on purpose makes a hook or an uppercut instead.
			{
				Elbow.Target = Elbow.Hi * 0.93f * FMath::SmoothStep(0.04f, 0.4f, -Shoulder.Angle);
				Elbow.Effort = 1.f;
			}
			else // Round the side with a bent arm, not a folded one: a folded one reaches nobody.
			{
				Elbow.Target = FMath::Max(Elbow.Target, Elbow.Hi * 0.42f);
			}
			Twist += Right * FMath::Clamp(-Shoulder.Angle / 0.9f, 0.f, 1.f);
		}
		else if (!Shoulder.bDriven)
		{
			Shoulder.Effort = FMath::Max(Shoulder.Effort, 0.95f); // The guard is held, not hung.
			Elbow.Effort = FMath::Max(Elbow.Effort, 0.95f);
		}
		if (bThrown && Animal->Balance.IsStanding() && !IsSpent())
		{
			// The back foot pushes: a little of the body goes with every punch.
			const float Speed = FMath::Clamp(-Shoulder.Velocity() / 9.f, 0.f, 1.f);
			// Clean: the arm nearly straight, the body coming with it. A flick has none of that.
			const float Straight = FMath::SmoothStep(0.25f, 0.8f, Elbow.bDriven ? 0.62f : Elbow.Angle / FMath::Max(Elbow.Hi, 0.1f));
			const float Coming = FMath::Clamp(0.45f + float(Animal->Trunk.Last()->V | Animal->Forward()) / 160.f, 0.2f, 1.f);
			Elbow.Child->Backing = 7.5f * Straight * Coming * Animal->Balance.Footing * Shoulder.Power;
			for (FAnimalBody* B : Animal->Trunk)
			{
				B->AddForce(Animal->Forward() * B->Part->Mass * 6000.f * Speed * Shoulder.Power);
			}
		}
	}
	// Turning the shoulder in behind the fist, against the other one coming back.
	Animal->MotorOf(*Animal->Trunk.Last())->SideTarget -= Twist * 0.45f;
	// ---- tail: planted hard while it carries the whole animal.
	if (Kick == EKick::Loading || Kick == EKick::Flying)
	{
		for (int32 i = 0; i < Animal->Tail.Num(); ++i)
		{
			Animal->Tail[i]->Effort = 1.f;
			Animal->Tail[i]->Target = i < 2 ? Animal->Tail[i]->Lo * 0.25f : 0.f;
		}
	}
}
