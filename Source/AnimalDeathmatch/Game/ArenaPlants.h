#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "ArenaPlants.generated.h"

class UInstancedStaticMeshComponent;
class UMaterialInterface;
class UStaticMesh;

/**
 * Scenery drawn as many copies of a few shapes: a bed of ferns, a stone, or one whole
 * tree (trunk, crowns, leaves). Nothing here can be touched; the arena's floor and wall
 * are separate. An actor tagged "Scenery" is hidden by the fight camera when it is in the
 * way, so keep one actor per thing that could be.
 */
UCLASS()
class ANIMALDEATHMATCH_API AArenaPlants : public AActor
{
	GENERATED_BODY()

public:
	AArenaPlants();

	/** Fills one of the three kinds (0 to 2). Places are relative to this actor. Far is the
	    distance in cm beyond which copies are not drawn, 0 for always. bBounces lets it
	    take part in reflected light and reflections: for large, solid things only. */
	UFUNCTION(BlueprintCallable, Category = Arena)
	void Plant(int32 Kind, UStaticMesh* Mesh, UMaterialInterface* Material, const TArray<FTransform>& Places, float Far = 0.f, bool bShadows = false, bool bBounces = false);

	UPROPERTY(VisibleAnywhere, Category = Arena) TObjectPtr<UInstancedStaticMeshComponent> Kinds[3];
};
