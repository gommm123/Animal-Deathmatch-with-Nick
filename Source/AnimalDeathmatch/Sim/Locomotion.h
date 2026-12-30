#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
class FJointMotor;
struct FAnimalBody;
struct FLimb;

/**
 * The shuffle keys: swing the same hip, knee, shoulder and elbow motors the
 * player has on individual keys, in a clumsy rhythm, forward, backward or
 * sidestepping. Any joint the player is holding is left alone.
 */
class ANIMALDEATHMATCH_API FGaitController
{
public:
	float Phase = 0.f;
	/** Signed blend, + is forward (the way the animal faces). */
	float Drive = 0.f;
	/** Signed blend, + is to the animal's own right. */
	float Strafe = 0.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void PoseJoints(float Dt);

private:
	FAnimalSim* Animal = nullptr;
	float NextHop = 0.f;

	void HoldGround();
	/** Hind legs gone and down on its belly: it drags itself along by its front paws. */
	void Crawl(float Want, float Dt);
	void StepLimb(const FLimb& L, float LimbPhase, float Dir, float Amp, float SwingDeg, float LiftDeg, float Bend);
	void Push();
	void Brake(const FVector& Way, float Most);
};

/**
 * Makes hand-driven legs matter. A hind foot you push with digs in; a bent knee
 * lifts its foot free; paws you are not using slide instead of anchoring the
 * body. Also tells the balance reflex to give way while the legs fold.
 */
class ANIMALDEATHMATCH_API FFootingReflex
{
public:
	/** 0..1: how far the hips are being let down on purpose. */
	float Slack = 0.f;
	/** True while hind legs are being worked by hand. */
	bool bStriding = false;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	void Step(float Dt);

private:
	FAnimalSim* Animal = nullptr;
};

/**
 * Crouch and spring. Holding the key folds the hind legs; letting go straightens
 * them against the ground. The push is a real force shared over the body, scaled
 * by how long it was loaded and how healthy the legs are.
 */
class ANIMALDEATHMATCH_API FLeapController
{
public:
	float Charge = 0.f;
	/** In flight after a leap, until something solid is underfoot. */
	bool bLeaping = false;
	/** This leap has already hit the opponent. */
	bool bConnected = false;
	/** Clumsy moment after a leap that hit nothing. */
	float Stagger = 0.f;

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	bool IsLoading() const { return bLoading; }
	void Step(float Dt);
	void PoseJoints();

private:
	FAnimalSim* Animal = nullptr;
	bool bLoading = false;
	float PushLeft = 0.f;
	float Air = 0.f;
	float Cooldown = 0.f;
	FVector Accel = FVector::ZeroVector;
	FVector LaunchDir = FVector::ForwardVector;
	float LaunchSpeed = 0.f;
	FAnimalBody* Touch = nullptr;
	float TouchTime = 0.f;

	void Launch();
	void KickOff(const FVector& V, bool bAway);
};
