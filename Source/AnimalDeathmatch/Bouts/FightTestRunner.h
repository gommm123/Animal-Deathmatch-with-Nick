#pragma once

#include "CoreMinimal.h"
#include <atomic>
#include "GameFramework/Actor.h"
#include "Sim/FightTypes.h"
#include "FightTestRunner.generated.h"

class AAnimalGameMode;
class AFightDirector;
class FFightSim;

/** What one bout looked like, gathered on the physics thread step by step. */
struct FFightRecord
{
	double SpinSum = 0.0;
	int32 Steps = 0;
	float WorstGap = 0.f;
	FString GapWhere; // Which joint, whose, and when.
	float WorstLean = 0.f;
	float TopSpeed = 0.f;
	float TopSpin = 0.f;
	float LowestHips = 1e9f;
	float FirstDown = -1.f;
	float BackUp = -1.f;
	int32 Falls = 0;
	/** Any number that is not a number: the simulation blew up. */
	bool bBroken = false;
	FVector Start[2];
	FVector End[2];
	float Mark[16] = {};
	FString Notes[2];
	TArray<FFightEvent> Events;
};

/**
 * Plays scripted bouts in the real game world, with the real physics step, and
 * checks what the bodies did. Started with -AnimalTest=<names or all>; writes
 * PASS and FAIL lines to the log and ends the program with 0 or 1.
 */
UCLASS()
class ANIMALDEATHMATCH_API AFightTestRunner : public AActor
{
	GENERATED_BODY()

public:
	AFightTestRunner();
	void Run(AAnimalGameMode* InMode, const FString& Names);
	virtual void Tick(float DeltaSeconds) override;

private:
	struct FBout
	{
		FString Name;
		float Length = 3.f;
		/** Called every physics step, with the clock, before the animals think. */
		TFunction<void(FFightSim&, float, FFightRecord&)> Script;
		/** Afterwards, on the game thread. */
		TFunction<void(const FFightRecord&)> Judge;
		/** Seconds at which to save a picture; needs a window. */
		TArray<float> Shots;
		/** One bear on open ground instead of two facing each other. */
		bool bAlone = false;
		/** Nobody scripts the joints: the keyboard does. */
		bool bKeys = false;
		/** Puts a loose 25 kg box in the bear's way. */
		bool bBox = false;
		/** Over as soon as one of them is dead; Length is only the longest it may take. */
		bool bToTheEnd = false;
		/** With slow motion, hit-stop and the lens moving in, as when really playing. */
		bool bCinematic = false;
		/** A whole match, run by the game's own match code instead of by this. */
		bool bMatch = false;
		/** Walks through the screens with key presses, as a player would. */
		bool bMenus = false;
		/** Writes down what it sounds like, to Saved/Sound/<name>.wav; needs -DeterministicAudio. */
		bool bSound = false;
		/** A match to be recorded: over after Length seconds, wherever it is. Tools/film.sh. */
		bool bFilm = false;
		/** Watches the visible skin for clipping, and photographs every so many seconds if there is a window. */
		bool bClip = false;
		/** Measured frame by frame, with everything on, as a player has it. */
		bool bBench = false;
		/** Benchmark of the arena by itself: the animals are there but not drawn. */
		bool bUnseen = false;
		/** Benchmark of the screen where the animals are chosen. */
		bool bSelect = false;
	};

	UPROPERTY(Transient) TObjectPtr<AAnimalGameMode> Mode;
	TArray<FBout> Bouts;
	TSharedPtr<FFightRecord, ESPMode::ThreadSafe> Record;
	int32 Current = -1;
	int32 NextShot = 0;
	int32 Passed = 0;
	int32 Failed = 0;
	int32 Settle = 0;
	int32 Frames = 0;
	int32 Cropped = 0;
	float WorstOver = 0.f;
	int32 FramesDrawn = 0;
	double Began = 0.0;
	int32 KeyFrame = 0;
	int32 KeysHeard = 0;
	UPROPERTY(Transient) TObjectPtr<AActor> Box;
	FVector BoxStart;
	/** Results carried from one bout to the next, to compare hurt with healthy. */
	TMap<FString, float> Kept;

	/** What the Godot animal did in the same scenarios: walking whole, with a broken foot,
	    a shattered foot, a broken thigh, no feet; head height and lift; arm raise and speed. */
	struct FGodot { float Walk[5]; float Neck[2]; float NeckBroken[2]; float Arm[2]; float ArmBroken[2]; };
	const FGodot& Godot() const;
	/** The animal under test: -Left=tiger. */
	const class UAnimalSpecies& Mine() const;

	void Begin();
	void Leave();
	FString Written;
	void TryKeys(AFightDirector& Director);
	void Check(bool bOk, const FString& What);
	void AddAll();
	void AddStand();
	void AddJoints();
	void AddMoving();
	void AddFalling();
	void AddInjuries();
	void AddFighting();
	void AddLong();
	void AddCpu();
	void AddLooks();
	void AddSpecials();
	void AddDuels();
	void AddBench();
	void AddBeak();
	void AddFlight();
	TSharedPtr<class FFrameLog> Log;
	uint64 SimWas = 0;
	bool bBenchCovered = false;
	int64 StepWas = 0;
	void AddClipping();
	void AddBoxing();
	void AddRunning();
	void AddHooks();
	void AddBulk();
	TSharedPtr<class FClipProbe> Probe;
	void WatchMatch();
	void WalkMenus();
	int32 Step = 0;
	TSharedRef<std::atomic<bool>> TapHeard = MakeShared<std::atomic<bool>>(false);
	float StepTime = 0.f;
	/** What the match went through, in order. */
	FString Stages;
	int32 StageSeen = -1;
	int32 Rematches = 0;
	int32 LastShot = 0;
	TWeakObjectPtr<AFightDirector> Driven;
};
