#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "PortraitStudio.generated.h"

class UPoseableMeshComponent;
class USceneCaptureComponent2D;
class USkeletalMeshComponent;
class UTextureRenderTarget2D;

/**
 * Takes live portraits for the menus: each animal, breathing and snarling, in front of
 * its own lens, far above the arena where nothing else is in shot.
 */
UCLASS()
class ANIMALDEATHMATCH_API APortraitStudio : public AActor
{
	GENERATED_BODY()

public:
	APortraitStudio();

	/** 0..1: how angry each one is; the one being looked at gets angrier. */
	float Roar[16] = {};
	/** One picture per animal, in roster order. */
	UTextureRenderTarget2D* Picture(int32 Which) const { return Sitters.IsValidIndex(Which) ? Sitters[Which].Film : nullptr; }

	/** Everybody is sitting and has been photographed. */
	bool IsReady() const;

	virtual void Tick(float DeltaSeconds) override;

protected:
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

private:
	struct FSitter
	{
		TObjectPtr<UPoseableMeshComponent> Body;
		TObjectPtr<USceneCaptureComponent2D> Lens;
		TObjectPtr<UTextureRenderTarget2D> Film;
		const class UAnimalSpecies* Species = nullptr;
		TArray<FTransform> Rest; // Bones against their parents.
		FVector Face = FVector::ZeroVector;
		float Distance = 275.f;
		int32 Shots = 0;
	};
	TArray<FSitter> Sitters;
	/** Keeps what the sitters use alive. */
	UPROPERTY(Transient) TArray<TObjectPtr<UObject>> Kept;
	UPROPERTY(Transient) TArray<TObjectPtr<class UTexture2D>> Paints;
	float Age = 0.f;
	int32 Turn = 0;
	int32 Seated = 0;

	void Seat(int32 Which);

	void Pose(FSitter& S, float Angry) const;
};
