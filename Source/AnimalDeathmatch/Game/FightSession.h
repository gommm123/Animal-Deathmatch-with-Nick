#pragma once

#include "CoreMinimal.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "FightSession.generated.h"

class UAnimalSettings;
class UAnimalSpecies;

/** What the screens share: the roster, who was picked, how many play, the settings. */
UCLASS()
class ANIMALDEATHMATCH_API UFightSession : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	/** The roster. A new animal is a DA_<Name> asset and one more name here. */
	static const TArray<FName>& Order();
	static UFightSession* Get(const UObject* World);

	virtual void Initialize(FSubsystemCollectionBase& Collection) override;

	UAnimalSpecies* Species(FName Id);
	/** Starts fetching the whole roster in the background, so that choosing never has to wait for the disk. */
	void Preload();
	bool IsLoaded(FName Id) const { return Loaded.Contains(Id) || !Fetching.IsValid(); }
	/** Left and right. */
	FName Picks[2];
	/** Two people on one keyboard instead of one against the CPU. */
	bool bVersus = false;
	/** Nobody to fight back, no score: a place to learn an animal in. */
	bool bPractice = false;
	/** Against the CPU, two players, practice, and round again. */
	void NextCrowd();
	/** Remembers who was picked, for the next time the game is started. */
	void KeepPicks();

	UPROPERTY() TObjectPtr<UAnimalSettings> Settings;

private:
	UPROPERTY() TMap<FName, TObjectPtr<UAnimalSpecies>> Loaded;
	TSharedPtr<struct FStreamableHandle> Fetching;
};
