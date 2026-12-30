#pragma once

#include "CoreMinimal.h"
#include "Game/AnimalSettings.h"

class UAnimalSpecies;

/** What an animal can do and how, in the player's own keys: for the pause screen, character select and practice. */
struct FMove
{
	FString Keys;
	FString What;
};

TArray<FMove> MovesOf(const UAnimalSpecies& Species, const UAnimalSettings& Settings, EKeyProfile Profile);
