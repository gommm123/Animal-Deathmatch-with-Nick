#include "Sim/AnimalSim.h"
#include "PhysicsProxy/JointConstraintProxy.h"
#include "PhysicsProxy/SingleParticlePhysicsProxy.h"

namespace
{
	constexpr float TurnRate = 3.4f;
	constexpr float SpinRate = 11.f;

	float HeadingOf(const FVector& D) { return FMath::Atan2(D.Y, D.X); }
}

void FAnimalSim::Setup(const UAnimalSpecies* InSpecies, const FAnimalTuning& InTuning, int32 InPlayer, float InHeading)
{
	Species = InSpecies;
	Tuning = InTuning;
	Player = InPlayer;
	Heading = InHeading;
	const int32 N = Species->Parts.Num();
	Bodies.SetNum(N); // Never resized again: everything below keeps pointers into it.
	Motors.Reserve(N);
	for (int32 i = 0; i < N; ++i)
	{
		const FAnimalPart& P = Species->Parts[i];
		FAnimalBody& B = Bodies[i];
		B.Setup(this, &P, i);
		if (P.Group == EAnimalGroup::Torso)
		{
			Trunk.Add(&B);
		}
		const int32 ParentIndex = Species->FindPart(P.Parent);
		if (ParentIndex == INDEX_NONE)
		{
			continue;
		}
		B.Parent = &Bodies[ParentIndex];
		FJointMotor& M = Motors.AddDefaulted_GetRef();
		M.Setup(&B, B.Parent);
		switch (P.Group)
		{
		case EAnimalGroup::Neck: Neck = &M; break;
		case EAnimalGroup::Head: Skull = &M; Head = &B; break;
		case EAnimalGroup::Jaw: Jaw = &M; break;
		case EAnimalGroup::Tail: Tail.Add(&M); break;
		default: break;
		}
	}
	for (const EAnimalGroup Group : { EAnimalGroup::Leg, EAnimalGroup::Arm })
	{
		for (const EAnimalSide Side : { EAnimalSide::Left, EAnimalSide::Right })
		{
			FLimb& L = Limbs.AddDefaulted_GetRef();
			L.Group = Group;
			L.Side = Side;
			for (FJointMotor& M : Motors)
			{
				if (M.Child->Part->Group == Group && M.Child->Part->Side == Side)
				{
					(M.Child->bHasEnd ? L.Lower : L.Upper) = &M;
				}
			}
			check(L.Upper && L.Lower);
			L.Upper->Beyond = L.Lower->Child;
		}
	}
	check(Trunk.Num() && Head && Neck && Jaw);
	for (int32 i = 0; i < NumJointActions; ++i)
	{
		const int32 PartIndex = Species->FindPart(AnimalActionInfo(i).Bone);
		Bound[i] = PartIndex == INDEX_NONE ? nullptr : MotorOf(Bodies[PartIndex]);
	}
	Ends.SetNum(Species->Ends.Num());
	for (int32 i = 0; i < Ends.Num(); ++i)
	{
		const FAnimalPart& P = Species->Ends[i];
		Ends[i].Carrier = &Bodies[Species->FindPart(P.Parent)];
		Ends[i].Body.Setup(this, &P, Ends[i].Carrier->Index);
		Ends[i].Body.Parent = Ends[i].Carrier;
		// The mesh knows best where the wrist or hock is.
		Ends[i].Carrier->Ankle = UAnimalSpecies::RestTransform(*Ends[i].Carrier->Part).InverseTransformPosition(P.RestLocation);
	}
	Health.Setup(this);
	Balance.Setup(this);
	Gait.Setup(this);
	Feet.Setup(this);
	Leap.Setup(this);
	Bite.Setup(this);
	Paws.Setup(this);
	Boxer.Setup(this);
	Run.Setup(this);
	Bulk.Setup(this);
	Legs.Setup(this);
	Beak.Setup(this);
	Flight.Setup(this);
}

bool FAnimalSim::Read()
{
	for (FAnimalBody& B : Bodies)
	{
		if (!B.Read())
		{
			return false;
		}
	}
	for (FEndJoint& E : Ends)
	{
		if (!E.Body.Read())
		{
			return false;
		}
		E.StayOn();
	}
	for (FJointMotor& M : Motors)
	{
		M.Measure();
	}
	return true;
}

void FAnimalSim::Step(float Dt)
{
	Clock += Dt;
	Health.Step(Dt);
	MeasureStruggle(Dt);
	for (FAnimalBody& B : Bodies)
	{
		B.Backing = 0.f;
	}
	Boxer.Step(Dt);
	Run.Step(Dt);
	Bulk.Step(Dt);
	Legs.Step(Dt);
	Beak.Step(Dt);
	Flight.Step(Dt);
	Steer(Dt);
	Leap.Step(Dt);
	Feet.Step(Dt);
	Balance.Step(Dt);
	DriveJoints(Dt);
	Bite.Step(Dt);
	Paws.Step(Dt);
}

// ---------------------------------------------------------------- questions

float FAnimalSim::Command(EAnimalAction A) const
{
	return bControlEnabled && Commands.bEnabled && Health.IsConscious() ? Commands.Value[static_cast<int32>(A)] : 0.f;
}

FVector FAnimalSim::TorsoCenter() const
{
	FVector Sum = FVector::ZeroVector;
	float M = 0.f;
	for (const FAnimalBody* B : Trunk)
	{
		Sum += B->Com * B->Part->Mass;
		M += B->Part->Mass;
	}
	return Sum / M;
}

FVector FAnimalSim::CenterOfMass() const
{
	FVector Sum = FVector::ZeroVector;
	float M = 0.f;
	for (const FAnimalBody& B : Bodies)
	{
		Sum += B.Com * B.Part->Mass;
		M += B.Part->Mass;
	}
	return Sum / M;
}

FVector FAnimalSim::TowardOpponent() const
{
	if (!Opponent)
	{
		return Forward();
	}
	FVector D = Opponent->TorsoCenter() - TorsoCenter();
	D.Z = 0;
	return D.Size() > 5.0 ? D.GetSafeNormal() : Forward();
}

int32 FAnimalSim::FeetPlanted() const
{
	int32 N = 0;
	for (const FAnimalBody& B : Bodies)
	{
		N += B.IsLimb() && (B.bGrounded || B.bPropped);
	}
	return N;
}

bool FAnimalSim::IsAnyGrounded() const
{
	return Bodies.ContainsByPredicate([](const FAnimalBody& B) { return B.bGrounded; });
}

const FLimb& FAnimalSim::Limb(EAnimalGroup Group, EAnimalSide Side) const
{
	return Limbs[(Group == EAnimalGroup::Arm ? 2 : 0) + (Side == EAnimalSide::Right ? 1 : 0)];
}

FJointMotor* FAnimalSim::MotorOf(const FAnimalBody& Body)
{
	return Motors.FindByPredicate([&Body](const FJointMotor& M) { return M.Child == &Body; });
}

float FAnimalSim::ShoulderAngleTo(const FJointMotor& Shoulder, const FVector& At) const
{
	const FAnimalBody& Arm = *Shoulder.Child;
	const FVector To = At - Arm.Frame.GetLocation();
	const float Ahead = FMath::Max<float>(To | Forward(), 45.f);
	// From hanging straight down (0) to straight ahead (a quarter turn) and above.
	const float Up = UE_HALF_PI + FMath::Clamp(FMath::Atan2(float(To.Z), Ahead), -1.1f, 0.6f);
	const FVector Hanging = Shoulder.Parent->Frame.TransformVectorNoScale(UAnimalSpecies::RestTransform(*Shoulder.Parent->Part).InverseTransformVectorNoScale(UAnimalSpecies::RestTransform(*Arm.Part).GetUnitAxis(EAxis::Z) * -1.0));
	const float Now = FMath::Atan2(float(Hanging | Forward()), float(-Hanging.Z)); // Where it hangs at rest on this trunk.
	return -(Up - Now);
}

FAnimalBody& FAnimalSim::Struck(FAnimalBody& Touched, const FVector& At)
{
	if (Touched.Part->Group == EAnimalGroup::Head && Jaw->Child->DistanceTo(At) < Touched.DistanceTo(At) + 3.0)
	{
		return *Jaw->Child;
	}
	return Touched;
}

/** A paw weighs next to nothing beside the limb that carries it, and when the limb is stopped
    dead the solver leaves the paw a few centimetres behind. It goes back onto its wrist. */
void FEndJoint::StayOn()
{
	const FVector Off = Carrier->ToWorld(Carrier->Ankle) - Body.Frame.GetLocation();
	Chaos::FRigidBodyHandle_Internal* H = Body.Proxy->GetPhysicsThreadAPI();
	if (H && Off.SizeSquared() > 0.25)
	{
		H->SetX(H->X() + Off);
		Body.Frame.AddToTranslation(Off);
		Body.Com += Off;
	}
}

float FEndJoint::Swing() const
{
	return Carrier->Frame.GetRotation().AngularDistance(Body.Frame.GetRotation());
}

/** A sound ankle gives so that the sole lies on the ground, whatever the leg above it does.
    Without that, every stride drove the toes through the floor. */
void FEndJoint::KeepLevel(Chaos::FPBDJointConstraintHandle& H)
{
	constexpr float Range = 0.62f;
	const FVector Down = Carrier->Frame.TransformVectorNoScale(Carrier->SoleDown);
	const FVector Right = Carrier->Right();
	const float Off = FMath::Atan2((Down ^ FVector::DownVector) | Right, Down | FVector::DownVector);
	const float High = FMath::Min(Body.Frame.GetLocation().Z, Carrier->Tip().Z);
	// A limping animal keeps its good ankles stiff: they carry more than their share.
	const float Near = (1.f - FMath::SmoothStep(16.f, 42.f, High)) * FMath::SmoothStep(0.5f, 0.95f, Body.Animal->Health.LegSupport());
	Level = FMath::FInterpTo(Level, FMath::Clamp(Off, -Range, Range) * Near, 1.f / 120.f, 24.f);
	Chaos::FPBDJointSettings S = H.GetSettings();
	if (!bReady)
	{
		bReady = true;
		S.bProjectionEnabled = true;
		S.LinearProjection = 1.f;
		S.AngularMotionTypes[0] = Chaos::EJointMotionType::Limited;
		S.AngularLimits[0] = Range + 0.05f;
		S.bAngularSLerpPositionDriveEnabled = S.bAngularSLerpVelocityDriveEnabled = false;
		S.bAngularTwistPositionDriveEnabled = S.bAngularTwistVelocityDriveEnabled = true;
		S.bAngularSwingPositionDriveEnabled = S.bAngularSwingVelocityDriveEnabled = false;
		S.AngularDriveForceMode = Chaos::EJointForceMode::Force;
		const float I = Body.Part->Inertia;
		S.AngularDriveStiffness = Chaos::FVec3(I * 5200.f);
		S.AngularDriveDamping = Chaos::FVec3(I * 130.f);
		S.AngularDriveMaxTorque = Chaos::FVec3(I * 9000.f);
	}
	S.AngularDrivePositionTarget = Chaos::FRotation3(FQuat(FVector::ForwardVector, Level));
	H.SetSettings(S);
}

/** Splintered, a paw is held on by skin and sinew: it swings, folds under the
    weight and drags. A clean break still has a little hold left in it. */
void FEndJoint::Step(const FAnimalTuning& Tuning, float Muscle)
{
	const EFracture Now = Carrier->Injury.Joint().Fracture;
	Chaos::FPBDJointConstraintHandle* H = Proxy ? Proxy->GetHandle() : nullptr;
	if (!H)
	{
		return;
	}
	if (Now == Set)
	{
		if (Set == EFracture::None)
		{
			KeepLevel(*H);
		}
		return;
	}
	Set = Now;
	Carrier->LooseEnd = &Body;
	const bool bGone = Now == EFracture::Shattered;
	Chaos::FPBDJointSettings S = H->GetSettings();
	// Order: twist (bend), swing 2 (roll), swing 1 (yaw).
	for (int32 i = 0; i < 3; ++i)
	{
		S.AngularMotionTypes[i] = Chaos::EJointMotionType::Limited;
	}
	S.bProjectionEnabled = true; // Whatever it is slammed into, it stays on the wrist.
	S.LinearProjection = 1.f;
	S.AngularLimits = Chaos::FVec3(bGone ? 1.45f : 0.65f, bGone ? 0.75f : 0.35f, bGone ? 0.9f : 0.4f);
	S.bAngularSLerpPositionDriveEnabled = S.bAngularSLerpVelocityDriveEnabled = false;
	S.bAngularTwistPositionDriveEnabled = S.bAngularSwingPositionDriveEnabled = !bGone;
	S.bAngularTwistVelocityDriveEnabled = S.bAngularSwingVelocityDriveEnabled = true;
	S.AngularDriveForceMode = Chaos::EJointForceMode::Force;
	S.AngularDriveVelocityTarget = Chaos::FVec3(0);
	S.AngularDriveStiffness = Chaos::FVec3(bGone ? 0.f : 90000.f);
	S.AngularDriveDamping = Chaos::FVec3(bGone ? 2200.f : 5000.f);
	S.AngularDriveMaxTorque = Chaos::FVec3(bGone ? 14000.f : 60000.f);
	H->SetSettings(S);
}

float FAnimalSim::YawOf(const FAnimalBody& Body)
{
	const FVector F = Body.Forward();
	if (FMath::Abs(F.Z) > 0.75) // Reared right up: the nose says nothing, the shoulders do.
	{
		const FVector R = Body.Right();
		return FMath::Atan2(-R.X, R.Y);
	}
	return HeadingOf(F);
}

void FAnimalSim::Emit(EFightEvent Type, const FVector& At)
{
	FFightEvent E;
	E.Type = Type;
	E.Attacker = Player;
	E.Victim = Player;
	E.Position = At.IsZero() ? TorsoCenter() : At;
	E.Time = Clock;
	Events->Add(E);
}

// ---------------------------------------------------------------- behaviour

/** Fresh key presses are what count: holding everything down is not thrashing. */
void FAnimalSim::MeasureStruggle(float Dt)
{
	Struggle = FMath::Max(0.f, Struggle - Dt * 0.7f);
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		const bool bOn = Command(static_cast<EAnimalAction>(i)) > 0.5f;
		if (bOn && !bPressed[i])
		{
			Struggle = FMath::Min(1.f, Struggle + 0.17f);
		}
		bPressed[i] = bOn;
	}
}

/** Turning is a real turn: the heading swings round at a limited rate and the
    balance reflex twists the body after it. */
void FAnimalSim::Steer(float Dt)
{
	Turned = FMath::Max(0.f, Turned - Dt);
	if (!Opponent || !Health.IsConscious() || !bControlEnabled || !Commands.bEnabled || !Balance.IsStanding() || Leap.bLeaping || Bite.bRolling || Flight.IsAloft())
	{
		return;
	}
	if (Run.SteersItself())
	{
		Heading = YawOf(*Trunk[0]); // It faces where its feet have taken it.
		Turned = 0.f;
		return;
	}
	const bool bTurning = Command(EAnimalAction::Turn) > 0.5f;
	if (bTurning && !bTurnHeld)
	{
		Turned = Turned > 0.f ? 0.f : 2.2f;
	}
	bTurnHeld = bTurning;
	float Want = HeadingOf(TowardOpponent()) + (Turned > 0.f ? UE_PI : 0.f);
	Want += FMath::Sin(Clock * 1.35f) * 0.5f * Health.Reeling(); // It cannot quite find its enemy.
	const float Err = FMath::UnwindRadians(Want - Heading);
	float Rate = Turned > 1.5f || FMath::Abs(Err) > 1.9f ? SpinRate : TurnRate;
	if (Bite.Gripped || Paws.IsHolding() || Flight.IsHolding())
	{
		Rate *= 0.35f;
	}
	Rate *= Species->TurnPace * Bulk.TurnShare() * (Beak.IsCaught() || Beak.IsStriking() ? 0.35f : 1.f);
	Rate *= FMath::Lerp(0.4f, 1.f, Health.LegSupport()); // Turning is done with the feet.
	float Step = FMath::Clamp(Err, -Rate * Dt, Rate * Dt);
	// Never aim more than a shoulder ahead of where the body has got to.
	const float Lead = FMath::UnwindRadians(Heading - YawOf(*Trunk[0]));
	if (FMath::Abs(Lead) > 1.5f && FMath::Sign(Step) == FMath::Sign(Lead))
	{
		Step = 0.f;
	}
	Heading = FMath::UnwindRadians(Heading + Step);
}

void FAnimalSim::DriveJoints(float Dt)
{
	const bool bAwake = Health.IsConscious();
	for (FJointMotor& M : Motors)
	{
		M.Target = 0.f;
		M.SideTarget = 0.f;
		M.RollTarget = 0.f;
		M.Surge = M.Snap = 1.f;
		M.bDriven = false;
		M.Effort = bAwake ? Tuning.HoldStrength : 0.f;
		M.RaisePace = 1.f;
	}
	for (const FLimb& L : Limbs)
	{
		if (L.Group == EAnimalGroup::Leg)
		{
			L.Upper->bPlanted = L.Lower->bPlanted = L.Lower->Child->bGrounded || L.Lower->Child->bPropped;
		}
	}
	if (bAwake)
	{
		Balance.PoseJoints();
		Gait.PoseJoints(Dt);
		Leap.PoseJoints();
		PoseSpine();
		ApplyJointKeys(Dt);
		Run.PoseJoints();
		Boxer.PoseJoints();
		Paws.PoseJoints(Dt);
		Bulk.PoseJoints();
		Legs.PoseJoints();
		Beak.PoseJoints();
		Flight.PoseJoints();
		if (Health.Concussion > 0.05f)
		{
			Scramble(Health.Dizziness());
			Reel();
		}
	}
	// Two arms going up together would lift the whole animal off its feet.
	if (!Run.CanRun() && !Boxer.IsBoxer() && Command(EAnimalAction::ShoulderLUp) > 0.5f && Command(EAnimalAction::ShoulderRUp) > 0.5f)
	{
		Limbs[2].Upper->RaisePace = Limbs[3].Upper->RaisePace = 0.5f;
	}
	// Neck and head each bend as far as they like, but bent together the chin meets the chest
	// before both are at their end: the neck goes on and the head gives way.
	// Looking right over a shoulder leaves less room to nod, as in any neck.
	const float Turn = FMath::SmoothStep(0.25f, 1.f, FMath::Abs(Neck->Side + Skull->Side));
	Neck->Target = FMath::Min(Neck->Target, Neck->Hi * (1.f - 0.55f * Turn));
	const float Room = Trunk.Last()->Part->Shapes[0].Radius > 60.f ? 0.34f : 0.55f; // A chest like a barrel leaves less of it.
	const float Folded = (Room - Room / 0.55f * 0.25f * Turn) * (Neck->Hi + Skull->Hi);
	Skull->Target = FMath::Min(Skull->Target, FMath::Max(Folded - FMath::Max(Neck->Angle, 0.f), -0.15f));
	AimArms();
	CommitWeight();
	const float Muscle = Health.Muscle();
	for (FJointMotor& M : Motors)
	{
		M.Step(Dt, Tuning, Muscle, Clock);
	}
	for (FEndJoint& E : Ends)
	{
		E.Step(Tuning, Muscle);
	}
}

/** The heart of the game: each key asks one joint to bend one way. */
void FAnimalSim::ApplyJointKeys(float Dt)
{
	// A dazed animal's limbs lag behind what it asked for.
	const float Rate = FMath::Lerp(60.f, 5.f, Health.Dizziness());
	for (int32 i = 0; i < NumJointActions; ++i)
	{
		Smooth[i] = FMath::FInterpConstantTo(Smooth[i], Command(static_cast<EAnimalAction>(i)), Dt, Rate);
		FJointMotor* M = Bound[i];
		// A runner's leg keys place and drive its feet instead (FFootworkController).
		if (Smooth[i] <= 0.05f || !M || (Run.CanRun() && i < static_cast<int32>(EAnimalAction::NeckUp)))
		{
			continue;
		}
		const float Limit = AnimalActionInfo(i).Direction < 0.f ? M->Lo : M->Hi;
		M->Target = (M->bDriven ? M->Target : 0.f) + Limit * Smooth[i];
		M->bDriven = true;
		M->Effort = 1.f;
	}
	if (Run.CanRun())
	{
		return;
	}
	// Pushing off: straighten the leg, do not kick the foot out in front.
	if (Command(EAnimalAction::HipLDown) > 0.5f && Command(EAnimalAction::KneeLDown) > 0.5f)
	{
		Limbs[0].Lower->Target *= 0.3f;
	}
	if (Command(EAnimalAction::HipRDown) > 0.5f && Command(EAnimalAction::KneeRDown) > 0.5f)
	{
		Limbs[1].Lower->Target *= 0.3f;
	}
}

/** Swinging down from overhead throws the body in behind the blow, as long as
    there is ground to push off. Reach comes from commitment, not longer arms. */
void FAnimalSim::CommitWeight()
{
	Lunging = 0.f;
	if (!Balance.IsStanding() || FeetPlanted() == 0 || IsTurned() || Run.CanRun() || Boxer.IsBoxer() || Species->Beak > 0.f)
	{
		return;
	}
	float Lean = 0.f;
	int32 Swinging = 0;
	for (const FLimb& L : Limbs)
	{
		const FJointMotor& M = *L.Upper;
		if (L.Group == EAnimalGroup::Arm && M.bDriven && M.Target > M.Angle + 0.5f && M.Angle < -0.55f)
		{
			// Only as much body as there is arm speed: a lazy paw moves nobody.
			Lean = FMath::Max(Lean, FMath::Clamp((M.Velocity() - 2.5f) / 7.f, 0.f, 1.f) * M.Power);
			++Swinging;
		}
	}
	// Two-handed smashes get most of their weight from the torso coming down.
	Lunging = Lean * (Swinging == 1 ? 1.f : 0.4f);
	if (Lunging > 0.f)
	{
		for (FAnimalBody* B : Trunk)
		{
			B->AddForce(Forward() * B->Part->Mass * Tuning.SwingLunge * 100.f * Lunging);
		}
	}
}

/** A working arm reaches in toward the opponent instead of swinging past it. */
void FAnimalSim::AimArms()
{
	if (!Opponent || IsTurned() || Run.IsRunning())
	{
		return;
	}
	const FVector Aim = FMath::Lerp(Opponent->TorsoCenter(), Opponent->Head->Com, 0.6);
	for (const FLimb& L : Limbs)
	{
		if (L.Group != EAnimalGroup::Arm || (!L.Upper->bDriven && !Leap.bLeaping))
		{
			continue;
		}
		if (Paws.IsReaching(L.Side == EAnimalSide::Right ? 1 : 0)) { continue; } // It has its own mark.
		const FVector To = (Boxer.IsBoxer() ? Boxer.MarkFor(*L.Upper) : Aim) - L.Upper->Child->Frame.GetLocation();
		const float Ahead = FMath::Max<float>(To | Forward(), 55.f);
		if (Ahead <= 320.f)
		{
			L.Upper->SideTarget = FMath::Clamp(FMath::Atan2(To | Rightward(), Ahead), -0.5f, 0.5f);
		}
	}
}

/** Head and neck look at the opponent; the tail trails turns and answers keys. */
void FAnimalSim::PoseSpine()
{
	if (Jaw->Child->Injury.Main().Fracture != EFracture::None && !Jaw->bDriven)
	{
		// Nothing left to hold it shut against its own weight.
		Jaw->Target = Jaw->Hi * (Jaw->Child->Injury.Main().Fracture == EFracture::Shattered ? 0.6f : 0.4f);
	}
	if (Opponent && !IsTurned())
	{
		const float Off = FMath::UnwindRadians(HeadingOf(TowardOpponent()) - YawOf(*Trunk.Last()));
		Neck->SideTarget = Skull->SideTarget = FMath::Clamp(Off * 0.5f, -0.5f, 0.5f);
	}
	if (ForcedLook.IsSet())
	{
		Neck->SideTarget = Skull->SideTarget = ForcedLook.GetValue();
	}
	const float Want = Command(EAnimalAction::TailUp) - Command(EAnimalAction::TailDown);
	for (int32 i = 0; i < Tail.Num(); ++i)
	{
		FJointMotor& M = *Tail[i];
		if (FMath::Abs(Want) > 0.1f)
		{
			// Tails point backward, so the same turn that lowers a nose lifts them.
			M.Target = (Want > 0.f ? M.Hi : M.Lo) * FMath::Abs(Want);
			M.bDriven = true;
			M.Effort = 1.f;
		}
		else if (i == 0)
		{
			M.Target = FMath::Clamp(-Balance.TrunkAngles(*Trunk[0]).Pitch * 0.8f, M.Lo, M.Hi);
		}
		if (Paws.HasHooks() && FMath::Abs(Want) <= 0.1f)
		{
			// Rearing sinks the rump: a tail that long has to come up with it, and lies slack where it meets the floor.
			if (!M.Child->Cushion.IsZero()) { M.Child->AddForce(M.Child->Cushion * M.Child->Part->Mass); }
			const float Lift = FMath::Max(0.f, -Balance.TrunkAngles(*Trunk[0]).Pitch);
			M.Target = i == 0 ? FMath::Clamp(Lift * 1.15f, M.Lo, M.Hi) : FMath::Clamp(Lift * 0.5f, M.Lo, M.Hi);
			for (const FJointMotor* T : Tail)
			{
				if (T->Child->Contacts.Num() || !T->Child->Cushion.IsZero()) { M.Effort = FMath::Min(M.Effort, 0.1f); } // Or backs into a wall.
			}
		}
		// Idle sway travelling down the tail; in a spin it cracks like a whip.
		const float Sway = FMath::Sin(Clock * 2.1f - i * 0.9f) * 0.13f + FMath::Sin(Gait.Phase - i * 0.8f) * 0.16f * FMath::Abs(Gait.Drive);
		M.SideTarget = FMath::Clamp(Sway - Trunk[0]->W.Z * 0.1f, -0.6f, 0.6f);
		if (IsTurned())
		{
			M.Effort = 1.f;
		}
	}
}

/** Concussion: every joint wanders off on its own slow drift. */
void FAnimalSim::Scramble(float Amount)
{
	for (int32 i = 0; i < Motors.Num(); ++i)
	{
		const float N = i + 1;
		Motors[i].Target += FMath::Sin(Clock * (2.1f + N * 0.37f) + N * 1.7f) * 0.5f * Amount;
		Motors[i].SideTarget += FMath::Sin(Clock * 1.7f + N) * 0.4f * Amount;
	}
}

/** What a rattled brain does to a body: the head hangs and lolls, the jaw goes
    slack, a knee gives way, and it staggers off a line it cannot hold. */
void FAnimalSim::Reel()
{
	const float K = Health.Reeling();
	if (K <= 0.01f || !Balance.IsStanding())
	{
		return;
	}
	const float Loll = 0.65f + 0.35f * FMath::Sin(Clock * 1.15f);
	Neck->Target = FMath::Lerp(Neck->Target, Neck->Hi * 0.55f, K * 0.6f * Loll);
	Skull->Target = FMath::Lerp(Skull->Target, Skull->Hi * 0.45f, K * 0.5f * Loll);
	Skull->SideTarget += FMath::Sin(Clock * 1.55f) * 0.42f * K;
	Neck->SideTarget += FMath::Sin(Clock * 1.55f - 0.7f) * 0.30f * K;
	if (!Jaw->bDriven)
	{
		Jaw->Target = Jaw->Hi * 0.32f * K;
	}
	// A knee goes now and then; which one, and how often, follows the damage.
	const float Beat = FMath::Sin(Clock * 2.7f) * FMath::Sin(Clock * 1.13f + 0.6f);
	if (FMath::Abs(Beat) > 1.f - 0.52f * K)
	{
		const FLimb& L = Limbs[Beat > 0.f ? 0 : 1];
		L.Lower->Target = FMath::Lerp(L.Lower->Target, L.Lower->Hi * 0.55f, K);
		L.Upper->Effort *= FMath::Lerp(1.f, 0.4f, K);
	}
	if (FeetPlanted() > 0)
	{
		const FVector Drift = Rightward() * FMath::Sin(Clock * 0.95f) + Forward() * 0.45f * FMath::Sin(Clock * 0.63f + 1.f);
		for (FAnimalBody* B : Trunk)
		{
			B->AddForce(Drift * B->Part->Mass * 550.f * K);
		}
	}
}

void FAnimalSim::Flinch(FAnimalBody& Body, float Seconds)
{
	FJointMotor* M = MotorOf(Body);
	if (!M || Body.Part->Group == EAnimalGroup::Torso)
	{
		return;
	}
	float Worst = 0.f;
	for (const FZoneInjury& Z : Body.Injury.Zones)
	{
		Worst = FMath::Max(Worst, Z.Severity());
	}
	M->Numb = FMath::Max(M->Numb, Seconds * FMath::SmoothStep(6.f, 45.f, Worst));
}

void FAnimalSim::Fill(FAnimalView& Out) const
{
	Out.Parts.SetNum(Bodies.Num());
	for (const FAnimalBody& B : Bodies)
	{
		FPartView& P = Out.Parts[B.Index];
		P.Frame = B.Frame;
		P.Velocity = B.V;
		P.Spin = B.W;
		P.bGrounded = B.bGrounded;
		P.Bleeding = B.Injury.Bleeding;
		P.Zones.Reset();
		for (const FZoneInjury& Z : B.Injury.Zones)
		{
			P.Zones.Add({ Z.Id, Z.Severity(), Z.Stage(), Z.Fracture, Z.Cuts, Z.Flesh });
		}
	}
	for (const FEndJoint& E : Ends)
	{
		Out.Parts[E.Carrier->Index].EndSwing = E.Swing();
	}
	for (const FJointMotor& M : Motors)
	{
		FPartView& P = Out.Parts[M.Child->Index];
		P.Angle = M.Angle;
		P.Target = M.Target;
		P.Hold = M.Hold;
		P.Reach = M.Reach;
		P.Gap = M.Separation();
	}
	Out.Posture = Balance.Posture;
	Out.Footing = Balance.Footing;
	Out.Lean = Balance.FallError();
	Out.Heading = Heading;
	Out.LegSupport = Health.LegSupport();
	Out.BloodRatio = Health.BloodRatio();
	Out.Dizziness = Health.Dizziness();
	Out.Reeling = Health.Reeling();
	Out.Concussion = Health.Concussion;
	Out.Awake = Health.Consciousness / 100.f;
	Out.Gape = Bite.JawOpenRatio();
	Out.Struggle = Struggle;
	Out.Mouth = Bite.MouthPoint();
	Out.Knockout = Health.KnockoutTime();
	Out.bConscious = Health.IsConscious();
	Out.bDead = Health.bDead;
	Out.Cause = Health.Cause;
	Out.bGripping = Bite.Gripped != nullptr;
	Out.bHolding = Paws.IsHolding();
	Out.bPinning = Paws.IsPinning();
	Out.bHugging = Paws.IsHugging();
	Out.bRolling = Bite.bRolling;
	Out.Grip = Bite.Gripped ? Bite.Grip : Paws.Grip;
	Out.bKicking = Boxer.IsKicking();
	Out.bCharging = Bulk.IsCharging();
	Out.bShaking = Bulk.IsShaking();
	Out.bCaught = Beak.IsCaught();
	Out.bAloft = Flight.IsAloft();
	Out.bCarrying = Flight.IsCarrying();
	Out.TailFan = Flight.Fan;
	Out.Beats = Flight.Beats;
	Out.Breath = Flight.Breath;
	Out.bHolding |= Out.bCaught || Flight.IsHolding();
	if (Out.bCaught) { Out.Grip = Beak.Hold; }
	else if (Flight.IsHolding()) { Out.Grip = Flight.Grip; }
	for (int32 i = 0; i < 2; ++i)
	{
		Out.Fold[i] = 1.f - FMath::Clamp(Flight.Wings[i].Spread, 0.f, 1.f);
		Out.WingLoad[i] = Flight.Wings[i].Load;
	}
	Out.Strain = Paws.Strain;
	for (int32 i = 0; i < 2; ++i)
	{
		Out.Claws[i] = Paws.Claws[i];
		Out.Hooked[i] = Paws.Holds[i].Part ? Paws.Holds[i].Depth : 0.f;
	}
	Out.Slip = Boxer.Slip;
	Out.bRunning = Run.IsRunning();
	Out.Run = { Run.Speed, Run.Accel, Run.TurnRate, Run.Placement, Run.Efficiency };
	for (int32 i = 0; i < 4; ++i)
	{
		const FRunningFoot& F = Run.Feet[i];
		Out.Feet[i] = { F.bDown, F.bLifted, F.bDriving && F.Left > 0.05f, F.Quality };
	}
	Out.Center = CenterOfMass();
	Out.Velocity = Trunk[0]->V;
}
