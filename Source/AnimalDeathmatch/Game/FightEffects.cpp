#include "Game/FightEffects.h"
#include "AnimalDeathmatch.h"
#include "Algo/Count.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/AudioComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/LightComponent.h"
#include "Components/SkyLightComponent.h"
#include "Data/AnimalSpecies.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/AnimalFighter.h"
#include "Game/AnimalLook.h"
#include "Game/ArenaWeather.h"
#include "Game/FightCamera.h"
#include "Game/FightDirector.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundAttenuation.h"
#include "Sound/SoundConcurrency.h"
#include "Kismet/KismetMaterialLibrary.h"
#include "Materials/MaterialInterface.h"
#include "Materials/MaterialParameterCollection.h"
#include "Misc/App.h"
#include "Sound/SoundBase.h"
#include "SubmixEffects/AudioMixerSubmixEffectDynamicsProcessor.h"
#include "UObject/ConstructorHelpers.h"

namespace
{
	constexpr int32 MaxBits = 460;
	constexpr int32 MaxSplats = 240;
	constexpr int32 MaxPuffs = 90;

	// Force a blow needs to earn a look inside. Everyday scratches and shoves are 1-4.
	constexpr float SkullGlance = 3.4f;
	constexpr float SkullFull = 9.f;
	constexpr float BodyGlance = 9.f;
	/** When the bone gives, in real seconds after contact. */
	constexpr float FullBreak = 0.36f;
	constexpr float GlanceBreak = 0.09f;

	float Smooth(float A, float B, float X) { return FMath::SmoothStep(A, B, X); }

	bool IsLimb(EAnimalGroup G) { return G == EAnimalGroup::Arm || G == EAnimalGroup::Leg; }
}

AFightEffects::AFightEffects()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickGroup = TG_PostPhysics;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	auto Mesh = [](const TCHAR* Path) { return ConstructorHelpers::FObjectFinder<UStaticMesh>(Path).Object; };
	auto Material = [](const TCHAR* Name) { return ConstructorHelpers::FObjectFinder<UMaterialInterface>(*FString::Printf(TEXT("/Game/AnimalDeathmatch/Materials/%s"), Name)).Object; };
	DropMesh = Mesh(TEXT("/Engine/BasicShapes/Sphere"));
	ChipMesh = Mesh(TEXT("/Engine/BasicShapes/Cube"));
	FlatMesh = Mesh(TEXT("/Engine/BasicShapes/Plane"));
	DropMaterial = Material(TEXT("M_BloodDrop"));
	ChipMaterial = Material(TEXT("M_Chip"));
	SplatMaterial = Material(TEXT("M_BloodSplat"));
	PuffMaterial = Material(TEXT("M_Puff"));
	Shared = ConstructorHelpers::FObjectFinder<UMaterialParameterCollection>(TEXT("/Game/AnimalDeathmatch/Materials/MPC_Fight")).Object;
	auto Many = [this](const TCHAR* Name, int32 Data)
	{
		UInstancedStaticMeshComponent* C = CreateDefaultSubobject<UInstancedStaticMeshComponent>(Name);
		C->SetupAttachment(GetRootComponent());
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetCastShadow(false);
		C->SetMobility(EComponentMobility::Movable);
		C->NumCustomDataFloats = Data;
		C->bAffectDistanceFieldLighting = false;
		return C;
	};
	Drops = Many(TEXT("Drops"), 3);
	Chips = Many(TEXT("Chips"), 3);
	Stains = Many(TEXT("Stains"), 4);
	Haze = Many(TEXT("Haze"), 6);
}

void AFightEffects::SetGore(bool bOn)
{
	bGore = bOn;
	for (int32 i = 0; i < 2; ++i)
	{
		if (UAnimalLook* L = LookOf(i))
		{
			L->SetGore(bGore);
		}
	}
}

void AFightEffects::Watch(AFightDirector* InDirector, AFightCamera* InCamera)
{
	EndXray();
	if (Director)
	{
		Director->OnFightEvent.Remove(Listening);
	}
	Director = InDirector;
	Camera = InCamera;
	Sounds = Director->Sounds;
	CryRest[0] = CryRest[1] = 0.0;
	SetGore(bGore);
	Bits.Reset();
	Splats.Reset();
	Puffs.Reset();
	DripIn.Reset();
	Wounds[0].Reset();
	Wounds[1].Reset();
	FMemory::Memzero(Ink);
	FMemory::Memset(bWasDown, 1);
	bSplatsMoved = true;
	NumFull = NumGlances = 0;
	Rest = 0.f;
	Listening = Director->OnFightEvent.AddUObject(this, &AFightEffects::OnEvent);
	Warming = 10;
	if (Drops->GetInstanceCount() == 0)
	{
		FSubmixEffectDynamicsProcessorSettings Limit;
		Limit.DynamicsProcessorType = ESubmixEffectDynamicsProcessorType::Limiter;
		Limit.LinkMode = ESubmixEffectDynamicsChannelLinkMode::Peak;
		Limit.ThresholdDb = -3.f;
		Limit.KneeBandwidthDb = 3.f;
		Limit.LookAheadMsec = 5.f;
		Limit.AttackTimeMsec = 1.f;
		Limit.ReleaseTimeMsec = 90.f;
		Ceiling = NewObject<USubmixEffectDynamicsProcessorPreset>(this);
		Ceiling->SetSettings(Limit);
		UAudioMixerBlueprintLibrary::AddMasterSubmixEffect(this, Ceiling);
		auto Fill = [](UInstancedStaticMeshComponent* C, UStaticMesh* M, UMaterialInterface* Skin, int32 N)
		{
			C->SetStaticMesh(M);
			C->SetMaterial(0, Skin);
			TArray<FTransform> None;
			None.Init(FTransform(FQuat::Identity, FVector(0, 0, -500), FVector::ZeroVector), N);
			C->AddInstances(None, false, true);
		};
		Fill(Drops, DropMesh, DropMaterial, MaxBits);
		Fill(Chips, ChipMesh, ChipMaterial, MaxBits);
		Fill(Stains, FlatMesh, SplatMaterial, MaxSplats);
		Fill(Haze, FlatMesh, PuffMaterial, MaxPuffs);
		for (TActorIterator<AActor> It(GetWorld()); It; ++It)
		{
			TArray<ULightComponentBase*> Found;
			It->GetComponents(Found);
			for (ULightComponentBase* L : Found)
			{
				Lights.Add({ L, L->Intensity });
			}
		}
	}
}

void AFightEffects::EndPlay(const EEndPlayReason::Type Reason)
{
	EndXray();
	if (UWorld* World = GetWorld())
	{
		UGameplayStatics::SetGlobalTimeDilation(World, 1.f);
		if (Ceiling)
		{
			UAudioMixerBlueprintLibrary::RemoveMasterSubmixEffect(this, Ceiling);
		}
	}
	Super::EndPlay(Reason);
}

// ---------------------------------------------------------------- questions

UAnimalLook* AFightEffects::LookOf(int32 Fighter) const
{
	return Director && Fighter >= 0 && Fighter < 2 && Director->Fighters[Fighter] ? Director->Fighters[Fighter]->Look : nullptr;
}

EAnimalGroup AFightEffects::GroupOf(const FFightEvent& E) const
{
	return Director->Fighters[E.Victim]->Species->Parts[E.VictimPart].Group;
}

const FPartView& AFightEffects::PartOf(int32 Fighter, int32 Part) const
{
	return Director->View.Animals[Fighter].Parts[Part];
}

FVector AFightEffects::DrawnAt(int32 Fighter, int32 Part, const FVector& Local) const
{
	const AAnimalFighter* F = Director->Fighters[Fighter];
	const FAnimalPart& P = F->Species->Parts[Part];
	return (P.PartInBone * F->Mesh->GetSocketTransform(P.Bone)).TransformPositionNoScale(Local);
}

// ---------------------------------------------------------------- sound

void AFightEffects::Play(FName Name, float Volume, float Pitch, const FVector* At)
{
	const TObjectPtr<USoundBase>* Sound = Sounds.Find(Name);
	if (!Sound || !*Sound || Volume <= 0.01f)
	{
		return;
	}
	// These two were recorded some 12 dB quieter than the rest.
	const float Lift = Name == TEXT("whoosh") ? 3.2f : Name == TEXT("splat") ? 2.2f : 1.f;
	const float V = FMath::Min(Volume, 1.2f) * 0.8f * Lift * Loudness;
	const float P = Pitch * FMath::FRandRange(0.93f, 1.07f);
	if (At)
	{
		if (!Placed)
		{
			Placed = NewObject<USoundAttenuation>(this);
			Placed->Attenuation.bAttenuate = false;
			Placed->Attenuation.bSpatialize = true;
		}
		TObjectPtr<USoundConcurrency>& Crowd = Crowds.FindOrAdd(Name);
		if (!Crowd)
		{
			Crowd = NewObject<USoundConcurrency>(this);
			Crowd->Concurrency.MaxCount = 5;
			Crowd->Concurrency.ResolutionRule = EMaxConcurrentResolutionRule::StopQuietest;
		}
		UGameplayStatics::PlaySoundAtLocation(this, *Sound, *At, FRotator::ZeroRotator, V, P, 0.f, Placed, Crowd);
	}
	else
	{
		UGameplayStatics::PlaySound2D(this, *Sound, V, P);
	}
}

void AFightEffects::PlayFlat(FName Name, float Volume, float Pitch)
{
	TGuardValue<float> Full(Loudness, 1.f);
	Play(Name, Volume, Pitch);
}

void AFightEffects::SetAmbienceLevel(float To)
{
	AmbienceLevel = To;
	if (AmbienceVoice) // At once: nothing ticks behind the pause screen, where the slider is.
	{
		AmbienceVoice->SetVolumeMultiplier(0.67f * AmbienceLevel * (1.f - 0.8f * Level));
	}
}

void AFightEffects::Calm()
{
	EndXray();
	FrozenUntil = 0.0;
	Slow = 1.f;
	Dim(0.f);
	UGameplayStatics::SetGlobalTimeDilation(this, 1.f);
}

/** Hurt badly enough, it says so. Not every time, and not over itself: an animal in a fight is mostly silent. */
void AFightEffects::Cry(const FFightEvent& E)
{
	const FAnimalView& A = Director->View.Animals[E.Victim];
	const bool bBroken = E.Fracture != EFracture::None;
	const double Now = FApp::GetCurrentTime();
	if (A.bDead || !A.bConscious || Now < CryRest[E.Victim] || (!bBroken && (E.Type == EFightEvent::Ground || E.Weight() < 0.6f)))
	{
		return;
	}
	CryRest[E.Victim] = Now + Between(2.2f, 3.6f);
	Roar(E.Victim, bBroken ? 0.7f : 0.42f, Between(1.04f, 1.12f), bBroken ? 1.1f : 0.6f);
}

void AFightEffects::Roar(int32 Fighter, float Volume, float Pitch, float Brief)
{
	if (Director && Director->Fighters[Fighter])
	{
		if (Brief > 0.f)
		{
			const TObjectPtr<USoundBase>* Sound = Sounds.Find(*(TEXT("roar_") + Director->Fighters[Fighter]->Species->Id.ToString()));
			UAudioComponent* Voice = Sound && *Sound ? UGameplayStatics::SpawnSoundAtLocation(this, *Sound, Director->View.Animals[Fighter].Mouth, FRotator::ZeroRotator, Volume * 0.8f * Loudness, Pitch * FMath::FRandRange(0.96f, 1.04f), 0.f, Placed) : nullptr;
			if (Voice)
			{
				Voice->FadeOut(Brief, 0.f);
			}
			return;
		}
		Play(*(TEXT("roar_") + Director->Fighters[Fighter]->Species->Id.ToString()), Volume, Pitch);
	}
}

void AFightEffects::Ambience(bool bOn)
{
	const TObjectPtr<USoundBase>* Sound = Director ? Director->Sounds.Find(TEXT("ambience")) : nullptr;
	if (bOn && Sound && *Sound && !AmbienceVoice)
	{
		AmbienceVoice = UGameplayStatics::SpawnSound2D(this, *Sound, 1.f, 1.f, 0.f, nullptr, false, false);
	}
	if (AmbienceVoice && !bOn)
	{
		AmbienceVoice->FadeOut(0.5f, 0.f);
		AmbienceVoice = nullptr;
	}
}

// ---------------------------------------------------------------- what each blow does

void AFightEffects::OnEvent(const FFightEvent& E)
{
	if (Director->View.NumAnimals == 0)
	{
		return;
	}
	if (E.IsBlow())
	{
		OnBlow(E);
		return;
	}
	const FVector Under(E.Position.X, E.Position.Y, 4);
	switch (E.Type)
	{
	case EFightEvent::BiteMissed: Play(TEXT("snap"), 0.6f, 1.f, &E.Position); break;
	case EFightEvent::Whiffed: Play(TEXT("whoosh"), FMath::Clamp(E.Speed / 1500.f, 0.3f, 0.9f), 1.f, &E.Position); break;
	case EFightEvent::Leapt: Dust(Under, 6); Play(TEXT("whoosh"), 0.8f, 0.75f, &E.Position); break;
	case EFightEvent::Landed: Dust(Under, 4); break;
	case EFightEvent::Kicked: Dust(Under, 8); Play(TEXT("whoosh"), 1.f, 0.7f, &E.Position); Play(TEXT("grunt"), 0.8f, 1.1f, &E.Position); break;
	case EFightEvent::Pounced:
	{
		const float W = FMath::Clamp(E.Force / 26.f, 0.2f, 1.f);
		Dust(Under, 8);
		Tufts(E.Victim, E.Position, E.Direction, 8);
		if (UAnimalLook* L = LookOf(E.Victim)) { L->TakeBlow(E, 6.f + W * 6.f); }
		Freeze(0.04f + W * 0.04f);
		Play(TEXT("smash"), 0.5f + W * 0.5f, 1.f, &E.Position);
		break;
	}
	case EFightEvent::Fell:
	{
		Dust(Under, 7);
		Play(TEXT("thud"), 0.6f, 0.7f, &E.Position);
		// The heavier, the deeper.
		Play(TEXT("grunt"), 0.6f, FMath::Clamp(FMath::Pow(55.f / Director->Fighters[E.Victim]->Species->TotalMass(), 0.35f), 0.72f, 1.2f), &E.Position);
		// Whatever is bloody leaves its mark where it lands.
		for (const FPartView& P : Director->View.Animals[E.Victim].Parts)
		{
			float Cuts = 0.f;
			for (const FZoneView& Z : P.Zones) { Cuts += Z.Cuts; }
			if (Cuts > 6.f && P.Frame.GetLocation().Z < 100.0)
			{
				Splat(P.Frame.GetLocation(), Between(10.f, 20.f) + Cuts * 0.2f, Loose(1.f), 1.6f);
			}
		}
		break;
	}
	case EFightEvent::Grabbed:
		Tufts(E.Victim, E.Position, FVector::UpVector, 4);
		Play(TEXT("thud"), 0.5f, 1.4f, &E.Position);
		if (Director->Fighters[E.Attacker]->Species->ClawHook > 0.f) { Play(TEXT("slash"), 0.55f, 0.7f, &E.Position); }
		break;
	case EFightEvent::LostGrip:
		if (Director->Fighters[E.Attacker]->Species->Beak > 0.f) { Play(TEXT("snap"), 0.6f, 0.7f, &E.Position); }
		Tufts(E.Victim, E.Position, FVector::UpVector, 7);
		Play(TEXT("slash"), 0.6f, 1.15f, &E.Position);
		break;
	case EFightEvent::Takedown:
		Dust(Under, 12);
		Roar(E.Attacker, 0.9f, 0.9f);
		Play(TEXT("smash"), 0.8f, 0.75f, &E.Position);
		Freeze(0.05f);
		break;
	case EFightEvent::Charged:
		Dust(Under, 14);
		Roar(E.Attacker, 0.9f, 0.85f);
		break;
	case EFightEvent::Swept:
		Play(TEXT("whoosh"), 1.f, 0.55f, &E.Position);
		break;
	case EFightEvent::RollStarted:
		Roar(E.Attacker, 1.f, 0.8f);
		Dust(Under, 8);
		break;
	case EFightEvent::KnockedOut: Play(TEXT("gong"), 0.7f, 1.2f); break;
	case EFightEvent::Defeated: Roar(E.Victim, 0.8f, 0.78f, 2.4f); break; // The last of its breath.
	default: break;
	}
}

void AFightEffects::OnBlow(const FFightEvent& E)
{
	const float W = E.Weight();
	UAnimalLook* L = LookOf(E.Victim);
	if (L)
	{
		L->TakeBlow(E, E.Type == EFightEvent::Slash ? 3.f : E.Type == EFightEvent::Bite ? 5.f : E.Type == EFightEvent::Crush ? 2.f : 3.5f + W * 8.5f);
	}
	Cry(E);
	const bool bShown = Consider(E);
	switch (E.Type)
	{
	case EFightEvent::Slash: Rake(E, W); break;
	case EFightEvent::Bite:
	case EFightEvent::Crush:
	case EFightEvent::Wrench: Maul(E, W); break;
	case EFightEvent::Ground:
		Dust(E.Position, 2 + int32(W * 5));
		if (L) { L->Paint.Stamp(L->Paint.ToMesh(E.VictimPart, E.Local), 13.f + W * 9.f, 0.16f + W * 0.35f, EPaint::Bruise); }
		Play(TEXT("thud"), 0.3f + W * 0.6f, 0.85f, &E.Position);
		break;
	default: Batter(E, W); break;
	}
	if (E.Type == EFightEvent::Wrench) // The death roll: flesh turned against itself, flung out all the way round.
	{
		for (int32 i = 0; i < 3; ++i)
		{
			Spray(E.Position, Loose(1.f), 11, 500.f, 0.4f);
		}
		Dust(FVector(E.Position.X, E.Position.Y, 5), 7);
		Play(TEXT("smash"), 0.9f, 0.9f, &E.Position);
	}
	MarkFlesh(E);
	if (L && E.Type != EFightEvent::Ground && (E.Type != EFightEvent::Blunt || E.Fracture == EFracture::Shattered))
	{
		Wounds[E.Victim].Add({ E.VictimPart, E.Local });
		if (Wounds[E.Victim].Num() > 40)
		{
			Wounds[E.Victim].RemoveAt(0);
		}
	}
	if (L && E.Fracture == EFracture::Shattered) // Bone through the skin.
	{
		L->Paint.Stamp(L->Paint.ToMesh(E.VictimPart, E.Local), 15.f, 0.7f);
		L->Paint.RunFrom(E.VictimPart, E.Local, 50.f, 5.f);
		Spray(E.Position, -E.Direction, 10, 240.f);
	}
	if (bShown)
	{
		Play(TEXT("boom"), Xray == EXrayKind::Full ? 0.9f : 0.5f);
	}
	else if (E.Fracture != EFracture::None)
	{
		OnBroke(E, E.Position);
		Freeze(0.09f);
	}
}

/** What is really gone from a region decides what is seen to be gone: the picture
    is drawn from the injury, never the other way round. */
void AFightEffects::MarkFlesh(const FFightEvent& E)
{
	UAnimalLook* L = LookOf(E.Victim);
	if (!L)
	{
		return;
	}
	float Flesh = 0.f;
	for (const FZoneView& Z : PartOf(E.Victim, E.VictimPart).Zones)
	{
		Flesh = Z.Id == E.Zone ? Z.Flesh : Flesh;
	}
	const FVector At = L->Paint.ToMesh(E.VictimPart, E.Local);
	if (E.Type == EFightEvent::Bite || E.Type == EFightEvent::Crush || E.Type == EFightEvent::Wrench)
	{
		L->Paint.Stamp(At, 9.f + Flesh * 0.13f, 0.12f + Flesh * 0.0095f, EPaint::Torn);
	}
	else if (E.Type == EFightEvent::Slash && Flesh > 6.f)
	{
		L->Paint.Stamp(At, 7.f, 0.05f + Flesh * 0.004f, EPaint::Torn);
	}
	if (E.Fracture != EFracture::None)
	{
		L->Paint.Swell(At, 17.f, E.Fracture == EFracture::Shattered ? 0.75f : 0.5f);
		L->Paint.Stamp(At, 20.f, 0.6f, EPaint::Bruise);
	}
}

/** The bone goes: heard, and thrown in splinters. */
void AFightEffects::OnBroke(const FFightEvent& E, const FVector& At)
{
	if (E.Fracture == EFracture::None)
	{
		if (GroupOf(E) == EAnimalGroup::Head || GroupOf(E) == EAnimalGroup::Jaw)
		{
			Play(TEXT("skull"), 0.8f, 1.f, &At);
		}
		return;
	}
	const bool bBad = E.Fracture == EFracture::Shattered;
	Play(TEXT("bone"), bBad ? 1.1f : 0.95f, bBad ? 0.85f : 1.f, &At);
	Play(TEXT("crack"), 0.5f, 1.f, &At);
	for (int32 i = 0; i < (bBad ? 34 : 18); ++i)
	{
		AddBit({ At + Loose(5.f), Loose(Between(0.4f, 1.f) * (bBad ? 340.f : 220.f)) + E.Direction * 80.f,
			FVector(Between(0.4f, 1.8f), Between(0.8f, 4.2f), Between(0.2f, 0.8f)), Loose(1.f),
			FLinearColor(0.42f, 0.36f, 0.25f) * Between(0.5f, 1.f), EBit::Chip, 0.f, Between(4.f, 16.f), 0.f });
	}
}

void AFightEffects::Batter(const FFightEvent& E, float W)
{
	UAnimalLook* L = LookOf(E.Victim);
	const EAnimalGroup G = GroupOf(E);
	float Cuts = 0.f;
	for (const FZoneView& Z : PartOf(E.Victim, E.VictimPart).Zones) { Cuts += Z.Cuts; }
	Tufts(E.Victim, E.Position, E.Direction, int32(W * 9));
	if (W > 0.35f)
	{
		Dust(FVector(E.Position.X, E.Position.Y, 5), int32(W * 5));
	}
	if (L)
	{
		const FVector At = L->Paint.ToMesh(E.VictimPart, E.Local);
		L->Paint.Stamp(At, 13.f + W * 13.f, 0.16f + W * 0.5f, EPaint::Bruise);
		if (Cuts > 8.f) // Hitting an open wound bursts it.
		{
			Spray(E.Position, E.Direction, 5 + int32(W * 14), 200.f + W * 300.f);
			Mist(E.Position, E.Direction, 2);
			L->Paint.Stamp(At, 12.f, 0.35f);
		}
		if ((G == EAnimalGroup::Head || G == EAnimalGroup::Jaw) && E.Force > 3.f)
		{
			// A head blow hard enough to matter shows at the nose and mouth.
			const float Much = FMath::Clamp(E.Force / 9.f, 0.3f, 1.f);
			const UAnimalSpecies& S = *Director->Fighters[E.Victim]->Species;
			const int32 Skull = S.Parts.IndexOfByPredicate([](const FAnimalPart& P) { return P.Group == EAnimalGroup::Head; });
			const FVector Nose = S.Mouth + FVector(4, 0, 8);
			const FTransform& Frame = PartOf(E.Victim, Skull).Frame;
			L->Paint.Stamp(L->Paint.ToMesh(Skull, Nose), 10.f, 0.35f + Much * 0.4f);
			L->Paint.RunFrom(Skull, Nose, 25.f + Much * 30.f, 4.f);
			Spray(Frame.TransformPositionNoScale(Nose), (E.Direction + Frame.GetUnitAxis(EAxis::X) * 0.5).GetSafeNormal(), 4 + int32(Much * 14), 180.f + Much * 320.f);
			Mist(Frame.TransformPositionNoScale(Nose), E.Direction, 1 + int32(Much * 2));
		}
	}
	Freeze(W > 0.25f ? 0.02f + W * 0.06f : 0.f);
	Play(W > 0.45f ? TEXT("smash") : TEXT("thud"), 0.35f + W * 0.8f, 1.1f - W * 0.35f, &E.Position);
}

/** Claws: parallel furrows in the direction the paw was really travelling. */
void AFightEffects::Rake(const FFightEvent& E, float W)
{
	const float Deep = FMath::Clamp(E.Damage / 16.f, 0.15f, 1.f);
	if (UAnimalLook* L = LookOf(E.Victim))
	{
		const FAnimalPart& P = Director->Fighters[E.Victim]->Species->Parts[E.VictimPart];
		const FVector Out = (E.Local - FMath::ClosestPointOnSegment(E.Local, P.Shapes[0].From, P.Shapes[0].To)).GetSafeNormal(0.01, FVector::RightVector);
		FVector Along = FVector::VectorPlaneProject(E.LocalDirection, Out);
		Along = Along.Size() > 0.15 ? Along.GetSafeNormal() : FVector::VectorPlaneProject(FVector::DownVector, Out).GetSafeNormal(0.01, FVector::ForwardVector);
		const FVector Across = (Along ^ Out).GetSafeNormal();
		for (const float Lane : { -1.5f, -0.5f, 0.5f, 1.5f })
		{
			const FVector At = E.Local + Across * Lane * 5.2f;
			const FVector A = L->Paint.ToMesh(E.VictimPart, At - Along * 10.f);
			const FVector B = L->Paint.ToMesh(E.VictimPart, At + Along * (13.f + Deep * 14.f));
			L->Paint.Smear(A, B, 3.6f, 0.45f + Deep * 0.55f);
			L->Paint.Smear(A, B, 2.6f, 0.10f + Deep * 0.38f, EPaint::Torn);
		}
		L->Paint.RunFrom(E.VictimPart, E.Local + Along * 10.f, 25.f + Deep * 40.f, 4.f);
	}
	if (E.AttackerPart != INDEX_NONE)
	{
		const FAnimalPart& Paw = Director->Fighters[E.Attacker]->Species->Parts[E.AttackerPart];
		Bloody(E.Attacker, E.AttackerPart, PartOf(E.Attacker, E.AttackerPart).Frame.TransformPositionNoScale(Paw.Shapes.Last().To), 9.f, 0.2f + Deep * 0.3f);
	}
	Spray(E.Position, E.Direction, 5 + int32(E.Damage * 0.9f), 260.f + W * 440.f, 0.35f);
	Tufts(E.Victim, E.Position, E.Direction, 3 + int32(Deep * 7));
	if (Deep > 0.45f)
	{
		Mist(E.Position, E.Direction, 2);
	}
	Freeze(0.02f + W * 0.04f);
	Play(TEXT("slash"), 0.5f + W * 0.6f, 1.f, &E.Position);
	if (Deep > 0.3f)
	{
		Play(TEXT("splat"), 0.4f + Deep * 0.4f, 1.f, &E.Position);
	}
}

/** Teeth: deep, wet and local. The muzzle comes away red. */
void AFightEffects::Maul(const FFightEvent& E, float W)
{
	if (UAnimalLook* L = LookOf(E.Victim))
	{
		L->Paint.Stamp(L->Paint.ToMesh(E.VictimPart, E.Local), 17.f + W * 5.f, 0.85f);
		for (int32 i = 0; i < 3; ++i)
		{
			L->Paint.RunFrom(E.VictimPart, E.Local + Loose(7.f), Between(35.f, 75.f), 4.5f);
		}
	}
	const UAnimalSpecies& S = *Director->Fighters[E.Attacker]->Species;
	for (int32 p = 0; p < S.Parts.Num(); ++p)
	{
		if (S.Parts[p].Group == EAnimalGroup::Head || S.Parts[p].Group == EAnimalGroup::Jaw)
		{
			Bloody(E.Attacker, p, E.Position, 19.f, 0.6f);
		}
	}
	Spray(E.Position, FVector::UpVector * 0.5 - E.Direction * 0.6, 20 + int32(W * 14), 280.f);
	Mist(E.Position, FVector::UpVector, 3);
	Tufts(E.Victim, E.Position, FVector::UpVector, 7);
	Freeze(0.07f);
	Play(TEXT("chomp"), 1.f, 1.f, &E.Position);
	Play(TEXT("splat"), 0.8f, 1.f, &E.Position);
}

void AFightEffects::Bloody(int32 Fighter, int32 Part, const FVector& At, float Size, float Amount)
{
	if (UAnimalLook* L = LookOf(Fighter))
	{
		L->Paint.Stamp(L->Paint.ToMesh(Part, PartOf(Fighter, Part).Frame.InverseTransformPositionNoScale(At)), Size, Amount);
	}
}

/** Brief full stop on impact, in real time. */
void AFightEffects::Freeze(float Seconds)
{
	if (bCinematic && bHitStop && Seconds > 0.f && Xray == EXrayKind::None)
	{
		FrozenUntil = FMath::Max(FrozenUntil, FApp::GetCurrentTime() + Seconds);
	}
}

// ---------------------------------------------------------------- things in the air

void AFightEffects::AddBit(const FBit& B)
{
	if (Bits.Num() >= MaxBits)
	{
		Bits.RemoveAt(0, 40);
	}
	Bits.Add(B);
}

/** Blood thrown along Way; Spread 0 is a jet, 1 is everywhere. */
void AFightEffects::Spray(const FVector& At, const FVector& Way, int32 Count, float Speed, float Spread)
{
	for (int32 i = 0; i < Count; ++i)
	{
		const FVector V = (Way + Loose(Spread * Between(0.4f, 1.f))) * FMath::Lerp(0.25f, 1.f, Between(0.f, 1.f)) * Speed + FVector(0, 0, Between(20.f, 170.f));
		const float Fat = Between(0.f, 1.f) < 0.85f ? Between(0.25f, 0.7f) : Between(0.8f, 1.3f);
		AddBit({ At + Loose(3.f), V, FVector(Fat), FVector::UpVector, Red(Between(0.f, 1.f) * 0.4f), EBit::Wet, 0.f, 0.f, 0.f });
	}
}

/** Hair knocked or pulled out, in the animal's own colour. */
void AFightEffects::Tufts(int32 Fighter, const FVector& At, const FVector& Way, int32 Count)
{
	if (!LookOf(Fighter) || !LookOf(Fighter)->HasFur())
	{
		return;
	}
	const FLinearColor Tone = Director->Fighters[Fighter]->Species->HairColor;
	for (int32 i = 0; i < Count; ++i)
	{
		AddBit({ At + Loose(8.f), Way * Between(20.f, 160.f) + Loose(Between(40.f, 170.f)) + FVector(0, 0, 70), FVector(0.3f, Between(3.f, 8.5f), 0.3f), Loose(1.f),
			Tone * Between(0.6f, 1.5f), EBit::Hair, 0.f, Between(4.f, 16.f), 0.f });
	}
}

void AFightEffects::Dust(const FVector& At, int32 Count)
{
	for (int32 i = 0; i < Count; ++i)
	{
		const float A = Between(0.f, 1.f) * UE_TWO_PI;
		const FVector Round(FMath::Cos(A), FMath::Sin(A), 0);
		Puffs.Add({ At + Round * Between(10.f, 70.f) + FVector(0, 0, 5), (Round + FVector(0, 0, Between(0.15f, 0.6f))) * Between(30.f, 110.f), Between(50.f, 115.f), Between(0.7f, 1.3f), 0.f, Between(0.f, 1.f), FLinearColor(0.13f, 0.09f, 0.055f, 0.3f) });
	}
}

void AFightEffects::Mist(const FVector& At, const FVector& Way, int32 Count)
{
	for (int32 i = 0; i < Count; ++i)
	{
		FLinearColor C = Red(0.1f);
		C.A = 0.42f;
		Puffs.Add({ At + Loose(5.f), Way * Between(30.f, 140.f) + Loose(40.f), Between(22.f, 50.f), Between(0.28f, 0.6f), 0.f, Between(0.f, 1.f), C });
	}
}

/** A mark on the ground. Long stretches it the way it was travelling. */
void AFightEffects::Splat(const FVector& At, float Size, const FVector& Way, float Long)
{
	if (Splats.Num() >= MaxSplats)
	{
		Splats.RemoveAt(0);
	}
	Splats.Add({ FVector(At.X, At.Y, 0.6f + Between(0.f, 1.f) * 0.8f), Way.GetSafeNormal2D(0.05, FVector::ForwardVector), Size, Long, Between(0.f, 1.f), Red(0.12f + Between(0.f, 1.f) * 0.2f) });
	bSplatsMoved = true;
}

void AFightEffects::Fly(float Dt)
{
	for (int32 i = Bits.Num() - 1; i >= 0; --i)
	{
		FBit& B = Bits[i];
		B.Age += Dt;
		B.Spun += B.Rate * Dt;
		B.Speed.Z -= 900.f * Dt * (B.Kind == EBit::Hair ? 0.22f : 1.f);
		if (B.Kind == EBit::Hair) // Air catches it at once.
		{
			B.Speed *= FMath::Exp(-Dt * 3.4f);
		}
		B.At += B.Speed * Dt;
		if (B.At.Z <= 1.0)
		{
			if (B.Kind == EBit::Wet)
			{
				Splat(B.At, B.Size.X * Between(4.f, 8.f), B.Speed, FMath::Clamp(1.f + float(B.Speed.Size2D()) * 0.0055f, 1.f, 3.4f));
				Bits.RemoveAtSwap(i);
				continue;
			}
			B.Speed = FVector::ZeroVector;
			B.Rate = 0.f;
			B.At.Z = 1.0;
		}
		if (B.Age > (B.Kind == EBit::Chip ? 7.f : 3.2f))
		{
			Bits.RemoveAtSwap(i);
		}
	}
	if (Puffs.Num() > MaxPuffs)
	{
		Puffs.RemoveAt(0, Puffs.Num() - MaxPuffs);
	}
	for (int32 i = Puffs.Num() - 1; i >= 0; --i)
	{
		FPuff& P = Puffs[i];
		P.Age += Dt;
		P.Speed *= FMath::Exp(-Dt * 2.6f);
		P.At += P.Speed * Dt;
		if (P.Age >= P.Life)
		{
			Puffs.RemoveAtSwap(i);
		}
	}
}

void AFightEffects::DrawAll()
{
	const FTransform Gone(FQuat::Identity, FVector(0, 0, -500), FVector::ZeroVector);
	const APlayerCameraManager* Eye = UGameplayStatics::GetPlayerCameraManager(this, 0);
	const FVector From = Eye ? Eye->GetCameraLocation() : FVector(0, 900, 150);
	// As many as there are now, and as many as there were, so that the last ones go away.
	TArray<FTransform> Wet, Dry, Smoke;
	const int32 NumWet = Algo::CountIf(Bits, [](const FBit& B) { return B.Kind == EBit::Wet; });
	Wet.Init(Gone, FMath::Max(NumWet, Drawn[0]));
	Dry.Init(Gone, FMath::Max(Bits.Num() - NumWet, Drawn[1]));
	Smoke.Init(Gone, FMath::Max(Puffs.Num(), Drawn[2]));
	Drawn[0] = NumWet;
	Drawn[1] = Bits.Num() - NumWet;
	Drawn[2] = Puffs.Num();
	int32 W = 0, D = 0;
	for (const FBit& B : Bits)
	{
		const float Tone[3] = { B.Color.R, B.Color.G, B.Color.B };
		if (B.Kind == EBit::Wet) // A drop stretches along its flight.
		{
			const float Fast = B.Speed.Size();
			Wet[W] = FTransform(FRotationMatrix::MakeFromX(Fast > 10.f ? B.Speed : FVector::UpVector).ToQuat(), B.At, FVector(FMath::Clamp(Fast * 0.0075f, 1.f, 5.5f), 1, 1) * B.Size.X * 0.02);
			Drops->SetCustomData(W++, Tone, false);
		}
		else
		{
			Dry[D] = FTransform(FQuat(B.Axis, B.Spun), B.At, B.Size * 0.01);
			Chips->SetCustomData(D++, Tone, false);
		}
	}
	for (int32 i = 0; i < Puffs.Num(); ++i)
	{
		const FPuff& P = Puffs[i];
		const float K = P.Age / P.Life;
		Smoke[i] = FTransform(FRotationMatrix::MakeFromZX(From - P.At, FVector::UpVector).ToQuat() * FQuat(FVector::UpVector, P.Seed * 6.28f + K * (P.Seed - 0.5f) * 1.6f), P.At, FVector(P.Size * (0.55f + FMath::Sqrt(K) * 0.9f) * 0.01f));
		const float Data[6] = { P.Color.R, P.Color.G, P.Color.B, P.Color.A, K, P.Seed };
		Haze->SetCustomData(i, Data, false);
	}
	// Not "render state dirty": that would throw the whole thing away and build it anew every frame.
	if (Wet.Num()) { Drops->BatchUpdateInstancesTransforms(0, Wet, true, false, true); }
	if (Dry.Num()) { Chips->BatchUpdateInstancesTransforms(0, Dry, true, false, true); }
	if (Smoke.Num()) { Haze->BatchUpdateInstancesTransforms(0, Smoke, true, false, true); }
	if (bSplatsMoved)
	{
		bSplatsMoved = false;
		TArray<FTransform> Marks;
		Marks.Init(Gone, MaxSplats);
		for (int32 i = 0; i < Splats.Num(); ++i)
		{
			const FSplat& S = Splats[i];
			Marks[i] = FTransform(S.Way.ToOrientationQuat(), S.At, FVector(S.Radius * S.Long, S.Radius, 1) * FVector(0.026, 0.026, 1));
			const float Data[4] = { S.Color.R, S.Color.G, S.Color.B, S.Seed };
			Stains->SetCustomData(i, Data, false);
		}
		Stains->BatchUpdateInstancesTransforms(0, Marks, true, false, true);
	}
}

/** Open wounds keep dripping, faster the worse they are; a bleeding animal that
    stays down lies in a pool that grows. */
void AFightEffects::Drip(int32 Fighter, float Dt)
{
	const FAnimalView& A = Director->View.Animals[Fighter];
	UAnimalLook* L = LookOf(Fighter);
	if (!L || (A.bDead && A.Cause != EDefeatCause::BledOut) || Wounds[Fighter].IsEmpty())
	{
		return;
	}
	for (int32 p = 0; p < A.Parts.Num(); ++p)
	{
		const FPartView& P = A.Parts[p];
		if (P.Bleeding < 0.08f)
		{
			continue;
		}
		float& In = DripIn.FindOrAdd(Fighter * 100 + p);
		In += Dt * FMath::Clamp(P.Bleeding * 5.f, 0.8f, 12.f);
		if (In < 1.f)
		{
			continue;
		}
		In = 0.f;
		TArray<const FWound*, TInlineAllocator<40>> Here;
		for (const FWound& W : Wounds[Fighter])
		{
			if (W.Part == p) { Here.Add(&W); }
		}
		if (Here.IsEmpty())
		{
			continue;
		}
		const FWound& W = *Here[Random.RandHelper(Here.Num())];
		const FVector At = P.Frame.TransformPositionNoScale(W.Local);
		if (Between(0.f, 1.f) < 0.3f)
		{
			L->Paint.RunFrom(p, W.Local, Between(20.f, 60.f) + FMath::Min(P.Bleeding, 2.f) * 14.f, 4.2f);
		}
		if (A.Posture != EPosture::Standing && P.Frame.GetLocation().Z < 65.0)
		{
			FSplat* Pool = Splats.FindByPredicate([&At](const FSplat& S) { return FVector::Dist2D(S.At, At) < 42.0 && S.Long < 1.5f; });
			if (Pool)
			{
				Pool->Radius = FMath::Min(Pool->Radius + 1.f + P.Bleeding, 62.f);
				bSplatsMoved = true;
			}
			else
			{
				Splat(At, 9.f);
			}
		}
		else
		{
			AddBit({ At, P.Velocity * 0.4 + Loose(20.f), FVector(Between(0.6f, 1.1f)), FVector::UpVector, Red(Between(0.f, 1.f) * 0.3f), EBit::Wet, 0.f, 0.f, 0.f });
		}
	}
	// Jaws that are locked on keep the blood coming.
	if (A.bGripping)
	{
		const FAnimalView& Foe = Director->View.Animals[1 - Fighter];
		float& In = DripIn.FindOrAdd(Fighter * 100 + 99);
		In += Dt * (3.f + Foe.Struggle * 9.f + (A.bRolling ? 12.f : 0.f));
		if (In > 1.f)
		{
			In = 0.f;
			Spray(A.Mouth, FVector::DownVector * 0.4, 2 + int32(Foe.Struggle * 4.f), 120.f);
		}
	}
}

/** Feet that have been in blood print it until it wears off. */
void AFightEffects::Track(int32 Fighter)
{
	UAnimalLook* L = LookOf(Fighter);
	if (!L)
	{
		return;
	}
	const UAnimalSpecies& S = *Director->Fighters[Fighter]->Species;
	const FAnimalView& A = Director->View.Animals[Fighter];
	int32 Foot = 0;
	for (int32 p = 0; p < S.Parts.Num() && Foot < 4; ++p)
	{
		const FAnimalPart& P = S.Parts[p];
		if (!IsLimb(P.Group) || P.Shapes.Num() < 2)
		{
			continue;
		}
		float& Wet = Ink[Fighter][Foot];
		bool& bDown = bWasDown[Fighter][Foot];
		++Foot;
		const FVector Sole = P.Shapes[1].To;
		const FVector At = A.Parts[p].Frame.TransformPositionNoScale(Sole);
		if (L->Paint.Read(L->Paint.ToMesh(p, Sole)) > 0.35f)
		{
			Wet = 1.f;
		}
		else if (A.Parts[p].bGrounded && Wet < 0.7f && Splats.ContainsByPredicate([&At](const FSplat& X) { return X.Radius > 10.f && FVector::Dist2D(X.At, At) < X.Radius; }))
		{
			Wet = 1.f; // Trod in it.
		}
		if (A.Parts[p].bGrounded && !bDown && Wet > 0.12f)
		{
			Splat(At, 5.5f + 5.5f * Wet, FVector(FMath::Cos(A.Heading), FMath::Sin(A.Heading), 0), 1.5f);
			Wet = FMath::Max(0.f, Wet - 0.16f);
		}
		bDown = A.Parts[p].bGrounded;
	}
}

// ---------------------------------------------------------------- the X-ray moment

EXrayKind AFightEffects::Verdict(const FFightEvent& E, EAnimalGroup G)
{
	if (!E.IsBlow() || E.Type == EFightEvent::Slash || G == EAnimalGroup::Tail)
	{
		return EXrayKind::None;
	}
	if (E.Fracture != EFracture::None)
	{
		return EXrayKind::Full;
	}
	if (G == EAnimalGroup::Head || G == EAnimalGroup::Jaw)
	{
		// Teeth on a skull that holds show nothing: the biter's face is in the way.
		if (E.Type == EFightEvent::Blunt || E.Type == EFightEvent::Ground)
		{
			return E.Force >= SkullFull ? EXrayKind::Full : E.Force >= SkullGlance ? EXrayKind::Glance : EXrayKind::None;
		}
		return EXrayKind::None;
	}
	return E.Type == EFightEvent::Blunt && E.Force >= BodyGlance ? EXrayKind::Glance : EXrayKind::None;
}

/** True if this blow gets a moment, and so its crack will be heard then. */
bool AFightEffects::Consider(const FFightEvent& E)
{
	UAnimalLook* L = LookOf(E.Victim);
	if (!L)
	{
		return false;
	}
	EXrayKind Want = Verdict(E, GroupOf(E));
	int32 Which = INDEX_NONE;
	float How = 0.f;
	if (E.Fracture != EFracture::None)
	{
		How = E.Fracture == EFracture::Shattered ? 2.f : 1.f;
		Which = L->AddBreak(E, How);
	}
	if (Want == EXrayKind::None || !bXray || !L->HasBones())
	{
		return false;
	}
	if (Xray != EXrayKind::None && (Want < Xray || Age < 0.5f))
	{
		return false;
	}
	if (Rest > 0.f)
	{
		if (Want != EXrayKind::Full)
		{
			return false;
		}
		Want = EXrayKind::Glance;
	}
	EndXray();
	Xray = Want;
	Hit = E;
	Age = 0.f;
	Broken = Which;
	BrokenHow = How;
	bSnapped = false;
	const FAnimalPart& P = Director->Fighters[E.Victim]->Species->Parts[E.VictimPart];
	const bool bSkull = P.Group == EAnimalGroup::Head || P.Group == EAnimalGroup::Jaw;
	// Look at the bone, not the skin: pull in from the point of contact.
	XrayLocal = FMath::Lerp(E.Local, P.CenterOfMass, bSkull || P.Group == EAnimalGroup::Neck ? 0.55 : 0.35);
	XrayRadius = bSkull || P.Group == EAnimalGroup::Torso ? 62.f : 50.f;
	if (Which != INDEX_NONE)
	{
		L->SetBreak(Which, 0.f); // Whole, for one more moment.
	}
	L->SetXray(EXrayRole::Struck);
	if (UAnimalLook* Other = LookOf(1 - E.Victim))
	{
		Other->SetXray(Xray == EXrayKind::Full && (E.Type == EFightEvent::Bite || E.Type == EFightEvent::Crush || E.Type == EFightEvent::Wrench) ? EXrayRole::Biting : EXrayRole::Other);
	}
	XraySwing = Xray == EXrayKind::Full && bCinematic ? ClearestSide(Focus()) : 0.f;
	++(Xray == EXrayKind::Full ? NumFull : NumGlances);
	return true;
}

FVector AFightEffects::Focus() const
{
	return Xray != EXrayKind::None && Director->View.NumAnimals ? DrawnAt(Hit.Victim, Hit.VictimPart, XrayLocal) : FVector::ZeroVector;
}

float AFightEffects::CloseUp() const
{
	if (Xray == EXrayKind::None || !bCinematic)
	{
		return 0.f;
	}
	return Xray == EXrayKind::Glance ? 0.42f * Smooth(0.f, 0.08f, Age) * (1.f - Smooth(Length() - 0.18f, Length(), Age)) // A lean, not a cut.
		: Smooth(0.f, 0.13f, Age) * (1.f - Smooth(Length() - 0.22f, Length(), Age));
}

/** Tries the present angle first, then steps either way round, and takes the first
    with nothing in front of the wound; failing that, the least blocked. */
float AFightEffects::ClearestSide(const FVector& At) const
{
	if (!Camera)
	{
		return 0.f;
	}
	FVector From = Camera->GetActorLocation() - At;
	From.Z = FMath::Clamp(From.Z, 15.0, 70.0);
	From.Normalize();
	const float Reach = XrayRadius * 3.9f;
	// Against the shapes as they were last seen. Asking the physics scene instead means waiting for the step it is in.
	const int32 Other = 1 - Hit.Victim;
	const bool bOther = Director->View.NumAnimals > 1 && Director->Fighters[Other];
	auto Blocked = [&](const FVector& Eye) -> float
	{
		float Nearest = Reach;
		if (!bOther) { return Nearest; }
		const UAnimalSpecies& S = *Director->Fighters[Other]->Species;
		const FAnimalView& A = Director->View.Animals[Other];
		for (int32 p = 0; p < S.Parts.Num() && p < A.Parts.Num(); ++p)
		{
			for (const FAnimalShape& C : S.Parts[p].Shapes)
			{
				FVector X, Y;
				FMath::SegmentDistToSegmentSafe(Eye, At, A.Parts[p].Frame.TransformPositionNoScale(C.From), A.Parts[p].Frame.TransformPositionNoScale(C.To), X, Y);
				const double Off = FVector::Dist(X, Y);
				if (Off < C.Radius)
				{
					Nearest = FMath::Min(Nearest, FMath::Max(0.f, float(FVector::Dist(Eye, X) - FMath::Sqrt(FMath::Square(C.Radius) - FMath::Square(Off)))));
				}
			}
		}
		return Nearest;
	};
	float Best = 0.f;
	float Room = -1.f;
	for (const float Turn : { 0.f, 0.4f, -0.4f, 0.8f, -0.8f, 1.25f, -1.25f })
	{
		const FVector Eye = At + From.RotateAngleAxisRad(Turn, FVector::UpVector) * Reach;
		const float Clear = Blocked(Eye);
		const bool bHit = Clear < Reach;
		if (Clear > Room + 12.f)
		{
			Room = Clear;
			Best = Turn;
		}
		if (!bHit)
		{
			return Turn;
		}
	}
	return Best;
}

void AFightEffects::StepXray(float Real)
{
	Rest = FMath::Max(0.f, Rest - Real);
	if (Xray == EXrayKind::None)
	{
		return;
	}
	Age += Real;
	const bool bFull = Xray == EXrayKind::Full;
	Level = Smooth(0.f, bFull ? 0.10f : 0.05f, Age) * (1.f - Smooth(Length() - 0.16f, Length(), Age));
	const FVector At = Focus();
	UKismetMaterialLibrary::SetVectorParameterValue(this, Shared, TEXT("XrayAt"), FLinearColor(At.X, At.Y, At.Z, XrayRadius * Level));
	UAnimalLook* L = LookOf(Hit.Victim);
	const float Breaks = bFull ? FullBreak : GlanceBreak;
	if (Age >= Breaks && !bSnapped)
	{
		bSnapped = true;
		OnBroke(Hit, FMath::Lerp(DrawnAt(Hit.Victim, Hit.VictimPart, Hit.Local), At, 0.5));
	}
	if (L && Broken != INDEX_NONE && bSnapped)
	{
		// Gives with a jolt, then settles open.
		const float T = Age - Breaks;
		L->SetBreak(Broken, BrokenHow * (1.f - FMath::Exp(-T * 26.f)) * (1.f + 0.35f * FMath::Exp(-T * 7.f) * FMath::Sin(T * 30.f)));
	}
	if (L)
	{
		const EAnimalGroup G = GroupOf(Hit);
		const float Brain = G == EAnimalGroup::Head || G == EAnimalGroup::Jaw ? 1.f : 0.55f;
		L->SetBleedInside(DrawnAt(Hit.Victim, Hit.VictimPart, Hit.Local), FMath::Clamp(Hit.Force / 9.f, 0.25f, 1.f) * Brain * Smooth(Breaks - 0.05f, Breaks + 0.3f, Age));
	}
	if (Age >= Length())
	{
		Rest = bFull ? 3.2f : 0.9f;
		EndXray();
	}
}

void AFightEffects::EndXray()
{
	if (Xray == EXrayKind::None)
	{
		return;
	}
	Xray = EXrayKind::None;
	Level = 0.f;
	if (Shared && GetWorld())
	{
		UKismetMaterialLibrary::SetVectorParameterValue(this, Shared, TEXT("XrayAt"), FLinearColor(0, 0, 0, 0));
	}
	for (int32 i = 0; i < 2; ++i)
	{
		if (UAnimalLook* L = LookOf(i))
		{
			L->SetXray(EXrayRole::Off);
			if (i == Hit.Victim && Broken != INDEX_NONE)
			{
				L->SetBreak(Broken, BrokenHow);
			}
		}
	}
}

/** The world drops back behind a breaking bone. */
void AFightEffects::Dim(float Amount)
{
	if (FMath::IsNearlyEqual(Amount, Dark, 0.004f))
	{
		return;
	}
	Dark = Amount;
	if (AArenaWeather* Weather = AArenaWeather::Find(this)) // It writes the arena's lights itself.
	{
		Weather->SetDark(Amount * 0.85f);
	}
	for (const TPair<TWeakObjectPtr<ULightComponentBase>, float>& Pair : Lights)
	{
		const float Now = Pair.Value * (1.f - 0.72f * Amount);
		if (ULightComponent* Light = Cast<ULightComponent>(Pair.Key.Get()))
		{
			Light->SetIntensity(Now);
		}
		else if (USkyLightComponent* Sky = Cast<USkyLightComponent>(Pair.Key.Get()))
		{
			Sky->SetIntensity(Now);
		}
	}
}

void AFightEffects::Wings(int32 Fighter)
{
	const FAnimalView& A = Director->View.Animals[Fighter];
	if (A.Beats == BeatsHeard[Fighter])
	{
		return;
	}
	BeatsHeard[Fighter] = A.Beats;
	if (A.Beats > 0 && A.bAloft)
	{
		Play(TEXT("whoosh"), 0.55f, Between(0.42f, 0.50f), &A.Center);
		if (A.Center.Z < 210.0) { Dust(FVector(A.Center.X, A.Center.Y, 4), 5); }
	}
}

void AFightEffects::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Director || Director->View.NumAnimals == 0)
	{
		return;
	}
	const float Real = bCinematic ? FMath::Min(float(FApp::GetDeltaTime()), 0.05f) : DeltaSeconds;
	StepXray(Real);
	float Pace = Slow;
	if (Xray != EXrayKind::None)
	{
		const bool bFull = Xray == EXrayKind::Full;
		const float Out = Smooth(Length() - (bFull ? 0.24f : 0.16f), Length(), Age);
		Pace = FMath::Min(Pace, FMath::Lerp(Age < (bFull ? FullBreak : GlanceBreak) ? 0.035f : 0.075f, 1.f, Out * Out));
	}
	if (FApp::GetCurrentTime() < FrozenUntil)
	{
		Pace = 0.02f;
	}
	if (bCinematic)
	{
		UGameplayStatics::SetGlobalTimeDilation(this, Pace);
	}
	Dim(Level * (Xray == EXrayKind::Full ? 1.f : 0.62f));
	Warming = FMath::Max(0, Warming - 1);
	AArenaWeather* const Weather = AArenaWeather::Find(this);
	if (Weather)
	{
		Weather->Warm(Warming > 0);
		// Behind a big blow, and a finish, the world falls away.
		Weather->SetDrama(Camera ? FMath::Max(Smooth(0.35f, 0.95f, Camera->Drama()) * 0.4f, Camera->Finale * 0.75f) : 0.f);
	}
	Fly(DeltaSeconds);
	for (int32 i = 0; i < Director->View.NumAnimals; ++i)
	{
		Drip(i, DeltaSeconds);
		Track(i);
		Wings(i);
		if (UAnimalLook* L = LookOf(i))
		{
			L->Warm(Warming > 0);
			if (Camera)
			{
				const float Far = FVector::Dist(Camera->GetActorLocation(), Director->View.Animals[i].Center);
				L->SetSharpness(Camera->PixelsPerCm(Far - 60.f));
			}
			L->Refresh(DeltaSeconds, Director->View.Animals[i]);
		}
	}
	DrawAll();
	// A rattled brain rings, and only the player's own.
	const float Daze = bCinematic ? Director->View.Animals[0].Reeling : 0.f;
	if (Daze > 0.45f && !(RingVoice && RingVoice->IsPlaying()))
	{
		if (const TObjectPtr<USoundBase>* Ring = Director->Sounds.Find(TEXT("ring")))
		{
			RingVoice = UGameplayStatics::SpawnSound2D(this, *Ring, 0.18f * Daze);
		}
	}
	if (AmbienceVoice)
	{
		AmbienceVoice->SetVolumeMultiplier(0.67f * AmbienceLevel * (1.f - 0.8f * FMath::Max(Level, Daze * 0.7f)));
	}
}
