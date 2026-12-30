#include "Game/ArenaWeather.h"
#include "AnimalDeathmatch.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/PostProcessComponent.h"
#include "Components/SkyLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/AnimalFighter.h"
#include "Game/FightDirector.h"
#include "HAL/IConsoleManager.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetMaterialLibrary.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialParameterCollection.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"

namespace
{
	enum { Clear, Mist, Rain, Storm };

	/** Towards the sun: over the camera's left shoulder, so the side we see is lit. */
	const FVector SunWay = FVector(-0.74, 0.30, 0.60).GetSafeNormal();

	constexpr int32 NumDrops = 1500;
	constexpr int32 NumSplashes = 260;
	constexpr int32 NumBeams = 30;
	constexpr int32 NumFireflies = 70;

	/** Seconds a bolt lasts, and its return strokes: at most three pulses a strike. */
	constexpr float BoltLife = 0.42f;
	const FVector2f Pulses[] = { { 0.f, 1.f }, { 0.05f, 0.25f }, { 0.10f, 0.85f }, { 0.16f, 0.18f }, { 0.24f, 0.45f }, { 0.42f, 0.f } };

	/** cm a second; brisk rather than true, so the gap is felt but nobody forgets the flash. */
	constexpr float SpeedOfThunder = 9000.f;

	FLinearColor Hex(uint32 RGB) { return FLinearColor::FromSRGBColor(FColor(RGB >> 16, (RGB >> 8) & 255, RGB & 255)); }

	const FArenaSky& Condition(int32 Kind)
	{
		//    sun   ambient cover disc  haze depth, amount, mist  beam  wet   rain  wind  expo   fill  rim   torch satur.  sun, ambient, zenith, horizon, cloud lit, cloud dark, haze
		static const FArenaSky All[4] = {
			{ 2.15f, 0.62f, 0.36f, 1.0f, 62.f, 0.74f, 0.035f, 0.16f, 0.16f, 0.00f, 0.8f, 0.92f, 0.55f, 1.1f, 1.6f, 1.12f, Hex(0xffe2b4), Hex(0xa9c6cf), Hex(0x1f5f86), Hex(0x9cc4b4), Hex(0xfff3df), Hex(0x7f9ba3), Hex(0x557d6a) },
			{ 1.90f, 0.62f, 0.50f, 0.85f, 46.f, 0.84f, 0.055f, 0.30f, 0.38f, 0.00f, 0.6f, 0.95f, 0.62f, 1.3f, 2.6f, 1.12f, Hex(0xffd79a), Hex(0x8fb8bd), Hex(0x24546a), Hex(0x8fb09a), Hex(0xf3e4c4), Hex(0x6d8a8c), Hex(0x527a66) },
			{ 0.85f, 0.86f, 0.82f, 0.0f, 40.f, 0.86f, 0.050f, 0.02f, 0.92f, 0.75f, 1.5f, 1.12f, 0.85f, 1.5f, 3.4f, 1.10f, Hex(0xc4d6dc), Hex(0x8ea9b8), Hex(0x35505e), Hex(0x7f9697), Hex(0xa3b3b8), Hex(0x44565f), Hex(0x4b686a) },
			{ 0.45f, 0.72f, 0.95f, 0.0f, 38.f, 0.88f, 0.050f, 0.00f, 1.00f, 1.00f, 2.6f, 1.30f, 1.05f, 1.9f, 3.6f, 1.10f, Hex(0x93a9c4), Hex(0x6f86a6), Hex(0x172638), Hex(0x46586a), Hex(0x66788a), Hex(0x222f3e), Hex(0x33485c) },
		};
		return All[FMath::Clamp(Kind, 0, 3)];
	}

	float BoltGlow(float T)
	{
		for (int32 i = 1; i < UE_ARRAY_COUNT(Pulses); ++i)
		{
			if (T <= Pulses[i].X)
			{
				return FMath::Lerp(Pulses[i - 1].Y, Pulses[i].Y, (T - Pulses[i - 1].X) / (Pulses[i].X - Pulses[i - 1].X));
			}
		}
		return 0.f;
	}

	/** A setting of the renderer, as the quality level wants it. */
	void Set(const TCHAR* Name, float Value)
	{
		if (IConsoleVariable* V = IConsoleManager::Get().FindConsoleVariable(Name))
		{
			V->SetWithCurrentPriority(Value);
		}
		else
		{
			UE_LOG(LogAnimal, Warning, TEXT("Weather: this engine has no setting %s"), Name);
		}
	}
}

FArenaSky FArenaSky::Blend(const FArenaSky& A, const FArenaSky& B, float K)
{
	// Nothing but floats in here, colours included.
	static_assert(sizeof(FArenaSky) % sizeof(float) == 0);
	FArenaSky Out;
	const float* PA = reinterpret_cast<const float*>(&A);
	const float* PB = reinterpret_cast<const float*>(&B);
	float* P = reinterpret_cast<float*>(&Out);
	for (int32 i = 0; i < int32(sizeof(FArenaSky) / sizeof(float)); ++i)
	{
		P[i] = FMath::Lerp(PA[i], PB[i], K);
	}
	return Out;
}

AArenaWeather::AArenaWeather()
{
	PrimaryActorTick.bCanEverTick = true;
	// After the camera and the effects: what is written here is what is drawn.
	PrimaryActorTick.TickGroup = TG_PostUpdateWork;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	auto Light = [this](const TCHAR* Name, int32 Priority)
	{
		UDirectionalLightComponent* L = CreateDefaultSubobject<UDirectionalLightComponent>(Name);
		L->SetupAttachment(GetRootComponent());
		L->SetMobility(EComponentMobility::Movable);
		L->bAtmosphereSunLight = false;
		L->ForwardShadingPriority = Priority;
		return L;
	};
	Sun = Light(TEXT("Sun"), 2);
	Sun->LightSourceAngle = 1.3f; // Crisp where a foot touches the ground, soft further off.
	Sun->VolumetricScatteringIntensity = 1.5f;
	for (TObjectPtr<UDirectionalLightComponent>* Help : { &Rim, &Fill })
	{
		*Help = Light(Help == &Rim ? TEXT("Rim") : TEXT("Fill"), 0);
		(*Help)->CastShadows = false;
		(*Help)->VolumetricScatteringIntensity = 0.f;
		(*Help)->LightingChannels.bChannel0 = false; // Only for the fighters, which are put in channel 1.
		(*Help)->LightingChannels.bChannel1 = true;
	}
	Fill->LightColor = FColor(255, 233, 208);
	Fill->SpecularScale = 0.4f;
	Flare = Light(TEXT("Flare"), 1);
	Flare->LightColor = FColor(185, 204, 255);
	Flare->SpecularScale = 0.3f;
	Flare->VolumetricScatteringIntensity = 0.5f;
	Flare->SetVisibility(false);

	Sky = CreateDefaultSubobject<USkyLightComponent>(TEXT("Sky"));
	Sky->SetupAttachment(GetRootComponent());
	Sky->SetMobility(EComponentMobility::Movable);
	Sky->bRealTimeCapture = true;
	Sky->bLowerHemisphereIsBlack = true;
	Sky->VolumetricScatteringIntensity = 0.6f;

	Air = CreateDefaultSubobject<UExponentialHeightFogComponent>(TEXT("Air"));
	Air->SetupAttachment(GetRootComponent());
	Air->FogHeightFalloff = 0.05f;
	Air->FogCutoffDistance = 12000.f; // The dome paints its own horizon.
	Air->bEnableVolumetricFog = true;
	Air->VolumetricFogScatteringDistribution = 0.3f;
	Air->VolumetricFogDistance = 4400.f;

	Lens = CreateDefaultSubobject<UPostProcessComponent>(TEXT("Lens"));
	Lens->SetupAttachment(GetRootComponent());
	Lens->bUnbound = true;
	FPostProcessSettings& P = Lens->Settings;
	P.bOverride_AutoExposureMethod = P.bOverride_AutoExposureBias = P.bOverride_AutoExposureApplyPhysicalCameraExposure = true;
	P.AutoExposureMethod = AEM_Manual;
	P.AutoExposureApplyPhysicalCameraExposure = false;
	P.bOverride_BloomIntensity = P.bOverride_BloomThreshold = true;
	P.BloomIntensity = 0.6f;
	P.BloomThreshold = 1.2f;
	P.bOverride_VignetteIntensity = true;
	P.VignetteIntensity = 0.35f;
	P.bOverride_MotionBlurAmount = true;
	P.MotionBlurAmount = 0.f;
	P.bOverride_ColorSaturation = true;

	Dome = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Dome"));
	Dome->SetupAttachment(GetRootComponent());
	Dome->SetMobility(EComponentMobility::Movable);
	Dome->SetCollisionProfileName(TEXT("NoCollision"));
	Dome->SetCastShadow(false);
	Dome->bAffectDistanceFieldLighting = false;
	Dome->bAffectDynamicIndirectLighting = false;
	Dome->SetRelativeScale3D(FVector(4000));

	auto Many = [this](const TCHAR* Name, int32 Data)
	{
		UInstancedStaticMeshComponent* C = CreateDefaultSubobject<UInstancedStaticMeshComponent>(Name);
		C->SetupAttachment(GetRootComponent());
		C->SetMobility(EComponentMobility::Movable);
		C->SetCollisionProfileName(TEXT("NoCollision"));
		C->SetCastShadow(false);
		C->bAffectDistanceFieldLighting = false;
		C->bAffectDynamicIndirectLighting = false;
		C->bVisibleInRayTracing = false;
		C->NumCustomDataFloats = Data;
		return C;
	};
	Drops = Many(TEXT("Drops"), 4);
	Splashes = Many(TEXT("Splashes"), 4);
	Beams = Many(TEXT("Beams"), 4);
	Fireflies = Many(TEXT("Fireflies"), 4);
	Bolt = Many(TEXT("Bolt"), 1);
	Now = From = To = Condition(Mist);
}

AArenaWeather* AArenaWeather::Find(const UObject* World)
{
	UWorld* W = World ? World->GetWorld() : nullptr;
	if (W)
	{
		for (TActorIterator<AArenaWeather> It(W); It; ++It)
		{
			return *It;
		}
	}
	return nullptr;
}

void AArenaWeather::OnConstruction(const FTransform& Transform)
{
	Super::OnConstruction(Transform);
	Dome->SetMaterial(0, SkyMaterial);
	Now = From = To = Condition(StartKind > 0 ? StartKind - 1 : Mist);
	Write(); // So that the editor shows the right light too.
}

void AArenaWeather::BeginPlay()
{
	Super::BeginPlay();
	int32 Seed = FMath::Rand();
	FParse::Value(FCommandLine::Get(), TEXT("Seed="), Seed);
	Dice.Initialize(Seed);
	for (TActorIterator<AActor> It(GetWorld()); It; ++It)
	{
		if (It->ActorHasTag(TEXT("Torch")))
		{
			TArray<UPointLightComponent*> Found;
			It->GetComponents(Found);
			Torches.Append(Found);
		}
	}
	DomeSkin = Dome->CreateDynamicMaterialInstance(0, SkyMaterial);
	if (HazeMaterial)
	{
		HazeSkin = UMaterialInstanceDynamic::Create(HazeMaterial, this);
		Lens->Settings.AddBlendable(HazeSkin, 1.f);
	}
	Scatter();
	int32 Kind = StartKind;
	FParse::Value(FCommandLine::Get(), TEXT("Weather="), Kind); // For tests and pictures.
	int32 Level = StartQuality;
	FParse::Value(FCommandLine::Get(), TEXT("ArenaQuality="), Level);
	FParse::Value(FCommandLine::Get(), TEXT("ArenaDark="), Dark);
	FParse::Value(FCommandLine::Get(), TEXT("ArenaDrama="), Drama);
	SetQuality(Level);
	bChanging = Kind <= 0;
	static const int32 Openings[4] = { Clear, Mist, Mist, Rain };
	Toward = bChanging ? Openings[Dice.RandHelper(4)] : FMath::Clamp(Kind, 1, 4) - 1;
	Now = From = To = Condition(Toward);
	Blend = 1.f;
	Hold = Dice.FRandRange(22.f, 34.f);
	NextStrike = Dice.FRandRange(3.5f, 7.f);
	FParse::Value(FCommandLine::Get(), TEXT("ArenaStrike="), NextStrike); // Seconds to the first bolt.
	Look();
	Write();
}

/** Lays out everything that moves by itself in its material: rain, splashes, beams, fireflies. */
void AArenaWeather::Scatter()
{
	auto Strew = [this](UInstancedStaticMeshComponent* C, UMaterialInterface* Skin, int32 N, TFunctionRef<FVector4f(int32)> Data)
	{
		C->SetStaticMesh(CardMesh);
		C->SetMaterial(0, Skin);
		if (!CardMesh || !Skin)
		{
			return;
		}
		// The copies sit round the arena only so that nothing thinks they are out of view:
		// the materials put each card where it belongs.
		TArray<FTransform> Places;
		for (int32 i = 0; i < N; ++i)
		{
			const float A = UE_TWO_PI * i / N;
			Places.Add(FTransform(FQuat::Identity, FVector(FMath::Cos(A) * 300.f, FMath::Sin(A) * 300.f, i % 2 ? 0.f : 300.f), FVector(12.f)));
		}
		C->AddInstances(Places, false);
		for (int32 i = 0; i < N; ++i)
		{
			const FVector4f D = Data(i);
			C->SetCustomData(i, MakeArrayView(&D.X, 4));
		}
		C->MarkRenderStateDirty();
	};
	auto Any = [this](int32) { return FVector4f(Dice.FRand(), Dice.FRand(), Dice.FRand(), Dice.FRand()); };
	Strew(Drops, RainMaterial, NumDrops, Any);
	Strew(Splashes, SplashMaterial, NumSplashes, Any);
	Strew(Fireflies, FireflyMaterial, NumFireflies, Any);
	BeamSkin = BeamMaterial ? UMaterialInstanceDynamic::Create(BeamMaterial, this) : nullptr;
	if (BeamSkin)
	{
		BeamSkin->SetVectorParameterValue(TEXT("SunWay"), FLinearColor(SunWay));
	}
	// A wide ring of beams, so some always stand behind the fight, whichever way we look.
	Strew(Beams, BeamSkin, NumBeams, [this](int32 i)
	{
		const float A = UE_TWO_PI * i / NumBeams + Dice.FRandRange(-0.1f, 0.1f);
		const float R = Dice.FRandRange(600.f, 1700.f);
		return FVector4f(FMath::Cos(A) * R, FMath::Sin(A) * R, Dice.FRandRange(1500.f, 2000.f), Dice.FRandRange(100.f, 320.f));
	});
	BoltSkin = BoltMaterial ? UMaterialInstanceDynamic::Create(BoltMaterial, this) : nullptr;
	Bolt->SetStaticMesh(CardMesh);
	Bolt->SetMaterial(0, BoltSkin);
}

// ---------------------------------------------------------------- asked for from outside

void AArenaWeather::SetWeather(int32 Kind)
{
	bChanging = Kind <= 0;
	if (Kind > 0 && FMath::Min(Kind, 4) - 1 != Toward)
	{
		GoTo(FMath::Min(Kind, 4) - 1, 3.f); // Drifts there rather than snapping.
	}
}

void AArenaWeather::SetFlashes(bool bOn)
{
	bFlashes = bOn;
	if (!bOn)
	{
		FlashAge = BoltLife;
	}
}

void AArenaWeather::SetDark(float Amount)
{
	Dark = FMath::Clamp(Amount, 0.f, 1.f);
}

void AArenaWeather::SetDrama(float Amount)
{
	Drama = FMath::Clamp(Amount, 0.f, 1.f);
}

void AArenaWeather::SetQuality(int32 Level)
{
	Quality = FMath::Clamp(Level, 0, 3);
	const int32 Q = Quality;
	auto Pick = [Q](const TCHAR* Name, float Low, float Medium, float High, float Ultra)
	{
		const float Values[4] = { Low, Medium, High, Ultra };
		Set(Name, Values[Q]);
	};
	// Bounced light. Without it the sky light alone fills the shadows, flatter but free.
	Pick(TEXT("r.Lumen.DiffuseIndirect.Allow"), 0, 1, 1, 1);
	// Pixels sharing one light probe: larger is cheaper and softer.
	Pick(TEXT("r.Lumen.ScreenProbeGather.DownsampleFactor"), 32, 32, 32, 16);
	// Puddles and wet stone: off, then up to this roughness. Dry ground is rougher than all of them.
	Pick(TEXT("r.Lumen.Reflections.Allow"), 0, 1, 1, 1);
	Pick(TEXT("r.Lumen.Reflections.MaxRoughnessToTrace"), 0.2f, 0.2f, 0.35f, 0.45f);
	Pick(TEXT("r.Lumen.Reflections.DownsampleFactor"), 2, 2, 1, 1);
	// What the low setting has instead of Lumen's reflections.
	Pick(TEXT("r.SSR.Quality"), 1, 2, 3, 3);
	// Air that light can be seen in: torch halos, shadows of trunks. Off, fewer cells, more cells.
	Pick(TEXT("r.VolumetricFog"), 0, 1, 1, 1);
	Pick(TEXT("r.VolumetricFog.GridPixelSize"), 16, 16, 12, 8);
	Pick(TEXT("r.VolumetricFog.GridSizeZ"), 48, 64, 80, 128);
	// Shadow sharpness: each step up of the bias halves the resolution.
	Pick(TEXT("r.Shadow.Virtual.ResolutionLodBiasDirectional"), 1.f, 0.f, -0.5f, -1.f);
	// Rays per pixel for the soft edge of the sun's shadow.
	Pick(TEXT("r.Shadow.Virtual.SMRT.RayCountDirectional"), 0, 4, 7, 8);
	// How far out anything casts a shadow. The clearing is 21 m across.
	static const float ShadowReach[4] = { 2200.f, 3000.f, 4500.f, 9000.f };
	Sun->SetDynamicShadowDistanceMovableLight(ShadowReach[Q]);
	Flare->SetCastShadows(Q >= 2);
	// Glow round flames and lightning.
	Pick(TEXT("r.BloomQuality"), 3, 4, 5, 5);
	// How many of the rain drops and beams there are.
	static const float Share[4] = { 0.35f, 0.6f, 1.f, 1.f };
	if (Arena)
	{
		UKismetMaterialLibrary::SetScalarParameterValue(this, Arena, TEXT("RainShare"), Share[Q]);
	}
	Beams->SetVisibility(Q >= 1);
	// Small plants come in four lots, tagged Detail0 (always there) to Detail3 (ultra only).
	for (TActorIterator<AActor> It(GetWorld()); It; ++It)
	{
		for (int32 i = 1; i <= 3; ++i)
		{
			if (It->ActorHasTag(*FString::Printf(TEXT("Detail%d"), i)))
			{
				It->SetActorHiddenInGame(i > Q);
			}
		}
	}
}

// ---------------------------------------------------------------- the weather itself

void AArenaWeather::GoTo(int32 Next, float Seconds)
{
	Toward = Next;
	From = Now;
	To = Condition(Next);
	Blend = 0.f;
	BlendTime = FMath::Max(Seconds, 0.01f);
}

void AArenaWeather::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	Clock += DeltaSeconds;
	Turn(DeltaSeconds);
	Look();
	Write();
}

void AArenaWeather::Turn(float Dt)
{
	if (bChanging && (Hold -= Dt) <= 0.f)
	{
		// One notch at a time, never from sunshine straight to a storm.
		const int32 Next = Toward == Clear ? Mist : Toward == Storm ? Rain : Toward + (Dice.FRand() < 0.5f ? -1 : 1);
		GoTo(Next, 9.f);
		Hold = Dice.FRandRange(26.f, 40.f);
	}
	if (Blend < 1.f)
	{
		Blend = FMath::Min(1.f, Blend + Dt / BlendTime);
		Now = FArenaSky::Blend(From, To, FMath::SmoothStep(0.f, 1.f, Blend));
	}
	Drift += FVector2D(110.0, 45.0) * Now.Wind * Dt;
	if (Toward == Storm && Blend > 0.6f && (NextStrike -= Dt) <= 0.f)
	{
		NextStrike = Dice.FRandRange(9.f, 19.f);
		if (bFlashes)
		{
			Strike();
		}
		else
		{
			Rumbles.Add({ 0.f, 6200.f });
		}
	}
	FlashAge += Dt;
	Flash = FlashAge < BoltLife ? BoltGlow(FlashAge) * FlashPower : 0.f;
	if (Flash <= 0.f && Bolt->GetInstanceCount() > 0)
	{
		Bolt->ClearInstances();
	}
	for (int32 i = Rumbles.Num() - 1; i >= 0; --i)
	{
		if ((Rumbles[i].Wait -= Dt) <= 0.f)
		{
			const float Distance = Rumbles[i].Distance;
			Rumbles.RemoveAt(i);
			OnThunder.Broadcast(Distance);
		}
	}
}

/** Where we are looking from and at. */
void AArenaWeather::Look()
{
	if (const APlayerCameraManager* Manager = UGameplayStatics::GetPlayerCameraManager(this, 0))
	{
		Eye = Manager->GetCameraLocation();
	}
	if (!Director.IsValid())
	{
		for (TActorIterator<AFightDirector> It(GetWorld()); It; ++It)
		{
			if (!It->Fighters[0])
			{
				continue;
			}
			Director = *It;
			for (AAnimalFighter* F : It->Fighters)
			{
				if (F)
				{
					F->ForEachComponent<UPrimitiveComponent>(false, [](UPrimitiveComponent* C) { C->SetLightingChannels(true, true, false); });
				}
			}
			break;
		}
	}
	if (Director.IsValid() && Director->View.NumAnimals > 0)
	{
		const FFightView& V = Director->View;
		Fight = V.NumAnimals > 1 ? (V.Animals[0].Center + V.Animals[1].Center) * 0.5 : V.Animals[0].Center;
	}
}

void AArenaWeather::Strike()
{
	FVector Ahead = Fight - Eye;
	Ahead.Z = 0.0;
	if (!Ahead.Normalize())
	{
		Ahead = FVector(0, -1, 0);
	}
	Ahead = Ahead.RotateAngleAxisRad(Dice.FRandRange(-0.5f, 0.5f), FVector::UpVector);
	const float Distance = Dice.FRandRange(4200.f, 6200.f);
	const FVector Foot = FVector(Fight.X, Fight.Y, 0) + Ahead * Distance;
	const FVector Top = Foot + FVector(Dice.FRandRange(-1200.f, 1200.f), Dice.FRandRange(-1200.f, 1200.f), Dice.FRandRange(4400.f, 5600.f));
	TArray<TPair<TArray<FVector>, float>> Paths;
	Grow(Top, Foot, (Top - Foot).Size() * 0.17f, 1.f, 0, Paths);

	// Cards along the path, turned to the lens: a wide faint sheath, then a hot thread.
	TArray<FTransform> Cards;
	int32 NumSheath = 0;
	for (const float Half : { 62.f, 13.f })
	{
		for (const TPair<TArray<FVector>, float>& Path : Paths)
		{
			for (int32 i = 0; i + 1 < Path.Key.Num(); ++i)
			{
				const FVector A = Path.Key[i];
				const FVector B = Path.Key[i + 1];
				const float Taper = FMath::Lerp(1.f, 0.35f, (i + 0.5f) / (Path.Key.Num() - 1));
				const FMatrix Turned = FRotationMatrix::MakeFromYZ(B - A, Eye - A);
				Cards.Add(FTransform(Turned.ToQuat(), (A + B) * 0.5, FVector(Half * Path.Value * Taper * 0.02, ((B - A).Size() + Half * 0.3) * 0.01, 1.0)));
			}
		}
		NumSheath = NumSheath ? NumSheath : Cards.Num();
	}
	Bolt->ClearInstances();
	Bolt->AddInstances(Cards, false, true);
	for (int32 i = 0; i < Cards.Num(); ++i)
	{
		Bolt->SetCustomDataValue(i, 0, i < NumSheath ? 0.f : 1.f);
	}
	Bolt->MarkRenderStateDirty();

	FlashAge = 0.f;
	FlashPower = FMath::GetMappedRangeValueClamped(FVector2f(4200.f, 6200.f), FVector2f(1.f, 0.7f), Distance);
	FlashFrom = Ahead;
	Flare->SetWorldRotation((-(Ahead * 0.72 + FVector::UpVector * 0.7)).Rotation());
	Rumbles.Add({ Distance / SpeedOfThunder, Distance });
}

/** Grown by midpoint displacement: every segment is split and its middle knocked sideways,
    less each time, and now and then a split throws off a thinner branch grown the same way. */
void AArenaWeather::Grow(const FVector& A, const FVector& B, float Spread, float Width, int32 Depth, TArray<TPair<TArray<FVector>, float>>& Out)
{
	TArray<FVector> Points = { A, B };
	float Kick = Spread;
	const int32 Levels = Depth == 0 ? 6 : 5 - Depth;
	for (int32 Level = 0; Level < Levels; ++Level)
	{
		TArray<FVector> Next;
		for (int32 i = 0; i + 1 < Points.Num(); ++i)
		{
			const FVector P = Points[i];
			const FVector Along = (Points[i + 1] - P).GetSafeNormal();
			const FVector Side = (Along ^ Dice.VRand()).GetSafeNormal();
			const FVector Middle = FMath::Lerp(P, Points[i + 1], Dice.FRandRange(0.4f, 0.6f)) + Side * Kick * Dice.FRandRange(0.25f, 1.f);
			Next.Add(P);
			Next.Add(Middle);
			// Branches leave early, lean outward and die before the ground.
			if (Depth < 3 && Level >= 1 && Level <= 3 && Dice.FRand() < (Depth == 0 ? 0.5f : 0.26f))
			{
				const float Reach = (B - Middle).Size() * Dice.FRandRange(0.25f, 0.6f);
				const FVector Way = (Along + Side * Dice.FRandRange(0.5f, 1.1f)).GetSafeNormal();
				Grow(Middle, Middle + Way * Reach, Reach * 0.18f, Width * Dice.FRandRange(0.3f, 0.5f), Depth + 1, Out);
			}
		}
		Next.Add(Points.Last());
		Points = MoveTemp(Next);
		Kick *= 0.52f;
	}
	Out.Emplace(MoveTemp(Points), Width);
}

/** Puts the present state of the sky into the lights, the air, the lens and the materials. */
void AArenaWeather::Write()
{
	const FArenaSky& N = Now;
	const float Lit = FMath::Lerp(1.f, 0.25f, Dark);
	Sun->SetWorldRotation((-SunWay).Rotation());
	Sun->SetIntensity(N.Sun * SunScale * Lit);
	Sun->SetLightColor(N.SunColor);
	FVector Ahead = Fight - Eye;
	Rim->SetWorldRotation(FRotator(-28.0, Ahead.Rotation().Yaw - 152.0, 0.0));
	Rim->SetIntensity(N.Rim * RimScale * FMath::Lerp(1.f, 0.65f, Dark));
	Rim->SetLightColor(FMath::Lerp(Hex(0x9fdcff), N.AmbientColor, 0.3f));
	Fill->SetWorldRotation(FRotator(-12.0, Ahead.Rotation().Yaw + 24.0, 0.0));
	Fill->SetIntensity(N.Fill * FillScale * FMath::Lerp(1.f, 0.6f, Dark));
	Flare->SetVisibility(Flash > 0.01f || bWarming);
	Flare->SetIntensity(FMath::Max(Flash * 3.4f * SunScale * Lit, bWarming ? 0.002f : 0.f));
	Sky->SetIntensity((N.Ambient * SkyScale * FMath::Lerp(1.f, 0.72f, Drama) + Flash * 0.5f) * Lit);
	Sky->SetLowerHemisphereColor(N.Haze * 0.18f);
	for (int32 i = 0; i < Torches.Num(); ++i)
	{
		const float Gust = FMath::Sin(Clock * 11.f + i * 2.1f) * 0.12f + FMath::Sin(Clock * 23.f + i) * 0.09f * N.Wind;
		Torches[i]->SetIntensity(N.Torch * TorchScale * (1.f + Gust) * Lit);
	}
	Air->SetFogDensity(N.Mist * Lit);
	Air->SetFogInscatteringColor(N.Haze * 0.25f * Lit);
	Air->SetVolumetricFogAlbedo(FMath::Lerp(N.Haze, FLinearColor::White, 0.55f).ToFColorSRGB());

	FPostProcessSettings& P = Lens->Settings;
	P.AutoExposureBias = FMath::Log2(FMath::Max(N.Exposure * ExposureScale, 0.01f));
	P.ColorSaturation = FVector4(1, 1, 1, N.Saturation);

	const float Reach = Ahead.Size();
	if (HazeSkin)
	{
		// Starts behind the fight, however far back the camera has gone.
		const float Begin = FMath::Max(FMath::Lerp(1100.f, 650.f, Drama), Reach + FMath::Lerp(400.f, 220.f, FMath::Max(Drama, Dark)));
		const float End = FMath::Max(FMath::Lerp(FMath::Lerp(N.HazeDepth * 100.f, 1500.f, Drama), 900.f, Dark), Begin + 700.f);
		HazeSkin->SetScalarParameterValue(TEXT("Begin"), Begin);
		HazeSkin->SetScalarParameterValue(TEXT("End"), End);
		HazeSkin->SetScalarParameterValue(TEXT("Amount"), FMath::Lerp(FMath::Lerp(N.HazeAmount, 0.97f, Drama), 1.f, Dark));
		HazeSkin->SetScalarParameterValue(TEXT("OnSky"), FMath::Lerp(FMath::Lerp(0.06f, 0.9f, Drama), 1.f, Dark));
		HazeSkin->SetVectorParameterValue(TEXT("Color"), FMath::Lerp(FMath::Lerp(N.Haze * (1.f + Flash * 0.6f), Hex(0x111930), Drama), Hex(0x03060a), Dark));
	}
	if (DomeSkin)
	{
		DomeSkin->SetVectorParameterValue(TEXT("SunWay"), FLinearColor(SunWay));
		DomeSkin->SetVectorParameterValue(TEXT("Zenith"), N.Zenith);
		DomeSkin->SetVectorParameterValue(TEXT("Horizon"), N.Horizon);
		DomeSkin->SetVectorParameterValue(TEXT("CloudLit"), N.CloudLit);
		DomeSkin->SetVectorParameterValue(TEXT("CloudDark"), N.CloudDark);
		DomeSkin->SetVectorParameterValue(TEXT("SunTint"), N.SunColor);
		DomeSkin->SetVectorParameterValue(TEXT("Haze"), N.Haze);
		DomeSkin->SetScalarParameterValue(TEXT("Cover"), N.Cover);
		DomeSkin->SetScalarParameterValue(TEXT("Disc"), N.Disc);
	}
	if (BeamSkin)
	{
		BeamSkin->SetVectorParameterValue(TEXT("Tint"), N.SunColor);
		BeamSkin->SetScalarParameterValue(TEXT("Strength"), N.Beam * Lit * Lit * (1.f - 0.6f * Drama));
	}
	if (BoltSkin)
	{
		BoltSkin->SetScalarParameterValue(TEXT("Glow"), FlashAge < BoltLife ? BoltGlow(FlashAge) * Lit : 0.f);
	}
	const bool bRaining = N.Rain > 0.04f || bWarming; // The material hides them until it rains.
	Drops->SetVisibility(bRaining);
	Splashes->SetVisibility(bRaining);
	if (GetWorld() && GetWorld()->IsGameWorld())
	{
		auto Num = [this](UMaterialParameterCollection* To, const TCHAR* Name, float V) { if (To) { UKismetMaterialLibrary::SetScalarParameterValue(this, To, Name, V); } };
		auto Vec = [this](UMaterialParameterCollection* To, const TCHAR* Name, const FLinearColor& V) { if (To) { UKismetMaterialLibrary::SetVectorParameterValue(this, To, Name, V); } };
		Num(Shared, TEXT("Wetness"), N.Wet);
		Num(Shared, TEXT("Wind"), N.Wind);
		Num(Shared, TEXT("Dark"), Dark);
		Num(Arena, TEXT("Rain"), N.Rain);
		Num(Arena, TEXT("Flash"), Flash);
		Vec(Arena, TEXT("FlashFrom"), FLinearColor(FlashFrom));
		Vec(Arena, TEXT("Fight"), FLinearColor(Fight.X, Fight.Y, Fight.Z, Ahead.Size2D()));
		Vec(Arena, TEXT("Lens"), FLinearColor(Eye.X, Eye.Y, Eye.Z, 1));
		Vec(Arena, TEXT("Drift"), FLinearColor(FMath::Fmod(Drift.X, 2200.0), FMath::Fmod(Drift.Y, 2200.0), 110.f * N.Wind, 45.f * N.Wind));
	}
}
