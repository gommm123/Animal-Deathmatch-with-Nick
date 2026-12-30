#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

/**
 * One leg used as a weapon while the other one carries the animal: drawn up while the
 * key is held, then driven out or down. What it does to anybody is up to the contact.
 */
class ANIMALDEATHMATCH_API FLegStrike
{
public:
	enum class EKind : uint8 { Kick, Stomp, Rake };

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	void PoseJoints();

	bool CanStrike() const;
	bool IsBusy() const { return Stage != EStage::None; }
	bool IsLoading() const { return Stage == EStage::Drawn; }
	/** A bird that strikes with its feet goes over backward to do it. */
	float Lean() const { return Kind == EKind::Rake && (Stage == EStage::Drawn || Stage == EStage::Going) ? -0.70f : 0.f; }
	/** This is the foot that is being driven at somebody right now. */
	bool IsDriving(const FAnimalBody& B) const;
	EKind GetKind() const { return Kind; }
	/** Tells it that it has met something. A brush on the way there does not count. */
	void Land() { bLanded = true; }
	bool HasLanded() const { return bLanded; }
	float MissedAt = -100.f;

private:
	enum class EStage : uint8 { None, Drawn, Going, Back };
	FAnimalSim* Animal = nullptr;
	EStage Stage = EStage::None;
	EKind Kind = EKind::Kick;
	int32 Leg = 1;
	float Time = 0.f;
	float Load = 0.f;
	bool bLanded = false;
	bool bWas[2] = {};
	/** Pressed while it was still busy with the last one, and held since. */
	bool bAsked[2] = {};
	void Pose(int32 Which);
};
