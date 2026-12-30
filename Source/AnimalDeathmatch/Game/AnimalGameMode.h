#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "AnimalGameMode.generated.h"

class AArenaWeather;
class AFightCamera;
class AFightDirector;
class AFightEffects;
class AFightMatch;
class APortraitStudio;

/** Where the player is. Tests stay in None and spawn their own fights. */
enum class EAnimalScreen : uint8 { None, Title, Select, Match };

/** Moves between the screens and sets up what each one needs: a brawl behind the
    title, the portrait studio for the posters, a match. */
UCLASS()
class ANIMALDEATHMATCH_API AAnimalGameMode : public AGameModeBase
{
	GENERATED_BODY()

public:
	AAnimalGameMode();

	/** Blueprints that choose the sounds, framing and look. */
	UPROPERTY(EditDefaultsOnly, Category = Fight) TSubclassOf<AFightDirector> DirectorClass;
	UPROPERTY(EditDefaultsOnly, Category = Fight) TSubclassOf<AFightCamera> CameraClass;
	UPROPERTY(EditDefaultsOnly, Category = Fight) TSubclassOf<AFightEffects> EffectsClass;
	UPROPERTY(EditDefaultsOnly, Category = Fight) TSubclassOf<AFightMatch> MatchClass;

	UPROPERTY(Transient) TObjectPtr<AFightDirector> Director;
	UPROPERTY(Transient) TObjectPtr<AFightCamera> Camera;
	UPROPERTY(Transient) TObjectPtr<AFightEffects> Effects;
	/** Null while scripted tests are running, and in the menus. */
	UPROPERTY(Transient) TObjectPtr<AFightMatch> Match;
	UPROPERTY(Transient) TObjectPtr<APortraitStudio> Studio;

	/** Wipes to another screen. Going to the match again is a rematch. */
	void GoTo(EAnimalScreen Next);
	EAnimalScreen Screen() const { return Now; }
	bool IsChanging() const { return bChanging; }
	/** Shuts the wipe until everything about the new screen is ready to be seen. */
	void Cover();
	bool IsCovered() const { return Covered >= 0.f; }

	void StartMatch();
	/** A fresh pair of animals: the ones picked, unless told otherwise. Alone, the first
	    one starts at the edge of the arena with the whole floor ahead of it. */
	AFightDirector* SpawnFight(bool bAlone = false, FName Left = NAME_None, FName Right = NAME_None);

	virtual void Tick(float DeltaSeconds) override;

protected:
	virtual void StartPlay() override;

private:
	EAnimalScreen Now = EAnimalScreen::None;
	EAnimalScreen Next = EAnimalScreen::None;
	bool bChanging = false;
	/** Real seconds since the change was asked for; frames since the old screen went. */
	float Changing = 0.f;
	int32 Settle = 0;
	float BrawlOver = 0.f;
	/** As last given to the sky. */
	int32 Weather = INDEX_NONE;
	int32 Quality = INDEX_NONE;

	/** Real seconds and frames the new screen has been kept covered; below zero when it is not. */
	float Covered = -1.f;
	int32 CoveredFrames = 0;
	/** For how many frames in a row everything has been ready. */
	int32 Quiet = 0;
	bool IsReady() const;
	void Clear();
	void Open(EAnimalScreen Which);
	void Brawl();
	void ApplySettings();
};
