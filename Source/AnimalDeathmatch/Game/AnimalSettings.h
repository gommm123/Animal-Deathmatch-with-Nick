#pragma once

#include "CoreMinimal.h"
#include "GameFramework/SaveGame.h"
#include "InputCoreTypes.h"
#include "AnimalSettings.generated.h"

/** Three independent sets of keys: one player gets both hands on the letters, two
    players split the keyboard. */
enum class EKeyProfile : uint8 { Solo, SharedLeft, SharedRight, Count };

/**
 * The player's preferences and keys, kept between sessions. Scripted tests never
 * read or write the real ones.
 */
UCLASS()
class ANIMALDEATHMATCH_API UAnimalSettings : public USaveGame
{
	GENERATED_BODY()

public:
	UPROPERTY() float MasterVolume = 0.8f;
	UPROPERTY() float AmbienceVolume = 0.6f;
	UPROPERTY() float ScreenShake = 1.f;
	/** Off: gold sparks instead of blood. */
	UPROPERTY() bool bGore = true;
	UPROPERTY() bool bHitStop = true;
	UPROPERTY() bool bFullscreen = false;
	UPROPERTY() bool bShowGuide = true;
	/** 0 cub, 1 brute, 2 apex. */
	UPROPERTY() int32 Difficulty = 1;
	/** 0 low, 1 medium, 2 high, 3 ultra. */
	UPROPERTY() int32 Quality = 2;
	/** 0 changes during the match; 1 clear, 2 mist, 3 rain, 4 storm. */
	UPROPERTY() int32 Weather = 0;
	/** Lightning can be switched off for anyone sensitive to flashing light. */
	UPROPERTY() bool bFlashes = true;
	/** Slow-motion looks inside when a bone goes. Off: it still breaks, unseen. */
	UPROPERTY() bool bXray = true;

	/** Who fought last. */
	UPROPERTY() FName Left;
	UPROPERTY() FName Right;

	/** By profile, then in the order of the actions. */
	UPROPERTY() TArray<FKey> Keys;

	DECLARE_MULTICAST_DELEGATE(FOnChanged);
	FOnChanged OnChanged;

	static UAnimalSettings* Load(bool bInReadOnly);
	/** Call after changing anything: takes effect, tells everyone, and is saved. */
	void Commit(const UObject* World);
	void Apply(const UObject* World) const;
	/** Only writes it down. */
	void Keep();

	FKey KeyFor(EKeyProfile Profile, int32 Action) const;
	/** If another action in the profile already used the key the two swap, so no action
	    is ever left without one. False for keys the game itself needs. */
	bool Rebind(EKeyProfile Profile, int32 Action, const FKey& Key);
	void ResetKeys(EKeyProfile Profile);
	/** Short enough for a key cap. */
	static FString Label(const FKey& Key);

	/** The colour each joint is known by everywhere in the interface, as RRGGBB. */
	static const TCHAR* ActionColor(int32 Action);
	static const TCHAR* DifficultyName(int32 i);
	static const TCHAR* QualityName(int32 i);
	static const TCHAR* WeatherName(int32 i);
	static const TCHAR* ProfileName(EKeyProfile Profile);

private:
	bool bReadOnly = false;

	void Check();
	static int32 Slot(EKeyProfile Profile, int32 Action);
};
