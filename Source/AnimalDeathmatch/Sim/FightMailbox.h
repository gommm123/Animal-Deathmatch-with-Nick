#pragma once

#include "CoreMinimal.h"
#include <atomic>
#include "HAL/CriticalSection.h"
#include "Sim/FightTypes.h"
#include "Templates/Function.h"

class FFightSim;

/**
 * Everything both threads touch, behind one lock. The game thread writes commands
 * and orders; the physics thread writes what it sees and what happened.
 */
struct FFightMailbox
{
	FCriticalSection Lock;
	FAnimalCommands Commands[2];
	/** Keys pressed since the last physics step, one bit an action. In slow motion a step takes a tenth of a second and more:
	    a quick tap is over before anybody looks. It counts for one step all the same. */
	uint64 Taps[2] = {};
	FVector ScreenRight = FVector::ForwardVector;
	/** One-off requests, run on the physics thread at the start of a step. */
	TArray<TFunction<void(FFightSim&)>> Orders;
	/** Replaces Commands while set: an exact, step-by-step performance for tests. */
	TFunction<void(FFightSim&, float)> Script;

	FFightView View;
	TArray<FFightEvent> Events;
	/** Processor time spent in our own part of the physics steps, for the benchmark. */
	std::atomic<uint64> Cycles{0};
};
