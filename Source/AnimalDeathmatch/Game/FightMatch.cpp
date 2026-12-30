#include "Game/FightMatch.h"
#include "AnimalDeathmatch.h"
#include "Data/AnimalSpecies.h"
#include "Game/AnimalFighter.h"
#include "Game/AnimalGameMode.h"
#include "Game/AnimalPlayerController.h"
#include "Game/AnimalSettings.h"
#include "Game/FightCamera.h"
#include "Game/FightDirector.h"
#include "Game/FightEffects.h"
#include "Game/FightSession.h"
#include "Game/Menus.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Sim/FightSim.h"

AFightMatch::AFightMatch()
{
	PrimaryActorTick.bCanEverTick = true;
}

void AFightMatch::Begin(AAnimalGameMode* InMode)
{
	Mode = InMode;
	Skill = UFightSession::Get(this)->Settings->Difficulty;
	NewRound();
	Mode->Effects->bCinematic = true;
}

void AFightMatch::NewRound()
{
	AFightDirector* Director = Mode->SpawnFight();
	Director->OnFightEvent.AddUObject(this, &AFightMatch::OnEvent);
	Mode->Effects->Ambience(true);
	Greeted = 0;
	bDraw = bWiped = false;
	Enter(EMatchStage::Intro);
	Drive();
}

void AFightMatch::Drive()
{
	if (Mode && Mode->Director)
	{
		const int32 Who = IsShared() || IsPractice() ? -1 : Skill;
		Mode->Director->Order([Who, Seed = FMath::Rand(), Kept = Memory](FFightSim& Sim)
		{
			Sim.SetDriver(1, Who, Seed);
			if (Sim.Drivers[1]) { Sim.Drivers[1]->Remember(Kept); }
		});
	}
}

bool AFightMatch::IsShared() const
{
	return UFightSession::Get(this)->bVersus;
}

bool AFightMatch::IsPractice() const
{
	return UFightSession::Get(this)->bPractice;
}

void AFightMatch::Hurry()
{
	if (Now == EMatchStage::Intro && Time > 0.6f)
	{
		Time = FMath::Max(Time, IntroLength() - 0.2f);
	}
}

FString AFightMatch::SkillName() const
{
	return UAnimalSettings::DifficultyName(Skill);
}

void AFightMatch::SetSkill(int32 InSkill)
{
	if (Skill != InSkill)
	{
		Skill = InSkill;
		Drive();
	}
}

void AFightMatch::Enter(EMatchStage Next)
{
	Now = Next;
	Time = 0.f;
	AFightDirector* Director = Mode->Director;
	switch (Next)
	{
	case EMatchStage::Intro:
		Director->Commands[0].bEnabled = Director->Commands[1].bEnabled = false;
		break;
	case EMatchStage::Fight:
		Director->Commands[0].bEnabled = Director->Commands[1].bEnabled = true;
		Mode->Effects->Play(TEXT("gong"), 0.9f);
		break;
	case EMatchStage::Finish:
		// Nothing after this moment can hurt anyone.
		Director->Order([Winner = bDraw ? INDEX_NONE : RoundWinner](FFightSim& Sim)
		{
			Sim.Combat.bActive = false;
			if (Sim.Animals.IsValidIndex(Winner)) { Sim.Animals[Winner]->Health.bSafe = true; }
		});
		Director->Commands[1 - RoundWinner].bEnabled = false;
		Mode->Camera->Punch(Director->View.Animals[1 - RoundWinner].Center, 1.f);
		Mode->Effects->Play(TEXT("smash"), 1.f, 0.7f);
		break;
	case EMatchStage::Changing:
		Mode->Effects->Slow = 1.f;
		Director->Destroy();
		Mode->Director = nullptr;
		Settle = 4; // Let the last pair leave the world before the next arrives.
		break;
	case EMatchStage::Result:
		Mode->Effects->Slow = 1.f;
		Director->Commands[0].bEnabled = Director->Commands[1].bEnabled = false;
		Mode->Effects->Roar(RoundWinner, 0.9f);
		break;
	default:
		break;
	}
}

void AFightMatch::OnEvent(const FFightEvent& E)
{
	if (Now != EMatchStage::Fight && Now != EMatchStage::Finish)
	{
		return;
	}
	if (E.IsBlow() && E.Fracture != EFracture::None)
	{
		const FAnimalPart& P = Mode->Director->Fighters[E.Victim]->Species->Parts[E.VictimPart];
		const FAnimalRegion* R = P.Regions.FindByPredicate([&E](const FAnimalRegion& X) { return X.Id == E.Zone; });
		const FString Name = P.Group == EAnimalGroup::Head ? TEXT("skull") : P.Bone == TEXT("chest") ? TEXT("ribs") : P.Bone == TEXT("pelvis") ? TEXT("pelvis") : (R ? R->Label : P.Label).ToLower();
		TArray<FString>& List = Injuries[E.Victim];
		List.RemoveAll([&Name](const FString& L) { return L.EndsWith(Name); });
		List.Add((E.Fracture == EFracture::Shattered ? TEXT("shattered ") : TEXT("broken ")) + Name);
	}
	if (E.Type != EFightEvent::Defeated || Now != EMatchStage::Fight)
	{
		return;
	}
	RoundWinner = 1 - E.Victim;
	bDraw = Mode->Director->View.Animals[0].bDead && Mode->Director->View.Animals[1].bDead;
	if (!bDraw && !IsPractice())
	{
		++Won[RoundWinner];
	}
	switch (Mode->Director->View.Animals[E.Victim].Cause)
	{
	case EDefeatCause::BledOut: Cause = TEXT("BLED OUT"); break;
	case EDefeatCause::Knockout: Cause = TEXT("COMPLETE KNOCKOUT"); break;
	case EDefeatCause::FatalInjury: Cause = TEXT("FATAL INJURIES"); break;
	case EDefeatCause::Crippled: Cause = TEXT("TOO BROKEN TO FIGHT"); break;
	default: Cause = TEXT("DEFEATED"); break;
	}
	if (bDraw)
	{
		Cause = TEXT("BOTH DEAD");
	}
	Enter(EMatchStage::Finish);
}

void AFightMatch::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Mode || Now == EMatchStage::Off)
	{
		return;
	}
	// Phase timing ignores hit-stop and slow motion.
	Time += Mode->Effects->bCinematic ? FMath::Min(float(FApp::GetDeltaTime()), 0.1f) : DeltaSeconds;
	AFightCamera& Camera = *Mode->Camera;
	if (Mode->Director)
	{
		Last = Mode->Director->View;
	}
	if (Mode->Director && Mode->Director->View.bLost && Now != EMatchStage::Result)
	{
		UE_LOG(LogAnimal, Warning, TEXT("The physics came apart: the round is fought again"));
		Enter(EMatchStage::Changing);
	}
	switch (Now)
	{
	case EMatchStage::Intro:
	{
		if (Mode->IsCovered())
		{
			Time = 0.f; // Nobody can see it yet.
		}
		// They announce themselves, one and then the other; later on only whoever has something to make good.
		if (Greeted == 0 && Time > 0.15f)
		{
			Greeted = 1;
			Mode->Effects->Roar(RoundNumber == 1 ? 0 : 1 - RoundWinner, 0.6f);
		}
		if (Greeted == 1 && Time > 1.25f && RoundNumber == 1)
		{
			Greeted = 2;
			Mode->Effects->Roar(1, 0.6f);
		}
		// Open wide and to the side, then sweep in to the fighting view.
		const float K = 1.f - FMath::SmoothStep(0.f, IntroLength() * 0.85f, Time);
		Camera.Orbit = K * 1.15f;
		Camera.Aloof = K * 650.f;
		if (Time >= IntroLength())
		{
			Enter(EMatchStage::Fight);
		}
		break;
	}
	case EMatchStage::Finish:
		Mode->Effects->Slow = FMath::Lerp(0.22f, 1.f, FMath::Clamp((Time - 0.5f) / 1.4f, 0.f, 1.f));
		Camera.Finale = FMath::Min(1.f, Time * 1.6f);
		if (!bWiped && Time >= FinishTime - SWipe::In && (bDraw || Won[RoundWinner] < RoundsToWin))
		{
			bWiped = true;
			if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
			{
				Player->Wipe();
			}
			Mode->Effects->PlayFlat(TEXT("whoosh"), 0.8f, 0.8f);
		}
		if (Time >= FinishTime)
		{
			if (!bDraw && Won[RoundWinner] >= RoundsToWin)
			{
				Enter(EMatchStage::Result);
				break;
			}
			RoundNumber += !bDraw && !IsPractice();
			bAgain = true;
			Enter(EMatchStage::Changing);
		}
		break;
	case EMatchStage::Changing:
		if (--Settle <= 0)
		{
			NewRound();
			Mode->Cover(); // The new pair is put together out of sight.
		}
		break;
	case EMatchStage::Result:
		// Not at once: players are still hammering keys (Space bites!) when the fight ends.
		if (Time > 1.3f && !bAsked)
		{
			bAsked = true;
			if (AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(UGameplayStatics::GetPlayerController(this, 0)))
			{
				Player->ShowResult();
			}
		}
		break;
	default:
		break;
	}
}
