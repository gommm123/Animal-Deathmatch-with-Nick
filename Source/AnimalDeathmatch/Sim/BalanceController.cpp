#include "Sim/BalanceController.h"
#include "Sim/AnimalSim.h"

namespace
{
	/** How much each limb counts when it cannot carry its weight. */
	float LimbShare(const FLimb& L) { return L.Group == EAnimalGroup::Leg ? 1.f : 0.45f; }
}

FTrunkAngles FBalanceController::TrunkAngles(const FAnimalBody& Body) const
{
	// Worked out from directions, not Euler angles, which fall apart when a
	// rearing animal points straight up.
	FTrunkAngles Out;
	const FVector F = Body.Forward();
	const FVector Ahead = Animal->Forward();
	FVector Right = Animal->Rightward();
	const FVector Level(F.X, F.Y, 0);
	if (Level.Size() > 0.35 && Body.Up().Z > 0.0)
	{
		// Upright: judge lean along its own nose, however far it has yet to turn.
		Out.Yaw = FMath::Atan2(Level | Right, Level | Ahead);
		Right = FVector::UpVector ^ Level.GetSafeNormal();
	}
	const float NoseDown = FMath::Atan2(-F.Z, F | (Right ^ FVector::UpVector));
	Out.Pitch = FMath::UnwindRadians(NoseDown + FMath::DegreesToRadians(Body.Part->RestPitch));
	const FVector FlatRight = (Right - F * (Right | F)).GetSafeNormal();
	const FVector R = Body.Right();
	Out.Roll = -FMath::Atan2((FlatRight ^ R) | F, FlatRight | R);
	return Out;
}

float FBalanceController::TiltError() const
{
	const FTrunkAngles A = TrunkAngles(*Animal->Trunk[0]);
	return FMath::Max(FMath::Abs(A.Pitch - Pitch), FMath::Abs(A.Roll));
}

float FBalanceController::FallError() const
{
	const FTrunkAngles A = TrunkAngles(*Animal->Trunk[0]);
	const float Low = Pitch < -0.1f || RecentRear > 0.f ? FMath::Min(FMath::DegreesToRadians(Animal->Species->RearUp) - (Animal->Species->KickPower > 0.f ? 0.75f : 0.f), Pitch) : 0.f;
	const float Over = FMath::Max(0.f, FMath::Abs(A.Roll) - FMath::Abs(Animal->Boxer.Lean()) * 1.3f); // A slip is not a fall.
	return FMath::Max(FMath::Abs(A.Pitch - FMath::Clamp(A.Pitch, Low, FMath::Max(Pitch, 0.f))), Over * 1.15f);
}

void FBalanceController::Shake(float Force)
{
	Footing = FMath::Max(0.f, Footing - Force * Animal->Tuning.BalanceLossPerForce / Animal->Species->Stability);
}

void FBalanceController::KnockDown(bool bHeard)
{
	// Whoever is on the wing has to come off it first, or the next step finds it standing again and it falls anew, 120 times a second.
	Animal->Flight.Fall();
	if (Posture != EPosture::Down)
	{
		Posture = EPosture::Down;
		DownTimer = Animal->Tuning.DownTime;
		if (bHeard) { Animal->Emit(EFightEvent::Fell); }
	}
}

float FBalanceController::Lopsided() const
{
	const FAnimalHealth& H = Animal->Health;
	return FMath::Clamp(H.Bearing(EAnimalGroup::Leg, EAnimalSide::Left) - H.Bearing(EAnimalGroup::Leg, EAnimalSide::Right)
		+ (Animal->Species->ArmsCarry() ? 0.45f * (H.Bearing(EAnimalGroup::Arm, EAnimalSide::Left) - H.Bearing(EAnimalGroup::Arm, EAnimalSide::Right)) : 0.f), -1.f, 1.f);
}

/** Lost its footing. If a leg gave way it goes down on that side. */
void FBalanceController::Topple()
{
	KnockDown();
	const float Bad = Lopsided();
	float Worst = 1.f;
	for (const FLimb& L : Animal->Limbs)
	{
		if (L.Group == EAnimalGroup::Leg || Animal->Species->ArmsCarry()) { Worst = FMath::Min(Worst, Animal->Health.Bearing(L.Group, L.Side)); }
	}
	if (Worst > 0.6f)
	{
		return;
	}
	DownTimer += 0.25f * (1.f - Worst);
	const FVector Way = Animal->Rightward() * (FMath::Abs(Bad) > 0.15f ? Bad : FMath::Sin(Animal->Clock * 5.f)) * 150.f - FVector::UpVector * 60.f;
	for (FAnimalBody* B : Animal->Trunk)
	{
		B->AddImpulse(Way * B->Part->Mass * (1.f - Worst));
	}
}

void FBalanceController::Step(float Dt)
{
	const FAnimalTuning& T = Animal->Tuning;
	const UAnimalSpecies& S = *Animal->Species;
	const float Want = Animal->Command(EAnimalAction::TorsoUp) * FMath::DegreesToRadians(S.RearUp) + Animal->Command(EAnimalAction::TorsoDown) * FMath::DegreesToRadians(S.LeanDown);
	Pitch = FMath::FInterpConstantTo(Pitch, Want + Animal->Boxer.RockBack() + Animal->Boxer.Bend() + (Want == 0.f ? Animal->Paws.Rise() : 0.f) + Animal->Bulk.Pitch() + Animal->Beak.Lean() + Animal->Legs.Lean() + Animal->Flight.Lean(), Dt, Animal->Legs.Lean() != 0.f || Animal->Flight.Lean() != 0.f || Animal->Boxer.IsKicking() || Animal->Bulk.IsCharging() ? 9.f : Animal->Boxer.IsBoxer() ? 5.5f : Animal->Paws.HasHooks() && Animal->Paws.IsHolding() ? 1.7f : 3.6f);
	RecentRear = Pitch < -0.1f ? 0.6f : RecentRear - Dt;
	if (!Animal->Health.IsConscious())
	{
		KnockDown();
		DownTimer = FMath::Max(DownTimer, 0.35f);
		return;
	}
	if (Animal->Flight.IsAloft())
	{
		// Nothing to stand on and no need of it: the wings hold it as it is.
		Posture = EPosture::Standing;
		Pitch = 0.f;
		Steady = 1.f;
		return;
	}
	if (Animal->Flight.IsTumbling())
	{
		KnockDown();
		return;
	}
	const float Legs = Animal->Health.LegSupport();
	Footing = FMath::FInterpConstantTo(Footing, FMath::Lerp(0.30f, 1.f, Legs), Dt, T.BalanceRecovery);
	Totter(Dt);
	if (Animal->Bite.bRolling)
	{
		return; // Upright means nothing in the middle of a death roll.
	}
	// Feet that skip off the ground for an instant have not lost it.
	Steady = FMath::Max(Support(), Steady - Dt * 3.2f);
	const float Held = Steady;
	const bool bPinned = Animal->Opponent && Animal->Opponent->Paws.IsPinning();
	switch (Posture)
	{
	case EPosture::Standing:
		if (FallError() > FMath::DegreesToRadians(T.FallAngle))
		{
			KnockDown();
		}
		else if (Footing <= 0.02f)
		{
			Topple();
		}
		break;
	case EPosture::Down:
	{
		TimeDown += Dt;
		float Flail = 0.f;
		for (int32 i = 0; i < NumJointActions; ++i)
		{
			Flail += Animal->Command(static_cast<EAnimalAction>(i));
		}
		// Thrashing is what gets it up. Leaning on three keys does half as much.
		Flail = FMath::Max(Animal->Struggle, FMath::Min(Flail, 3.f) * 0.165f);
		DownTimer -= Dt * (1.f + Flail * T.FlailRecovery) * (bPinned ? 0.4f : 1.f);
		if (DownTimer <= 0.f && Animal->IsAnyGrounded())
		{
			Posture = EPosture::Rising;
			Rise = 0.f;
			// Get up facing whichever way the body already points.
			Animal->Heading = FAnimalSim::YawOf(*Animal->Trunk[0]);
		}
		break;
	}
	case EPosture::Rising:
		TimeDown += Dt;
		Rise = FMath::Min(Rise + Dt * (bPinned ? 0.3f : 1.f), 1.f);
		// With bad legs, up on its elbows has to count as up.
		if (TiltError() < 0.4f && Held > FMath::Lerp(0.20f, 0.4f, Legs) && Rise > 0.35f)
		{
			Posture = EPosture::Standing;
			Footing = FMath::Max(Footing, 0.55f);
			TimeDown = 0.f;
			Animal->Emit(EFightEvent::GotUp);
		}
		else if (Rise >= 1.f && TimeDown > 5.f)
		{
			TimeDown = 0.f; // Try again from scratch.
			Posture = EPosture::Down;
			DownTimer = 0.3f;
		}
		break;
	}
	float Righting = 0.f;
	if (Posture == EPosture::Standing)
	{
		Righting = FMath::Lerp(0.25f, 1.f, Footing) * Held;
		if (Animal->Leap.bLeaping) // Cats twist in the air.
		{
			Righting = FMath::Max(Righting, 0.5f);
		}
	}
	else if (Posture == EPosture::Rising)
	{
		Righting = Rise * 1.3f * FMath::Max(Held, Animal->IsAnyGrounded() ? 0.65f : 0.f);
	}
	if (Righting <= 0.f)
	{
		return;
	}
	// Folded legs let the hips drop instead of hanging in mid-air.
	Righting *= FMath::Lerp(1.f, 0.1f, Animal->Boxer.IsBoxer() ? 0.f : Animal->Feet.Slack);
	// Rolling over is done with the back and the front legs; staying up is not.
	Righting *= T.RightingStrength * FMath::Lerp(Posture == EPosture::Rising ? 0.72f : 0.22f, 1.f, Legs) * FMath::Lerp(0.5f, 1.f, Animal->Health.Muscle());
	// Swinging heavy arms down pushes the body up and back; plant and drive
	// through it, or the blow throws the one who threw it.
	const float Brace = ArmEffort();
	if (Brace > 0.f && Posture == EPosture::Standing && !Animal->Leap.bLeaping)
	{
		Righting = FMath::Max(Righting, 0.6f) * (1.f + 0.7f * Brace);
		for (FAnimalBody* B : Animal->Trunk)
		{
			B->AddForce(FVector::DownVector * B->Part->Mass * 1300.f * Brace);
		}
	}
	ApplyRighting(Righting, Dt);
}

/** 0..1: how hard both arms are being thrown about together, up or down. */
float FBalanceController::ArmEffort() const
{
	const FJointMotor& L = *Animal->Limb(EAnimalGroup::Arm, EAnimalSide::Left).Upper;
	const FJointMotor& R = *Animal->Limb(EAnimalGroup::Arm, EAnimalSide::Right).Upper;
	if (!(L.bDriven && R.bDriven) || FMath::Max(L.Angle, R.Angle) > -0.5f)
	{
		return 0.f; // One arm the body can carry by itself.
	}
	return FMath::Clamp(FMath::Max(FMath::Abs(L.Velocity()), FMath::Abs(R.Velocity())) / 5.f, 0.f, 1.f);
}

void FBalanceController::ApplyRighting(float RightingGain, float Dt)
{
	// A dazed animal reels from side to side more than it tips back and forth.
	float Sway = 0.f;
	float Reel = 0.f;
	const float Dizzy = Animal->Health.Dizziness();
	if (Dizzy > 0.05f)
	{
		Sway = FMath::Sin(Animal->Clock * 2.3f) * 0.22f * Dizzy;
		Reel = FMath::Sin(Animal->Clock * 1.7f + 0.8f) * 0.34f * Dizzy;
	}
	// It leans off the leg that will not hold it, onto the good one, and bobs as it
	// catches itself.
	Reel += Lopsided() * (0.22f + 0.12f * FMath::Abs(Animal->Gait.Drive) * (1.f + FMath::Sin(Animal->Gait.Phase))) / FMath::Max(Animal->Species->Stability, 1.f);

	float TotalInertia = 0.f;
	for (const FAnimalBody* B : Animal->Trunk)
	{
		TotalInertia += B->Part->Inertia + B->Part->Mass * 1600.f;
	}
	const float Limit = Animal->Species->RightingTorque * RightingGain / Animal->Trunk.Num();
	const float Off = FMath::Abs(FMath::UnwindRadians(Animal->Heading - FAnimalSim::YawOf(*Animal->Trunk[0])));
	const bool bSpinning = Animal->IsTurned() && Off > 0.25f;
	const bool bBehind = Off > 0.45f && !bSpinning && !Animal->Run.SteersItself();
	const FQuat Yaw(FVector::UpVector, Animal->Heading);
	for (FAnimalBody* B : Animal->Trunk)
	{
		// A runner is not told where to face: its spine and feet settle that.
		const FQuat Facing = Animal->Run.SteersItself() ? FQuat(FVector::UpVector, FAnimalSim::YawOf(*B)) : Yaw;
		FQuat Goal = Facing * FQuat(FVector::RightVector, Pitch + Sway - FMath::DegreesToRadians(B->Part->RestPitch)) * FQuat(FVector::ForwardVector, Reel);
		if (Animal->Boxer.IsBoxer())
		{
			// Slipping leans it over sideways about the line it faces along, more the higher up.
			Goal = FQuat(Animal->Forward(), -Animal->Boxer.Lean() * (B == Animal->Trunk[0] ? 0.55f : 1.f)) * Goal;
		}
		FQuat Err = Goal * B->Frame.GetRotation().Inverse();
		Err.Normalize();
		Err.EnforceShortestArcWith(FQuat::Identity); // Never the long way round.
		const FVector Twist = Err.ToRotationVector();
		const float Kp = FMath::Min(Limit / 0.45f, TotalInertia * 0.06f / (Dt * Dt));
		const float Kd = 1.5f * FMath::Sqrt(Kp * TotalInertia);
		FVector Spin = B->W;
		if (Animal->Run.SteersItself())
		{
			Spin.Z *= FMath::Lerp(0.40f, 0.04f, FMath::Min(1.f, FMath::Abs(Animal->Run.Steer) + (Animal->Run.Speed < 120.f ? 0.8f : 0.f))); // Straight on unless told otherwise.
		}
		B->AddTorque((Twist * Kp).GetClampedToMaxSize(Limit) - (Spin * Kd).GetClampedToMaxSize(Limit));
		if (!bBehind && !bSpinning)
		{
			continue;
		}
		// Shuffle the hips round after the head, or throw them round in a spin.
		const float Way = FMath::Sign(FMath::UnwindRadians(Animal->Heading - FAnimalSim::YawOf(*B)));
		const float Gap = Way * (bSpinning ? 9.f : 3.6f) - B->W.Z;
		const float Cap = Limit * (bSpinning ? 2.5f : 1.4f);
		B->AddTorque(FVector::UpVector * FMath::Clamp(Gap * TotalInertia * 1.6f / (Dt * 60.f), -Cap, Cap));
		if (bSpinning && Animal->Species->FindPart(TEXT("tail_1")) != INDEX_NONE && Animal->Opponent)
		{
			B->AddForce(Animal->TowardOpponent() * B->Part->Mass * 1600.f); // Lean into it, so the tail arrives.
		}
	}
}

/**
 * Weight on a limb that cannot take it. Standing on it wears the footing down
 * slowly, walking on it quickly, and each step onto it lets the knee go.
 */
void FBalanceController::Totter(float Dt)
{
	if (Posture != EPosture::Standing)
	{
		FMemory::Memzero(bWasLoaded);
		return;
	}
	const float Moving = FMath::Clamp(FMath::Abs(Animal->Gait.Drive) + FMath::Abs(Animal->Gait.Strafe) * 0.7f, 0.f, 1.f);
	const float Stability = Animal->Species->Stability;
	float Trouble = 0.f;
	float Arms = 0.f;
	for (int32 i = 0; i < 4; ++i)
	{
		const FLimb& L = Animal->Limbs[i];
		const FAnimalBody& Foot = *L.Lower->Child;
		const bool bArm = L.Group == EAnimalGroup::Arm;
		const float Bearing = Animal->Health.Bearing(L.Group, L.Side);
		if (bArm && Pitch > -0.3f && Foot.bGrounded)
		{
			Arms += 0.5f * Bearing;
		}
		const float Weak = 1.f - Bearing;
		if (Weak < 0.18f || (bArm && (Pitch < -0.3f || !Animal->Species->ArmsCarry()))) // Reared up, the front paws carry nothing.
		{
			continue;
		}
		const bool bOn = Foot.bGrounded || Foot.bPropped;
		const float Share = LimbShare(L);
		Trouble += Share * FMath::Pow(Weak, 1.4f) * (0.44f + 0.62f * Moving) * (bOn ? 1.f : 0.35f);
		if (bOn && !bWasLoaded[i] && Moving > 0.2f)
		{
			Footing = FMath::Max(0.f, Footing - Share * Weak * Weak * 0.16f / Stability);
			L.Lower->Numb = FMath::Max(L.Lower->Numb, 0.16f * Weak * Share);
		}
		bWasLoaded[i] = bOn;
	}
	// Sound front limbs, planted, take over some of what a bad hind leg drops.
	Trouble *= 1.f - 0.62f * Arms * Animal->Species->FrontCarry;
	// Somebody who has only ever had two hops well on one: neck and tail see to that.
	if (Animal->Species->Beak > 0.f) { Trouble *= 0.35f; }
	Footing = FMath::Max(0.f, Footing - Trouble * Dt * Animal->Tuning.BadLegDrain / FMath::Pow(Stability, 0.8f));
}

/** 0..1: how much of the animal is actually standing on something that holds. */
float FBalanceController::Support() const
{
	float S = 0.f;
	for (const FLimb& L : Animal->Limbs)
	{
		const FAnimalBody& Foot = *L.Lower->Child;
		const float Base = L.Group == EAnimalGroup::Leg ? 0.55f : 0.3f;
		if (Foot.bGrounded)
		{
			S += Base * FMath::Lerp(0.10f, 1.f, Animal->Health.Bearing(L.Group, L.Side));
		}
		else if (Foot.Parent->bGrounded) // Down on a knee or an elbow.
		{
			S += Base * 0.6f;
		}
	}
	int32 Props = 0;
	for (const FAnimalBody& B : Animal->Bodies)
	{
		Props += B.bPropped && !B.bGrounded;
	}
	if (Animal->Species->TailStand > 0.f)
	{
		float Sound = 1.f;
		for (const FJointMotor* T : Animal->Tail)
		{
			Sound = FMath::Min(Sound, T->Hold);
			if (T->Child->bGrounded)
			{
				S += Animal->Species->TailStand * Sound; // The third leg, as far as it is still one.
				break;
			}
		}
	}
	return FMath::Clamp(S + FMath::Min(Props, 3) * 0.22f, 0.f, 1.f);
}

void FBalanceController::PoseJoints()
{
	if (Posture == EPosture::Down)
	{
		for (FJointMotor& M : Animal->Motors)
		{
			M.Effort *= 0.35f;
		}
		for (const FLimb& L : Animal->Limbs) // Legs that cannot carry it fold under it.
		{
			const float K = FMath::Lerp(0.02f, 1.f, Animal->Health.Bearing(L.Group, L.Side));
			L.Lower->Effort *= K;
			L.Upper->Effort *= K;
		}
		return;
	}
	if (Animal->Flight.IsAloft())
	{
		return;
	}
	const float Lean = FMath::Clamp(TrunkAngles(*Animal->Trunk[0]).Pitch, -1.2f, 0.7f);
	for (const FLimb& L : Animal->Limbs)
	{
		if (L.Group == EAnimalGroup::Leg)
		{
			L.Upper->Target = FMath::Clamp(-Lean, L.Upper->Lo, L.Upper->Hi);
			L.Upper->Effort = 1.f;
			L.Lower->Effort = 1.f;
		}
	}
}
