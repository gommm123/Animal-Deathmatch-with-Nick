#include "Game/FightDirector.h"
#include "AnimalDeathmatch.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"
#include "Engine/World.h"
#include "Game/AnimalFighter.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "PBDRigidsSolver.h"
#include "Physics/Experimental/PhysScene_Chaos.h"
#include "Sim/FightSim.h"
#include "Sound/SoundBase.h"

AFightDirector::AFightDirector()
	: Mailbox(MakeShared<FFightMailbox, ESPMode::ThreadSafe>())
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickGroup = TG_PrePhysics;
}

void AFightDirector::BeginPlay()
{
	Super::BeginPlay();
	FAnimalTuning Values = Tuning ? Tuning->Values : FAnimalTuning();
	// For trying numbers out without touching the asset: -Tune=BadLegDrain:1.4+WalkSpeed:200
	FString Tune;
	if (FParse::Value(FCommandLine::Get(), TEXT("Tune="), Tune))
	{
		TArray<FString> Pairs;
		Tune.ParseIntoArray(Pairs, TEXT("+"));
		for (const FString& Pair : Pairs)
		{
			FString Name, Value;
			const FFloatProperty* Property = Pair.Split(TEXT(":"), &Name, &Value) ? FindFProperty<FFloatProperty>(FAnimalTuning::StaticStruct(), *Name) : nullptr;
			if (!Property)
			{
				UE_LOG(LogAnimal, Error, TEXT("No tuning value called %s"), *Pair);
				continue;
			}
			Property->SetPropertyValue_InContainer(&Values, FCString::Atof(*Value));
		}
	}
	InUse = Values;
	TArray<FAnimalSetup> Setups;
	UAnimalSpecies* const Species[2] = { LeftAnimal, RightAnimal };
	if (!LeftAnimal)
	{
		UE_LOG(LogAnimal, Error, TEXT("No animal chosen: set one in BP_FightDirector"));
		return;
	}
	// They start the same air apart: one that is longer than that leaves room for stands further back.
	float Longer = 0.f;
	for (const UAnimalSpecies* S : Species)
	{
		float Nose = 0.f;
		for (const FAnimalPart& P : S ? S->Parts : TArray<FAnimalPart>())
		{
			for (const FAnimalShape& C : P.Shapes) { Nose = FMath::Max<float>(Nose, UAnimalSpecies::RestTransform(P).TransformPosition(C.To).X + C.Radius); }
		}
		Longer += FMath::Max(0.f, Nose - 355.f);
	}
	for (int32 i = 0; i < 2; ++i)
	{
		if (!Species[i])
		{
			continue;
		}
		const float Side = i == 0 ? -1.f : 1.f;
		AAnimalFighter* Fighter = GetWorld()->SpawnActor<AAnimalFighter>();
		Fighter->Place(Species[i], i, GetActorLocation() + FVector((SpawnDistance + Longer) * Side, 0, 0), i == 0 ? 0.f : 180.f);
		if (!Fighter->Handover(Setups.AddDefaulted_GetRef()))
		{
			UE_LOG(LogAnimal, Error, TEXT("The fight cannot start: %s is not rigged"), *Species[i]->GetName());
			return;
		}
		Fighters[i] = Fighter;
	}
	FPhysScene* Scene = GetWorld()->GetPhysicsScene();
	if (Setups.IsEmpty() || !Scene)
	{
		return;
	}
	Sim = Scene->GetSolver()->CreateAndRegisterSimCallbackObject_External<FFightSim>();
	// Scripted bouts roll the same dice every time; -Seed= rolls others.
	int32 Seed = FString(FCommandLine::Get()).Contains(TEXT("AnimalTest=")) ? 4 : FMath::Rand();
	FParse::Value(FCommandLine::Get(), TEXT("Seed="), Seed);
	Sim->Setup(Setups, Values, Mailbox, Seed);
	UE_LOG(LogAnimal, Display, TEXT("Fight ready: %d animals, physics step %.5f s"), Setups.Num(), Scene->GetSolver()->GetAsyncDeltaTime());
}

void AFightDirector::EndPlay(const EEndPlayReason::Type Reason)
{
	if (Sim)
	{
		if (FPhysScene* Scene = GetWorld()->GetPhysicsScene())
		{
			Scene->GetSolver()->UnregisterAndFreeSimCallbackObject_External(Sim);
		}
		Sim = nullptr;
	}
	for (TObjectPtr<AAnimalFighter>& Fighter : MakeArrayView(Fighters, Reason == EEndPlayReason::Destroyed ? 2 : 0))
	{
		if (Fighter)
		{
			Fighter->Destroy();
			Fighter = nullptr;
		}
	}
	View = FFightView(); // Nothing left to look at, for the camera and the HUD.
	Super::EndPlay(Reason);
}

void AFightDirector::Retune()
{
	Order([Values = InUse](FFightSim& S)
	{
		S.Combat.Tuning = Values;
		for (const TUniquePtr<FAnimalSim>& A : S.Animals)
		{
			A->Tuning = Values;
		}
	});
}

void AFightDirector::Order(TFunction<void(FFightSim&)> What)
{
	FScopeLock Guard(&Mailbox->Lock);
	Mailbox->Orders.Add(MoveTemp(What));
}

void AFightDirector::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	TArray<FFightEvent> Events;
	{
		FScopeLock Guard(&Mailbox->Lock);
		Mailbox->Commands[0] = Commands[0];
		Mailbox->Commands[1] = Commands[1];
		for (int32 i = 0; i < 2; ++i)
		{
			Mailbox->Taps[i] |= Taps[i];
			Taps[i] = 0;
		}
		Mailbox->ScreenRight = ScreenRight;
		View = Mailbox->View;
		Events = MoveTemp(Mailbox->Events);
		Mailbox->Events.Reset();
	}
	for (const FFightEvent& E : Events)
	{
		OnFightEvent.Broadcast(E);
	}
}
