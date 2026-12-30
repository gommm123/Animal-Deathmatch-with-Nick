#include "Data/AnimalSpecies.h"
#include "Engine/SkeletalMesh.h"
#include "Materials/MaterialInterface.h"

float UAnimalSpecies::TotalMass() const
{
	float Sum = 0.f;
	for (const FAnimalPart& P : Parts)
	{
		Sum += P.Mass;
	}
	return Sum;
}

FTransform UAnimalSpecies::RestTransform(const FAnimalPart& Part)
{
	return FTransform(FRotator(Part.RestPitch, 0, 0), Part.RestLocation);
}
