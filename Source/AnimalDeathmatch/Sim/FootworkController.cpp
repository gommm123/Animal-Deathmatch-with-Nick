#include "Sim/FootworkController.h"
#include "Sim/AnimalSim.h"

namespace
{
	struct FKeys { EAnimalAction Forward, Back, Out, In; };
	constexpr FKeys Keys[4] = {
		{ EAnimalAction::HipLUp, EAnimalAction::HipLDown, EAnimalAction::KneeLUp, EAnimalAction::KneeLDown },
		{ EAnimalAction::HipRUp, EAnimalAction::HipRDown, EAnimalAction::KneeRUp, EAnimalAction::KneeRDown },
		{ EAnimalAction::ShoulderLUp, EAnimalAction::ShoulderLDown, EAnimalAction::ElbowLUp, EAnimalAction::ElbowLDown },
		{ EAnimalAction::ShoulderRUp, EAnimalAction::ShoulderRDown, EAnimalAction::ElbowRUp, EAnimalAction::ElbowRDown },
	};
	constexpr float ReachAngle = 0.62f;  // Radians ahead of its rest that counts as a full reach.
	constexpr float SpentAngle = 0.52f;  // And behind it, where the stroke has nothing left.
	constexpr float OutAngle = 0.36f;
	constexpr float FadeAfter = 0.5f;    // Seconds of leaving the feet alone.
	constexpr float Rubber = 1.05f;      // Grip of a pad on stone.
	constexpr float G = 980.f;

	FVector Flat(const FVector& V) { return FVector(V.X, V.Y, 0).GetSafeNormal(); }
}

bool FFootworkController::CanRun() const
{
	return Animal->Species->Footwork > 0.f;
}

void FFootworkController::Stride(FAnimalSim& Animal, EGait Gait, float Phase, float Good, bool bRightLead)
{
	// Hind left, hind right, front left, front right.
	static constexpr float Offsets[2][4] = { { 0.f, 0.5f, 0.5f, 0.f }, { 0.f, 0.14f, 0.50f, 0.64f } };
	for (int32 i = 0; i < 4; ++i)
	{
		// A gallop leans into the turn it leads with.
		const float P = FMath::Frac(Phase + Offsets[static_cast<int32>(Gait)][bRightLead ? i ^ 1 : i]);
		// Reach out for less than half the time, then shove. A poor runner shoves too soon.
		const float Reach = FMath::Lerp(0.12f, 0.44f, Good);
		if (P < Reach)
		{
			Animal.Commands[Keys[i].Forward] = 1.f;
		}
		else if (P < Reach + 0.44f)
		{
			Animal.Commands[Keys[i].Back] = 1.f;
		}
	}
}

void FFootworkController::Step(float Dt)
{
	if (!CanRun())
	{
		return;
	}
	const FAnimalBody& Hips = *Animal->Trunk[0];
	const FVector V(Hips.V.X, Hips.V.Y, 0);
	Speed = V.Size();
	Accel = FMath::FInterpTo(Accel, (Speed - LastSpeed) / Dt, Dt, 8.f);
	LastSpeed = Speed;
	TurnRate = FMath::FInterpTo(TurnRate, float(Hips.W.Z), Dt, 12.f);

	bool bUsed = false;
	for (const FKeys& K : Keys)
	{
		bUsed |= Animal->Command(K.Forward) + Animal->Command(K.Back) + Animal->Command(K.Out) + Animal->Command(K.In) > 0.3f;
	}
	const bool bAble = Animal->Balance.IsStanding() && Animal->Health.IsConscious() && !Animal->Leap.IsLoading();
	Freedom = bUsed && bAble ? 1.f : bAble ? FMath::Max(0.f, Freedom - Dt / FadeAfter) : 0.f;
	const float Want = IsRunning() ? Animal->Command(EAnimalAction::StepOut) - Animal->Command(EAnimalAction::StepIn) : 0.f;
	Steer = FMath::FInterpConstantTo(Steer, Want, Dt, 7.f);
	if (!IsRunning())
	{
		for (FRunningFoot& F : Feet) { F = FRunningFoot(); }
		Efficiency = FMath::FInterpTo(Efficiency, 0.f, Dt, 3.f);
		return;
	}
	// ---- what each foot is up to
	int32 Down = 0;
	for (int32 i = 0; i < 4; ++i)
	{
		FRunningFoot& F = Feet[i];
		const FLimb& L = Animal->Limbs[i];
		const bool bPlace = Animal->Command(Keys[i].Forward) > 0.3f || Animal->Command(Keys[i].Out) > 0.3f;
		const bool bPush = Animal->Command(Keys[i].Back) > 0.3f || Animal->Command(Keys[i].In) > 0.3f;
		F.bDown = L.Lower->Child->bGrounded || L.Lower->Child->bPropped;
		F.Push = 0.f;
		if (bPlace && !bPush)
		{
			if (!F.bLifted) // A fresh step starts from nothing.
			{
				F.Reached = F.ReachedOut = 0.f;
			}
			F.bLifted = true;
			F.bDriving = false;
			F.Reached = FMath::Max(F.Reached, FMath::Clamp(-L.Upper->Angle / ReachAngle, 0.f, 1.f));
			const float Outward = L.Upper->Roll * (L.Side == EAnimalSide::Right ? 1.f : -1.f);
			F.ReachedOut = FMath::Max(F.ReachedOut, FMath::Clamp(Outward / OutAngle, 0.f, 1.f));
			F.Left = 1.f;
			F.StrokeTime = 0.f;
			continue;
		}
		if (bPush && !bPlace)
		{
			if (!F.bDriving)
			{
				F.bDriving = true;
				// Shoving a foot back that was never picked up is half a stroke at best.
				F.Quality = F.bLifted ? 0.22f + 0.78f * FMath::Max(F.Reached, F.ReachedOut * 0.8f) : 0.18f;
				F.Left = F.bLifted ? 1.f : 0.45f;
				F.StrokeTime = 0.f;
				Placement = FMath::Lerp(Placement, F.Quality, 0.25f);
			}
			F.bLifted = false;
			F.StrokeTime += Dt;
			// Run out of leg, or out of time: a stroke is a shove, not a lean.
			const float Behind = Animal->Command(Keys[i].Back) > 0.3f ? FMath::Clamp((L.Upper->Angle + ReachAngle) / (ReachAngle + SpentAngle), 0.f, 1.f) : F.StrokeTime / 0.3f;
			F.Left = FMath::Min(F.Left, FMath::Clamp(FMath::Min((1.f - Behind) * 3.f, (0.42f - F.StrokeTime) / 0.12f), 0.f, 1.f));
		}
		else
		{
			F.bLifted = false;
			F.bDriving = false; // Both at once digs the foot in where it is; neither lets it stand.
		}
		Down += F.bDown;
	}
	if (Feet[0].bLifted && Feet[1].bLifted && Feet[2].bLifted && Feet[3].bLifted)
	{
		// Nothing left to stand on: the balance goes with the feet.
		Animal->Balance.Footing = FMath::Max(0.05f, Animal->Balance.Footing - Dt * 1.6f);
	}
	if (Down == 0)
	{
		return;
	}
	float Useful = 0.f, All = 0.f;
	for (int32 i = 0; i < 4; ++i)
	{
		if (Feet[i].bDriving)
		{
			// Strokes begun as one are one stroke, whichever foot happens to be off the ground by now.
			int32 Together = 0;
			for (const FRunningFoot& O : Feet) { Together += O.bDriving && FMath::Abs(O.StrokeTime - Feet[i].StrokeTime) < 0.06f; }
			Drive(i, Dt, Together);
			Useful += Feet[i].Push;
		}
		if (Feet[i].bDown && !Feet[i].bLifted)
		{
			All += Grip(i, Dt, Down);
		}
	}
	Efficiency = FMath::FInterpTo(Efficiency, Useful > 0.f ? Useful / (Useful + All) : All > 0.f ? 0.f : Efficiency, Dt, 2.5f);
}

/** The shove of one leg, given at that leg's own corner of the body. */
void FFootworkController::Drive(int32 i, float Dt, int32 Together)
{
	FRunningFoot& F = Feet[i];
	const FLimb& L = Animal->Limbs[i];
	if (!F.bDown || F.Left <= 0.f)
	{
		return;
	}
	const bool bFront = L.Group == EAnimalGroup::Arm;
	FAnimalBody& Body = bFront ? *Animal->Trunk.Last() : *Animal->Trunk[0];
	const FVector Ahead = Flat(Body.Forward());
	const FVector Right = FVector::UpVector ^ Ahead;
	const float Outward = L.Side == EAnimalSide::Right ? 1.f : -1.f;
	const float Back = Animal->Command(Keys[i].Back), In = Animal->Command(Keys[i].In);
	// Drawn back, it sends the body forward; drawn in, it pulls the body over to its own side.
	const FVector Way = (Ahead * Back + Right * Outward * In).GetSafeNormal();
	if (Way.IsNearlyZero())
	{
		return;
	}
	const FAnimalBody& Foot = *L.Lower->Child;
	const FVector Hip = L.Upper->Child->Frame.GetLocation();
	// Four legs shoving at once are one shove. Taking turns is what keeps it going.
	static constexpr float Share[5] = { 1.f, 1.f, 0.90f, 0.36f, 0.08f };
	const float Good = Animal->Health.Bearing(L.Group, L.Side) * FMath::Lerp(0.5f, 1.f, Animal->Health.Muscle());
	const float Top = Animal->Species->Footwork * F.Quality * Good * (bFront ? 0.94f : 1.f);
	const float Gap = Top - (Body.VelocityAt(Hip) | Way);
	if (Gap <= 0.f)
	{
		return; // The ground is already going by faster than the leg.
	}
	const float M = Animal->Species->TotalMass();
	const float Most = M * 1900.f * FMath::Lerp(0.35f, 1.f, F.Quality) * Good * F.Left * Share[FMath::Clamp(Together, 0, 4)];
	F.Push = FMath::Min(Gap * M * 9.f, Most) * (1.f + 0.7f * In); // Sideways is a jump, not a stride.
	FVector At = FMath::Lerp(Hip, Foot.Tip(), 0.5f) + Right * Outward * 16.f;
	At.Z = Body.Com.Z; // Level with the weight, or every stride would stand it on its head.
	Body.AddForceAt(Way * F.Push, At);
}

/** A foot that is down holds its ground: sideways always, lengthways only when nobody is
    using it. That is what turns the body, and what stops it. */
float FFootworkController::Grip(int32 i, float Dt, int32 Down)
{
	const FRunningFoot& F = Feet[i];
	const FLimb& L = Animal->Limbs[i];
	const bool bFront = L.Group == EAnimalGroup::Arm;
	FAnimalBody& Body = bFront ? *Animal->Trunk.Last() : *Animal->Trunk[0];
	// Front feet point where the chest does and a little further: that is the steering.
	const FVector Ahead = Flat(Body.Forward()).RotateAngleAxisRad(bFront ? Steer * 0.30f : -Steer * 0.10f, FVector::UpVector);
	const FVector Right = FVector::UpVector ^ Ahead;
	const FVector Hip = L.Upper->Child->Frame.GetLocation();
	const FVector V = Body.VelocityAt(Hip);
	const float Load = Animal->Species->TotalMass() / Down;
	const float Hold = Animal->Health.Bearing(L.Group, L.Side);
	const bool bDug = Animal->Command(Keys[i].Forward) > 0.3f && Animal->Command(Keys[i].Back) > 0.3f;
	const float Across = V | Right, Along = V | Ahead;
	float Side = -Across * Load * 14.f;
	for (int32 k = 0; k < 4; ++k)
	{
		if (Feet[k].bDriving && Animal->Command(Keys[k].In) > 0.3f)
		{
			Side *= 0.12f; // Going sideways on purpose: the others let go.
			break;
		}
	}
	float Drag = 0.f;
	if (bDug)
	{
		Drag = -Along * Load * 9.f; // Claws out, leg locked: a brake, or a pivot if it is only one side.
	}
	else if (!F.bDriving || F.Left <= 0.02f)
	{
		Drag = -Along * Load * 2.4f; // In the way.
	}
	FVector Force = Right * Side + Ahead * Drag;
	Force = Force.GetClampedToMaxSize(Load * G * Rubber * (bDug ? 1.35f : 1.f) * Hold * 1.6f);
	FVector At = Hip;
	At.Z = Body.Com.Z;
	Body.AddForceAt(Force, At);
	return FMath::Abs(Force | Ahead);
}

void FFootworkController::PoseJoints()
{
	if (!CanRun() || !IsRunning())
	{
		return;
	}
	const UAnimalSpecies& S = *Animal->Species;
	for (int32 i = 0; i < 4; ++i)
	{
		const FRunningFoot& F = Feet[i];
		const FLimb& L = Animal->Limbs[i];
		const bool bArm = L.Group == EAnimalGroup::Arm;
		const float Outward = L.Side == EAnimalSide::Right ? 1.f : -1.f;
		const float Fwd = Animal->Command(Keys[i].Forward), Back = Animal->Command(Keys[i].Back);
		const float Out = Animal->Command(Keys[i].Out), In = Animal->Command(Keys[i].In);
		const bool bDug = Fwd > 0.3f && Back > 0.3f;
		float Swing = 0.f;
		if (bDug) { Swing = -0.45f; }
		else if (Fwd > 0.3f) { Swing = -ReachAngle * 1.12f * FMath::Lerp(0.45f, 1.f, Animal->Health.Bearing(L.Group, L.Side)); } // A bad leg does not reach.
		else if (Back > 0.3f) { Swing = SpentAngle * 1.2f; }
		L.Upper->Target += FMath::Clamp(Swing, L.Upper->Lo, L.Upper->Hi);
		L.Upper->SideTarget += Outward * (Out > 0.3f ? OutAngle * 1.1f : In > 0.3f ? -0.16f : 0.f);
		L.Upper->Effort = L.Lower->Effort = 1.f;
		L.Upper->bDriven = L.Lower->bDriven = Fwd + Back + Out + In > 0.3f;
		if (F.bLifted)
		{
			// Folded while it travels, opening as it gets there, so it lands on the toes.
			const float There = FMath::Clamp(-L.Upper->Angle / ReachAngle, 0.f, 1.f);
			const float Fold = FMath::DegreesToRadians(bArm ? S.ElbowLift : S.KneeLift) * FMath::Lerp(1.15f, 0.35f, There);
			L.Lower->Target += bArm ? -Fold : Fold;
		}
	}
	// The spine leads the turn, the head leads the spine, the tail swings out against it.
	Animal->MotorOf(*Animal->Trunk.Last())->SideTarget = Steer * 0.40f;
	Animal->Neck->SideTarget = FMath::Lerp(Animal->Neck->SideTarget, Steer * 0.45f, 0.6f);
	for (FJointMotor* T : Animal->Tail)
	{
		T->SideTarget += Steer * 0.35f; // Tails point backward: the same sign swings them the other way.
	}
}
