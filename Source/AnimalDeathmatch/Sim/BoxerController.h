#pragma once

#include "CoreMinimal.h"

class FAnimalSim;

/**
 * An upright fighter that boxes: slips to either side, ducks, sways back, throws straight
 * punches out of a guard, and kicks with both feet while it stands on its tail. All of it is
 * the same joints and motors as everybody else's; this only decides where they aim. A dodge
 * works because the head is no longer there.
 */
class ANIMALDEATHMATCH_API FBoxerController
{
public:
	enum class EKick : uint8 { None, Loading, Flying, Recovering };

	/** How far over to its own right the upper body has slipped, -1..1. */
	float Slip = 0.f;
	/** How far the knees are bent on purpose, 0..1. */
	float Duck = 0.f;
	EKick Kick = EKick::None;
	/** 0..1: how far back on the tail it has rocked. */
	float Load = 0.f;
	/** This kick has already struck something. */
	bool bLanded = false;
	/** When it last let go with one. */
	float LastKick = -100.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	bool IsBoxer() const;
	/** What a fist from this shoulder goes for: the jaw while it is in line, the body when the head has swung away. */
	FVector MarkFor(const class FJointMotor& Shoulder) const;
	void Step(float Dt);
	/** Joint targets; called after the ordinary keys have had their say. */
	void PoseJoints();
	/** Radians the trunk leans over to its right. */
	float Lean() const;
	/** Extra radians of rocking back while a kick loads. */
	float RockBack() const;
	float Bend() const { return Stoop; }
	/** How much the legs hold up the body right now: folded knees let it sink. */
	float Sink() const;
	/** The legs are out, or have been until just now: a sole that arrives late still arrives. */
	bool IsKicking() const { return Kick == EKick::Flying || (Kick == EKick::Recovering && !bLanded && Time < 0.18f); }
	/** Used up and open, for a moment. */
	bool IsSpent() const { return Kick == EKick::Recovering; }

private:
	FAnimalSim* Animal = nullptr;
	float Time = 0.f;
	float Power = 0.f;
	/** When in the flight the legs shot out; below zero, they have not yet. */
	float Snapped = -1.f;
	/** How long each side key has been down: a tap slips, holding it steps. */
	float Held = 0.f;
	/** Rest before the next burst of the feet, and what is left of this one. */
	float DashRest = 0.f;
	float DashLeft = 0.f;
	FVector Dash = FVector::ZeroVector;
	bool bWasSide = false, bWasBack = false, bWasDown = false;
	void Burst(const FVector& Velocity);
	FVector Way = FVector::ForwardVector;

	void Launch();
	/** The shoulder angle that puts a straight arm on the opponent, for this shoulder. */
	/** Radians it bends forward to get its fists down to something low. */
	float Stoop = 0.f;
	float AimOf(const class FJointMotor& Shoulder) const;
};
