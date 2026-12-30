#pragma once

#include "CoreMinimal.h"

class FAnimalSim;
struct FAnimalBody;

/** One foot as the runner sees it. */
struct FRunningFoot
{
	/** Up off the ground, on its way to where it is wanted. */
	bool bLifted = false;
	bool bDown = false;
	/** Pushing the ground away right now. */
	bool bDriving = false;
	/** How well it was set down before this stroke: far enough ahead, off the ground first, 0..1. */
	float Quality = 0.f;
	/** What is left in the stroke. A foot that has gone all the way back only drags. */
	float Left = 0.f;
	float StrokeTime = 0.f;
	/** The furthest it reached while it was up. */
	float Reached = 0.f;
	float ReachedOut = 0.f;
	/** Force it gave last step, kg cm/s2. */
	float Push = 0.f;
};

/**
 * Running foot by foot. Each foot has two keys that PLACE it (forward, outward) and two that
 * DRIVE it (back, inward). A placed foot is off the ground; a driven one is on it and shoves
 * the body the other way, from where that foot is, as hard as its leg is really moving. Feet
 * that are down and idle drag, and every foot that is down grips sideways like a tyre. So
 * speed, turning, braking and falling over all come out of which feet do what, and when.
 *
 * Steering bends the spine: the front feet then pull along the chest, the hind ones push
 * along the hips, and the body has to come round.
 */
class ANIMALDEATHMATCH_API FFootworkController
{
public:
	/** Legs left and right, then arms left and right, like FAnimalSim::Limbs. */
	FRunningFoot Feet[4];
	/** 1 while the feet are being run by hand; fades when they are left alone. */
	float Freedom = 0.f;
	/** -1 left .. 1 right, by its own lights. */
	float Steer = 0.f;

	// ---- how well it is going, for the debug page, the tests and the CPU
	float Speed = 0.f;       // cm/s along the ground
	float Accel = 0.f;       // cm/s2
	float TurnRate = 0.f;    // rad/s, + right
	float Placement = 0.f;   // quality of the last few strokes, 0..1
	float Efficiency = 0.f;  // push against drag: 1 when no foot is ever in the way

	void Setup(FAnimalSim* InAnimal) { Animal = InAnimal; }
	bool CanRun() const;
	/** In charge of the legs right now. */
	bool IsRunning() const { return Freedom > 0.05f; }
	void Step(float Dt);
	void PoseJoints();
	/** The keys of a practised gait, for the CPU and the tests: diagonal pairs, or hind feet then
	    front ones. Phase runs 0..1 per stride. Good = 1 sets every foot down where it should go. */
	enum class EGait : uint8 { Trot, Gallop };
	static void Stride(FAnimalSim& Animal, EGait Gait, float Phase, float Good = 1.f, bool bRightLead = false);
	/** Yaw the trunk is told to hold: its own, while it runs free. */
	bool SteersItself() const { return Freedom > 0.5f; }

private:
	FAnimalSim* Animal = nullptr;
	float LastSpeed = 0.f;

	void Drive(int32 i, float Dt, int32 Together);
	/** Returns how hard the foot held it back. */
	float Grip(int32 i, float Dt, int32 Down);
};
