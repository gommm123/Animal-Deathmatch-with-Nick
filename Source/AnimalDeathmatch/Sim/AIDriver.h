#pragma once

#include "CoreMinimal.h"
#include "Sim/AnimalActions.h"

class FAnimalSim;
struct FFightEvent;

/** One key held for part of a move. Times are seconds from the start of its phase. */
struct FAIKey
{
	/** An EAnimalAction, or In / Out: walk toward or away from the opponent. */
	int32 Action = 0;
	float From = 0.f;
	/** Below zero: until the strike. */
	float To = -1.f;

	static constexpr int32 In = -1;
	static constexpr int32 Out = -2;
};

/**
 * A wind-up that can be held, then a strike. A move is nothing but player keys
 * with timings; whether it lands is up to the physics.
 */
struct FAIMove
{
	FName Name;
	TArray<FAIKey> Wind;
	/** Seconds before the strike may start, and the longest it waits after that. */
	float Ready = 0.3f;
	float Wait = 0.5f;
	TArray<FAIKey> Strike;
	float Length = 0.4f;
	/** Nose-to-nose gap the strike works from, cm. */
	float Near = -80.f;
	float Far = 20.f;
	/** Holds the mouth open until flesh is in it, then bites. */
	bool bJaw = false;
	/** Front paws try to hold on through the strike. */
	bool bGrab = false;
	/** Typical hurt and footing taken, measured in the Godot game. */
	float Hurt = 5.f;
	float Footing = 0.2f;
};

/**
 * What the CPU can see. Looks queue up, so it only ever acts on what was visible
 * one reaction time ago, as a person would.
 */
struct FAISenses
{
	struct FLook
	{
		float At = 0.f;
		float Gap = 500.f;
		float Closing = 0.f;
		bool bDown = false;
		bool bOpen = false;
		bool bArmUp = false;
		/** Something very heavy is on its way here. */
		bool bRam = false;
		/** Up in the air, out of reach of anything on legs. */
		bool bHigh = false;
		float Threat = 0.f;
		/** What sort of thing is coming: what it gets hurt by again and again it starts to expect. */
		enum class EKind : uint8 { Arm, Jaw, Rush, Other } Kind = EKind::Arm;
	};

	FLook Now;
	float MissedUntil = -1.f;

	void Observe(const FAnimalSim& Me, const FAnimalSim& Foe, float Delay);
	/** Nose-to-nose air between two animals, cm; negative when they overlap. */
	static float Gap(const FAnimalSim& A, const FAnimalSim& B);

private:
	TArray<FLook> Queue;
	FLook Look(const FAnimalSim& Me, const FAnimalSim& Foe) const;
};

/** How one species thinks. A new animal is a new one of these. */
class FAITactics
{
public:
	virtual ~FAITactics() = default;

	TArray<FAIMove> Moves;
	/** Gap it hovers at between attacks. */
	float Spacing = 60.f;

	/** Desirability of a move right now; 1 is ordinary, 0 pointless. */
	virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const { return 1.f; }
	/** Keys while its teeth or paws are locked on. False lets go. */
	virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const { return false; }
	/** Keys that get it out of the way of what is coming, if it has a better way than backing off. */
	virtual TArray<EAnimalAction> Evade(const FAnimalSim& Me, const FAISenses& S, FRandomStream& Dice) const { return {}; }
	/** Too close for what it is good at: get out of there first. */
	virtual bool Crowded(const FAISenses& S, const FAnimalSim& Me) const { return false; }
	/** For an animal that moves like no other: takes over completely, every step it returns true. */
	virtual bool Run(FAnimalSim& Me, const FAISenses& S, float Dt, int32 Skill, float Guard, FRandomStream& Dice) { return false; }
	/** Anything it wants to say in FAIDriver::Report. */
	virtual FString Note() const { return FString(); }
	/** Would rather keep away right now. */
	virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const { return false; }

	/** Whether the body can still do what a move asks, 0..1. */
	float Fitness(const FAIMove& M, const FAnimalSim& Me) const;
	/** What a move is worth against this opponent at this moment. */
	float Insight(const FAIMove& M, const FAISenses& S, const FAnimalSim& Foe) const;

	static float ArmHealth(const FAnimalSim& A, bool bRight);
	static TUniquePtr<FAITactics> For(FName Species);
	static TUniquePtr<FAITactics> ForBird(FName Species);
};

/**
 * The CPU opponent. The same body, keys and rules as a player: all it ever does
 * is write the animal's commands. Difficulty changes how quickly it sees, how well
 * it judges and how much it learns, never how hard it hits.
 */
class ANIMALDEATHMATCH_API FAIDriver
{
public:
	void Setup(FAnimalSim* InAnimal, int32 InSkill, int32 Seed);
	/** Writes this step's commands. */
	void Drive(float Dt);
	/** Everything that happened last step; it learns from hits and sees misses. */
	void Watch(const TArray<FFightEvent>& Events);
	/** 0 cub, 1 brute, 2 apex. */
	void SetSkill(int32 InSkill);
	/** What it has found out about its moves against this opponent outlives the round. */
	void Remember(TSharedPtr<TArray<float>, ESPMode::ThreadSafe> Kept);
	int32 GetSkill() const { return Skill; }
	/** What each move has earned so far, for tuning. */
	FString Report() const;
	/** For trying a trait out: -AITrait=Rest:0.3+Stalk:0.5 changes the hardest level. */
	void Tweak(const FString& Pairs);

private:
	struct FTraits
	{
		float Reaction, Think, Rest, Noise, JawDelay, Thrash, Guard, Learn, Lead, Slop, Abort, Caution, Insight, Poise, Stalk, Sidestep;
	};

	FAnimalSim* Animal = nullptr;
	TUniquePtr<FAITactics> Tactics;
	FAISenses Senses;
	FTraits Brain;
	int32 Skill = 1;
	FRandomStream Random;
	/** Learned worth of each move against this opponent. */
	TArray<float> Learned;
	TSharedPtr<TArray<float>, ESPMode::ThreadSafe> Memory;
	/** How often it was lately hurt by each kind of threat. */
	float Habit[4] = {};
	/** The last thing it did, and whether that got it anywhere: doing it again is worth less. */
	int32 LastMove = INDEX_NONE;
	bool bLastWorked = false;
	struct FTally { int32 Tries = 0; float Scored = 0.f; float Suffered = 0.f; float Time = 0.f; };
	TArray<FTally> Tally;
	float Spent[5] = {}; // Seconds dodging, on its feet, making moves, holding, down.

	// The move being made.
	int32 Move = INDEX_NONE;
	float MoveTime = 0.f;
	float MoveAge = 0.f;
	bool bStriking = false;
	float JawTime = 0.f;
	bool bJawShut = false;

	float ThinkIn = 0.f;
	float Rest = 0.4f;
	float Dodge = 0.f;
	int32 DodgeSide = INDEX_NONE;
	static constexpr int32 Still = -2;
	/** One threat, one decision: rolled when it is first seen, not twenty times a second until it comes out as wanted. */
	bool bAlarmed = false;
	float AlarmDice = 1.f;
	/** Seconds after a dodge in which it does not dodge again. */
	float GuardRest = 0.f;
	bool Guards(float Share = 1.f) const;
	int32 SafeSide();
	void Retreat(float Amount);
	TArray<EAnimalAction> EvadeKeys;
	bool bCircleIn = true;
	float HoldTime = 0.f;
	bool bHooked = false;
	float ThrashIn = 0.f;
	TArray<int32, TInlineAllocator<4>> ThrashKeys;
	float Scored = 0.f;
	float Suffered = 0.f;

	void Press(EAnimalAction A, float Amount = 1.f);
	void Walk(float Amount);
	void Begin(int32 Which);
	void FinishMove();
	void RunMove(float Dt);
	void StepMove(float Dt, bool bGo);
	void Consider(bool bCornered);
	float Score(int32 Which);
	void MoveFeet();
	void Mash(float Dt, float PerSecond, int32 Count);
};
