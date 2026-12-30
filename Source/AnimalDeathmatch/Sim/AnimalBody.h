#pragma once

#include "CoreMinimal.h"
#include "Data/AnimalSpecies.h"
#include "Sim/AnimalInjury.h"

class FAnimalSim;
struct FAnimalBody;

namespace Chaos
{
	class FSingleParticlePhysicsProxy;
	class FJointConstraintPhysicsProxy;
}

/** One touch, as seen by the body that reports it, before the solver answered it. */
struct FBodyContact
{
	/** Null when it touched the world. */
	FAnimalBody* Other = nullptr;
	/** The bodies whose motion counts: a dangling paw moves apart from its limb. */
	const FAnimalBody* Via = nullptr;
	const FAnimalBody* OtherVia = nullptr;
	FVector Position = FVector::ZeroVector;
	/** Points toward the body reporting the contact. */
	FVector Normal = FVector::UpVector;
	EAnimalShapeTag Tag = EAnimalShapeTag::Body;
	EAnimalShapeTag OtherTag = EAnimalShapeTag::Body;
};

/**
 * One independently simulated piece of an animal, as the physics thread sees it.
 * Wraps the engine's rigid body so the rest of the simulation can talk about
 * parts: X forward, Y right, Z up, the joint at the origin.
 */
struct ANIMALDEATHMATCH_API FAnimalBody
{
	static constexpr float MaxSpeed = 2200.f; // cm/s
	static constexpr float MaxSpin = 24.f;    // rad/s

	const FAnimalPart* Part = nullptr;
	FAnimalSim* Animal = nullptr;
	FAnimalBody* Parent = nullptr;
	int32 Index = 0;

	Chaos::FSingleParticlePhysicsProxy* Proxy = nullptr;
	/** Constant: this part's frame inside the engine body's frame. */
	FTransform PartInBody;

	FInjuryState Injury;
	bool bGrounded = false;
	/** Body weight thrown in behind this part right now, kg: a punch with the hips in it. */
	float Backing = 0.f;
	/** How hard it is up against another part of its own body, cm. */
	float Pressed = 0.f;
	/** Resting on top of the opponent. */
	bool bPropped = false;
	/** How a wall pushes back on something too light to be stopped by it, cm/s2. */
	FVector Cushion = FVector::ZeroVector;
	TArray<FBodyContact> Contacts;
	/** Grip of the sole right now; the footing reflex changes it. */
	float Friction = 0.35f;

	/** State at the start of this step. */
	FTransform Frame;
	FVector Com = FVector::ZeroVector;
	FVector V = FVector::ZeroVector;
	FVector W = FVector::ZeroVector;
	/** Motion just before the last solver step: what it was carrying INTO a contact. */
	FVector PreV = FVector::ZeroVector;
	FVector PreW = FVector::ZeroVector;

	/** True for the pieces that end in a paw or foot. */
	bool bHasEnd = false;
	/** The paw or foot itself, once its bones have gone and it hangs loose. */
	FAnimalBody* LooseEnd = nullptr;
	FVector Ankle = FVector::ZeroVector;
	FVector RestDown = FVector::DownVector;
	/** What points straight down when the sole is flat. */
	FVector SoleDown = FVector::DownVector;

	void Setup(FAnimalSim* InAnimal, const FAnimalPart* InPart, int32 InIndex);
	/** Reads the engine body; false until it exists on the physics thread. */
	bool Read();

	FVector Forward() const { return Frame.GetUnitAxis(EAxis::X); }
	FVector Right() const { return Frame.GetUnitAxis(EAxis::Y); }
	FVector Up() const { return Frame.GetUnitAxis(EAxis::Z); }
	FVector ToWorld(const FVector& Local) const { return Frame.TransformPositionNoScale(Local); }
	FVector ToLocal(const FVector& World) const { return Frame.InverseTransformPositionNoScale(World); }
	FVector VelocityAt(const FVector& P) const { return V + FVector::CrossProduct(W, P - Com); }
	FVector PreVelocityAt(const FVector& P) const { return PreV + FVector::CrossProduct(PreW, P - Com); }

	void AddForce(const FVector& F);
	void AddForceAt(const FVector& F, const FVector& Point);
	void AddTorque(const FVector& T);
	void AddImpulse(const FVector& J);
	void AddImpulseAt(const FVector& J, const FVector& Point);

	bool IsLimb() const { return Part->Group == EAnimalGroup::Arm || Part->Group == EAnimalGroup::Leg; }
	/** The region a point in the world belongs to. */
	FZoneInjury& ZoneAt(const FVector& World);
	/** Mass that gets behind a blow: a fist brings some of its arm with it. */
	float EffectiveMass() const;
	/** Nearest gap between a point and this body's capsules, cm. */
	double DistanceTo(const FVector& World) const;
	/** The outermost working point: claw tips, knuckles, tail tip. */
	FVector Tip() const;

	/** A damped spring between points on two bodies, with a breaking-strength cap. */
	/** Returns how hard it was pulled, as a share of what it can take. */
	static float Tie(FAnimalBody& A, const FVector& AtA, FAnimalBody& B, const FVector& AtB, float Stiffness, float Damping, float Limit);
};
