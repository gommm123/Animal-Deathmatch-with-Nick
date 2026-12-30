#include "Game/AnimalGameMode.h"
#include "AnimalDeathmatch.h"
#include "Bouts/FightTestRunner.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "Game/AnimalFighter.h"
#include "Game/AnimalLook.h"
#include "Game/AnimalPlayerController.h"
#include "Game/AnimalSettings.h"
#include "Game/ArenaWeather.h"
#include "Game/FightCamera.h"
#include "Game/FightDirector.h"
#include "Game/FightEffects.h"
#include "Game/FightHud.h"
#include "Game/FightMatch.h"
#include "Game/FightSession.h"
#include "Game/Menus.h"
#include "Game/PortraitStudio.h"
#include "Game/UiKit.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "PipelineStateCache.h"
#include "Sim/FightSim.h"

AAnimalGameMode::AAnimalGameMode()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.bTickEvenWhenPaused = true;
	DefaultPawnClass = nullptr;
	PlayerControllerClass = AAnimalPlayerController::StaticClass();
	HUDClass = AFightHud::StaticClass();
	DirectorClass = AFightDirector::StaticClass();
	CameraClass = AFightCamera::StaticClass();
	EffectsClass = AFightEffects::StaticClass();
	MatchClass = AFightMatch::StaticClass();
}

void AAnimalGameMode::StartPlay()
{
	Super::StartPlay();
	UFightSession& Session = *UFightSession::Get(this);
	Session.Settings->OnChanged.AddUObject(this, &AAnimalGameMode::ApplySettings);
	Session.Settings->Apply(this);
	UiKit::Sound = [Weak = TWeakObjectPtr<AAnimalGameMode>(this)](FName Name, float Volume)
	{
		if (Weak.IsValid() && Weak->Effects)
		{
			Weak->Effects->PlayFlat(Name, Volume);
		}
	};
	if (GEngine && GEngine->GameViewport)
	{
		GEngine->GameViewport->OnToggleFullscreen().AddWeakLambda(this, [this](bool bOn) // Alt+Enter counts as much as the button.
		{
			UAnimalSettings& S = *UFightSession::Get(this)->Settings;
			if (S.bFullscreen != bOn)
			{
				S.bFullscreen = bOn;
				S.Keep();
			}
		});
	}
	if (AArenaWeather* Sky = AArenaWeather::Find(this))
	{
		// It calls when the thunder arrives, not when the bolt is seen.
		Sky->OnThunder.AddWeakLambda(this, [this](float Distance)
		{
			if (Effects)
			{
				Effects->Play(TEXT("thunder"), FMath::GetMappedRangeValueClamped(FVector2f(3000, 20000), FVector2f(1.f, 0.35f), Distance), FMath::FRandRange(0.8f, 1.1f));
			}
		});
	}
	FString Tests;
	if (FParse::Value(FCommandLine::Get(), TEXT("AnimalTest="), Tests))
	{
		if (Tests.Contains(TEXT("bench_select"))) { Session.Preload(); } // As a player finds it.
		GetWorld()->SpawnActor<AFightTestRunner>()->Run(this, Tests);
		return;
	}
	Session.Preload();
	Open(FParse::Param(FCommandLine::Get(), TEXT("Fight")) ? EAnimalScreen::Match : EAnimalScreen::Title);
	Cover();
}

/** The new screen is built behind the ink, and shown when nothing about it is still being made. */
void AAnimalGameMode::Cover()
{
	if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
	{
		Player->HoldWipe(true);
	}
	Covered = 0.f;
	CoveredFrames = Quiet = 0;
}

bool AAnimalGameMode::IsReady() const
{
	if (CoveredFrames < 4 || (Effects && Director && Effects->Warming > 0) || (Studio && !Studio->IsReady()))
	{
		return false;
	}
	for (int32 i = 0; Director && i < 2; ++i)
	{
		if (Director->Fighters[i] && !Director->Fighters[i]->Look->IsSharp()) { return false; }
	}
	return PipelineStateCache::NumActivePrecacheRequests() == 0;
}

// ---------------------------------------------------------------- screens

void AAnimalGameMode::GoTo(EAnimalScreen Which)
{
	if (IsChanging())
	{
		return;
	}
	Next = Which;
	bChanging = true;
	Changing = 0.f;
	Settle = 0;
	if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
	{
		Player->Wipe();
	}
	if (Effects)
	{
		Effects->Play(TEXT("whoosh"), 1.f, 0.8f);
	}
}

void AAnimalGameMode::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	const float Real = FMath::Min(float(FApp::GetDeltaTime()), 0.1f);
	if (Covered >= 0.f)
	{
		Covered += Real;
		++CoveredFrames;
		Quiet = IsReady() ? Quiet + 1 : 0;
		// Memory that is no longer needed is given back some twenty frames later, and that costs a moment too.
		if (Quiet > 26 || Covered > 5.f) // Whatever is missing by then, nobody should have to stare at ink for it.
		{
			Covered = -1.f;
			if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
			{
				Player->HoldWipe(false);
			}
		}
	}
	if (IsChanging())
	{
		Changing += Real;
		if (Changing < SWipe::In)
		{
			return;
		}
		if (Settle == 0)
		{
			Clear();
		}
		if (++Settle > 5) // Let the last pair leave the world before the next arrives.
		{
			bChanging = false;
			Open(Next);
			Cover();
		}
		return;
	}
	if (Now == EAnimalScreen::Title)
	{
		if (Director && (Director->View.Animals[0].bDead || Director->View.Animals[1].bDead))
		{
			BrawlOver += Real;
			if (BrawlOver > 3.f)
			{
				Director->Destroy();
				Director = nullptr;
				BrawlOver = -0.1f;
			}
		}
		else if (!Director && (BrawlOver += Real) > 0.f)
		{
			Brawl();
		}
	}
}

void AAnimalGameMode::Clear()
{
	UGameplayStatics::SetGamePaused(this, false);
	if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
	{
		Player->Present(nullptr);
	}
	if (Match)
	{
		Match->Destroy();
		Match = nullptr;
	}
	if (Director)
	{
		Director->Destroy();
		Director = nullptr;
	}
	if (Studio)
	{
		Studio->Destroy();
		Studio = nullptr;
	}
	if (Effects)
	{
		Effects->Calm();
	}
	Now = EAnimalScreen::None;
}

void AAnimalGameMode::Open(EAnimalScreen Which)
{
	Now = Which;
	AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0));
	switch (Which)
	{
	case EAnimalScreen::Title:
		Brawl();
		Player->ShowTitle();
		break;
	case EAnimalScreen::Select:
		Studio = GetWorld()->SpawnActor<APortraitStudio>();
		Player->ShowSelect(Studio);
		break;
	case EAnimalScreen::Match:
		UFightSession::Get(this)->KeepPicks();
		StartMatch();
		break;
	default:
		break;
	}
}

/** Behind the title: the real game playing itself, any two animals. */
void AAnimalGameMode::Brawl()
{
	TArray<FName> Names = UFightSession::Order();
	const int32 First = FMath::RandHelper(Names.Num());
	const FName Left = Names[First];
	Names.RemoveAt(First);
	SpawnFight(false, Left, Names[FMath::RandHelper(Names.Num())]);
	Director->Order([Seed = FMath::Rand()](FFightSim& Sim)
	{
		Sim.SetDriver(0, 1, Seed);
		Sim.SetDriver(1, 1, Seed + 1);
	});
	Effects->bCinematic = false;
	Effects->Loudness = 0.35f;
	Effects->Ambience(true);
	Camera->ShiftX = 0.36f;
	Camera->Aloof = 220.f;
	BrawlOver = 0.f;
}

void AAnimalGameMode::StartMatch()
{
	Match = GetWorld()->SpawnActor<AFightMatch>(MatchClass);
	Match->Begin(this);
}

/** Anything the player can change while things are running. */
void AAnimalGameMode::ApplySettings()
{
	const UAnimalSettings& S = *UFightSession::Get(this)->Settings;
	if (Effects)
	{
		Effects->bXray = S.bXray;
		Effects->bHitStop = S.bHitStop;
		if (Effects->bGore != S.bGore)
		{
			Effects->SetGore(S.bGore);
		}
		Effects->SetAmbienceLevel(S.AmbienceVolume);
	}
	if (Camera)
	{
		Camera->ShakeScale = S.ScreenShake;
	}
	if (AArenaWeather* Sky = AArenaWeather::Find(this))
	{
		if (Weather != S.Weather)
		{
			Weather = S.Weather;
			Sky->SetWeather(Weather);
		}
		if (Quality != S.Quality)
		{
			Quality = S.Quality;
			Sky->SetQuality(Quality);
		}
		Sky->SetFlashes(S.bFlashes);
	}
	if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
	{
		Player->ApplyContexts();
	}
	if (Match)
	{
		Match->SetSkill(S.Difficulty);
	}
}

// ---------------------------------------------------------------- the fight

AFightDirector* AAnimalGameMode::SpawnFight(bool bAlone, FName Left, FName Right)
{
	UFightSession& Session = *UFightSession::Get(this);
	Director = GetWorld()->SpawnActorDeferred<AFightDirector>(DirectorClass, FTransform::Identity);
	Director->LeftAnimal = Session.Species(Left.IsNone() ? Session.Picks[0] : Left);
	Director->RightAnimal = Session.Species(Right.IsNone() ? Session.Picks[1] : Right);
	if (bAlone)
	{
		Director->RightAnimal = nullptr;
		Director->SpawnDistance = 700.f; // Any further and a crocodile's tail starts inside the wall.
	}
	Director->FinishSpawning(FTransform::Identity);
	if (!Camera)
	{
		Camera = GetWorld()->SpawnActor<AFightCamera>(CameraClass);
	}
	if (!Effects)
	{
		Effects = GetWorld()->SpawnActor<AFightEffects>(EffectsClass);
	}
	Effects->Loudness = 1.f;
	Effects->Watch(Director, Camera);
	Camera->Follow(Director, Effects);
	if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
	{
		Player->Drive(Director);
		Player->SetViewTarget(Camera);
	}
	ApplySettings();
	return Director;
}
