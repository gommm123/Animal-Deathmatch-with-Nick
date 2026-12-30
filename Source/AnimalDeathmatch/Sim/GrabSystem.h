#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;
struct FLimb;

/**
 * Front paws that hold on. A paw touching the opponent while the key is down is
 * tied to that spot by a limited spring. Weight does the pinning; thrashing wears
 * the hold out.
 *
 * Where ClawHook is set the paws carry hooks instead. The key puts the claws out and
 * reaches; a claw only goes in where the paw has really struck, each paw holds by
 * itself, and how deep it is in decides what it can take. Pulling straight away from
 * the lion sets a hook; twisting off it, struggling, a blow on the arm that holds, or
 * more distance than an arm has, works it loose or tears it out through the skin.
 */
class ANIMALDEATHMATCH_API FGrabSystem
{
public:
	struct FHold
	{
		FAnimalBody* Part = nullptr;
		/** Where the paw closed, in the held part's own space. */
		FVector Spot = FVector::ZeroVector;
		/** Hooks: how well they are in, 1 to the root, 0 out; and for how long. */
		float Depth = 1.f;
		float Time = 0.f;
	};

	/** Left and right paw. */
	FHold Holds[2];
	/** 1 = fresh, 0 = slipping off. */
	float Grip = 1.f;
	/** Hooks: how far the claws are out, 0..1. */
	float Claws[2] = {};
	/** The hardest either hook is being pulled at, as a share of what it can take. */
	float Strain = 0.f;
	/** When it last lost a hold it wanted to keep, and when it last reached for one and closed on air. */
	float LostAt = -100.f;
	float MissedAt = -100.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	/** Hooks: reaching out, holding on, hauling in. After the player's own arm keys. */
	void PoseJoints(float Dt);
	void ReleaseAll();
	bool IsHolding() const { return Holds[0].Part || Holds[1].Part; }
	bool HasHooks() const;
	/** A bear: rears, throws both arms round what is in front of it, and crushes it as long as both paws have hold. */
	bool CanHug() const;
	bool IsHugging() const { return CanHug() && Holds[0].Part && Holds[1].Part; }
	/** Arms out and nothing in them yet; and open to whatever comes, because they closed on air. */
	bool IsOpeningArms() const { return HugTime >= 0.f && !IsHolding(); }
	bool IsSpent() const { return HugRest > 0.f; }
	/** 0..1: how tight it is. */
	float Squeeze = 0.f;
	int32 Crushes = 0;
	/** Hooks only: a paw that merely presses and holds is still aimed like any other arm. */
	bool IsReaching(int32 Paw) const { return (HasHooks() && (ReachTime[Paw] >= 0.f || Holds[Paw].Part)) || (CanHug() && (HugTime >= 0.f || Holds[Paw].Part)); }
	/** On top of a toppled opponent and hanging on. */
	bool IsPinning() const;
	/** Pulling the other way with something on the hooks. */
	bool IsHauling() const { return Haul > 0.3f; }
	/** Where the hooks of this paw are: the middle of the claws, not the pad. */
	FVector ClawAt(int32 Paw) const;
	/** What has worn its holds out so far, for tests: time, struggling, twisting, pulling, stretching, blows, falling; and how often they tore. */
	float Worn[8] = {};
	/** Touches of a reaching paw, and how many were too still, on their way out, or not at the claws. */
	int32 Tried[4] = {};
	/** 0..1: whether this paw can close on anything, and how hard. */
	float StrengthOf(int32 Paw) const;
	/** Radians it rises off its front feet to get its paws up. */
	float Rise() const;
	/** A blow on this animal: an arm that is struck loses some of what it had. */
	void Jolt(const FAnimalBody& Struck, float Force);

private:
	FAnimalSim* Animal = nullptr;
	float Cooldown = 0.f;
	float Rest[2] = {};
	/** Seconds into this paw's reach; below zero, not reaching. */
	float ReachTime[2] = { -1.f, -1.f };
	/** A reach is under way, and whether either paw has struck anything during it. */
	bool bReached = false;
	bool bStruck = false;
	float Haul = 0.f;
	bool bFoeStood = true;
	/** Seconds into opening the arms; below zero, not doing it. */
	float HugTime = -1.f;
	float HugRest = 0.f;
	float NextCrush = 0.f;
	bool bHugAsked = false, bWasHug = false;
	void StepHug(float Dt);
	void PoseHug();
	/** Over the shoulder and onto the back: where this arm wants to close. */
	FVector HugAt(int32 Paw) const;

	const FLimb& Arm(int32 Paw) const;
	void Try(int32 Paw);
	void Pull(int32 Paw);

	void StepHooks(float Dt);
	void TryHook(int32 Paw);
	void KeepHook(int32 Paw, float Dt);
	void LoseHook(int32 Paw, bool bTorn);
	void Wrestle(float Dt);
	FVector Mark() const;
	/** 1 while every joint between the two of them sits home, 0 when one is about to come apart: the skin tears first. */
	float JointsGive(int32 Paw) const;
	/** How much further off this spot is than the arm is long, cm. */
	float Overreach(int32 Paw, const FVector& At) const;
	/** Bends shoulder and elbow so that the claws are at this place. */
	void PutClaws(int32 Paw, const FVector& At);
};
