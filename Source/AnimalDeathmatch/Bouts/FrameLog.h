#pragma once

#include "CoreMinimal.h"

/**
 * Writes down what every frame cost while a benchmark runs: the whole frame, each thread,
 * the graphics card, the fight simulation, memory. Works in a Shipping build as well.
 */
class FFrameLog
{
public:
	/** Vsync and frame cap off, the player's quality level on. */
	static void Prepare(int32 Quality);

	void Start(const FString& InName);
	/** Once a frame. What is going on belongs to the row, so that a slow one can be explained. */
	void Frame(float FightTime, double SimMs, int32 SimSteps, const TCHAR* What);
	/** Saves Saved/Bench/<file>_<name>.csv and returns a line that sums it up. */
	FString Finish();
	double Seconds() const;

	/** -BenchTry="r.This:0;r.That:1+r.Other:2": every so many seconds the next of these, with the
	    usual state in between, all on the same scene. Says what each saves. */
	bool HasTrials();
	void Trial();
	TArray<FString> TrialResults() const;

private:
	static void Show(const FString& What, bool bOn);
	struct FRow { float Ms, Game, GameWait, Render, Rhi, Gpu, Sim, Fight; int32 Steps; const TCHAR* What; };
	FString Name;
	TArray<FRow> Rows;
	double Began = 0.0, Last = 0.0;
	TArray<FString> Try;
	TMap<FString, FString> Was;
	struct FSum { double Ms = 0.0, Gpu = 0.0; int32 N = 0; };
	/** For each trial: with it, and the usual state just before it. */
	TArray<FSum> With, Without;
	int32 Slot = -1;
};
