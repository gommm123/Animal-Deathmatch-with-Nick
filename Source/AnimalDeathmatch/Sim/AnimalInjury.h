#pragma once

#include "CoreMinimal.h"

struct FAnimalPart;

enum class EFracture : uint8 { None, Broken, Shattered };
enum class EInjuryStage : uint8 { Fine, Minor, Moderate, Severe, Critical };
enum class EWoundKind : uint8 { Bruise, Scratch, Bite, Fracture };

/** Function lost at which each stage begins, 0..100. */
constexpr float InjurySteps[5] = { 0.f, 8.f, 26.f, 50.f, 78.f };

/**
 * Damage to one anatomical region: a shoulder, a paw, a neck. Kinds of hurt pile
 * up separately, because a snapped bone, a chewed muscle, a slashed tendon and a
 * swollen joint do not fail in the same way. The curves turn that damage into
 * what the joint can still do.
 */
struct ANIMALDEATHMATCH_API FZoneInjury
{
	FName Id;
	float Bone = 1.f;
	bool bCore = false;

	float Trauma = 0.f;  // Bruising and swelling: stiff, sore, short of reach.
	float Cuts = 0.f;    // Slashes: bleed, and slow the tendons under them.
	float Flesh = 0.f;   // Muscle bitten or torn away: weak, shaking, late.
	float Stress = 0.f;  // Bone cracking under repeated blows; at 100 it goes.
	EFracture Fracture = EFracture::None;

	/** How much of this region's job it can no longer do, 0..100. */
	float Severity() const;
	EInjuryStage Stage() const;
	/** Strength left, 0..1. Bone carries the load, muscle makes it. */
	float Force() const;
	/** How fast it still moves. Cuts matter most here. */
	float Pace() const;
	/** Share of its range it can still be made to use. */
	float Reach() const;
	/** How loosely the joint hangs together, 0..1: bends where it should not. */
	float Laxity() const;
	/** Trembling when asked to work, 0..1. */
	float Shake() const;
	/** How late it answers, 0..1. */
	float Lag() const;
};

/** A mark on the skin, kept in the part's own space for the wound visuals to come. */
struct FWoundMark
{
	EWoundKind Kind = EWoundKind::Bruise;
	FVector Position = FVector::ZeroVector;
	FVector Into = FVector::ZeroVector;
	float Size = 1.f;
};

/** Everything wrong with one rigid body, which holds one or two regions. */
struct ANIMALDEATHMATCH_API FInjuryState
{
	TArray<FZoneInjury, TInlineAllocator<2>> Zones;
	float Bleeding = 0.f; // Blood lost per second from this part.
	/** The part of that which is torn too deep to clot: it lasts most of a fight. */
	float Deep = 0.f;
	TArray<FWoundMark> Wounds;

	void Setup(const FAnimalPart& Part);

	FZoneInjury& Main() { return Zones[0]; }
	const FZoneInjury& Main() const { return Zones[0]; }
	/** The shoulder, hip, paw or foot; the piece itself where there is none. */
	FZoneInjury& Joint() { return Zones.Last(); }
	const FZoneInjury& Joint() const { return Zones.Last(); }

	float Trauma() const { return Sum(&FZoneInjury::Trauma); }
	float Cuts() const { return Sum(&FZoneInjury::Cuts); }
	float Flesh() const { return Sum(&FZoneInjury::Flesh); }
	EFracture WorstFracture() const;
	float Total() const;
	bool IsDestroyed() const { return Trauma() >= 100.f || Total() >= 100.f; }
	/** Past saving, for a part an animal cannot live without. */
	bool IsFatal() const;
	float Strength() const;
	void AddWound(EWoundKind Kind, const FVector& Position, const FVector& Into, float Size);

private:
	float Sum(float FZoneInjury::*Member) const;
};
