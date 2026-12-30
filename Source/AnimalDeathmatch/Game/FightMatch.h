#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Sim/FightTypes.h"
#include "FightMatch.generated.h"

class AAnimalGameMode;

enum class EMatchStage : uint8 { Off, Intro, Fight, Finish, Changing, Result };

/** Runs a match: countdown, fight, the finishing moment, the next round, the verdict. */
UCLASS()
class ANIMALDEATHMATCH_API AFightMatch : public AActor
{
	GENERATED_BODY()

public:
	AFightMatch();

	static constexpr float IntroTime = 2.6f;
	static constexpr float FinishTime = 3.f;

	/** Rounds an animal has to win. */
	UPROPERTY(EditAnywhere, Category = Match) int32 RoundsToWin = 2;

	void Begin(AAnimalGameMode* InMode);
	virtual void Tick(float DeltaSeconds) override;

	/** 0 cub, 1 brute, 2 apex; takes effect at once. */
	void SetSkill(int32 InSkill);
	/** Tells the simulation who thinks for the right-hand animal. */
	void Drive();

	EMatchStage Stage() const { return Now; }
	/** Real seconds in this stage. */
	float Clock() const { return Time; }
	int32 Round() const { return RoundNumber; }
	int32 Wins(int32 Fighter) const { return Won[Fighter]; }
	int32 Winner() const { return RoundWinner; }
	bool IsShared() const;
	bool IsPractice() const;
	/** Somebody is impatient: the introduction is over. */
	void Hurry();
	/** The first one of a match is a presentation; after that everybody knows each other. */
	float IntroLength() const { return RoundNumber == 1 && !bAgain ? IntroTime : 1.7f; }
	FString SkillName() const;
	/** How the loser went, in words. */
	const FString& CauseText() const { return Cause; }
	/** Bones each animal lost over the match, worst last. */
	const TArray<FString>& Broken(int32 Fighter) const { return Injuries[Fighter]; }
	/** Each animal as it was when the last round ended. */
	FFightView Last;

private:
	UPROPERTY(Transient) TObjectPtr<AAnimalGameMode> Mode;
	EMatchStage Now = EMatchStage::Off;
	float Time = 0.f;
	int32 RoundNumber = 1;
	int32 Won[2] = {};
	int32 RoundWinner = 0;
	int32 Settle = 0;
	bool bAsked = false;
	/** Both died in the same instant: nobody's round, and it is fought again. */
	bool bDraw = false;
	bool bAgain = false;
	bool bWiped = false;
	int32 Greeted = 0;
	int32 Skill = -1;
	/** What the CPU has learned about this opponent, from round to round. */
	TSharedRef<TArray<float>, ESPMode::ThreadSafe> Memory = MakeShared<TArray<float>, ESPMode::ThreadSafe>();
	FString Cause;
	TArray<FString> Injuries[2];

	void Enter(EMatchStage Next);
	void NewRound();
	void OnEvent(const FFightEvent& E);
};
