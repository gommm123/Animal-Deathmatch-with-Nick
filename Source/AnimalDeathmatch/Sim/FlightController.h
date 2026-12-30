#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

/** One wing: how it is held now and where the muscles want it. */
struct FWing
{
	/** 0 folded against the body, 1 spread right out. */
	float Spread = 0.f;
	/** Up from level, radians. */
	float Flap = 0.f;
	/** What is left of it: bone, flesh and nerve. */
	float Good = 1.f;
	/** The push of the air on it last step, kg cm/s2, for feathers that bend and for the tests. */
	float Load = 0.f;
	/** Where it was, to know how fast it really moved. */
	FVector Hand = FVector::ZeroVector;
	FVector Air = FVector::ZeroVector;
	bool bKnown = false;
};

/** Where one foot has hold of somebody. */
struct FTalon
{
	FAnimalBody* Part = nullptr;
	FVector Spot = FVector::ZeroVector;
	float Rest = 0.f;
};

/**
 * Wings. Every beat is a real stroke of two jointed limbs, and what holds the animal up
 * is the air those limbs actually push, worked out from how fast and at what angle each
 * one moved. Nothing floats: without beats it glides down, nose down it dives, too slow
 * it drops. On the ground the wings are front legs like anybody's, and none of this runs.
 *
 * The talons take hold of what they have touched and keep it with a spring of limited
 * strength; whether it leaves the ground is then a matter of weight against lift.
 */
class ANIMALDEATHMATCH_API FFlightController
{
public:
	enum class EState : uint8 { Ground, Springing, Aloft, Tumbling };

	void Setup(FAnimalSim* InAnimal);
	void Step(float Dt);
	void PoseJoints();

	bool Has() const;
	/** Off the ground on its wings, or on the way there. Balance and gait keep out of it. */
	bool IsAloft() const { return State == EState::Springing || State == EState::Aloft; }
	bool IsTumbling() const { return State == EState::Tumbling; }
	bool IsDiving() const { return IsAloft() && Nose > 0.55f; }
	bool IsHolding() const { return Talons[0].Part || Talons[1].Part; }
	/** Has somebody by the feet and their weight is off the ground. */
	bool IsCarrying() const { return IsHolding() && Clear > 0.25f; }
	bool IsBuffeting() const { return Buffet > 0.f; }
	/** Up on its feet to have the wings free, radians. */
	float Lean() const { return State == EState::Ground && Buffet > 0.f ? -0.18f : 0.f; }
	FAnimalBody* Held() const { return Talons[0].Part ? Talons[0].Part : Talons[1].Part; }
	/** A blow. In the air that can be the end of the flight. */
	void Struck(const FAnimalBody& Where, float Force);
	void LetGo();
	/** Out of the air: no more beats until it has caught itself or hit the ground. */
	void Fall();

	/** Share of the lift of two sound wings, 0..1. */
	float WingPower() const;
	/** Kilograms two wings could hold up right now, itself included. */
	float Capacity() const;
	/** What it would weigh on the feet: their mass, and what they can still do to stay where they are. */
	static float Heft(const FAnimalSim& Foe);
	float Height() const;
	/** How strongly the talons of this foot can close, 0..1. */
	float GripOf(int32 Foot) const;

	FWing Wings[2]; // Left, right.
	FTalon Talons[2];
	/** Wind in it: 1 fresh, 0 it can hardly lift a wing. Comes back on the ground and, slowly, on a glide. */
	float Breath = 1.f;
	/** 1 locked on, 0 about to be shaken off. */
	float Grip = 1.f;
	/** Tail feathers, 0 closed, 1 fanned. */
	float Fan = 0.f;
	/** Seconds the one it holds has been off the ground. */
	float Clear = 0.f;
	/** For the tests and the CPU. */
	int32 Beats = 0, Catches = 0;
	float LastBeat = -100.f, LandedAt = -100.f, MissedAt = -100.f, LostAt = -100.f;
	/** The way it wants to go, level, or zero. */
	FVector Going = FVector::ZeroVector;

private:
	FAnimalSim* Animal = nullptr;
	EState State = EState::Ground;
	float Time = 0.f;
	/** Nose down, radians, and leaning into the turn, + right. */
	float Nose = 0.f;
	float Bank = 0.f;
	/** Where in a stroke it is: below zero wings coming up, above going down. */
	float Stroke = -1.f;
	bool bDown = false;
	float Quality = 0.f;
	float Buffet = 0.f;
	float BuffetRest = 0.f;
	float Maul = 0.f;
	float Stunned = 0.f;
	float Reached = -1.f;
	bool bWasBeat = false;
	bool bWasBuffet = false;

	void ToGround(bool bHard);
	void Spring();
	void Beat(float Dt);
	void HoldWings(float Dt);
	/** Turns arm and hand toward these, with the strength this wing has left. */
	void Muscle(int32 i, const FQuat& ArmTo, const FQuat& HandTo, float Limp);
	void Fly(float Dt);
	void Air(int32 i, float Dt);
	void Attitude(float Dt);
	void StepTalons(float Dt);
	void StepBuffet(float Dt);
	FVector SpanOf(int32 i) const;
	FQuat PoseOf(int32 i, bool bHand) const;
};
