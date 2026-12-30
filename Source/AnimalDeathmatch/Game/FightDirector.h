#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Data/AnimalTuning.h"
#include "Sim/FightMailbox.h"
#include "FightDirector.generated.h"

class AAnimalFighter;
class FFightSim;
class UAnimalSpecies;
class UAnimalTuningAsset;
class USoundBase;

DECLARE_MULTICAST_DELEGATE_OneParam(FOnFightEvent, const FFightEvent&);

/**
 * Puts two animals in the arena and carries messages between the game and the
 * physics thread: commands in, a picture of the fight and its events out.
 */
UCLASS()
class ANIMALDEATHMATCH_API AFightDirector : public AActor
{
	GENERATED_BODY()

public:
	AFightDirector();

	/** Who fights. Both may be the same species; the right one may be left out. */
	UPROPERTY(EditAnywhere, Category = Fight) TObjectPtr<UAnimalSpecies> LeftAnimal;
	UPROPERTY(EditAnywhere, Category = Fight) TObjectPtr<UAnimalSpecies> RightAnimal;
	UPROPERTY(EditAnywhere, Category = Fight) TObjectPtr<UAnimalTuningAsset> Tuning;
	/** How far each starts from the middle, cm. */
	UPROPERTY(EditAnywhere, Category = Fight) float SpawnDistance = 340.f;
	/** By the names AFightEffects plays them under: thud, smash, slash, roar, ambience... */
	UPROPERTY(EditAnywhere, Category = Sound) TMap<FName, TObjectPtr<USoundBase>> Sounds;

	UPROPERTY(Transient) TObjectPtr<AAnimalFighter> Fighters[2];
	/** The latest picture of the fight, refreshed every frame. */
	FFightView View;
	/** What each fighter is being told to do; written by whoever drives it. */
	FAnimalCommands Commands[2];
	/** Keys that went down since the last frame, one bit an action. */
	uint64 Taps[2] = {};
	/** Which way "right" is on the screen; the camera keeps this up to date. */
	FVector ScreenRight = FVector::ForwardVector;
	FOnFightEvent OnFightEvent;
	/** The tuning this fight runs on; change it and call Retune to feel the difference. */
	FAnimalTuning InUse;
	void Retune();

	TSharedRef<FFightMailbox, ESPMode::ThreadSafe> GetMailbox() const { return Mailbox; }
	/** Runs something on the physics thread at the start of the next step. */
	void Order(TFunction<void(FFightSim&)> What);
	bool IsRunning() const { return Sim != nullptr; }

	virtual void Tick(float DeltaSeconds) override;

protected:
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

private:
	TSharedRef<FFightMailbox, ESPMode::ThreadSafe> Mailbox;
	/** Owned by the physics solver from the moment it is made. */
	FFightSim* Sim = nullptr;

};
