#include "Sim/BulkController.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"

namespace
{
	constexpr float LoadTime = 0.55f;
	constexpr float LeastLoad = 0.3f;
	constexpr float LongestRun = 1.7f;
	constexpr float SpentTime = 1.25f;  // Stopping two tons takes this long.
	constexpr float StopTime = 0.5f;    // Less if somebody was there to stop it.
	constexpr float SlamTime = 0.75f;
	constexpr float LeastWind = 0.17f;
	constexpr float LongestWind = 0.6f;
	constexpr float SwingTimeMost = 0.42f;
	constexpr float ShakeHz = 2.3f;
	constexpr float ShakeForce = 0.8f;
	constexpr float FootLoad = 20.f;    // The front of the animal comes down on two forefeet.
}

bool FBulkController::CanCharge() const { return Animal->Species->Charge > 0.f; }
bool FBulkController::CanSwing() const { return Animal->Species->HeadSwing > 0.f; }

float FBulkController::Pitch() const
{
	switch (Charge)
	{
	case ECharge::Loading: return 0.10f * Load; // Head down, weight on the back legs.
	case ECharge::Slamming: return Time < 0.30f ? FMath::DegreesToRadians(Animal->Species->RearUp) : 0.12f;
	default: return 0.f;
	}
}

float FBulkController::TurnShare() const
{
	return IsCharging() ? 0.12f : IsSpent() ? 0.25f : bShaking ? 0.3f : 1.f;
}

float FBulkController::LegPace() const
{
	if (Charge != ECharge::Running)
	{
		return 0.f;
	}
	const float Speed = FMath::Max(0.0, Animal->Trunk[0]->V | Way);
	return FMath::Clamp(Speed / (Animal->Tuning.WalkSpeed * Animal->Species->WalkSpeedScale), 0.9f, 2.1f);
}

float FBulkController::HeadAcross() const
{
	return (Animal->Head->VelocityAt(Animal->Bite.MouthPoint()) - Animal->Trunk.Last()->V) | Animal->Trunk.Last()->Right();
}

void FBulkController::Step(float Dt)
{
	if (CanCharge()) { StepCharge(Dt); }
	if (CanSwing())
	{
		StepSwing(Dt);
		StepShake(Dt);
	}
	if (CanCharge() && Animal->Species->SolidJaw > 0.f)
	{
		// Up on the hind legs and down again: the forefeet arrive with the front half on top of them.
		const bool bUp = Animal->Balance.IsStanding() && Animal->Balance.TrunkAngles(*Animal->Trunk.Last()).Pitch < -0.22f;
		// Coming down starts when it lets itself fall, not when it is level again: whoever lies there is met long before that.
		const bool bFalling = bUp && Animal->Command(EAnimalAction::TorsoUp) < 0.5f && Animal->Trunk.Last()->V.Z < -60.0;
		if (bFalling)
		{
			Raised = 0.f;
			Stomping = 0.30f;
		}
		else if (bUp)
		{
			Trodden = 0.f;
			Raised = 0.06f; // Any longer and the feet are down before they count as coming down.
			Stomping = 0.f;
			// Up there it can be walked forward, over whatever is lying in the way.
			const float Fwd = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
			const float Short = 250.f - float(Animal->Trunk[0]->V | Animal->Forward());
			if (Fwd > 0.3f && Short > 0.f && Animal->FeetPlanted() > 0)
			{
				for (FAnimalBody& B : Animal->Bodies) { B.AddForce(Animal->Forward() * B.Part->Mass * FMath::Min(Short * 9.f, 1900.f)); }
			}
		}
		else if (Raised > 0.f) { Raised -= Dt; Stomping = 0.38f; }
		else { Stomping = FMath::Max(0.f, Stomping - Dt); }
	}
}

void FBulkController::Finish(bool bMissed)
{
	Charge = ECharge::Spent;
	Time = 0.f;
	Load = 0.f;
	if (bMissed)
	{
		MissedAt = Animal->Clock;
		Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.4f);
		Animal->Emit(EFightEvent::Whiffed, Animal->Head->Com);
		Animal->Events->Last().Speed = 1200.f;
	}
}

void FBulkController::StepCharge(float Dt)
{
	const bool bUp = Animal->Balance.IsStanding() && Animal->Health.IsConscious();
	const bool bKey = Animal->Command(EAnimalAction::Leap) > 0.5f;
	const float Legs = Animal->Health.LegSupport();
	Time += Dt;
	switch (Charge)
	{
	case ECharge::None:
		if (bKey && bUp && Animal->Balance.Footing > 0.35f && Legs > 0.3f && !Animal->Bite.Gripped)
		{
			Charge = ECharge::Loading;
			Load = Time = 0.f;
		}
		return;
	case ECharge::Loading:
		if (!bUp || Animal->Bite.Gripped || !Animal->bControlEnabled || !Animal->Commands.bEnabled) // Nobody at the controls any more: it comes to nothing.
		{
			Charge = ECharge::None;
			Load = 0.f;
			return;
		}
		if (bKey)
		{
			Load = FMath::Min(1.f, Load + Dt / LoadTime);
			return;
		}
		if (Load < LeastLoad)
		{
			Charge = ECharge::None;
			return;
		}
		Charge = ECharge::Running;
		Time = 0.f;
		Hardest = 0.f;
		bLanded = false;
		LastCharge = Animal->Clock;
		Way = Animal->Forward();
		Power = FMath::Lerp(0.62f, 1.f, (Load - LeastLoad) / (1.f - LeastLoad)) * FMath::Lerp(0.25f, 1.f, Legs) * FMath::Lerp(0.55f, 1.f, Animal->Health.Muscle());
		Animal->Emit(EFightEvent::Charged);
		return;
	case ECharge::Running:
	case ECharge::Slamming:
	{
		if (!Animal->Health.IsConscious() || Animal->Balance.Posture == EPosture::Down)
		{
			Finish(!bLanded);
			return;
		}
		if (Animal->Bite.Gripped) { bLanded = true; } // Teeth first is still arriving.
		Way = Animal->Forward(); // It can lean on the line a little, no more: see TurnShare.
		const float Speed = Animal->Trunk[0]->V | Way;
		const int32 Feet = Animal->FeetPlanted();
		if (Charge == ECharge::Running && Feet > 0)
		{
			// Four short legs, one long shove. The feet have to be down for it.
			const float Want = Animal->Species->Charge * Power;
			const float Push = FMath::Clamp((Want - Speed) * 4.f, 0.f, 950.f) * FMath::Min(Feet, 3) / 2.f * (bLanded ? 0.35f : 1.f);
			for (FAnimalBody& B : Animal->Bodies)
			{
				B.AddForce(Way * Push * B.Part->Mass);
			}
		}
		const float Mass = Animal->Species->TotalMass();
		const float Behind = Mass * 0.32f * FMath::Clamp(Speed / FMath::Max(Animal->Species->Charge, 1.f), 0.f, 1.f);
		for (FAnimalBody* B : { Animal->Head, Animal->Neck->Child, Animal->Trunk.Last() })
		{
			B->Backing = Behind;
		}
		if (Charge == ECharge::Running && Animal->Species->SolidJaw > 0.f && Animal->Command(EAnimalAction::TorsoUp) > 0.5f && Speed > 170.f && Feet > 0 && Near())
		{
			// Everything it has gathered goes up, and then has to come down somewhere.
			Charge = ECharge::Slamming;
			Time = 0.f;
			for (FAnimalBody& B : Animal->Bodies)
			{
				const bool bFront = B.Part->Group == EAnimalGroup::Arm || &B == Animal->Trunk.Last() || B.Part->Group == EAnimalGroup::Head || B.Part->Group == EAnimalGroup::Neck || B.Part->Group == EAnimalGroup::Jaw;
				B.AddImpulse((FVector::UpVector * (bFront ? 250.f : 70.f) + Way * 150.f) * B.Part->Mass * Power);
			}
			return;
		}
		if (Charge == ECharge::Slamming)
		{
			if (Time < 0.30f)
			{
				for (FAnimalBody& B : Animal->Bodies) { B.AddForce(Way * B.Part->Mass * 700.f); } // Still going forward up there.
			}
			else if (Time - 1.f / 120.f < 0.30f)
			{
				for (FAnimalBody* B : { Animal->Head, Animal->Neck->Child, Animal->Trunk.Last() })
				{
					B->AddImpulse((FVector::DownVector * 230.f + Way * 120.f) * B->Part->Mass * Power); // And down, with the back behind it.
				}
			}
			if (Time > 0.30f && !bLanded)
			{
				for (FAnimalBody* B : { Animal->Head, Animal->Neck->Child, Animal->Trunk.Last() })
				{
					B->AddForce(FVector::DownVector * B->Part->Mass * 2200.f);
					B->Backing = Mass * 0.40f;
				}
			}
			if (Time > SlamTime) { Finish(!bLanded); }
			return;
		}
		const bool bPast = Animal->Opponent && ((Animal->Opponent->TorsoCenter() - Animal->Trunk.Last()->Com) | Way) < -40.0;
		const bool bStopped = Time > 0.45f && Speed < 110.f;
		if (Time > LongestRun || bPast || bStopped || (bLanded && Time > 0.55f && Speed < 230.f))
		{
			Finish(!bLanded);
		}
		return;
	}
	case ECharge::Spent:
	{
		// Heels in, sliding, all that weight still going where it was going.
		for (FAnimalBody* B : Animal->Trunk)
		{
			const FVector V(B->V.X, B->V.Y, 0);
			B->AddForce((-V * B->Part->Mass * 3.2f).GetClampedToMaxSize(B->Part->Mass * 650.f) * (Animal->FeetPlanted() > 0 ? 1.f : 0.f));
		}
		if (Time > (bLanded ? StopTime : SpentTime)) { Charge = ECharge::None; }
		return;
	}
	}
}

/** Close enough that what goes up now comes down on somebody. */
bool FBulkController::Near() const
{
	if (!Animal->Opponent)
	{
		return true;
	}
	double Best = 1e9;
	for (const FAnimalBody& B : Animal->Opponent->Bodies)
	{
		Best = FMath::Min(Best, B.DistanceTo(Animal->Bite.MouthPoint()));
	}
	return Best < 150.0;
}

void FBulkController::StepSwing(float Dt)
{
	const bool bUp = Animal->Balance.IsStanding() && Animal->Health.IsConscious() && !Animal->Bite.Gripped && !IsCharging() && !IsSpent();
	const bool bKey = Animal->Command(EAnimalAction::Grab) > 0.5f;
	SwingRest = FMath::Max(0.f, SwingRest - Dt);
	SwingTime += Dt;
	if (!bUp)
	{
		Swing = ESwing::None;
		return;
	}
	switch (Swing)
	{
	case ESwing::None:
		if (bKey && SwingRest <= 0.f)
		{
			Swing = ESwing::Wound;
			SwingTime = 0.f;
			bSwingHit = false;
			// Drawn back to the side asked for, or away from whichever side they are standing.
			const float Asked = (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn)) * Animal->Facing();
			const float Theirs = Animal->Opponent ? float((Animal->Opponent->TorsoCenter() - Animal->Head->Com) | Animal->Trunk.Last()->Right()) : 0.f;
			SwingSide = FMath::Abs(Asked) > 0.4f ? FMath::Sign(Asked) : FMath::Abs(Theirs) > 25.f ? -FMath::Sign(Theirs) : -SwingSide;
		}
		break;
	case ESwing::Wound:
		if ((!bKey && SwingTime > LeastWind) || SwingTime > LongestWind)
		{
			Swing = ESwing::Going;
			SwingTime = 0.f;
			Hardest = 0.f;
			Animal->Emit(EFightEvent::Swept, Animal->Bite.MouthPoint());
		}
		break;
	case ESwing::Going:
		if (Animal->FeetPlanted() > 0)
		{
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Animal->Forward() * B->Part->Mass * 900.f); } // A step into it.
		}
		if (SwingTime > SwingTimeMost)
		{
			Swing = ESwing::Back;
			SwingTime = 0.f;
			if (!bSwingHit)
			{
				Animal->Emit(EFightEvent::Whiffed, Animal->Bite.MouthPoint());
				Animal->Events->Last().Speed = 1000.f;
			}
		}
		break;
	case ESwing::Back:
		if (SwingTime > 0.26f)
		{
			Swing = ESwing::None;
			SwingRest = 0.14f;
		}
		break;
	}
}

/** Side to side, as hard as the neck can. What tears is up to how fast the head really goes. */
void FBulkController::StepShake(float Dt)
{
	const bool bWant = Animal->Bite.Gripped && Animal->Command(EAnimalAction::Grab) > 0.5f && Animal->Health.IsConscious();
	if (!bWant || bWinded)
	{
		bShaking = false;
		ShakeFuel = FMath::Min(1.f, ShakeFuel + Dt * 0.22f);
		bWinded &= ShakeFuel < 0.45f;
		return;
	}
	if (!bShaking)
	{
		bShaking = true;
		ShakeClock = 0.f;
		ShakeWay = 1.f;
	}
	ShakeFuel -= Dt * 0.55f;
	bWinded = ShakeFuel <= 0.f;
	ShakeClock += Dt;
	const float Before = ShakeWay;
	ShakeWay = FMath::Sin(ShakeClock * UE_TWO_PI * ShakeHz) >= 0.f ? 1.f : -1.f;
	FAnimalBody& Prey = *Animal->Bite.Gripped;
	FAnimalSim& Foe = *Prey.Animal;
	const float Across = FMath::Abs(HeadAcross());
	if (Before != ShakeWay && ShakeClock > 0.1f)
	{
		const float Hard = FMath::Clamp(Across / 380.f, 0.f, 1.35f) * Animal->Species->HeadSwing * FMath::Lerp(0.3f, 1.f, Animal->Jaw->Power);
		if (Hard > 0.22f)
		{
			Animal->Combat->Grind(*Animal, Prey, Animal->Bite.MouthPoint(), ShakeForce * Hard, true);
			Foe.Balance.Shake(2.2f * Hard);
		}
	}
	Animal->Bite.Grip -= Dt * 0.10f; // It costs the hold something too.
}

void FBulkController::Struck(const FAnimalBody& With, float Force)
{
	if (IsCharging() && (!With.IsLimb() || IsSlamming())) { bLanded = true; }
	if (With.Part->Group == EAnimalGroup::Arm && IsStomping()) { Trodden = FMath::Max(Trodden, Force); }
	if (IsSweeping()) { bSwingHit = true; }
	if ((IsSweeping() || IsCharging()) && !With.IsLimb()) { Hardest = FMath::Max(Hardest, Force); }
}

float FBulkController::ShareLeft(const FAnimalBody& With, float Force) const
{
	if (With.Part->Group == EAnimalGroup::Arm && IsStomping())
	{
		return Trodden < Force * 0.5f ? 1.f : 0.3f; // Coming down is one blow. Standing there afterwards is not another.
	}
	if (!(IsSweeping() || IsCharging()) || With.IsLimb() || Hardest < Force * 0.5f)
	{
		return 1.f; // A graze on the way in does not use it up.
	}
	return 0.4f;
}

void FBulkController::PoseJoints()
{
	if (!CanSwing() && !CanCharge())
	{
		return;
	}
	FJointMotor& Neck = *Animal->Neck;
	FJointMotor& Skull = *Animal->Skull;
	FJointMotor& Jaw = *Animal->Jaw;
	// The upper jaw is the head: to open that far, both have to move.
	const float Gape = Animal->Command(EAnimalAction::JawOpen);
	if (Gape > 0.1f && Animal->Balance.Posture != EPosture::Down)
	{
		// Half the gape goes up and half goes down, about a line to the nearest thing worth closing on.
		float Line = 0.f;
		if (Animal->Opponent)
		{
			const FVector From = Neck.Child->Frame.GetLocation();
			const FAnimalBody* At = Animal->Opponent->Trunk.Last();
			for (const FAnimalBody* B : { Animal->Opponent->Trunk[0], Animal->Opponent->Neck->Child })
			{
				if (FVector::Dist2D(B->Com, From) < FVector::Dist2D(At->Com, From) - 20.0) { At = B; }
			}
			Line = FMath::Clamp(FMath::Atan2(float(At->Com.Z - 12.0 - From.Z), FMath::Max<float>(FVector::Dist2D(At->Com, From), 80.f)), -0.6f, 0.45f);
		}
		const float Up = FMath::Max(0.f, FMath::Max(Jaw.Angle, 0.4f) * 0.5f + Line + 0.17f) * Gape;
		if (!Skull.bDriven) { Skull.Target = FMath::Max(-Up * 0.62f, Skull.Lo * 0.92f); Skull.Effort = 1.f; }
		if (!Neck.bDriven) { Neck.Target = FMath::Max(-Up * 0.38f, Neck.Lo * 0.8f); Neck.Effort = 1.f; }
	}
	else if (Animal->Bite.IsArmed()) // Coming down on it, hard.
	{
		if (!Skull.bDriven) { Skull.Target = Skull.Hi * 0.30f; }
		Skull.Effort = Jaw.Effort = 1.f;
		Skull.Surge = 1.5f;
		Jaw.Surge = 1.8f;
		Skull.Snap = Jaw.Snap = 4.f;
	}
	if (Animal->Bite.Gripped && !bShaking && !Jaw.bDriven)
	{
		Jaw.Effort = 0.35f; // Holding, not chewing: full force against something solid only makes it tremble.
	}
	if (Charge == ECharge::Loading || Charge == ECharge::Running)
	{
		if (!Neck.bDriven) { Neck.Target += Neck.Hi * 0.30f; }
		if (!Skull.bDriven && Gape < 0.1f) { Skull.Target += Skull.Hi * 0.10f; }
		Neck.Effort = Skull.Effort = 1.f; // The whole front is one ram.
	}
	if (Raised > 0.f || Charge == ECharge::Slamming)
	{
		for (int32 i = 2; i < 4; ++i)
		{
			FJointMotor& Shoulder = *Animal->Limbs[i].Upper;
			FJointMotor& Knee = *Animal->Limbs[i].Lower;
			if (!Shoulder.bDriven) { Shoulder.Target = Shoulder.Lo * 0.34f; Shoulder.Effort = 1.f; }
			if (!Knee.bDriven) { Knee.Target = Knee.Lo * 0.35f; Knee.Effort = 1.f; }
			if (IsSlamming() && Time > 0.30f) { Knee.Target = 0.f; Knee.Child->Backing = FootLoad * Animal->Health.Muscle(); }
		}
	}
	else if (Stomping > 0.f)
	{
		for (int32 i = 2; i < 4; ++i)
		{
			FJointMotor& Knee = *Animal->Limbs[i].Lower;
			Knee.Target = FMath::Max(Knee.Target, 0.f);
			Animal->Limbs[i].Upper->Effort = Knee.Effort = 1.f;
			Knee.Child->Backing = FootLoad * Animal->Health.Muscle();
			Animal->Limbs[i].Upper->Child->AddForce(FVector::DownVector * Animal->Limbs[i].Upper->Child->Part->Mass * 1500.f); // The leg's own weight and no more: pressed harder it comes off its shoulder.
		}
		Animal->Trunk.Last()->AddForce(FVector::DownVector * Animal->Trunk.Last()->Part->Mass * 1200.f);
	}
	// ---- the head as a hammer on the end of the neck
	const float Muscle = Animal->Species->HeadSwing;
	FJointMotor* Chest = Animal->MotorOf(*Animal->Trunk.Last());
	float Aim = 0.f;
	if (Swing == ESwing::Wound) { Aim = SwingSide; }
	else if (Swing == ESwing::Going) { Aim = -SwingSide; }
	if (bShaking) { Aim = ShakeWay; }
	if (Aim == 0.f)
	{
		return;
	}
	const bool bHard = bShaking || Swing == ESwing::Going;
	Neck.SideTarget = Aim * 0.62f;
	Skull.SideTarget = Aim * 0.50f;
	Neck.RollTarget = -Aim * 0.20f;
	Skull.RollTarget = -Aim * 0.24f;
	if (Chest) { Chest->SideTarget += Aim * (bHard ? 0.20f : 0.14f); }
	Neck.Effort = Skull.Effort = 1.f;
	if (bHard)
	{
		Neck.Surge = Skull.Surge = 1.f + 1.1f * Muscle;
		Neck.Snap = Skull.Snap = 4.f;
		Animal->Head->Backing = FMath::Max(Animal->Head->Backing, 12.f * Muscle * Neck.Power);
		Animal->Jaw->Child->Backing = Animal->Head->Backing;
	}
}
