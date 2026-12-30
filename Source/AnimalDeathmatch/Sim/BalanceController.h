#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

enum class EPosture : uint8 { Standing, Down, Rising };

/** How a trunk part sits compared with its resting stance, radians. */
struct FTrunkAngles
{
	float Pitch = 0.f; // + nose down
	float Yaw = 0.f;   // + turned right of the heading
	float Roll = 0.f;  // + right side down
};

/**
 * The inner ear. Twists the trunk toward "upright, facing my heading" with a
 * limited torque while the feet are planted, and gives up when the animal is
 * knocked past its tipping point: forward, backward or sideways.
 */
class ANIMALDEATHMATCH_API FBalanceController
{
public:
	EPosture Posture = EPosture::Standing;
	/** 1 = rock solid, 0 = about to go over. */
	float Footing = 1.f;
	float DownTimer = 0.f;
	/** Current torso pitch command, smoothed. Radians, negative = rearing up. */
	float Pitch = 0.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);
	/** Reflexes: keep the hind legs under the body whatever the trunk is doing. */
	void PoseJoints();

	float Support() const;
	bool IsStanding() const { return Posture == EPosture::Standing; }
	FTrunkAngles TrunkAngles(const FAnimalBody& Body) const;
	/** Total lean away from where the torso was told to be, radians. */
	float TiltError() const;
	/** Lean beyond anything the torso keys could have asked for: really falling. */
	float FallError() const;
	/** Called for every solid hit taken. Force is in combat units. */
	void Shake(float Force);
	/** Off its feet, or out of the air. Unheard: it was down already and is only kept there. */
	void KnockDown(bool bHeard = true);
	/** +1 when all the trouble is on the right, -1 on the left. */
	float Lopsided() const;

private:
	FAnimalSim* Animal = nullptr;
	float Rise = 1.f;
	float RecentRear = 0.f;
	float Steady = 0.f;
	float TimeDown = 0.f;
	bool bWasLoaded[4] = {};

	void Topple();
	void Totter(float Dt);
	float ArmEffort() const;
	void ApplyRighting(float RightingGain, float Dt);
};
