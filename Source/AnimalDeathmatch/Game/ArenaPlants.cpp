#include "Game/ArenaPlants.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"

AArenaPlants::AArenaPlants()
{
	PrimaryActorTick.bCanEverTick = false;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	GetRootComponent()->SetMobility(EComponentMobility::Static);
	static const TCHAR* const Names[3] = { TEXT("First"), TEXT("Second"), TEXT("Third") };
	for (int32 i = 0; i < 3; ++i)
	{
		Kinds[i] = CreateDefaultSubobject<UInstancedStaticMeshComponent>(Names[i]);
		Kinds[i]->SetupAttachment(GetRootComponent());
		Kinds[i]->SetMobility(EComponentMobility::Static);
		Kinds[i]->SetCollisionProfileName(TEXT("NoCollision"));
		Kinds[i]->SetCanEverAffectNavigation(false);
		Kinds[i]->SetGenerateOverlapEvents(false);
	}
}

void AArenaPlants::Plant(int32 Kind, UStaticMesh* Mesh, UMaterialInterface* Material, const TArray<FTransform>& Places, float Far, bool bShadows, bool bBounces)
{
	UInstancedStaticMeshComponent* C = Kinds[FMath::Clamp(Kind, 0, 2)];
	C->Modify();
	C->ClearInstances();
	C->SetStaticMesh(Mesh);
	C->SetMaterial(0, Material);
	C->SetCastShadow(bShadows);
	C->bAffectDynamicIndirectLighting = bBounces;
	C->bAffectDistanceFieldLighting = bBounces;
	C->bVisibleInRayTracing = bBounces;
	C->SetCullDistances(FMath::RoundToInt(Far * 0.85f), FMath::RoundToInt(Far));
	C->AddInstances(Places, false);
	C->MarkRenderStateDirty();
}
