#pragma once

#include "CoreMinimal.h"
#include "Sim/AnimalActions.h"
#include "Sim/AnimalInjury.h"
#include "Sim/AnimalHealth.h"
#include "Sim/BalanceController.h"

/** What crosses between the game thread and the physics thread. Plain data only. */

enum class EFightEvent : uint8
{
	// Blows. Everything after Wrench is about one animal.
	Blunt, Slash, Bite, Crush, Wrench, Ground,
	BiteMissed, Whiffed, Fell, GotUp, Leapt, Landed, Pounced, KnockedOut, WokeUp, Defeated, Grabbed, RollStarted, Kicked,
	/** A charge set off, a swing of the head, claws torn out or shaken off, and an opponent put on the ground by whoever had hold of it. */
	Charged, Swept, LostGrip, Takedown
};

/** Something happened that sound, effects, camera or tests may care about. */
struct FFightEvent
{
	EFightEvent Type = EFightEvent::Blunt;
	/** Which fighter did it; INDEX_NONE for the ground. */
	int32 Attacker = INDEX_NONE;
	int32 AttackerPart = INDEX_NONE;
	int32 Victim = INDEX_NONE;
	int32 VictimPart = INDEX_NONE;
	FName Zone;
	FVector Position = FVector::ZeroVector;
	FVector Direction = FVector::ZeroVector;
	/** The same two in the struck part's own space, so a mark stays where it was made. */
	FVector Local = FVector::ZeroVector;
	FVector LocalDirection = FVector::ZeroVector;
	/** The region is a shoulder, hip, paw or foot rather than the shaft of the part. */
	bool bJointZone = false;
	float Speed = 0.f;
	float Force = 0.f;
	float Damage = 0.f;
	/** New break caused by this blow. */
	EFracture Fracture = EFracture::None;
	bool bOverhand = false;
	float Time = 0.f;

	bool IsBlow() const { return Type <= EFightEvent::Ground; }
	/** 0..1: how hard the presentation should react. */
	float Weight() const
	{
		float W = FMath::Clamp(Force / 11.f, 0.f, 1.f);
		if (Fracture != EFracture::None) { W = FMath::Max(W, 0.8f); }
		if (Type == EFightEvent::Wrench) { W = FMath::Max(W, 0.75f); }
		if (Type == EFightEvent::Bite) { W = FMath::Max(W, 0.55f); }
		return W;
	}
};

/** Written by whoever drives an animal. */
struct FAnimalCommands
{
	float Value[NumAnimalActions] = {};
	/** When false (countdown, defeat) commands are ignored. */
	bool bEnabled = true;

	float& operator[](EAnimalAction A) { return Value[static_cast<int32>(A)]; }
	void Clear() { FMemory::Memzero(Value); }
};

struct FZoneView
{
	FName Id;
	float Severity = 0.f;
	EInjuryStage Stage = EInjuryStage::Fine;
	EFracture Fracture = EFracture::None;
	float Cuts = 0.f;
	float Flesh = 0.f;
};

struct FPartView
{
	TArray<FZoneView, TInlineAllocator<2>> Zones;
	FTransform Frame;
	FVector Velocity = FVector::ZeroVector;
	FVector Spin = FVector::ZeroVector;
	/** Joint bend from the resting stance, radians, + nose-down; and strength left. */
	float Angle = 0.f;
	float Target = 0.f;
	float Hold = 1.f;
	float Reach = 1.f;
	float Gap = 0.f;
	bool bGrounded = false;
	/** Blood lost per second from here. */
	float Bleeding = 0.f;
	/** How far a broken paw or foot has flopped, radians. */
	float EndSwing = 0.f;
};

/** One animal's state, copied out after each step for drawing, sound and tests. */
/** How a runner is doing: cm/s, cm/s2, rad/s, and two marks out of 1. */
struct FRunView { float Speed = 0.f, Accel = 0.f, TurnRate = 0.f, Placement = 0.f, Efficiency = 0.f; };
struct FFootView { bool bDown = false, bLifted = false, bDriving = false; float Quality = 0.f; };

struct FAnimalView
{
	TArray<FPartView> Parts;
	EPosture Posture = EPosture::Standing;
	float Footing = 1.f;
	float Lean = 0.f;
	float Heading = 0.f;
	float LegSupport = 1.f;
	float BloodRatio = 1.f;
	float Dizziness = 0.f;
	float Reeling = 0.f;
	float Struggle = 0.f;
	float Knockout = 0.f;
	/** How rattled the brain is, how awake it is, and how far the mouth is open; all 0..1, for the eyes. */
	float Concussion = 0.f;
	float Awake = 1.f;
	float Gape = 0.f;
	FVector Mouth = FVector::ZeroVector;
	bool bConscious = true;
	bool bDead = false;
	bool bGripping = false;
	bool bHolding = false;
	bool bPinning = false;
	/** Both arms round somebody. */
	bool bHugging = false;
	bool bRolling = false;
	bool bKicking = false;
	bool bCharging = false;
	/** Has something in its jaws and is shaking it. */
	bool bShaking = false;
	/** How far its front claws are out, left and right, 0..1; how deep they are in, and how hard they are being pulled at. */
	float Claws[2] = {};
	float Hooked[2] = {};
	float Strain = 0.f;
	/** The hook of a beak is behind something; on the wing; with somebody in its talons and off the ground. */
	bool bCaught = false;
	bool bAloft = false;
	bool bCarrying = false;
	/** Wings, left and right: 0 open, 1 folded, and the push of the air on them. The tail, 0 shut, 1 fanned. */
	float Fold[2] = { 1.f, 1.f };
	float WingLoad[2] = {};
	float TailFan = 0.f;
	/** Beats so far: each one is heard. */
	int32 Beats = 0;
	/** 1 fresh, 0 too tired to beat its wings. */
	float Breath = 1.f;
	bool bRunning = false;
	/** How far a boxer has slipped to its right, -1..1. */
	float Slip = 0.f;
	FRunView Run;
	/** Hind left and right, front left and right. */
	FFootView Feet[4];
	/** 1 = locked on, 0 = about to be shaken off; for teeth or paws. */
	float Grip = 1.f;
	EDefeatCause Cause = EDefeatCause::None;
	FVector Center = FVector::ZeroVector;
	FVector Velocity = FVector::ZeroVector;
};

struct FFightView
{
	FAnimalView Animals[2];
	int32 NumAnimals = 0;
	/** The physics came apart: a body that is nowhere, or far outside the arena. The round is worth nothing. */
	bool bLost = false;
	/** Physics steps taken so far. */
	int64 Step = 0;
	float Time = 0.f;
};
