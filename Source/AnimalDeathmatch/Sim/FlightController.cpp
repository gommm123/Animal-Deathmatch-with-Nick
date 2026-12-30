#include "Sim/FlightController.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"

namespace
{
	constexpr float Gravity = 980.f;
	constexpr float SpringTime = 0.22f;
	constexpr float Top = 0.95f;          // How high the wings go, radians above level, and how low.
	constexpr float Bottom = -0.70f;
	constexpr float DownRate = 9.6f;      // rad/s at full strength.
	constexpr float UpRate = 7.2f;
	constexpr float HeldBeat = 0.36f;     // Holding the key beats by itself, with this pause at the top: steady, but not the best there is.
	constexpr float AirBite = 1.7e-6f;    // Lift as a share of what it can carry, for a wing moving at 1 cm/s straight against the air; it grows with the square.
	constexpr float Ceiling = 560.f;      // From here up the air under the canopy is still, and gives less and less.
	constexpr float Roof = 800.f;
	constexpr float TalonForce = 88000.f;
	constexpr float TalonTear = 46.f;
	constexpr float BuffetTime = 0.44f;

	float SideSign(int32 i) { return i == 1 ? 1.f : -1.f; } // Right is +.
}

void FFlightController::Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
bool FFlightController::Has() const { return Animal->Species->Wings > 0.f; }

float FFlightController::Height() const
{
	double Low = 1e9;
	for (int32 i = 0; i < 2; ++i) { Low = FMath::Min(Low, Animal->Limbs[i].Lower->Child->Tip().Z); }
	return FMath::Min(Low, Animal->Trunk[0]->Com.Z - 20.0);
}

float FFlightController::WingPower() const { return (Wings[0].Good + Wings[1].Good) * 0.5f; }

float FFlightController::Capacity() const
{
	// The worse wing sets most of it: one alone flies nobody.
	const float Worse = FMath::Min(Wings[0].Good, Wings[1].Good);
	return Animal->Species->Wings * FMath::Lerp(Worse, WingPower(), 0.35f) * Animal->Health.Muscle() * FMath::Lerp(0.35f, 1.f, FMath::SmoothStep(0.05f, 0.35f, Breath));
}

float FFlightController::Heft(const FAnimalSim& Foe)
{
	// Anybody whose feet still answer digs them in.
	const float Digs = Foe.Balance.IsStanding() && Foe.Health.IsConscious() && !Foe.Flight.IsAloft()
		? Foe.Balance.Footing * Foe.Health.Muscle() * Foe.Health.LegSupport() * FMath::Clamp(Foe.FeetPlanted() / 2.f, 0.f, 1.f) : 0.f;
	return Foe.Species->TotalMass() * (1.f + 1.7f * Digs);
}

float FFlightController::GripOf(int32 Foot) const
{
	const FAnimalBody& Lower = *Animal->Limbs[Foot].Lower->Child;
	return Lower.Injury.Joint().Force() * FMath::Lerp(0.3f, 1.f, Lower.Injury.Main().Force()) * FMath::Lerp(0.5f, 1.f, Lower.Parent->Injury.Strength());
}

/** Out along the wing as it is held now. */
FVector FFlightController::SpanOf(int32 i) const
{
	const FQuat Body = Animal->Trunk.Last()->Frame.GetRotation() * FQuat(FVector::RightVector, FMath::DegreesToRadians(Animal->Trunk.Last()->Part->RestPitch));
	return Body.RotateVector(FVector(0, SideSign(i) * FMath::Cos(Wings[i].Flap), FMath::Sin(Wings[i].Flap)));
}

/** Where the upper arm, or the hand, belongs: limb pointing out along the wing, its front staying the body's front. */
FQuat FFlightController::PoseOf(int32 i, bool bHand) const
{
	const FQuat Body = Animal->Trunk.Last()->Frame.GetRotation() * FQuat(FVector::RightVector, FMath::DegreesToRadians(Animal->Trunk.Last()->Part->RestPitch));
	const float Out = FMath::Clamp(Wings[i].Spread, 0.f, 1.f);
	// A diving bird draws its elbows in and lets the hands trail; a spread one is nearly straight, the hand a little swept.
	const float Sweep = bHand ? FMath::Lerp(1.35f, 0.18f, Out) : FMath::Lerp(-0.55f, -0.10f, Out);
	const float Droop = bHand && bDown ? 0.10f : bHand ? -0.28f : 0.f; // On the way up the hand hangs behind.
	const float Up = Wings[i].Flap + Droop;
	FVector Along(-FMath::Sin(Sweep) * FMath::Cos(Up), SideSign(i) * FMath::Cos(Sweep) * FMath::Cos(Up), FMath::Sin(Up));
	const FVector Ahead = (FVector::ForwardVector - Along * Along.X).GetSafeNormal(UE_SMALL_NUMBER, FVector::ForwardVector);
	return Body * FRotationMatrix::MakeFromXZ(Ahead, -Along).ToQuat();
}

void FFlightController::ToGround(bool bHard)
{
	State = EState::Ground;
	Time = 0.f;
	LandedAt = Animal->Clock;
	Nose = Bank = 0.f;
	Animal->Heading = FAnimalSim::YawOf(*Animal->Trunk[0]);
	for (FWing& W : Wings) { W.bKnown = false; }
	Animal->Emit(EFightEvent::Landed);
	if (bHard) { Animal->Balance.KnockDown(); }
}

/** Both legs and one great beat. */
void FFlightController::Spring()
{
	State = EState::Springing;
	Time = 0.f;
	Stroke = -1.f;
	bDown = false;
	const float Legs = FMath::Lerp(0.25f, 1.f, Animal->Health.LegSupport());
	const FVector Way = Going.IsNearlyZero() ? FVector::ZeroVector : Going * 150.f;
	for (FAnimalBody& B : Animal->Bodies)
	{
		B.AddImpulse((FVector::UpVector * (IsHolding() ? 150.f : 500.f) + Way) * B.Part->Mass * Legs); // Feet that are full push off nothing.
	}
	Breath = FMath::Max(0.f, Breath - 0.05f);
	Animal->Emit(EFightEvent::Leapt);
}

void FFlightController::Struck(const FAnimalBody& Where, float Force)
{
	if (!Has() || Force < 1.5f)
	{
		return;
	}
	const bool bWing = Where.Part->Group == EAnimalGroup::Arm;
	Grip -= Force * 0.022f;
	if (!IsAloft())
	{
		return;
	}
	// Bones like straws, and nothing to brace against up there.
	Stunned = FMath::Max(Stunned, FMath::Clamp((Force - 2.5f) * (bWing ? 0.11f : 0.07f), 0.f, 0.8f));
	if (Force > (State == EState::Springing ? 3.f : 7.5f))
	{
		Fall();
	}
}

void FFlightController::Fall()
{
	if (IsAloft())
	{
		State = EState::Tumbling;
		Time = 0.f;
		LetGo();
	}
}

void FFlightController::Step(float Dt)
{
	if (!Has())
	{
		return;
	}
	Time += Dt;
	Stunned = FMath::Max(0.f, Stunned - Dt);
	for (int32 i = 0; i < 2; ++i)
	{
		const FLimb& L = Animal->Limbs[2 + i];
		const FInjuryState& Arm = L.Upper->Child->Injury;
		const FInjuryState& Hand = L.Lower->Child->Injury;
		auto Bone = [](const FInjuryState& S) { const EFracture F = S.Main().Fracture; return F == EFracture::None ? 1.f : F == EFracture::Broken ? 0.35f : 0.12f; };
		Wings[i].Good = Arm.Main().Force() * Arm.Joint().Force() * FMath::Lerp(0.25f, 1.f, Hand.Main().Force()) * FMath::Lerp(0.6f, 1.f, Hand.Joint().Force()) * Bone(Arm) * FMath::Lerp(0.4f, 1.f, Bone(Hand));
		Wings[i].Load = FMath::FInterpTo(Wings[i].Load, 0.f, Dt, 14.f);
	}
	const FVector Across = FVector::UpVector ^ Animal->ScreenRight; // Into the screen is minus, toward you plus, as with sidesteps.
	Going = Animal->ScreenRight * (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) + Across * (Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn));
	Going = Going.GetClampedToMaxSize(1.0);
	const bool bAwake = Animal->Health.IsConscious() && !Animal->Health.bDead;
	const bool bBeat = Animal->Command(EAnimalAction::Leap) > 0.5f;
	StepBuffet(Dt);
	StepTalons(Dt);
	switch (State)
	{
	case EState::Ground:
		Breath = FMath::Min(1.f, Breath + Dt * 0.26f);
		Fan = FMath::FInterpTo(Fan, IsBuffeting() ? 1.f : 0.12f, Dt, 6.f);
		if (bBeat && !bWasBeat && bAwake && Animal->Balance.IsStanding() && Animal->FeetPlanted() > 0 && Animal->Clock > LandedAt + 0.45f && WingPower() > 0.12f && !Animal->Bite.Gripped)
		{
			Spring();
		}
		break;
	case EState::Springing:
	case EState::Aloft:
		if (!bAwake)
		{
			Fall();
			break;
		}
		if (State == EState::Springing && Time > SpringTime) { State = EState::Aloft; }
		Beat(Dt);
		HoldWings(Dt);
		Fly(Dt);
		break;
	case EState::Tumbling:
		// Falling, with a wing out here and there.
		HoldWings(Dt);
		if (Animal->IsAnyGrounded() && Time > 0.1f) { ToGround(true); }
		else if (Animal->Opponent && Animal->Opponent->Bite.bRolling) { Time = FMath::Min(Time, 0.5f); } // Nobody catches themselves while they are being whirled round.
		else if (Time > 0.75f && bAwake && Stunned <= 0.f && Height() > 90.f && WingPower() > 0.4f) { State = EState::Aloft; Time = 0.f; Animal->Balance.Footing = FMath::Max(Animal->Balance.Footing, 0.4f); } // Caught itself.
		break;
	}
	bWasBeat = bBeat;
}

// ---------------------------------------------------------------- wings

/** The stroke. Each press is a beat; one that starts when the wings are all the way up catches the most air. */
void FFlightController::Beat(float Dt)
{
	const bool bKey = Animal->Command(EAnimalAction::Leap) > 0.5f && Stunned <= 0.f;
	const float Now = (Wings[0].Flap + Wings[1].Flap) * 0.5f;
	const bool bFresh = bKey && !bWasBeat;
	const bool bAgain = bKey && Animal->Clock > LastBeat + HeldBeat && Now > Top - 0.15f;
	const bool bFirst = State == EState::Springing && Time > 0.05f && Time < 0.12f && !bDown;
	if (!bDown && Now > 0.05f && (bFresh || bAgain || (bFirst && Now > 0.3f)))
	{
		bDown = true;
		LastBeat = Animal->Clock;
		++Beats;
		// Tapped at the top of the stroke it is worth a third more than one that was merely held down.
		Quality = FMath::GetMappedRangeValueClamped(FVector2f(0.1f, Top - 0.1f), FVector2f(0.55f, 1.f), Now) * (bFresh ? 1.f : 0.80f);
		Breath = FMath::Max(0.f, Breath - (IsCarrying() ? 0.055f : 0.027f));
	}
	else if (bDown && Now < Bottom + 0.06f)
	{
		bDown = false;
	}
}

void FFlightController::HoldWings(float Dt)
{
	const bool bLimp = State == EState::Tumbling;
	const float Strength = FMath::Lerp(0.45f, 1.f, FMath::SmoothStep(0.f, 0.3f, Breath)) * FMath::Lerp(0.5f, 1.f, Animal->Health.Muscle());
	// Nose hard down and no beat: wings half shut, like a stooping falcon.
	const float Tuck = IsDiving() && !bDown ? FMath::GetMappedRangeValueClamped(FVector2f(0.55f, 1.0f), FVector2f(0.f, 0.72f), Nose) : 0.f;
	for (int32 i = 0; i < 2; ++i)
	{
		FWing& W = Wings[i];
		const float Good = FMath::Lerp(0.15f, 1.f, W.Good);
		const float Out = bLimp ? 0.55f : FMath::Lerp(1.f, 0.12f, Tuck) * FMath::Lerp(0.55f, 1.f, W.Good);
		W.Spread = FMath::FInterpConstantTo(W.Spread, Out, Dt, State == EState::Springing ? 9.f : 4.5f);
		float To = bDown ? Bottom : Top;
		float Rate = bDown ? DownRate * Strength * Good * (IsCarrying() ? 1.f : 0.86f) : UpRate * Strength * Good;
		const bool bResting = !bDown && Animal->Command(EAnimalAction::Leap) < 0.5f && Animal->Clock > LastBeat + 0.55f;
		if (bResting) { To = 0.20f; Rate = 2.6f; } // Gliding on level wings.
		if (Tuck > 0.05f) { To = 0.28f; Rate = 4.f; }
		if (bLimp) { To = 0.7f * FMath::Sin(Animal->Clock * 9.f + i * 2.f); Rate = 6.f; }
		W.Flap = FMath::FInterpConstantTo(W.Flap, To, Dt, Rate);
		// The muscles, as a torque on arm and hand toward where the stroke is, and the same back on the chest.
		if (Buffet <= 0.f || bLimp) { Muscle(i, PoseOf(i, false), PoseOf(i, true), bLimp ? 0.12f : 1.f); } // StepBuffet has them otherwise.
	}
}

void FFlightController::Muscle(int32 i, const FQuat& ArmTo, const FQuat& HandTo, float Limp)
{
	const float Good = FMath::Lerp(0.15f, 1.f, Wings[i].Good);
	FVector Back = FVector::ZeroVector;
	for (const bool bHand : { false, true })
	{
		FAnimalBody& B = bHand ? *Animal->Limbs[2 + i].Lower->Child : *Animal->Limbs[2 + i].Upper->Child;
		FQuat Err = (bHand ? HandTo : ArmTo) * B.Frame.GetRotation().Inverse();
		Err.Normalize();
		Err.EnforceShortestArcWith(FQuat::Identity);
		const float I = B.Part->Inertia + B.Part->Mass * 900.f;
		const float Kp = I * 2600.f * Limp * Good, Kd = I * 78.f * FMath::Lerp(0.4f, 1.f, Limp);
		const FVector T = (Err.ToRotationVector() * Kp - (B.W - Animal->Trunk.Last()->W) * Kd).GetClampedToMaxSize(4.2e6f * Limp * FMath::Lerp(0.2f, 1.f, Wings[i].Good));
		B.AddTorque(T);
		Back -= T;
	}
	Animal->Trunk.Last()->AddTorque(Back * 0.25f); // The other wing takes up most of it.
}

/** What the air does to one wing, from how that wing really moved since the last step. */
void FFlightController::Air(int32 i, float Dt)
{
	FWing& W = Wings[i];
	const FAnimalBody& Hand = *Animal->Limbs[2 + i].Lower->Child;
	const FVector Shoulder = Animal->Limbs[2 + i].Upper->Child->Frame.GetLocation();
	// The middle of the feathered surface: well outside the wrist.
	const FVector Out = (Hand.ToWorld(FVector(0, 0, -57)) - Shoulder);
	const FVector At = Shoulder + Out * 1.12;
	if (!W.bKnown)
	{
		W.Hand = At;
		W.Air = Animal->Trunk[0]->V;
		W.bKnown = true;
		return;
	}
	W.Air = FMath::Lerp(W.Air, ((At - W.Hand) / Dt).GetClampedToMaxSize(2200.0), 0.45); // Air has some give.
	const FVector V = W.Air;
	W.Hand = At;
	const FVector Along = Out.GetSafeNormal();
	const FQuat Body = Animal->Trunk.Last()->Frame.GetRotation() * FQuat(FVector::RightVector, FMath::DegreesToRadians(Animal->Trunk.Last()->Part->RestPitch));
	const FVector Front = Body.GetAxisX();
	FVector N = (Front ^ Along) * SideSign(i); // Up through the wing.
	N = N.GetSafeNormal(UE_SMALL_NUMBER, FVector::UpVector);
	if (N.Z < 0.0 && Body.GetAxisZ().Z > 0.0) { N = -N; }
	// The leading edge is turned down on the beat, more the faster it wants to go, up when it wants to stop.
	const float Wanted = float(Going.Size());
	const float Twist = bDown ? FMath::Lerp(0.02f, 0.30f, Wanted) : 0.f;
	N = (N * FMath::Cos(Twist) + Front * FMath::Sin(Twist)).GetSafeNormal();
	const FVector Flow = V - Along * (V | Along); // Along the wing it only slides.
	const float Fast = Flow.Size();
	const float Into = Flow | N; // Plus: the wing is moving up against the air.
	// Closed vanes going down, open ones coming up.
	const float Shut = Into < 0.f ? 1.f : 0.10f;
	const float High = 1.f - FMath::SmoothStep(Ceiling, Roof, float(Animal->Trunk[0]->Com.Z));
	const float Area = Animal->Species->Wings * Gravity * AirBite * W.Spread * W.Spread * FMath::Lerp(0.05f, 1.f, W.Good) * FMath::Lerp(0.35f, 1.f, High);
	const float Work = bDown && Into < 0.f ? Quality * FMath::Lerp(0.55f, 1.f, FMath::SmoothStep(0.f, 0.3f, Breath)) * (IsCarrying() ? 1.50f : IsHolding() ? 1.12f : 0.66f) : 1.f;
	FVector F = -N * Area * Shut * Work * Fast * Into * 0.5f;
	F -= Flow * Area * Fast * 0.022f; // And what it costs to push it through the air at all.
	F = F.GetClampedToMaxSize(Animal->Species->Wings * Gravity * (IsCarrying() ? 1.50f : IsHolding() ? 1.15f : 0.75f));
	W.Load = FMath::FInterpTo(W.Load, float(F | N), Dt, 40.f);
	// It reaches the body through the shoulder. Uneven wings tip it over.
	const float M = Animal->Trunk[0]->Part->Mass + Animal->Trunk.Last()->Part->Mass;
	for (FAnimalBody* B : Animal->Trunk) { B->AddForce(F * B->Part->Mass / M); }
	Animal->Trunk.Last()->AddTorque(((Shoulder + Along * 40.f - Animal->Trunk.Last()->Com) ^ F) * 0.10f);
}

void FFlightController::Fly(float Dt)
{
	const float Speed = Animal->Trunk[0]->V.Size();
	const float Up = Animal->Command(EAnimalAction::TorsoUp), Down = Animal->Command(EAnimalAction::TorsoDown);
	// ---- where the nose goes, and the turn
	const float WantNose = Up > 0.3f ? -0.62f * Up : Down > 0.3f ? 1.08f * Down : Going.IsNearlyZero() ? -0.06f : 0.10f;
	Nose = FMath::FInterpConstantTo(Nose, WantNose, Dt, Down > 0.3f ? 3.2f : 3.8f);
	float Turn = 0.f;
	if (!Going.IsNearlyZero())
	{
		const float Off = FMath::UnwindRadians(FMath::Atan2(Going.Y, Going.X) - Animal->Heading);
		const float Rate = FMath::GetMappedRangeValueClamped(FVector2f(100.f, 900.f), FVector2f(3.6f, 2.0f), Speed) * FMath::Lerp(0.3f, 1.f, WingPower()) * (IsHolding() ? 0.6f : 1.f);
		Turn = FMath::Clamp(Off * 3.2f, -Rate, Rate);
	}
	else if (Animal->Opponent && !IsDiving() && Animal->Command(EAnimalAction::Grab) > 0.5f)
	{
		// With its feet out it squares up to what it is reaching for.
		const FVector To = Animal->TowardOpponent();
		Turn = FMath::Clamp(FMath::UnwindRadians(FMath::Atan2(To.Y, To.X) - Animal->Heading) * 2.5f, -1.6f, 1.6f);
	}
	// The better wing carries it round toward the worse one.
	Turn += (Wings[0].Good - Wings[1].Good) * 1.1f;
	Animal->Heading = FMath::UnwindRadians(Animal->Heading + Turn * Dt);
	Bank = FMath::FInterpTo(Bank, FMath::Clamp(Turn * 0.27f * FMath::Clamp(Speed / 400.f, 0.35f, 1.4f), -0.62f, 0.62f) + (Wings[0].Good - Wings[1].Good) * 0.6f, Dt, 6.f);
	Fan = FMath::FInterpTo(Fan, Up > 0.3f ? 1.f : IsDiving() ? 0.05f : 0.45f + FMath::Abs(Bank) * 0.5f, Dt, 7.f);
	Attitude(Dt);
	for (int32 i = 0; i < 2; ++i) { Air(i, Dt); }

	const FVector V = Animal->CenterOfMass().IsZero() ? FVector::ZeroVector : Animal->Trunk[0]->V;
	const FVector Front = Animal->Forward();
	const float Area = WingPower() * (Wings[0].Spread + Wings[1].Spread) * 0.5f;
	const float Mass = Animal->Species->TotalMass();
	FVector F = FVector::ZeroVector;
	// ---- a bird goes where it points: sideways the body and tail bite into the air
	const FVector Level(V.X, V.Y, 0);
	const FVector Slip = Level - Front * (Level | Front);
	F -= Slip * Mass * 2.6f * FMath::Lerp(0.3f, 1.f, Area);
	// ---- forward it slows down by itself, and hard when the nose is up and the tail is out
	const float Fwd = Level | Front;
	F -= Front * Fwd * Mass * (Up > 0.3f ? 2.6f * Area : 0.22f);
	// ---- speed holds it up: the faster it goes the less it sinks
	const float Glide = FMath::Clamp(Fwd / 620.f, 0.f, 1.f);
	const float Sink = FMath::Max(0.f, float(-V.Z));
	if (!IsDiving()) { F += FVector::UpVector * Mass * (Gravity * 0.62f * Glide + Sink * 1.5f) * Area; }
	// ---- falling is turned into going: that is what a dive is for
	if (Nose > 0.2f && Sink > 0.f)
	{
		F += Front * Mass * Sink * 1.25f * FMath::Sin(FMath::Min(Nose, 1.f)) * FMath::Lerp(0.4f, 1.f, Area);
		F += FVector::DownVector * Mass * 520.f * FMath::Clamp((Nose - 0.4f) / 0.6f, 0.f, 1.f);
	}
	if (Up > 0.3f && V.Z < -40.0 && V.Size() > 260.0)
	{
		// Pulling out: the wings come open against all that speed, which bends the way it goes. It takes height to do.
		const float Bite = FMath::Min(float(V.Size()) * 3.4f, 3000.f) * Area * Area * FMath::Clamp(1.2f - Nose, 0.f, 1.f);
		F += FVector::UpVector * Mass * Bite + Front * Mass * Bite * 0.35f;
	}
	const float Fastest = 1150.f;
	if (V.Size() > Fastest) { F -= V.GetSafeNormal() * Mass * (V.Size() - Fastest) * 6.f; }
	for (FAnimalBody* B : Animal->Trunk) { B->AddForce(F / Animal->Trunk.Num()); }
	if (Animal->Clock > LastBeat + 0.75f && !IsHolding()) { Breath = FMath::Min(1.f, Breath + Dt * 0.06f); } // Only a glide is a rest.

	// ---- coming down
	Animal->Balance.Footing = FMath::Min(1.f, Animal->Balance.Footing + Dt * 0.5f);
	if (Animal->Balance.Footing <= 0.02f && Time > 0.5f) // Hauled at, bitten and thrown about: up here that ends the flight.
	{
		Fall();
		return;
	}
	if (State == EState::Aloft && Time > 0.35f && Animal->Clock > LastBeat + 0.16f)
	{
		bool bFeet = false, bBody = false;
		for (const FAnimalBody& B : Animal->Bodies)
		{
			bFeet |= B.bGrounded && B.Part->Group == EAnimalGroup::Leg;
			bBody |= B.bGrounded && B.Part->Group != EAnimalGroup::Leg && B.Part->Group != EAnimalGroup::Tail && B.Part->Group != EAnimalGroup::Arm;
		}
		if (bFeet || bBody)
		{
			// On its feet and slowly, or it goes over them.
			ToGround(bBody || Animal->Trunk[0]->PreV.Z < -640.0 || Nose > 0.6f || Level.Size() > 720.0);
		}
	}
}

/** The body is held in the air as it is on the ground, by a torque of limited strength. */
void FFlightController::Attitude(float Dt)
{
	const float Strength = FMath::Lerp(0.25f, 1.f, WingPower()) * (Stunned > 0.f ? 0.25f : 1.f);
	const FQuat Facing = FQuat(FVector::UpVector, Animal->Heading) * FQuat(FVector::ForwardVector, Bank);
	for (FAnimalBody* B : Animal->Trunk)
	{
		FQuat Err = Facing * FQuat(FVector::RightVector, Nose - FMath::DegreesToRadians(B->Part->RestPitch)) * B->Frame.GetRotation().Inverse();
		Err.Normalize();
		Err.EnforceShortestArcWith(FQuat::Identity);
		const float I = B->Part->Inertia + B->Part->Mass * 1500.f;
		const float Limit = Animal->Species->RightingTorque * 0.9f * Strength;
		B->AddTorque((Err.ToRotationVector() * I * 420.f).GetClampedToMaxSize(Limit) - (B->W * I * 34.f).GetClampedToMaxSize(Limit));
	}
}

/** Both wings brought round to the front, hard. Contact does the hurting; the wind they make does the rest. */
void FFlightController::StepBuffet(float Dt)
{
	const bool bKey = Animal->Command(EAnimalAction::TailUp) > 0.5f;
	BuffetRest = FMath::Max(0.f, BuffetRest - Dt);
	if (IsTumbling() || !Animal->Health.IsConscious()) { Buffet = 0.f; }
	if (Buffet > 0.f)
	{
		Buffet = FMath::Max(0.f, Buffet - Dt);
		const float K = 1.f - Buffet / BuffetTime;
		FAnimalSim* Foe = Animal->Opponent;
		if (State == EState::Ground && K > 0.30f && K < 0.85f && Animal->FeetPlanted() > 0)
		{
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Animal->Forward() * B->Part->Mass * 1900.f * Animal->Health.LegSupport()); } // The legs hold it against its own wings.
		}
		if (Foe && K > 0.35f && K < 0.85f)
		{
			const FVector To = Foe->Trunk.Last()->Com - Animal->Trunk.Last()->Com;
			const float Ahead = To | Animal->Forward();
			if (Ahead > 0.f && To.Size() < 260.0)
			{
				const float Wind = WingPower() * FMath::GetMappedRangeValueClamped(FVector2f(120.f, 260.f), FVector2f(1.f, 0.f), float(To.Size()));
				for (FAnimalBody& B : Foe->Bodies) { B.AddForce((Animal->Forward() + FVector(0, 0, 0.1)) * Wind * 62000.f * B.Part->Mass / Foe->Species->TotalMass()); }
				Foe->Balance.Shake(Dt * 26.f * Wind);
			}
		}
		// Out and back, then round to the front as fast as they will go.
		const float Round = K < 0.35f ? -0.45f * (K / 0.35f) : FMath::Lerp(-0.45f, 1.72f, FMath::Min(1.f, (K - 0.35f) / 0.45f)); // From straight out to the side, forward and together.
		const FQuat Level(FVector::UpVector, Animal->Heading);
		// At the height of whatever of the other one is nearest.
		const FVector Mine = Animal->Trunk.Last()->Com;
		const FVector ToFoe = !Foe ? FVector(100, 0, 0) : (FVector::Dist2D(Foe->Head->Com, Mine) < FVector::Dist2D(Foe->Trunk.Last()->Com, Mine) ? Foe->Head->Com : Foe->Trunk.Last()->Com) - Mine;
		const float Aim = FMath::Clamp(FMath::Atan2(float(ToFoe.Z), FMath::Max(80.f, float(ToFoe.Size2D()))), -0.75f, 0.45f);
		for (int32 i = 0; i < 2; ++i)
		{
			auto Pose = [&](float Ahead, float Up)
			{
				const FVector Along(FMath::Sin(Ahead) * FMath::Cos(Up), SideSign(i) * FMath::Cos(Ahead) * FMath::Cos(Up), FMath::Sin(Up));
				return Level * FRotationMatrix::MakeFromXZ((FVector::ForwardVector * FMath::Cos(Ahead) + FVector(0, -SideSign(i), 0) * FMath::Sin(Ahead)).GetSafeNormal(), -Along).ToQuat();
			};
			Muscle(i, Pose(Round, Aim * 0.8f + 0.06f), Pose(Round * 1.06f, Aim), 1.f);
			Animal->Limbs[2 + i].Lower->Child->Backing = 4.5f * WingPower();
		}
	}
	else if (bKey && !bWasBuffet && BuffetRest <= 0.f && WingPower() > 0.15f && Animal->Health.IsConscious() && (State == EState::Ground ? Animal->Balance.IsStanding() : State == EState::Aloft))
	{
		Buffet = BuffetTime;
		BuffetRest = 0.62f;
		if (State == EState::Ground) { for (FAnimalBody* B : Animal->Trunk) { B->AddImpulse(Animal->Forward() * B->Part->Mass * 190.f); } } // Into it.
		Breath = FMath::Max(0.f, Breath - 0.05f);
		Animal->Emit(EFightEvent::Swept, Animal->Trunk.Last()->Com);
	}
	bWasBuffet = bKey;
}

// ---------------------------------------------------------------- talons

void FFlightController::LetGo()
{
	if (IsCarrying() && !Held()->Animal->Flight.IsAloft()) // Another eagle that gets loose up here simply flies on.
	{
		FAnimalSim& Foe = *Held()->Animal;
		Foe.DroppedUntil = Foe.Clock + 1.6f;
		Foe.bDropPaid = false;
		Foe.Balance.KnockDown();
	}
	for (FTalon& T : Talons)
	{
		if (T.Part)
		{
			Animal->Emit(EFightEvent::LostGrip, T.Part->ToWorld(T.Spot));
			Animal->Events->Last().Victim = T.Part->Animal->Player;
			Animal->Events->Last().VictimPart = T.Part->Index;
			LostAt = Animal->Clock;
		}
		T.Part = nullptr;
		T.Rest = 0.45f;
	}
	Clear = 0.f;
}

void FFlightController::StepTalons(float Dt)
{
	const bool bWant = Animal->Command(EAnimalAction::Grab) > 0.5f && Animal->Health.IsConscious() && Animal->Opponent && !Animal->Opponent->Health.bDead;
	for (FTalon& T : Talons) { T.Rest = FMath::Max(0.f, T.Rest - Dt); }
	Maul = FMath::Max(0.f, Maul - Dt);
	if (!bWant)
	{
		if (IsHolding()) { LetGo(); }
		else if (Reached > 0.f && IsAloft())
		{
			MissedAt = Animal->Clock; // Feet out, and nothing in them.
		}
		Reached = -1.f;
		Grip = FMath::Min(1.f, Grip + Dt);
		return;
	}
	Reached = FMath::Max(0.f, Reached) + Dt;
	const bool bWasHolding = IsHolding();
	for (int32 i = 0; i < 2; ++i)
	{
		FTalon& T = Talons[i];
		FAnimalBody& Foot = *Animal->Limbs[i].Lower->Child;
		if (T.Part || T.Rest > 0.f || GripOf(i) < 0.18f)
		{
			continue;
		}
		for (const FBodyContact& C : Foot.Contacts)
		{
			if (!C.Other || C.Other->Animal == Animal || C.Other->Part->Group == EAnimalGroup::Jaw || C.Other->Part->Group == EAnimalGroup::Tail || (C.Tag != EAnimalShapeTag::Foot && C.Tag != EAnimalShapeTag::Claw))
			{
				continue;
			}
			T.Part = C.Other;
			T.Spot = C.Other->ToLocal(C.Position);
			++Catches;
			Animal->Emit(EFightEvent::Grabbed, C.Position);
			Animal->Events->Last().Victim = C.Other->Animal->Player;
			Animal->Events->Last().VictimPart = C.Other->Index;
			Animal->Events->Last().Force = 1.f;
			const float Fast = FMath::Clamp(float((Foot.PreVelocityAt(C.Position) - C.Other->PreVelocityAt(C.Position)).Size()) / 700.f, 0.3f, 1.5f);
			Animal->Combat->Puncture(*Animal, Foot, *C.Other, C.Position, 11.f * Fast * GripOf(i) * FMath::Clamp((Animal->Clock - LostAt) / 2.5f, 0.25f, 1.f)); // Back into the same holes does less.
			break;
		}
	}
	if (!IsHolding())
	{
		Clear = 0.f;
		return;
	}
	if (!bWasHolding) { Grip = 1.f; Maul = 0.3f; }
	FAnimalSim& Foe = *Held()->Animal;
	// Hanging: nothing of it down, or only a toe or a tail still dragging.
	const bool bUp = Foe.FeetPlanted() <= 1 && (!Foe.IsAnyGrounded() || (IsAloft() && Held()->Com.Z > Held()->Part->RestLocation.Z + 70.0));
	Clear = bUp ? Clear + Dt : 0.f;
	// Whoever still has feet on the ground hangs on to it.
	const float Dug = (Heft(Foe) / Foe.Species->TotalMass() - 1.f);
	if (!bUp && Dug > 0.02f)
	{
		for (FAnimalBody* B : Foe.Trunk) { B->AddForce(FVector::DownVector * Foe.Species->TotalMass() * Gravity * Dug * FMath::Clamp(float(B->V.Z) / 40.f, 0.f, 1.f) / Foe.Trunk.Num()); }
	}
	float Best = 0.f;
	for (int32 i = 0; i < 2; ++i)
	{
		FTalon& T = Talons[i];
		if (!T.Part) { continue; }
		FAnimalBody& Foot = *Animal->Limbs[i].Lower->Child;
		const FVector To = T.Part->ToWorld(T.Spot);
		const FVector From = Foot.ToWorld(FVector(10, 0, -35));
		// A leg that is being pulled out of itself pulls less.
		const float Good = GripOf(i) * FMath::GetMappedRangeValueClamped(FVector2f(2.5f, 8.f), FVector2f(1.f, 0.15f), FMath::Max(Animal->Limbs[i].Lower->Separation(), Animal->Limbs[i].Upper->Separation()));
		Best = FMath::Max(Best, Good);
		if (FVector::Dist(From, To) > TalonTear || GripOf(i) < 0.12f)
		{
			Animal->Combat->Puncture(*Animal, Foot, *T.Part, To, 9.f); // Out the hard way.
			T.Part = nullptr;
			T.Rest = 0.5f;
			LostAt = Animal->Clock;
			continue;
		}
		// The foot closes on it, and the weight hangs from the body, not from a shin that weighs a kilo.
		FAnimalBody::Tie(Foot, From, *T.Part, To, 520.f, 24.f, 26000.f * Good);
		const FVector Under = Animal->Trunk[0]->Com - Animal->Trunk[0]->Up() * 46.f + Animal->Rightward() * (i == 0 ? -9.f : 9.f);
		FAnimalBody::Tie(*Animal->Trunk[0], Under, *T.Part, To, 420.f, 26.f, TalonForce * Good * (T.Part->Part->Group == EAnimalGroup::Arm || T.Part->Part->Group == EAnimalGroup::Leg ? 0.6f : 1.f)); // A limb slides through them.
	}
	if (!IsHolding()) { return; }
	if (bUp && IsDiving())
	{
		// Going down with it: whatever meets the ground first has both of them on top of it.
		if (Foe.Clock > Foe.DroppedUntil) { Foe.bDropPaid = false; }
		Foe.DroppedUntil = Foe.Clock + 0.25f;
	}
	Grip -= Dt * (0.05f + Foe.Struggle * (bUp ? 0.42f : 0.62f)) / FMath::Lerp(0.25f, 1.f, Best);
	Foe.Balance.Shake(Dt * (IsAloft() ? 7.f : 3.f));
	if (Grip <= 0.f)
	{
		LetGo();
		return;
	}
	// Tearing at what it has under it: one foot, then the other.
	if (Maul <= 0.f && Animal->Command(EAnimalAction::TorsoDown) > 0.5f && !bUp)
	{
		Maul = 0.34f;
		const int32 i = Talons[1].Part && (!Talons[0].Part || FMath::Fmod(Animal->Clock, 0.68f) < 0.34f) ? 1 : 0;
		if (FTalon& T = Talons[i]; T.Part)
		{
			const FVector To = T.Part->ToWorld(T.Spot);
			Animal->Combat->Puncture(*Animal, *Animal->Limbs[i].Lower->Child, *T.Part, To, 7.5f * GripOf(i));
			T.Part->AddImpulseAt((FVector::UpVector * 0.4 - Animal->Forward()) * 900.f, To);
			Foe.Balance.Shake(1.6f);
		}
	}
}

// ---------------------------------------------------------------- limbs

void FFlightController::PoseJoints()
{
	if (!Has())
	{
		return;
	}
	const bool bAir = IsAloft() || IsTumbling();
	if (bAir)
	{
		for (int32 i = 2; i < 4; ++i)
		{
			Animal->Limbs[i].Upper->Effort = Animal->Limbs[i].Lower->Effort = 0.f; // HoldWings has them.
		}
	}
	else if (Buffet > 0.f)
	{
		for (int32 i = 2; i < 4; ++i)
		{
			Animal->Limbs[i].Upper->Effort = Animal->Limbs[i].Lower->Effort = 0.f; // StepBuffet swings them.
		}
	}
	for (FWing& W : Wings)
	{
		if (!bAir)
		{
			W.Spread = FMath::FInterpTo(W.Spread, Buffet > 0.f ? 1.f : 0.f, 1.f / 120.f, 8.f);
			W.Flap = FMath::FInterpTo(W.Flap, 0.45f, 1.f / 120.f, 5.f);
		}
	}
	if (!IsAloft())
	{
		return;
	}
	// ---- legs: trailing in flight, down to land, and thrown out in front to seize
	const bool bSeize = Animal->Command(EAnimalAction::Grab) > 0.5f;
	const bool bLanding = !bSeize && Height() < 75.f && Animal->Trunk[0]->V.Z < 20.0 && Nose < 0.3f;
	for (int32 i = 0; i < 2; ++i)
	{
		FJointMotor& Hip = *Animal->Limbs[i].Upper;
		FJointMotor& Ankle = *Animal->Limbs[i].Lower;
		Hip.Effort = Ankle.Effort = 1.f;
		if (IsHolding())
		{
			Hip.Target = -0.15f;
			Ankle.Target = 0.10f;
		}
		else if (bSeize && Animal->Opponent)
		{
			// The feet go to the nearest thing worth having hold of, wherever the body is pointing.
			const FVector From = Hip.Child->Frame.GetLocation();
			const FAnimalBody* At = Animal->Opponent->Trunk.Last();
			for (const FAnimalBody* B : { Animal->Opponent->Trunk[0], Animal->Opponent->Neck->Child })
			{
				if (FVector::Dist(B->Com, From) < FVector::Dist(At->Com, From) - 12.0) { At = B; }
			}
			const FVector To = (At->Com - From).GetSafeNormal();
			const FVector Down = -Hip.Child->Up();
			const float Now = FMath::Atan2(float(Down | Animal->Trunk[0]->Forward()), float(-(Down | Animal->Trunk[0]->Up())));
			const float Want = FMath::Atan2(float(To | Animal->Trunk[0]->Forward()), float(-(To | Animal->Trunk[0]->Up())));
			Hip.Target = FMath::Clamp(Hip.Angle - FMath::UnwindRadians(Want - Now), Hip.Lo, Hip.Hi);
			Ankle.Target = Ankle.Lo * 0.4f;
			Hip.Snap = Ankle.Snap = 3.f;
			// A stooping eagle is all behind its feet.
			const float Falling = FMath::Clamp(float(Animal->Trunk[0]->V.Size()) / 900.f, 0.f, 1.f);
			Ankle.Child->Backing = Animal->Species->TotalMass() * 0.55f * Falling;
		}
		else if (bLanding || State == EState::Springing)
		{
			Hip.Target = Hip.Lo * 0.12f;
			Ankle.Target = 0.f;
		}
		else
		{
			Hip.Target = Hip.Hi * 0.9f;
			Ankle.Target = Ankle.Lo * 0.7f;
		}
	}
	// Head level whatever the body does.
	if (!Animal->Neck->bDriven) { Animal->Neck->Target = FMath::Clamp(0.55f - Nose * 0.8f, Animal->Neck->Lo, Animal->Neck->Hi); Animal->Neck->Effort = 1.f; }
	if (!Animal->Skull->bDriven) { Animal->Skull->Target = FMath::Clamp(-0.1f - Nose * 0.2f, Animal->Skull->Lo, Animal->Skull->Hi); }
	for (FJointMotor* T : Animal->Tail)
	{
		T->Target = FMath::Clamp(-Nose * 0.25f, T->Lo, T->Hi);
		T->Effort = 1.f;
	}
}
