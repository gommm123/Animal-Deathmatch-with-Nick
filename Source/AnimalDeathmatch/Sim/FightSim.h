#pragma once

#include "CoreMinimal.h"
#include "Chaos/ParticleHandleFwd.h"
#include "Chaos/SimCallbackObject.h"
#include "Sim/AIDriver.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"
#include "Sim/FightMailbox.h"

/** Where one animal's engine bodies and constraints are, handed over at start-up. */
struct FAnimalSetup
{
	const UAnimalSpecies* Species = nullptr;
	float Heading = 0.f;
	/** In the order of the species' parts. */
	TArray<Chaos::FSingleParticlePhysicsProxy*> Bodies;
	TArray<FTransform> PartInBody;
	/** In the same order; null for the root. */
	TArray<Chaos::FJointConstraintPhysicsProxy*> Joints;
	/** The same for paws and feet, in the order of the species' ends. */
	TArray<Chaos::FSingleParticlePhysicsProxy*> EndBodies;
	TArray<FTransform> EndInBody;
	TArray<Chaos::FJointConstraintPhysicsProxy*> EndJoints;
};

/**
 * The fight itself. Runs inside the engine's physics step, at a fixed 120 Hz
 * whatever the frame rate: reads the bodies, lets each animal react, and hands
 * the solver new motor speeds and forces. Then it looks at the contacts the
 * solver is about to resolve, sets each foot's grip, and remembers who touched
 * whom and how fast.
 */
class ANIMALDEATHMATCH_API FFightSim : public Chaos::TSimCallbackObject<Chaos::FSimCallbackNoInput, Chaos::FSimCallbackNoOutput, Chaos::ESimCallbackOptions::Presimulate | Chaos::ESimCallbackOptions::ContactModification>
{
public:
	/** Call right after creating it, before the next physics step. */
	void Setup(const TArray<FAnimalSetup>& Setups, const FAnimalTuning& Tuning, TSharedRef<FFightMailbox, ESPMode::ThreadSafe> InMailbox, int32 Seed);

	/** Snaps one bone outright, for practice and tests. Physics thread only. */
	void BreakBone(int32 Animal, FName Bone, int32 Zone, EFracture How = EFracture::Broken);

	TArray<TUniquePtr<FAnimalSim>> Animals;
	FCombatSystem Combat;
	/** Who thinks for each animal; empty while a person, or a test, does. */
	TUniquePtr<FAIDriver> Drivers[2];
	/** Hands an animal to the CPU (skill 0..2), or takes it back (below 0). */
	void SetDriver(int32 Animal, int32 Skill, int32 Seed);
	float Clock = 0.f;

private:
	TSharedPtr<FFightMailbox, ESPMode::ThreadSafe> Mailbox;
	TArray<FFightEvent> Events;
	TMap<Chaos::FGeometryParticleHandle*, FAnimalBody*> ByParticle;
	int64 StepCount = 0;
	/** By species: how deep two shapes of one body may sink into each other, because at rest
	    they already do. Pairs that are missing do not touch at all. */
	TMap<uint32, float> Allowed[2];
	static uint32 PairOf(int32 PartA, int32 ShapeA, int32 PartB, int32 ShapeB) { return (PartA << 24) | (ShapeA << 16) | (PartB << 8) | ShapeB; }
	void MeasureRest(int32 Animal);

public:
	/** For tests: which parts of one body press on each other, and how far, cm. */
	bool bLogPress = false;
	TMap<FString, float> PressLog;

private:
	bool bReady = false;

	virtual void OnPreSimulate_Internal() override;
	virtual void OnContactModification_Internal(Chaos::FCollisionContactModifier& Modifier) override;
	virtual FName GetFNameForStatId() const override { return TEXT("AnimalFight"); }
};
