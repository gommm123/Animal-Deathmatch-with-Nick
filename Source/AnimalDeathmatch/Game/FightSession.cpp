#include "Game/FightSession.h"
#include "AnimalDeathmatch.h"
#include "Data/AnimalSpecies.h"
#include "Engine/AssetManager.h"
#include "Engine/Engine.h"
#include "Engine/StreamableManager.h"
#include "Engine/GameInstance.h"
#include "Engine/World.h"
#include "Game/AnimalSettings.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"

const TArray<FName>& UFightSession::Order()
{
	static const TArray<FName> Names = { TEXT("bear"), TEXT("gorilla"), TEXT("tiger"), TEXT("crocodile"), TEXT("kangaroo"), TEXT("direwolf"), TEXT("lion"), TEXT("hippo"), TEXT("titanis"), TEXT("eagle") };
	return Names;
}

UFightSession* UFightSession::Get(const UObject* Context)
{
	const UWorld* World = GEngine ? GEngine->GetWorldFromContextObject(Context, EGetWorldErrorMode::ReturnNull) : nullptr;
	return World && World->GetGameInstance() ? World->GetGameInstance()->GetSubsystem<UFightSession>() : nullptr;
}

void UFightSession::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	const bool bTesting = FString(FCommandLine::Get()).Contains(TEXT("AnimalTest="));
	Settings = UAnimalSettings::Load(bTesting);
	Picks[0] = TEXT("bear");
	Picks[1] = bTesting ? TEXT("bear") : TEXT("gorilla");
	if (!bTesting && Order().Contains(Settings->Left) && Order().Contains(Settings->Right))
	{
		Picks[0] = Settings->Left;
		Picks[1] = Settings->Right;
	}
	FParse::Value(FCommandLine::Get(), TEXT("Left="), Picks[0]);
	FParse::Value(FCommandLine::Get(), TEXT("Right="), Picks[1]);
	FParse::Value(FCommandLine::Get(), TEXT("Skill="), Settings->Difficulty);
}

void UFightSession::NextCrowd()
{
	const int32 Now = bPractice ? 2 : bVersus ? 1 : 0;
	bVersus = Now == 0;
	bPractice = Now == 1;
}

void UFightSession::KeepPicks()
{
	if (Settings->Left != Picks[0] || Settings->Right != Picks[1])
	{
		Settings->Left = Picks[0];
		Settings->Right = Picks[1];
		Settings->Keep();
	}
}

namespace
{
	FString PathOf(FName Id)
	{
		FString Name = Id.ToString().ToLower();
		Name[0] = FChar::ToUpper(Name[0]);
		return FString::Printf(TEXT("/Game/AnimalDeathmatch/Data/DA_%s.DA_%s"), *Name, *Name);
	}
}

void UFightSession::Preload()
{
	if (Fetching)
	{
		return;
	}
	TArray<FSoftObjectPath> Paths;
	for (const FName Id : Order()) { Paths.Add(FSoftObjectPath(PathOf(Id))); }
	Fetching = UAssetManager::GetStreamableManager().RequestAsyncLoad(Paths, FStreamableDelegate::CreateWeakLambda(this, [this]
	{
		for (const FName Id : Order()) { Species(Id); } // All there already: this only writes them down.
	}));
}

UAnimalSpecies* UFightSession::Species(FName Id)
{
	if (const TObjectPtr<UAnimalSpecies>* Found = Loaded.Find(Id))
	{
		return *Found;
	}
	UAnimalSpecies* S = LoadObject<UAnimalSpecies>(nullptr, *PathOf(Id));
	if (!S)
	{
		UE_LOG(LogAnimal, Error, TEXT("There is no animal called %s"), *Id.ToString());
		return Id == Order()[0] ? nullptr : Species(Order()[0]);
	}
	Loaded.Add(Id, S);
	return S;
}
