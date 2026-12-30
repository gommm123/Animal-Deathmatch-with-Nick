#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
class FJointMotor;
struct FAnimalBody;

/**
 * An axe on a long neck. Holding the key draws it back, letting go swings it, and what
 * else is held says how: over the top, straight down, a thrust, or round from the side.
 * The neck and head are swung by their own joints at a real place on the opponent; if
 * the hook of the beak gets behind something it stays there and pulls, until it tears
 * out or is shaken off.
 */
class ANIMALDEATHMATCH_API FBeakController
{
public:
	enum class EKind : uint8 { Hook, Down, Thrust, Sweep };
	enum class EStage : uint8 { None, Drawn, Going, Caught, Back };

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	void PoseJoints();

	bool Has() const;
	bool IsBusy() const { return Stage != EStage::None; }
	bool IsDrawn() const { return Stage == EStage::Drawn; }
	bool IsStriking() const { return Stage == EStage::Going; }
	bool IsSweeping() const { return Stage == EStage::Going && Kind == EKind::Sweep; }
	bool IsCaught() const { return Stage == EStage::Caught; }
	/** Open to whatever comes: the last one went past them. */
	bool IsSpent() const { return Stage == EStage::Back && !bLanded; }
	EKind GetKind() const { return Kind; }
	FAnimalBody* Caught() const { return Stage == EStage::Caught ? Prey : nullptr; }
	/** What it adds to how far the body leans, radians. */
	float Lean() const { return LeanNow; }
	/** Called for every blow this animal lands. */
	const FVector& Target() const { return Mark; }
	void Struck(const FAnimalBody& With, FAnimalBody& On, const FVector& At, float Force);
	/** The point of the hook. */
	FVector Point() const;
	/** 1 fast, 0 about to come out. */
	float Hold = 0.f;
	/** How hard it is pulling at them, 0..1. */
	float Strain = 0.f;
	/** For the tests and the CPU. */
	float MissedAt = -100.f, CaughtAt = -100.f;
	int32 Catches = 0;

private:
	FAnimalSim* Animal = nullptr;
	EStage Stage = EStage::None;
	EKind Kind = EKind::Hook;
	float Time = 0.f;
	float Load = 0.f;
	float Rest = 0.f;
	float Side = 1.f;
	float LeanNow = 0.f;
	bool bLanded = false;
	bool bWas = false;
	/** Pressed too early, and held since: it begins as soon as the neck is back. */
	bool bAsked = false;
	bool bFirstPull = false;
	FVector Mark = FVector::ZeroVector;
	FAnimalBody* Prey = nullptr;
	FVector Spot = FVector::ZeroVector;

	void Choose();
	void Aim();
	void Pull(float Dt);
	void LetGo(bool bTorn);
	/** Bends neck and head so that the point of the beak is at this place. */
	void Reach(const FVector& At, float& NeckTo, float& HeadTo) const;
	float PitchOf(const FJointMotor& M, float AtAngle) const;
};
