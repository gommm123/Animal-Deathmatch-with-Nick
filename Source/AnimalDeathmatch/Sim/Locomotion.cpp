#include "Sim/Locomotion.h"
#include "Sim/AnimalSim.h"

// ---------------------------------------------------------------- walking

void FGaitController::PoseJoints(float Dt)
{
	float Want = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
	// "In" is away from the camera: to the left of someone facing screen right.
	float Side = (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn)) * Animal->Facing();
	if (!Animal->Balance.IsStanding() && FMath::Abs(Want) > 0.1f && Animal->Health.LegSupport() < 0.4f)
	{
		Crawl(Want, Dt);
		return;
	}
	if (Animal->Run.IsRunning() || Animal->Flight.IsAloft())
	{
		Drive = Strafe = 0.f; // The feet are being run one by one, or are not on the ground at all.
		return;
	}
	if (!Animal->Balance.IsStanding() || Animal->Leap.Stagger > 0.f || Animal->Leap.IsLoading() || Animal->Boxer.Kick != FBoxerController::EKick::None || Animal->Legs.IsBusy())
	{
		Want = 0.f;
		Side = 0.f;
	}
	const float Gallop = Animal->Bulk.LegPace();
	if (Gallop > 0.f || Animal->Bulk.IsSpent() || Animal->Bulk.IsLoading())
	{
		Want = Gallop > 0.f ? 1.f : 0.f; // Flat out one way, or stopping.
		Side = 0.f;
	}
	if (Animal->Boxer.IsBoxer())
	{
		// The slip comes first; keep leaning that way and the feet follow.
		Side *= FMath::SmoothStep(0.7f, 1.f, FMath::Abs(Animal->Boxer.Slip));
	}
	Drive = FMath::FInterpConstantTo(Drive, Want, Dt, 5.f);
	Strafe = FMath::FInterpConstantTo(Strafe, Side, Dt, 6.f);
	const float Amp = FMath::Clamp(FMath::Abs(Drive) + FMath::Abs(Strafe), 0.f, 1.f);
	if (Amp < 0.02f)
	{
		HoldGround();
		return;
	}
	const UAnimalSpecies& S = *Animal->Species;
	const float Dir = FMath::Abs(Drive) > 0.05f ? FMath::Sign(Drive) : 1.f;
	// A limp: hurry off the bad leg, linger on the good one.
	const float Bad = Animal->Balance.Lopsided();
	const bool bOnRight = FMath::Cos(Phase) * Dir > 0.f;
	const float Hurry = 1.f + 0.9f * FMath::Abs(Bad) * (bOnRight == (Bad > 0.f) ? 1.f : -0.35f);
	Phase = FMath::Fmod(Phase + UE_TWO_PI * S.GaitHz * Animal->Tuning.GaitRate * Dir * Hurry * FMath::Max(1.f, Gallop) * Dt + UE_TWO_PI, UE_TWO_PI);
	// Sidestepping is mostly picking the feet up and putting them down again.
	const float Stride = FMath::Max(FMath::Abs(Drive), 0.22f);
	for (const FLimb& L : Animal->Limbs)
	{
		const bool bRight = L.Side == EAnimalSide::Right;
		if (L.Group == EAnimalGroup::Leg)
		{
			StepLimb(L, bRight || S.HopLift > 0.f ? Phase : Phase + UE_PI, Dir, Amp, S.HipSwing * Stride, S.KneeLift, 1.f);
		}
		// Front limbs only join in while they are down on the ground.
		else if (Animal->Balance.Pitch > FMath::DegreesToRadians(-20.f))
		{
			StepLimb(L, bRight ? Phase + UE_PI : Phase, Dir, Amp, S.ShoulderSwing * Stride, S.ElbowLift, -1.f);
		}
	}
	if (Animal->Trunk.Num() > 2) // Long bodies snake along.
	{
		Animal->MotorOf(*Animal->Trunk[1])->SideTarget -= FMath::Sin(Phase) * 0.2f * Amp;
		Animal->MotorOf(*Animal->Trunk.Last())->SideTarget += FMath::Sin(Phase) * 0.2f * Amp;
	}
	if (S.HopLift > 0.f && FMath::Cos(Phase) * Dir > 0.55f && Animal->Clock > NextHop && Animal->FeetPlanted() > 0)
	{
		// Both feet push off together.
		NextHop = Animal->Clock + 0.6f / S.GaitHz;
		for (FAnimalBody& B : Animal->Bodies)
		{
			B.AddImpulse(FVector::UpVector * B.Part->Mass * S.HopLift * Amp * Animal->Health.LegSupport());
		}
	}
	Push();
}

void FGaitController::Crawl(float Want, float Dt)
{
	Drive = Strafe = 0.f;
	Phase = FMath::Fmod(Phase + UE_TWO_PI * 0.8f * Dt, UE_TWO_PI);
	const FVector Way = Animal->Trunk[0]->Forward().GetSafeNormal2D() * FMath::Sign(Want);
	const float Most = 0.3f * Animal->Tuning.WalkSpeed * Animal->Species->WalkSpeedScale;
	Brake(Way, Most);
	for (const FLimb& L : Animal->Limbs)
	{
		if (L.Group != EAnimalGroup::Arm)
		{
			continue;
		}
		// Reach out, set the paw, haul; one after the other.
		const float Beat = FMath::Sin(Phase + (L.Side == EAnimalSide::Right ? UE_PI : 0.f)) * FMath::Sign(Want);
		L.Upper->Target = FMath::DegreesToRadians(-30.f + 45.f * Beat);
		L.Lower->Target = FMath::DegreesToRadians(-20.f + 15.f * Beat);
		L.Upper->Effort = L.Lower->Effort = 1.f;
		const FAnimalBody& Paw = *L.Lower->Child;
		const float Good = Animal->Health.Bearing(L.Group, L.Side);
		if (Beat < 0.f || !(Paw.bGrounded || Paw.Parent->bGrounded))
		{
			continue;
		}
		const float Pace = Most * 1.8f * Good * Beat;
		for (FAnimalBody* B : Animal->Trunk)
		{
			const float Short = Pace - (B->V | Way);
			if (Short > 0.f)
			{
				B->AddForce(Way * FMath::Min(Short * Animal->Species->TotalMass() * 12.f, 60000.f) * Good / Animal->Trunk.Num());
			}
		}
	}
}

/** Standing still means standing still: planted feet soak up the recoil of
    rearing and swinging instead of skating. */
void FGaitController::HoldGround()
{
	if (!Animal->Balance.IsStanding() || Animal->Leap.bLeaping || Animal->Lunging > 0.05f || Animal->Feet.bStriding || Animal->IsTurned() || Animal->FeetPlanted() == 0)
	{
		return;
	}
	if (Animal->Bite.Gripped || Animal->Paws.IsHolding() || Animal->Balance.Footing < 0.6f || Animal->Bulk.IsCharging() || Animal->Bulk.IsSpent())
	{
		return; // Being shoved is another matter.
	}
	for (FAnimalBody* B : Animal->Trunk)
	{
		const FVector V(B->V.X, B->V.Y, 0);
		B->AddForce((-V * B->Part->Mass * 9.f).GetClampedToMaxSize(B->Part->Mass * 700.f));
	}
}

void FGaitController::StepLimb(const FLimb& L, float LimbPhase, float Dir, float Amp, float SwingDeg, float LiftDeg, float Bend)
{
	// A leg that cannot carry takes short steps, puts its foot down in the wrong
	// place, and drags it because it cannot pick it up.
	const float Good = FMath::Min(L.Upper->Hold, L.Lower->Hold) * FMath::Lerp(0.35f, 1.f, L.Lower->Child->Injury.Joint().Force());
	const float Stray = (1.f - Good) * Amp;
	Amp *= FMath::Lerp(0.30f, 1.f, Good);
	LiftDeg *= FMath::Lerp(0.08f, 1.f, Good);
	L.Upper->Target += FMath::Sin(LimbPhase) * FMath::DegreesToRadians(SwingDeg) * Amp + Stray * 0.30f * FMath::Sin(Animal->Clock * 3.7f + LimbPhase * 0.5f);
	L.Upper->SideTarget += Stray * 0.22f * FMath::Sin(Animal->Clock * 2.9f + (L.Side == EAnimalSide::Left ? 2.f : 0.f));
	// A crawler throws the limb out to the side as it brings it forward.
	L.Upper->SideTarget += FMath::DegreesToRadians(Animal->Species->Sprawl) * (L.Side == EAnimalSide::Right ? 1.f : -1.f) * FMath::Max(0.f, -FMath::Cos(LimbPhase) * Dir) * Amp;
	L.Upper->Effort = 1.f;
	L.Lower->Target += FMath::Max(0.f, -FMath::Cos(LimbPhase) * Dir) * FMath::DegreesToRadians(LiftDeg) * Bend * Amp;
	L.Lower->Effort = 1.f;
}

/** Holds the trunk back to a speed along a level direction. */
void FGaitController::Brake(const FVector& Way, float Most)
{
	for (FAnimalBody* B : Animal->Trunk)
	{
		const float Over = (B->V | Way) - Most;
		if (Over > 0.f)
		{
			B->AddForce(-Way * FMath::Min(Over * 9.f, 900.f) * Animal->Species->TotalMass() / Animal->Trunk.Num());
		}
	}
}

/** Traction help, only while feet are planted and only up to walking pace. */
void FGaitController::Push()
{
	const FAnimalTuning& T = Animal->Tuning;
	// Only feet that are down, and can push, push.
	float Right = 0.f;
	float Left = 0.f;
	float Could = 0.f;
	for (const FLimb& L : Animal->Limbs)
	{
		if (L.Lower->Child->bGrounded)
		{
			const float Share = L.Group == EAnimalGroup::Leg ? 1.f : 0.45f;
			Could += Share;
			(L.Side == EAnimalSide::Right ? Right : Left) += Animal->Health.Bearing(L.Group, L.Side) * Share;
		}
	}
	if (Could <= 0.f || T.WalkAssist <= 0.f)
	{
		return;
	}
	const float Legs = FMath::Lerp(0.05f, 1.f, FMath::Clamp((Right + Left) / Could, 0.f, 1.f)) * FMath::Lerp(Animal->Species->HopLift > 0.f ? 0.1f : 0.45f, 1.f, Animal->Health.LegSupport()); // Hopping takes both legs.
	// A thigh that cannot swing sets the length of every stride, whatever the rest can do.
	const float Stride = FMath::Lerp(0.6f, 1.f, FMath::Min(Animal->Limbs[0].Upper->Hold, Animal->Limbs[1].Upper->Hold));
	// With something on the hooks it goes at the pace of what it is dragging.
	const bool bDrags = Animal->Paws.HasHooks() && Animal->Paws.IsHolding();
	const float Pace = T.WalkSpeed * Animal->Species->WalkSpeedScale * Legs * Stride * (bDrags ? 0.45f : 1.f);
	// Backing up is slower, and circling slower still, but both have to work.
	const FVector Goal = Animal->Forward() * Pace * (Drive > 0.f ? Drive : Drive * 0.72f) + Animal->Rightward() * Pace * Strafe * 0.8f;
	// Strong front legs would gallop on past a bad hind one. It hurts: nobody does.
	const float Weakest = FMath::Min(Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Left), Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Right));
	if (Weakest < 0.7f)
	{
		Brake(Goal.GetSafeNormal(), Goal.Size() * 1.25f);
	}
	for (FAnimalBody* B : Animal->Trunk)
	{
		const FVector Gap = Goal - FVector(B->V.X, B->V.Y, 0);
		if ((Gap | Goal) <= 0.0)
		{
			continue;
		}
		const float Stiff = Drive > 0.05f ? 2.6f : 7.f;
		FVector F = (Gap * Animal->Species->TotalMass() * Stiff).GetClampedToMaxSize(90000.f + FMath::Max(0.f, Animal->Species->TotalMass() - 65.f) * 1700.f) * 2.f / Animal->Trunk.Num() * T.WalkAssist * Legs;
		if (bDrags) { F *= 1.7f; }
		if (Animal->Bite.Gripped) // Dig in and haul.
		{
			F *= 1.f + 1.6f * FMath::Min(Animal->Species->JawGrip / 2.7f, 1.f);
		}
		B->AddForce(F);
		// Pushed from one side only, it slews round.
		B->AddTorque(FVector::DownVector * FMath::Clamp(Right - Left, -1.f, 1.f) * F.Size() * 10.f * (FMath::Abs(Drive) > 0.05f ? FMath::Sign(Drive) : 1.f));
	}
}

// ---------------------------------------------------------------- footing

void FFootingReflex::Step(float Dt)
{
	constexpr float Grip = 1.6f;
	constexpr float Glide = 0.1f;
	struct FUse { float Hip = 0.f; float Knee = 0.f; };
	auto Read = [this](EAnimalAction HipUp, EAnimalAction HipDown, EAnimalAction KneeUp, EAnimalAction KneeDown)
	{
		return FUse{ Animal->Command(HipDown) - Animal->Command(HipUp), Animal->Command(KneeDown) - Animal->Command(KneeUp) };
	};
	const FUse Left = Read(EAnimalAction::HipLUp, EAnimalAction::HipLDown, EAnimalAction::KneeLUp, EAnimalAction::KneeLDown);
	const FUse Right = Read(EAnimalAction::HipRUp, EAnimalAction::HipRDown, EAnimalAction::KneeRUp, EAnimalAction::KneeRDown);
	if (Animal->Run.CanRun())
	{
		bStriding = Animal->Run.IsRunning();
		Slack = 0.f;
	}
	else
	{
		bStriding = Left.Hip != 0.f || Left.Knee != 0.f || Right.Hip != 0.f || Right.Knee != 0.f;
	}
	const float Fold = Animal->Boxer.IsBoxer() ? Animal->Boxer.Sink() : Animal->Run.CanRun() ? (Animal->Leap.IsLoading() ? 1.f : 0.f) : Animal->Leap.IsLoading() ? 1.f : (Left.Knee < 0.f ? 0.5f : 0.f) + (Right.Knee < 0.f ? 0.5f : 0.f);
	Slack = FMath::FInterpConstantTo(Slack, Fold, Dt, 7.f);

	const bool bWalking = FMath::Abs(Animal->Gait.Drive) > 0.05f;
	const bool bShuffling = FMath::Abs(Animal->Gait.Strafe) > 0.05f || Animal->IsTurned()
		|| FMath::Abs(FMath::UnwindRadians(Animal->Heading - FAnimalSim::YawOf(*Animal->Trunk[0]))) > 0.3f;
	for (const FLimb& L : Animal->Limbs)
	{
		FAnimalBody& Foot = *L.Lower->Child;
		const bool bLeg = L.Group == EAnimalGroup::Leg;
		const bool bLeft = L.Side == EAnimalSide::Left;
		float F = Foot.Part->Friction;
		if (Animal->Run.IsRunning())
		{
			// FFootworkController gives and takes the ground forces of a running foot itself.
			F = Animal->Run.Feet[(bLeg ? 0 : 2) + (bLeft ? 0 : 1)].bLifted ? 0.02f : 0.22f;
		}
		else if (Animal->Bulk.IsRaised() && bWalking)
		{
			F = 0.45f; // Shuffling forward on two feet with the rest of it in the air.
		}
		else if (Animal->Lunging > 0.1f) // Slide into the blow.
		{
			F = bLeg ? 0.3f : 0.15f;
		}
		else if (bShuffling) // Shuffling round: feet have to slide.
		{
			F = bLeg ? 0.35f : 0.25f;
		}
		else if (bStriding && !bWalking && Animal->Balance.IsStanding())
		{
			const FUse& U = bLeft ? Left : Right;
			const bool bArmUsed = Animal->Command(bLeft ? EAnimalAction::ShoulderLDown : EAnimalAction::ShoulderRDown) + Animal->Command(bLeft ? EAnimalAction::ShoulderLUp : EAnimalAction::ShoulderRUp) > 0.f;
			const bool bDigIn = bLeg ? Slack > 0.75f || ((U.Hip != 0.f || U.Knee != 0.f) && U.Knee >= 0.f) : bArmUsed;
			F = bDigIn ? Grip : Glide;
		}
		// A paw being picked up does not anchor the body. (In the Godot game it did,
		// and a hurt shoulder could stay stuck to the floor.)
		if (!bLeg && !Animal->Run.CanRun() && Animal->Command(bLeft ? EAnimalAction::ShoulderLUp : EAnimalAction::ShoulderRUp) > 0.05f)
		{
			F = Glide;
		}
		// The side of a rolled ankle does not grip like the sole of a foot.
		Foot.Friction = FMath::Lerp(FMath::Min(F, 0.45f), F, Foot.Injury.Joint().Force());
	}
}

// ---------------------------------------------------------------- leaping

namespace
{
	constexpr float LeapPushTime = 0.13f;
	constexpr float LeapCooldown = 0.45f;

	void AimJoint(FJointMotor& M, float Amount, float Dir)
	{
		M.Target = (Dir < 0.f ? M.Lo : M.Hi) * Amount;
		M.Effort = 1.f;
	}
}

void FLeapController::Step(float Dt)
{
	Cooldown = FMath::Max(0.f, Cooldown - Dt);
	Stagger = FMath::Max(0.f, Stagger - Dt);
	TouchTime -= Dt;
	for (const FAnimalBody& B : Animal->Bodies)
	{
		for (const FBodyContact& C : B.Contacts)
		{
			if (C.Other)
			{
				Touch = C.Other;
				TouchTime = 0.6f;
			}
		}
	}
	if (bLeaping)
	{
		Air += Dt;
		// Low leaps skim the ground; they are over when the speed is gone.
		const bool bSpent = (Animal->Trunk.Last()->V | LaunchDir) < LaunchSpeed * 0.4f || Air > 0.7f;
		if (Air > LeapPushTime + 0.1f && bSpent && Animal->IsAnyGrounded())
		{
			bLeaping = false;
			if (!bConnected)
			{
				Stagger = 0.4f;
				Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.4f);
			}
			Animal->Emit(EFightEvent::Landed);
		}
	}
	const bool bHeld = Animal->Command(EAnimalAction::Leap) > 0.5f && !Animal->Bulk.CanCharge() && !Animal->Flight.Has();
	if (bHeld && Cooldown <= 0.f && PushLeft <= 0.f && Animal->Balance.IsStanding())
	{
		bLoading = true;
		Charge = FMath::Min(1.f, Charge + Dt / Animal->Species->LeapChargeTime);
	}
	else if (bLoading)
	{
		bLoading = false;
		// Knocked out, knocked down or called off while crouching is not the same as letting go of the key.
		if (!bHeld && Charge > 0.12f && Animal->Health.IsConscious() && Animal->bControlEnabled && Animal->Commands.bEnabled && Animal->Balance.IsStanding())
		{
			Launch();
		}
		Charge = 0.f;
	}
	if (PushLeft > 0.f)
	{
		PushLeft -= Dt;
		for (FAnimalBody& B : Animal->Bodies)
		{
			B.AddForce(Accel * B.Part->Mass);
		}
	}
}

void FLeapController::Launch()
{
	if (Animal->FeetPlanted() == 0)
	{
		return;
	}
	const UAnimalSpecies& S = *Animal->Species;
	const float Fwd = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
	const float Side = (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn)) * Animal->Facing();
	const bool bAway = Fwd < -0.5f;
	FVector Flat = Animal->Forward() * (bAway ? -1.f : 1.f);
	if (FMath::Abs(Side) > 0.5f)
	{
		Flat = (Flat + Animal->Rightward() * FMath::Sign(Side) * 1.2f).GetSafeNormal();
	}
	// Off one good leg it goes where that leg sends it.
	const float Uneven = Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Right) - Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Left);
	Flat = FQuat(FVector::UpVector, -FMath::Clamp(Uneven, -1.f, 1.f) * 0.45f).RotateVector(Flat);
	float Angle = FMath::DegreesToRadians(S.LeapAngle + 24.f * Animal->Command(EAnimalAction::TorsoUp) - 12.f * Animal->Command(EAnimalAction::TorsoDown));
	if (bAway)
	{
		Angle = FMath::DegreesToRadians(32.f); // Springing away is always a hop.
	}
	const float Speed = S.LeapSpeed * FMath::Lerp(0.4f, 1.f, Charge) * FMath::Lerp(0.12f, 1.f, Animal->Health.LegSupport()) * FMath::Lerp(0.5f, 1.f, Animal->Health.Muscle());
	const FVector V = (Flat * FMath::Cos(Angle) + FVector::UpVector * FMath::Sin(Angle)) * Speed;
	Accel = V / LeapPushTime;
	LaunchDir = Flat;
	LaunchSpeed = FMath::Cos(Angle) * Speed;
	PushLeft = LeapPushTime;
	Cooldown = LeapCooldown;
	Air = 0.f;
	bLeaping = true;
	bConnected = false;
	KickOff(V, bAway);
	Animal->Emit(EFightEvent::Leapt);
}

/** Newton's third law: if what it pushes off from is the opponent, the opponent
    takes the other half. */
void FLeapController::KickOff(const FVector& V, bool bAway)
{
	if (TouchTime <= 0.f || !Touch)
	{
		return;
	}
	if (bAway || Animal->Bite.Gripped || Animal->Paws.IsHolding() || Touch->Frame.GetLocation().Z < Animal->CenterOfMass().Z)
	{
		const FVector J = -V * Animal->Species->TotalMass() * 0.75f;
		Touch->AddImpulse(J * 0.25f);
		Touch->Animal->Trunk.Last()->AddImpulse(J * 0.45f);
		Touch->Animal->Balance.Shake(V.Size() * 0.009f);
		if (bAway)
		{
			Animal->Bite.Release();
			Animal->Paws.ReleaseAll();
			bConnected = true;
		}
	}
}

void FLeapController::PoseJoints()
{
	if (!bLoading && !bLeaping)
	{
		return;
	}
	for (const FLimb& L : Animal->Limbs)
	{
		const bool bLeg = L.Group == EAnimalGroup::Leg;
		if (bLoading)
		{
			AimJoint(*L.Upper, (bLeg ? 0.62f : 0.4f) * Charge, bLeg ? -1.f : 1.f);
			AimJoint(*L.Lower, (bLeg ? 0.72f : 0.34f) * Charge, bLeg ? 1.f : -1.f);
		}
		else if (bLeg)
		{
			AimJoint(*L.Upper, Air < 0.3f ? 0.75f : 0.1f, 1.f);
			AimJoint(*L.Lower, Air < 0.3f ? 0.7f : 0.f, -1.f);
		}
		else if (Animal->Species->bLeapReach)
		{
			AimJoint(*L.Upper, 0.46f, -1.f);
			AimJoint(*L.Lower, 0.12f, -1.f);
		}
	}
}
