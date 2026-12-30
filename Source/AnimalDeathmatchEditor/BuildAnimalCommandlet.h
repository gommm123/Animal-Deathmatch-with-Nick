#pragma once

#include "CoreMinimal.h"
#include "Commandlets/Commandlet.h"
#include "BuildAnimalCommandlet.generated.h"

class FJsonObject;
class UAnimalSpecies;

/**
 * Turns SourceAssets/data/<animal>.json and an imported skeletal mesh into the
 * assets the game runs on: a species, its Physics Asset, the global tuning and the
 * input actions. Safe to run again after changing the data; it rebuilds in place.
 *
 *   UnrealEditor-Cmd <project> -run=BuildAnimal -animal=bear -mesh=/Game/...
 */
UCLASS()
class UBuildAnimalCommandlet : public UCommandlet
{
	GENERATED_BODY()

public:
	virtual int32 Main(const FString& Params) override;

private:
	bool ReadSpecies(const FJsonObject& Json, UAnimalSpecies& Out) const;
	bool FitToMesh(UAnimalSpecies& Species) const;
	/** Fills in collision where the visible skin sticks out of it. */
	void FitFlesh(UAnimalSpecies& Species) const;
	bool BuildPhysics(UAnimalSpecies& Species, const FString& Name) const;
	bool BuildTuning() const;
	bool BuildInput() const;
};
