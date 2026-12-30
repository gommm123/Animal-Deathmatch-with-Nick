#include "Sim/JointMotor.h"
#include "Sim/AnimalBody.h"
#include "Sim/AnimalSim.h"
#include "Data/AnimalTuning.h"
#include "PhysicsProxy/JointConstraintProxy.h"
#include "PhysicsProxy/SingleParticlePhysicsProxy.h"

namespace
{
	/** Speed error, rad/s, at which a motor gives everything it has. Small enough
	    to feel like a muscle that means it, big enough not to buzz. */
	constexpr float FullTorqueError = 0.12f;

	float ByBreak(EFracture F, float Whole, float Broken, float Shattered)
	{
		return F == EFracture::None ? Whole : F == EFracture::Broken ? Broken : Shattered;
	}

	/** What is left of 1 when a neighbour with Share of the say is only Good. */
	float Along(float Good, float Share)
	{
		return FMath::Lerp(1.f, Good, Share);
	}
}

FQuat FJointMotor::ChildFrame()
{
	// The engine's joint: X is the bend (twist), Z the yaw (swing 1), Y the roll (swing 2).
	return FQuat(FVector::UpVector, UE_HALF_PI);
}

FQuat FJointMotor::ParentFrame(const FQuat& InRestInParent, float Middle)
{
	return InRestInParent * FQuat(FVector::RightVector, Middle) * ChildFrame();
}

void FJointMotor::Setup(FAnimalBody* InChild, FAnimalBody* InParent)
{
	Child = InChild;
	Parent = InParent;
	const FAnimalPart& P = *Child->Part;
	Lo = -FMath::DegreesToRadians(P.PitchMax);
	Hi = -FMath::DegreesToRadians(P.PitchMin);
	RawLo = LowNow = Lo;
	RawHi = HighNow = Hi;
	if (P.Group == EAnimalGroup::Leg && Child->bHasEnd && Child->Animal->Species->Hock > 0.f)
	{
		Sense = -1.f;
		Lo = -RawHi;
		Hi = -RawLo;
	}
	YawRange = FMath::DegreesToRadians(P.YawHalfRange);
	RollRange = FMath::DegreesToRadians(P.RollHalfRange);
	Seed = GetTypeHash(P.Bone.ToString()) % 97;
	const FTransform Rest = UAnimalSpecies::RestTransform(P).GetRelativeTransform(UAnimalSpecies::RestTransform(*Parent->Part));
	RestInParent = Rest.GetRotation();
	AttachInParent = Rest.GetLocation();
}

void FJointMotor::Measure()
{
	const float Middle = (LowNow + HighNow) * 0.5f;
	FQuat Q = (Parent->Frame.GetRotation() * RestInParent * FQuat(FVector::RightVector, Middle)).Inverse() * Child->Frame.GetRotation();
	Q.Normalize();
	// Split into a bend about the hinge and whatever swing is left over.
	const float Bend = FMath::UnwindRadians(2.f * FMath::Atan2(Q.Y, Q.W));
	Angle = Sense * (Bend + Middle);
	const FQuat Swing = Q * FQuat(FVector::RightVector, Bend).Inverse();
	const float Sign = Swing.W < 0.0 ? -1.f : 1.f;
	Side = 2.f * FMath::Atan2(Swing.Z * Sign, Swing.W * Sign);
	Roll = 2.f * FMath::Atan2(Swing.X * Sign, Swing.W * Sign);
}

float FJointMotor::Velocity() const
{
	return Sense * FVector::DotProduct(Child->W - Parent->W, Parent->Right());
}

float FJointMotor::Separation() const
{
	return FVector::Dist(Child->Frame.GetLocation(), Parent->ToWorld(AttachInParent));
}

void FJointMotor::Diagnose()
{
	const FInjuryState& C = Child->Injury;
	const FZoneInjury& Own = C.Main();
	const FZoneInjury& End = C.Joint();
	const FZoneInjury& Above = Parent->Injury.Main();
	switch (Child->Part->Group)
	{
	case EAnimalGroup::Arm:
	case EAnimalGroup::Leg:
		if (Child->bHasEnd) // Elbow or knee, with a paw or foot beyond it.
		{
			Hold = Own.Force() * Along(Above.Force(), 0.55f) * Along(End.Force(), Child->Part->Group == EAnimalGroup::Leg ? 0.60f : 0.20f);
			Pace = Own.Pace() * Along(Above.Pace(), 0.4f) * Along(End.Pace(), 0.25f);
			Reach = Own.Reach() * Along(Above.Reach(), 0.3f);
			Laxity = FMath::Max(Own.Laxity(), Above.Laxity() * 0.75f);
			Shake = FMath::Max3(Own.Shake(), Above.Shake(), End.Shake() * 0.5f);
			Lag = FMath::Max(Own.Lag(), Above.Lag() * 0.7f);
		}
		else // Shoulder or hip.
		{
			Hold = End.Force() * Along(Own.Force(), 0.85f) * Along(Above.Force(), 0.35f);
			Pace = End.Pace() * Along(Own.Pace(), 0.7f);
			Reach = End.Reach() * Along(Own.Reach(), 0.88f);
			Laxity = FMath::Max(End.Laxity(), Own.Laxity() * 0.5f);
			Shake = FMath::Max(End.Shake(), Own.Shake());
			Lag = FMath::Max(End.Lag(), Own.Lag());
			if (Beyond) // Nobody swings a shredded forearm as if it were whole.
			{
				const FZoneInjury& Low = Beyond->Injury.Main();
				Hold *= Along(Low.Force(), 0.50f);
				Pace *= Along(Low.Pace() * Low.Force(), 0.42f);
				Reach *= Along(Low.Reach(), 0.45f);
				Shake = FMath::Max(Shake, Low.Shake() * 0.7f);
				Lag = FMath::Max(Lag, Low.Lag() * 0.75f);
			}
		}
		break;
	case EAnimalGroup::Neck:
		// Broken, it cannot hold up a skull at all; that is the point.
		Hold = Own.Force() * ByBreak(Own.Fracture, 1.f, 0.34f, 0.12f);
		Pace = Own.Pace();
		Reach = Own.Reach();
		Laxity = Own.Laxity();
		Shake = Own.Shake();
		Lag = Own.Lag();
		break;
	case EAnimalGroup::Head:
		Hold = Along(Own.Force(), 0.35f) * Along(Above.Force(), 0.92f) * ByBreak(Above.Fracture, 1.f, 0.5f, 0.15f);
		Pace = Above.Pace();
		Reach = Above.Reach();
		Laxity = Above.Laxity() * 0.7f;
		Shake = Above.Shake();
		Lag = FMath::Max(Above.Lag(), Own.Lag() * 0.4f);
		break;
	case EAnimalGroup::Torso:
		Hold = FMath::Min(Own.Force(), Above.Force());
		Pace = FMath::Min(Own.Pace(), Above.Pace());
		Reach = FMath::Min(Own.Reach(), Above.Reach());
		Laxity = 0.f;
		Shake = FMath::Max(Own.Shake(), Above.Shake()) * 0.5f;
		Lag = FMath::Max(Own.Lag(), Above.Lag()) * 0.6f;
		break;
	default: // Jaw and tail
		Hold = Own.Force();
		Pace = Own.Pace();
		Reach = Own.Reach();
		Laxity = Own.Laxity() * 0.6f;
		Shake = Own.Shake();
		Lag = Own.Lag();
		break;
	}
}

void FJointMotor::Step(float Dt, const FAnimalTuning& Tuning, float Muscle, float Clock)
{
	Chaos::FPBDJointConstraintHandle* H = Proxy ? Proxy->GetHandle() : nullptr;
	if (!H)
	{
		return;
	}
	const EAnimalGroup Group = Child->Part->Group;
	Diagnose();
	Numb = FMath::Max(0.f, Numb - Dt);
	Power = Muscle * Hold * (Numb > 0.f ? 0.12f : 1.f);
	const float Torque = Child->Part->MaxTorque * Tuning.JointStrength;
	float MaxTorque = Torque * Power * Effort;
	if (bDriven && Group == EAnimalGroup::Leg && bPlanted)
	{
		MaxTorque *= Tuning.PlantedLegBoost;
	}

	MaxTorque *= Surge;
	// Nobody forces their own fist through their own chest: the muscle gives in first.
	const float Press = FMath::Max(Child->Pressed, Beyond ? Beyond->Pressed : 0.f);
	MaxTorque *= FMath::Lerp(1.f, 0.3f, FMath::Clamp(Press / 3.f, 0.f, 1.f));

	// Torn muscle answers late, and shakes when it does.
	const float Want = FMath::Clamp(Target, Lo * Reach, Hi * Reach);
	Aim = Lag < 0.02f ? Want : FMath::FInterpConstantTo(Aim, Want, Dt, FMath::Lerp(40.f, 2.4f, FMath::Sqrt(Lag)));
	float Goal = Aim;
	if (Shake > 0.02f && Effort > 0.f)
	{
		Goal += Shake * (0.10f * FMath::Sin(Clock * 47.f + Seed) + (bDriven ? 0.13f * FMath::Sin(Clock * 6.1f + Seed * 1.7f) : 0.f));
	}
	float MaxRate = FMath::DegreesToRadians(Child->Part->MaxSpeed) * Tuning.JointSpeed * Pace * (1.f + (Surge - 1.f) * 0.5f);
	if (Group == EAnimalGroup::Arm && Goal < Angle - 0.3f)
	{
		MaxRate *= RaisePace; // Lifting is the wind-up; the violence is on the way down.
	}

	// A limp joint still has a little friction, so bodies fold instead of flail.
	const float Limp = Torque * 0.012f;
	const bool bWorking = MaxTorque > Limp;
	const float BendRate = bWorking ? FMath::Clamp((Goal - Angle) * Gain * Snap, -MaxRate, MaxRate) : 0.f;
	const float BendTorque = FMath::Max(MaxTorque, Limp);
	float SideRate = 0.f;
	float RollRate = 0.f;
	float SideTorque = Torque * 0.03f; // Loose, but not frictionless.
	if (IsFlexible())
	{
		SideTorque = FMath::Max(MaxTorque * 0.8f, Limp);
		if (bWorking)
		{
			// Spines swing about their upright axis; arms swing across the chest.
			const bool bArm = Group == EAnimalGroup::Arm || Group == EAnimalGroup::Leg;
			const float YawGoal = bArm ? 0.f : FMath::Clamp(SideTarget, -YawRange, YawRange);
			const float RollGoal = FMath::Clamp(bArm ? SideTarget : RollTarget, -RollRange, RollRange);
			SideRate = FMath::Clamp((YawGoal - Side) * Gain, -MaxRate, MaxRate);
			RollRate = FMath::Clamp((RollGoal - Roll) * Gain, -MaxRate, MaxRate);
			// The engine's motor turns about the limb's own axis, the joint about
			// the shoulder's; past a quarter turn from the middle they oppose.
			RollRate *= bArm ? FMath::Cos(Sense * Angle - (LowNow + HighNow) * 0.5f) : 1.f;
		}
	}

	Chaos::FPBDJointSettings S = H->GetSettings();
	if (LaxSet < 0.f || FMath::Abs(Laxity - LaxSet) >= 0.04f)
	{
		// A torn or broken joint gives in directions a sound one cannot. Neck and
		// jaw mostly give downward.
		LaxSet = Laxity;
		const bool bHangs = Group == EAnimalGroup::Neck || Group == EAnimalGroup::Head;
		LowNow = RawLo - Laxity * 0.22f;
		HighNow = RawHi + Laxity * (bHangs ? 0.65f : 0.30f);
		const float Wide = YawRange + Laxity * 0.42f;
		const float Twist = RollRange + Laxity * 0.42f;
		S.AngularMotionTypes[0] = Chaos::EJointMotionType::Limited;
		S.AngularLimits[0] = (HighNow - LowNow) * 0.5f;
		S.AngularMotionTypes[2] = Wide > 0.02f ? Chaos::EJointMotionType::Limited : Chaos::EJointMotionType::Locked;
		S.AngularLimits[2] = Wide;
		S.AngularMotionTypes[1] = Twist > 0.02f ? Chaos::EJointMotionType::Limited : Chaos::EJointMotionType::Locked;
		S.AngularLimits[1] = Twist;
		const FTransform InPart(ParentFrame(RestInParent, (LowNow + HighNow) * 0.5f), AttachInParent);
		S.ConnectorTransforms[1] = InPart * Parent->PartInBody;
	}
	// Order: twist (bend), swing 2 (roll, its axis points backward), swing 1 (yaw).
	S.bAngularSLerpPositionDriveEnabled = false;
	S.bAngularSLerpVelocityDriveEnabled = false;
	S.bAngularTwistPositionDriveEnabled = false;
	S.bAngularSwingPositionDriveEnabled = false;
	S.bAngularTwistVelocityDriveEnabled = true;
	S.bAngularSwingVelocityDriveEnabled = true;
	S.AngularDriveForceMode = Chaos::EJointForceMode::Force;
	S.AngularDriveStiffness = Chaos::FVec3(0);
	S.AngularDriveDamping = Chaos::FVec3(Torque / FullTorqueError);
	S.AngularDriveVelocityTarget = Chaos::FVec3(Sense * BendRate, -RollRate, SideRate);
	// A cap of zero would mean no cap at all, so it never gets there.
	S.AngularDriveMaxTorque = Chaos::FVec3(FMath::Max(BendTorque, 1.f), FMath::Max(SideTorque, 1.f), FMath::Max(SideTorque, 1.f));
	H->SetSettings(S);
}
