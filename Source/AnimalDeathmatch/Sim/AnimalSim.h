#pragma once

#include "CoreMinimal.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"
#include "Sim/AnimalActions.h"
#include "Sim/AnimalBody.h"
#include "Sim/AnimalHealth.h"
#include "Sim/BalanceController.h"
#include "Sim/BeakController.h"
#include "Sim/BiteSystem.h"
#include "Sim/BoxerController.h"
#include "Sim/BulkController.h"
#include "Sim/FlightController.h"
#include "Sim/FootworkController.h"
#include "Sim/GrabSystem.h"
#include "Sim/FightTypes.h"
#include "Sim/JointMotor.h"
#include "Sim/LegStrike.h"
#include "Sim/Locomotion.h"

class FCombatSystem;

/** A two-joint limb: shoulder and elbow, or hip and knee. */
struct FLimb
{
	EAnimalGroup Group = EAnimalGroup::Leg;
	EAnimalSide Side = EAnimalSide::Left;
	FJointMotor* Upper = nullptr;
	FJointMotor* Lower = nullptr;
};

/** A paw or foot: welded to its limb while whole, a weight on a rag when broken. */
struct FEndJoint
{
	FAnimalBody Body;
	FAnimalBody* Carrier = nullptr;
	Chaos::FJointConstraintPhysicsProxy* Proxy = nullptr;
	EFracture Set = EFracture::None;
	/** How far it has swung from where it belongs, radians. */
	float Swing() const;
	/** What the solver could not hold together is put right before anyone sees it. */
	void StayOn();
	void Step(const FAnimalTuning& Tuning, float Muscle);

private:
	bool bReady = false;
	/** How far the sole is turned against the leg to lie flat, radians. */
	float Level = 0.f;
	void KeepLevel(class Chaos::FPBDJointConstraintHandle& H);
};

/**
 * A complete articulated animal on the physics thread: its bodies, a muscle for
 * every joint, its reflexes and its condition. Built entirely from a species
 * asset; nothing in here asks which animal it is.
 */
class ANIMALDEATHMATCH_API FAnimalSim
{
public:
	/** Kept alive by the fighter actor for as long as the simulation runs. */
	const UAnimalSpecies* Species = nullptr;
	FAnimalTuning Tuning;
	int32 Player = 0;

	TArray<FAnimalBody> Bodies;
	TArray<FJointMotor> Motors;
	TArray<FEndJoint> Ends;     // Paws and feet.
	TArray<FAnimalBody*> Trunk; // The spine segments, hips first.
	TArray<FLimb> Limbs;        // Legs left and right, then arms left and right.
	TArray<FJointMotor*> Tail;
	FAnimalBody* Head = nullptr;
	FJointMotor* Neck = nullptr;
	FJointMotor* Skull = nullptr;
	FJointMotor* Jaw = nullptr;

	FAnimalHealth Health;
	FBalanceController Balance;
	FGaitController Gait;
	FFootingReflex Feet;
	FLeapController Leap;
	FBiteSystem Bite;
	FGrabSystem Paws;
	FBoxerController Boxer;
	FFootworkController Run;
	FBulkController Bulk;
	FLegStrike Legs;
	FBeakController Beak;
	FFlightController Flight;

	FAnimalSim* Opponent = nullptr;
	FCombatSystem* Combat = nullptr;
	TArray<FFightEvent>* Events = nullptr;

	FAnimalCommands Commands;
	bool bControlEnabled = true;
	/** Which way "right" is for whoever watches; left/right keys follow the screen. */
	FVector ScreenRight = FVector::ForwardVector;
	/** Yaw it is trying to face, radians. */
	float Heading = 0.f;
	float Clock = 0.f;
	/** 0..1 while a one-armed swing is carrying the body forward. */
	float Lunging = 0.f;
	/** For tests: neck and head turned this far to the side, whoever stands there. */
	TOptional<float> ForcedLook;
	/** 0..1: how hard it is thrashing about right now. Loosens grips on it. */
	float Struggle = 0.f;
	/** Let go of in the air, until this time: no feet under it, and nothing to break the fall with. */
	float DroppedUntil = -1.f;
	/** The first part of it to hit the ground takes the fall; what follows only comes down after it. */
	bool bDropPaid = false;

	FAnimalSim() = default;
	UE_NONCOPYABLE(FAnimalSim);

	void Setup(const UAnimalSpecies* InSpecies, const FAnimalTuning& InTuning, int32 InPlayer, float InHeading);
	/** Reads every body; false until all of them exist on the physics thread. */
	bool Read();
	void Step(float Dt);
	void Fill(FAnimalView& Out) const;

	float Command(EAnimalAction A) const;
	FVector Forward() const { return FVector(FMath::Cos(Heading), FMath::Sin(Heading), 0); }
	FVector Rightward() const { return FVector(-FMath::Sin(Heading), FMath::Cos(Heading), 0); }
	/** +1 when facing the right of the screen, -1 when facing the left. */
	float Facing() const { return (Forward() | ScreenRight) >= 0.0 ? 1.f : -1.f; }
	FVector TowardOpponent() const;
	FVector TorsoCenter() const;
	FVector CenterOfMass() const;
	bool IsTurned() const { return Turned > 0.f; }
	int32 FeetPlanted() const;
	bool IsAnyGrounded() const;
	const FLimb& Limb(EAnimalGroup Group, EAnimalSide Side) const;
	FJointMotor* MotorOf(const FAnimalBody& Body);
	/** The bend that points a straight arm at this place, not yet limited to what the joint can do. */
	float ShoulderAngleTo(const FJointMotor& Shoulder, const FVector& At) const;
	/** The part a blow at this point really lands on: low on a muzzle is a jaw. */
	FAnimalBody& Struck(FAnimalBody& Touched, const FVector& At);
	/** A blow on something already hurt makes it let go for a moment. */
	void Flinch(FAnimalBody& Body, float Seconds);
	void Emit(EFightEvent Type, const FVector& At = FVector::ZeroVector);

	static float YawOf(const FAnimalBody& Body);

private:
	float Turned = 0.f;
	bool bTurnHeld = false;
	bool bPressed[NumAnimalActions] = {};
	float Smooth[NumJointActions] = {};
	/** Which motor each joint action drives. */
	FJointMotor* Bound[NumJointActions] = {};

	void MeasureStruggle(float Dt);
	void Steer(float Dt);
	void DriveJoints(float Dt);
	void ApplyJointKeys(float Dt);
	void CommitWeight();
	void AimArms();
	void PoseSpine();
	void Scramble(float Amount);
	void Reel();
};
