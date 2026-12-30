#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "AnimalFighter.generated.h"

class UAnimalSpecies;
class UAnimalLook;
class USkeletalMeshComponent;
struct FAnimalSetup;

namespace Chaos
{
	class FSingleParticlePhysicsProxy;
	class FJointConstraintPhysicsProxy;
}

/**
 * An animal in the world: a skeletal mesh whose every bone is a simulated body.
 * It has no movement component and plays no animation. The mesh is the ragdoll,
 * and the ragdoll is the character; FFightSim drives it from the physics step.
 */
UCLASS()
class ANIMALDEATHMATCH_API AAnimalFighter : public AActor
{
	GENERATED_BODY()

public:
	AAnimalFighter();

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Animal) TObjectPtr<UAnimalSpecies> Species;
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = Animal) TObjectPtr<USkeletalMeshComponent> Mesh;
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = Animal) TObjectPtr<UAnimalLook> Look;

	/** Stands the animal on a point of the ground, facing a yaw, and turns physics on. */
	void Place(UAnimalSpecies* InSpecies, int32 InPlayer, const FVector& Ground, float YawDegrees);
	/** Gives every body its real mass, balance point and inertia, and lists the
	    engine objects the simulation needs. False if anything is missing. */
	bool Handover(FAnimalSetup& Out);

	int32 GetPlayer() const { return Player; }

private:
	bool HandOver(const struct FAnimalPart& Part, bool bRoot, TArray<Chaos::FSingleParticlePhysicsProxy*>& Bodies, TArray<FTransform>& Frames, TArray<Chaos::FJointConstraintPhysicsProxy*>& Joints);
	int32 Player = 0;
};
