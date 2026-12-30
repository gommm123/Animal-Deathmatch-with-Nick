#include "Sim/BeakController.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"

namespace
{
	constexpr float LoadTime = 0.42f;
	constexpr float LeastDraw = 0.13f;
	constexpr float LongestDraw = 1.3f;
	//                                 hook   down   thrust sweep
	constexpr float GoTime[4]     = { 0.26f, 0.30f, 0.20f, 0.34f };
	constexpr float BackLanded[4] = { 0.24f, 0.30f, 0.26f, 0.28f };
	constexpr float BackMissed[4] = { 0.50f, 0.72f, 0.62f, 0.55f }; // A beak in the ground, a neck stretched right out.
	constexpr float PullForce = 62000.f;
	constexpr float TearGap = 42.f;
	constexpr float LongestHold = 1.6f;
}

bool FBeakController::Has() const { return Animal->Species->Beak > 0.f; }

FVector FBeakController::Point() const
{
	return Animal->Head->ToWorld(Animal->Species->Mouth + FVector(16, 0, -9));
}

/** Where it is worth hitting them, for this kind of blow. */
void FBeakController::Aim()
{
	const FAnimalSim* Foe = Animal->Opponent;
	const FVector From = Animal->Neck->Child->Frame.GetLocation();
	if (!Foe)
	{
		Mark = From + Animal->Forward() * 110.f + FVector::DownVector * 40.f;
		return;
	}
	const FAnimalBody* Best = Foe->Trunk.Last();
	float Most = -1e9f;
	for (const FAnimalBody& B : Foe->Bodies)
	{
		const EAnimalGroup G = B.Part->Group;
		if (G == EAnimalGroup::Tail || G == EAnimalGroup::Jaw || B.IsLimb()) { continue; }
		float Worth = G == EAnimalGroup::Neck ? 0.55f : G == EAnimalGroup::Head ? 0.35f : 0.30f;
		if (Kind == EKind::Down) { Worth += B.Com.Z * 0.0012f; }             // Whatever is on top.
		if (Kind == EKind::Thrust && G == EAnimalGroup::Torso) { Worth += 0.2f; } // Straight at the middle of them.
		Worth -= FMath::Max(0.f, float(FVector::Dist(B.Com, From)) - 125.f) / 32.f; // No use aiming past the end of its own neck.
		if (Worth > Most) { Most = Worth; Best = &B; }
	}
	// Ahead of where they are by the time it arrives, and at the skin on this side, not the middle.
	const FVector Core = Best->Com + (Best->V - Animal->Trunk.Last()->V) * 0.10f;
	const float Thick = Best->Part->Shapes[0].Radius;
	Mark = Kind == EKind::Down ? Core + FVector(0, 0, Thick * 0.5) : Core + (From - Core).GetSafeNormal() * Thick * 0.5;
	if (Kind == EKind::Hook) { Mark.Z += Thick * 0.45f; }
}

void FBeakController::Choose()
{
	const float Aside = (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn)) * Animal->Facing();
	if (FMath::Abs(Aside) > 0.4f)
	{
		Kind = EKind::Sweep;
		Side = FMath::Sign(Aside);
	}
	else if (Animal->Command(EAnimalAction::TorsoDown) > 0.4f) { Kind = EKind::Down; }
	else if (Animal->Command(EAnimalAction::TorsoUp) > 0.4f) { Kind = EKind::Thrust; }
	else { Kind = EKind::Hook; }
}

void FBeakController::Step(float Dt)
{
	if (!Has())
	{
		return;
	}
	Time += Dt;
	Rest = FMath::Max(0.f, Rest - Dt);
	Strain = FMath::FInterpTo(Strain, 0.f, Dt, 6.f);
	const bool bUp = Animal->Balance.IsStanding() && Animal->Health.IsConscious();
	const bool bKey = Animal->Command(EAnimalAction::Grab) > 0.5f;
	if (!bUp && Stage != EStage::None)
	{
		if (Stage == EStage::Caught) { LetGo(false); }
		Stage = EStage::None;
	}
	bAsked = bKey && Stage != EStage::Caught && (bAsked || !bWas);
	switch (Stage)
	{
	case EStage::None:
		if (bAsked && bUp && Rest <= 0.f && !Animal->Bite.Gripped && !Animal->Bulk.IsCharging() && !Animal->Bulk.IsSpent())
		{
			Stage = EStage::Drawn;
			Time = Load = 0.f;
			bLanded = bAsked = false;
			Choose();
		}
		break;
	case EStage::Drawn:
		Load = FMath::Min(1.f, Load + Dt / LoadTime);
		if (bKey && Time < LongestDraw)
		{
			Choose(); // It can change its mind until it lets go.
			break;
		}
		if (Time < LeastDraw)
		{
			break;
		}
		Stage = EStage::Going;
		Time = 0.f;
		Aim();
		Animal->Emit(EFightEvent::Swept, Point());
		break;
	case EStage::Going:
	{
		const float Good = Animal->Neck->Power * FMath::Lerp(0.6f, 1.f, Load);
		// Weight behind the point: the neck, and a share of the body leaning after it.
		Animal->Head->Backing = FMath::Max(Animal->Head->Backing, (Kind == EKind::Down ? 7.f : Kind == EKind::Thrust ? 4.f : 5.5f) * Animal->Species->Beak * Good);
		if (Animal->FeetPlanted() > 0)
		{
			const float Step = Kind == EKind::Thrust ? 3600.f : Kind == EKind::Down ? 900.f : 2500.f;
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Animal->Forward() * B->Part->Mass * Step * Good * (bLanded ? 0.2f : 1.f)); }
		}
		if (Time > GoTime[static_cast<int32>(Kind)])
		{
			Stage = EStage::Back;
			Time = 0.f;
			if (!bLanded)
			{
				MissedAt = Animal->Clock;
				Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, Kind == EKind::Thrust ? 0.42f : 0.6f);
				Animal->Emit(EFightEvent::Whiffed, Point());
				Animal->Events->Last().Speed = 1100.f;
			}
		}
		break;
	}
	case EStage::Caught:
		Pull(Dt);
		if (Stage == EStage::Caught && !bKey && Time > 0.18f) { LetGo(false); } // Opened its neck and let them go.
		break;
	case EStage::Back:
		if (Time > (bLanded ? BackLanded : BackMissed)[static_cast<int32>(Kind)])
		{
			Stage = EStage::None;
			Rest = 0.10f;
		}
		break;
	}
	bWas = bKey;
	// Something low is reached by bending over it, not by a longer neck.
	float Want = 0.f;
	if (Stage == EStage::Drawn) { Want = -0.10f * Load; }
	else if (Stage == EStage::Going || Stage == EStage::Caught)
	{
		const FVector At = Stage == EStage::Caught && Prey ? Prey->ToWorld(Spot) : Mark;
		const float Below = float(Animal->Neck->Child->Frame.GetLocation().Z - At.Z);
		Want = FMath::GetMappedRangeValueClamped(FVector2f(40.f, 170.f), FVector2f(0.10f, 0.72f), Below);
		if (Stage == EStage::Caught) { Want *= 0.6f; }
	}
	else if (Stage == EStage::Back && !bLanded && Kind == EKind::Down) { Want = 0.35f; }
	LeanNow = FMath::FInterpConstantTo(LeanNow, Want, Dt, Stage == EStage::Going ? 5.f : 2.2f);
}

void FBeakController::Struck(const FAnimalBody& With, FAnimalBody& On, const FVector& At, float Force)
{
	if (Stage != EStage::Going || (With.Part->Group != EAnimalGroup::Head && With.Part->Group != EAnimalGroup::Jaw) || On.Animal == Animal)
	{
		return;
	}
	const bool bFirst = !bLanded;
	bLanded = true;
	const double FromPoint = FVector::Dist(At, Point());
	if (bFirst && FromPoint < (Kind == EKind::Thrust ? 74.0 : 48.0))
	{
		// It is a point, whatever is behind it: it goes in.
		const float Fast = FMath::Clamp(float(Animal->Head->PreVelocityAt(At).Size()) / 900.f, 0.55f, 1.4f);
		Animal->Combat->Puncture(*Animal, *Animal->Head, On, At, (Kind == EKind::Down ? 15.f : Kind == EKind::Thrust ? 13.f : Kind == EKind::Sweep ? 6.f : 20.f) * Fast);
	}
	if (Kind == EKind::Thrust || Kind == EKind::Sweep || On.Part->Group == EAnimalGroup::Jaw || On.Part->Group == EAnimalGroup::Tail || Animal->Neck->Power < 0.25f || FromPoint > 60.0)
	{
		return;
	}
	// Over the top and behind: the hook has them.
	Prey = &On;
	Spot = On.ToLocal(FMath::Lerp(At, Point(), 0.5));
	Hold = FMath::Lerp(0.65f, 1.f, Load) * FMath::Lerp(0.4f, 1.f, Animal->Neck->Power);
	Stage = EStage::Caught;
	Time = 0.f;
	CaughtAt = Animal->Clock;
	++Catches;
	bFirstPull = true;
	Animal->Emit(EFightEvent::Grabbed, At);
	Animal->Events->Last().Victim = On.Animal->Player;
	Animal->Events->Last().VictimPart = On.Index;
	Animal->Events->Last().Force = 1.f;
}

/** Neck, back and legs, through the hook, into them; and the same into itself. */
void FBeakController::Pull(float Dt)
{
	FAnimalSim& Foe = *Prey->Animal;
	const FVector From = Point();
	const FVector To = Prey->ToWorld(Spot);
	const float Gap = FVector::Dist(From, To);
	const float Good = Animal->Neck->Power;
	if (Gap > TearGap || Good < 0.12f || Foe.Health.bDead || Time > LongestHold)
	{
		LetGo(Gap > TearGap);
		return;
	}
	const float Apart = FMath::Max(Animal->Skull->Separation(), Animal->Neck->Separation());
	const float Whole = FMath::GetMappedRangeValueClamped(FVector2f(2.f, 7.f), FVector2f(1.f, 0.f), Apart);
	const float Share = FAnimalBody::Tie(*Animal->Head, From, *Prey, To, 560.f, 26.f, PullForce * Animal->Species->Beak * Good * Whole);
	Strain = FMath::Max(Strain, FMath::Min(Share, 1.f));
	const bool bFeet = Animal->FeetPlanted() > 0;
	const float Fwd = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
	const float Heavy = FMath::Clamp(Animal->Species->TotalMass() / Foe.Species->TotalMass(), 0.35f, 1.4f);
	if (bFeet)
	{
		// Toward itself, and down: that is what unbalances anything on legs.
		const float Haul = Fwd < -0.3f ? 1.f : 0.45f;
		const FVector Way = (-Animal->Forward() * (Kind == EKind::Down ? 0.45f : 1.f) + FVector::DownVector * (Kind == EKind::Down ? 1.f : 0.35f)).GetSafeNormal();
		if (Kind == EKind::Down && bFirstPull) { Foe.Balance.Shake(5.f * Good * Heavy); }
		bFirstPull = false;
		const FVector F = Way * 42000.f * Animal->Species->Beak * Haul * Good * Whole * Hold;
		Prey->AddForceAt(F, To);
		Animal->Trunk[0]->AddForce(FVector(-F.X, -F.Y, 0) * 0.35f);
		const float Lever = FMath::GetMappedRangeValueClamped(FVector2f(35.f, 130.f), FVector2f(0.4f, 1.15f), float(To.Z));
		Foe.Balance.Shake(Dt * (Kind == EKind::Down ? 26.f : 13.f) * Haul * Good * Hold * Lever * Heavy);
	}
	Hold -= Dt * (0.28f + Foe.Struggle * 2.4f + FMath::Max(0.f, Share - 0.85f) * 1.2f) / FMath::Lerp(0.4f, 1.f, Good);
	Prey->Injury.Bleeding += Dt * 0.05f * FMath::Min(Share, 1.f);
	if (Hold <= 0.f)
	{
		LetGo(Share > 0.7f);
	}
}

void FBeakController::LetGo(bool bTorn)
{
	if (Prey)
	{
		const FVector At = Prey->ToWorld(Spot);
		Animal->Emit(EFightEvent::LostGrip, At);
		Animal->Events->Last().Victim = Prey->Animal->Player;
		Animal->Events->Last().VictimPart = Prey->Index;
		if (bTorn) { Animal->Combat->Puncture(*Animal, *Animal->Head, *Prey, At, 9.f); }
	}
	Prey = nullptr;
	Stage = EStage::Back;
	Time = 0.f;
}

/** How this part would be tilted, nose down, if its joint stood at this angle. */
float FBeakController::PitchOf(const FJointMotor& M, float AtAngle) const
{
	const FVector F = M.Child->Forward();
	const float Now = FMath::Atan2(float(-F.Z), float(F | Animal->Forward()));
	return Now + (AtAngle - M.Angle);
}

void FBeakController::Reach(const FVector& At, float& NeckTo, float& HeadTo) const
{
	const FJointMotor& Neck = *Animal->Neck;
	const FJointMotor& Skull = *Animal->Skull;
	const FVector Base = Neck.Child->Frame.GetLocation();
	const FVector Ahead = Animal->Forward();
	const float L1 = FVector::Dist(Base, Skull.Child->Frame.GetLocation());
	const FVector Tip = Animal->Species->Mouth + FVector(16, 0, -9);
	const float L2 = Tip.Size(), Droop = FMath::Atan2(float(-Tip.Z), float(Tip.X)); // The point hangs below the line of the head.
	const float X = FMath::Max<float>((At - Base) | Ahead, 25.f), Z = float(At.Z - Base.Z);
	const float D = FMath::Clamp(FMath::Sqrt(X * X + Z * Z), FMath::Abs(L1 - L2) + 6.f, L1 + L2 - 2.f);
	const float Line = FMath::Atan2(-Z, X); // Nose down is plus.
	const float A = FMath::Acos(FMath::Clamp((L1 * L1 + D * D - L2 * L2) / (2.f * L1 * D), -1.f, 1.f));
	const float B = FMath::Acos(FMath::Clamp((L2 * L2 + D * D - L1 * L1) / (2.f * L2 * D), -1.f, 1.f));
	// The neck arches over, the head comes down from it.
	const float NeckPitch = Line - A, HeadPitch = Line + B - Droop;
	NeckTo = FMath::Clamp(Neck.Angle + NeckPitch - PitchOf(Neck, Neck.Angle), Neck.Lo, Neck.Hi);
	const float NeckReally = PitchOf(Neck, NeckTo);
	HeadTo = FMath::Clamp(Skull.Angle + (HeadPitch - NeckReally) - (PitchOf(Skull, Skull.Angle) - PitchOf(Neck, Neck.Angle)), Skull.Lo, Skull.Hi);
}

void FBeakController::PoseJoints()
{
	if (!Has() || Stage == EStage::None || Stage == EStage::Back)
	{
		return;
	}
	FJointMotor& Neck = *Animal->Neck;
	FJointMotor& Skull = *Animal->Skull;
	FJointMotor* Chest = Animal->MotorOf(*Animal->Trunk.Last());
	Neck.Effort = Skull.Effort = 1.f;
	if (Stage == EStage::Drawn)
	{
		const float K = FMath::SmoothStep(0.f, 0.8f, Load);
		if (Kind == EKind::Sweep)
		{
			Neck.SideTarget = -Side * 0.75f * K;
			Skull.SideTarget = -Side * 0.40f * K;
			Neck.Target = Neck.Hi * 0.30f * K;
			if (Chest) { Chest->SideTarget -= Side * 0.20f * K; }
			return;
		}
		// Up and back, eyes still on them. A thrust is drawn straight back like a spear.
		Neck.Target = FMath::Lerp(0.f, Kind == EKind::Thrust ? Neck.Lo * 0.55f : Neck.Lo * 0.95f, K);
		Skull.Target = FMath::Lerp(0.f, Kind == EKind::Down ? Skull.Lo * 0.35f : Skull.Hi * 0.42f, K);
		return;
	}
	const float Hard = Animal->Species->Beak * FMath::Lerp(0.6f, 1.f, Load);
	if (Stage == EStage::Going)
	{
		Neck.Surge = Skull.Surge = 1.f + (Kind == EKind::Down ? 1.6f : 0.6f) * Hard;
		Neck.Snap = Kind == EKind::Down ? 5.f : 3.4f;
		Skull.Snap = 5.f;
		if (Kind == EKind::Hook) { Skull.Surge = 1.f + 2.2f * Hard; } // The head is dragged along by the neck and tips back, unless something holds it down.
		if (Kind == EKind::Sweep)
		{
			float N = 0.f, H = 0.f;
			Reach(Mark, N, H);
			Neck.Target = N;
			Skull.Target = H * 0.6f;
			Neck.SideTarget = Side * 0.85f;
			Skull.SideTarget = Side * 0.55f;
			Neck.RollTarget = -Side * 0.2f;
			if (Chest) { Chest->SideTarget += Side * 0.3f; }
			return;
		}
	}
	const FVector At = Stage == EStage::Caught && Prey ? Prey->ToWorld(Spot) - Animal->Forward() * (Kind == EKind::Down ? 20.f : 55.f) - FVector(0, 0, Kind == EKind::Down ? 60.f : 15.f)
		: Mark + (Kind == EKind::Down ? FVector(0, 0, -30) : Kind == EKind::Thrust ? Animal->Forward() * 35.f : FVector(0, 0, -18)); // Through it, not up to it.
	Reach(At, Neck.Target, Skull.Target);
	if (Stage == EStage::Going && Kind == EKind::Hook) { Skull.Target = FMath::Min(Skull.Hi, Skull.Target + 0.35f); }
	if (Stage == EStage::Caught) { Skull.Target = FMath::Lerp(Skull.Target, Skull.Hi * 0.8f, 0.6f); } // Beak tucked in, so that the hook stays behind them.
}
