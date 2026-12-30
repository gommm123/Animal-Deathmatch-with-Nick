#include "Game/PortraitStudio.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/SceneCaptureComponent2D.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/SpotLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Data/AnimalSpecies.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/TextureRenderTarget2D.h"
#include "Game/FightSession.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/App.h"
#include "UObject/ConstructorHelpers.h"

APortraitStudio::APortraitStudio()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.bTickEvenWhenPaused = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	Kept.Add(ConstructorHelpers::FObjectFinder<UMaterialInterface>(TEXT("/Game/AnimalDeathmatch/Materials/M_Backdrop")).Object);
	Kept.Add(ConstructorHelpers::FObjectFinder<UStaticMesh>(TEXT("/Engine/BasicShapes/Plane")).Object);
}

void APortraitStudio::BeginPlay()
{
	Super::BeginPlay();
	UTexture2D* Spotless = UTexture2D::CreateTransient(4, 4, PF_B8G8R8A8);
	FMemory::Memzero(Spotless->GetPlatformData()->Mips[0].BulkData.Lock(LOCK_READ_WRITE), 64);
	Spotless->GetPlatformData()->Mips[0].BulkData.Unlock();
	Spotless->SRGB = false;
	Spotless->UpdateResource();
	Kept.Add(Spotless);
	// The canvases are cheap, and the cards on the screen want them at once. The sitters come in one by one: see Tick.
	for (int32 i = 0; i < UFightSession::Order().Num(); ++i)
	{
		FSitter& S = Sitters.AddDefaulted_GetRef();
		S.Film = NewObject<UTextureRenderTarget2D>(this);
		S.Film->InitCustomFormat(760, 540, PF_B8G8R8A8, false);
		S.Film->UpdateResourceImmediate(true);
		Kept.Add(S.Film);
	}
}

/** Brings in one animal, its lamps, its backdrop and its lens. */
void APortraitStudio::Seat(int32 i)
{
	UTexture2D* const Spotless = CastChecked<UTexture2D>(Kept[2]);
	const UAnimalSpecies* Species = UFightSession::Get(this)->Species(UFightSession::Order()[i]);
	{
		FSitter& S = Sitters[i];
		S.Species = Species;
		// Hidden from the game's own camera by sheer distance; the lens only shows this actor.
		const FVector Seat(i * 3000.0, 0, 60000);
		USceneComponent* Stand = NewObject<USceneComponent>(this);
		Stand->SetupAttachment(GetRootComponent());
		Stand->SetRelativeLocation(Seat);
		Stand->RegisterComponent();
		S.Body = NewObject<UPoseableMeshComponent>(this);
		S.Body->SetupAttachment(Stand);
		S.Body->SetRelativeRotation(FRotator(0, -Species->MeshYaw, 0)); // Facing +X.
		S.Body->SetSkinnedAssetAndUpdate(Species->Mesh);
		S.Body->RegisterComponent();
		Kept.Add(S.Body);
		S.Rest = Species->Mesh->GetRefSkeleton().GetRefBonePose();
		if (Species->FurMesh)
		{
			USkeletalMeshComponent* Fur = NewObject<USkeletalMeshComponent>(this);
			Fur->SetupAttachment(S.Body);
			Fur->SetSkeletalMeshAsset(Species->FurFarMesh ? Species->FurFarMesh : Species->FurMesh); // On a card this size a hair is thinner than a pixel.
			Fur->SetCastShadow(false);
			Fur->RegisterComponent();
			Fur->SetLeaderPoseComponent(S.Body);
			Kept.Add(Fur);
		}
		const FAnimalPart& Head = Species->Parts[Species->Parts.IndexOfByPredicate([](const FAnimalPart& P) { return P.Group == EAnimalGroup::Head; })];
		const bool bLong = Species->MouthLength > 20.f;
		const bool bHippo = Species->Id == TEXT("hippo");
		S.Face = Head.RestLocation + FVector(bHippo ? 62 : bLong ? 50 : 26, 0, bHippo ? -4 : bLong ? 6 : Species->Id == TEXT("gorilla") ? 12 : 3);
		const bool bTitanis = Species->Id == TEXT("titanis");
		if (bTitanis) { S.Face = Head.RestLocation + FVector(22, 0, -2); }
		S.Distance = bHippo ? 530.f : bTitanis ? 262.f : Species->Id == TEXT("eagle") ? 160.f : Species->Id == TEXT("lion") ? 330.f : bLong && Species->Id == TEXT("crocodile") ? 400.f : Species->Id == TEXT("gorilla") ? 310.f : Species->Id == TEXT("kangaroo") ? 270.f : 290.f;

		UStaticMeshComponent* Cloth = NewObject<UStaticMeshComponent>(this);
		Cloth->SetupAttachment(Stand);
		Cloth->SetStaticMesh(Cast<UStaticMesh>(Kept[1]));
		Cloth->SetWorldScale3D(FVector(16, 16, 1));
		Cloth->SetRelativeLocationAndRotation(S.Face + FVector(-420, bLong ? -150 : -110, 0), FRotationMatrix::MakeFromZX(FVector(1, 0.3, 0), FVector::UpVector).ToQuat());
		Cloth->SetCastShadow(false);
		Cloth->RegisterComponent();
		UMaterialInstanceDynamic* Dye = UMaterialInstanceDynamic::Create(Cast<UMaterialInterface>(Kept[0]), this);
		Dye->SetVectorParameterValue(TEXT("Accent"), Species->Accent);
		Cloth->SetMaterial(0, Dye);
		Kept.Add(Dye);

		// Unhurt, whatever the materials show when nobody tells them; lit only by its own lamps.
		TArray<USceneComponent*> Mine;
		Stand->GetChildrenComponents(true, Mine);
		TArray<USkinnedMeshComponent*> Skins;
		for (USceneComponent* C : Mine) { if (USkinnedMeshComponent* K = Cast<USkinnedMeshComponent>(C)) { Skins.Add(K); } }
		for (USkinnedMeshComponent* C : Skins)
		{
			C->SetLightingChannels(false, false, true);
			TArray<UTexture*> Used;
			for (UMaterialInterface* M : C->GetMaterials())
			{
				TArray<UTexture*> Some;
				if (M) { M->GetUsedTextures(Some); }
				Used.Append(Some);
			}
			for (UTexture* T : Used) // Nobody but a portrait lens ever comes near them.
			{
				UTexture2D* Flat = Cast<UTexture2D>(T);
				if (Flat && !Flat->NeverStream && !Paints.Contains(Flat))
				{
					Flat->SetForceMipLevelsToBeResident(3600.f, 0);
					Paints.Add(Flat);
				}
			}
			for (int32 m = 0; m < C->GetNumMaterials(); ++m)
			{
				if (UMaterialInstanceDynamic* Own = C->CreateDynamicMaterialInstance(m))
				{
					Own->SetTextureParameterValue(TEXT("Soak"), Spotless);
				}
			}
		}

		auto Lamp = [&](const FVector& From, const FColor& Color, float Power)
		{
			USpotLightComponent* L = NewObject<USpotLightComponent>(this);
			L->SetupAttachment(Stand);
			L->SetRelativeLocationAndRotation(S.Face + From, (-From).Rotation());
			L->IntensityUnits = ELightUnits::Unitless;
			L->Intensity = Power;
			L->LightColor = Color;
			L->AttenuationRadius = 1600.f;
			L->OuterConeAngle = 40.f;
			L->bUseInverseSquaredFalloff = false;
			L->LightFalloffExponent = 1.f;
			L->VolumetricScatteringIntensity = 0.f;
			L->LightingChannels.bChannel0 = false;
			L->LightingChannels.bChannel2 = true;
			L->RegisterComponent();
		};
		Lamp(FVector(420, 300, 330), FColor(255, 236, 208), 2.4f);
		Lamp(FVector(-300, -330, 260), FColor(150, 215, 255), 3.2f);

		S.Lens = NewObject<USceneCaptureComponent2D>(this);
		S.Lens->SetupAttachment(Stand);
		S.Lens->TextureTarget = S.Film;
		S.Lens->CaptureSource = SCS_FinalColorLDR;
		S.Lens->PrimitiveRenderMode = ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList;
		S.Lens->ShowOnlyActors.Add(this);
		S.Lens->bCaptureEveryFrame = false;
		S.Lens->bCaptureOnMovement = false;
		S.Lens->bAlwaysPersistRenderingState = true;
		S.Lens->FOVAngle = 36.f;
		S.Lens->ShowFlags.SetFog(false);
		S.Lens->ShowFlags.SetAtmosphere(false);
		S.Lens->ShowFlags.SetVolumetricFog(false);
		S.Lens->ShowFlags.SetMotionBlur(false);
		FPostProcessSettings& P = S.Lens->PostProcessSettings;
		P.bOverride_AutoExposureMethod = P.bOverride_AutoExposureBias = P.bOverride_AutoExposureApplyPhysicalCameraExposure = P.bOverride_VignetteIntensity = true;
		P.AutoExposureMethod = AEM_Manual;
		P.AutoExposureBias = 0.f;
		P.AutoExposureApplyPhysicalCameraExposure = false;
		P.VignetteIntensity = 0.f;
		S.Lens->RegisterComponent();
		Kept.Add(S.Lens);
	}
}

/** Breathing, swaying, jaw working: enough to look alive on a poster. */
void APortraitStudio::Pose(FSitter& S, float Angry) const
{
	const FReferenceSkeleton& Skeleton = S.Species->Mesh->GetRefSkeleton();
	const float T = Age;
	TArray<FTransform>& Bones = S.Body->BoneSpaceTransforms;
	Bones = S.Rest;
	TArray<FTransform> Whole = S.Rest;
	for (int32 i = 1; i < Whole.Num(); ++i)
	{
		Whole[i] = S.Rest[i] * Whole[Skeleton.GetParentIndex(i)];
	}
	int32 Link = 0;
	for (const FAnimalPart& P : S.Species->Parts)
	{
		float Bend = 0.f, Side = 0.f; // Bend is nose up.
		switch (P.Group)
		{
		case EAnimalGroup::Torso: Bend = FMath::Sin(T * 1.6f) * 0.012f; break;
		case EAnimalGroup::Neck: Bend = FMath::Sin(T * 1.6f + 0.6f) * 0.04f - 0.05f * Angry; Side = FMath::Sin(T * 0.7f) * 0.1f; break;
		case EAnimalGroup::Head: Bend = FMath::Sin(T * 1.6f + 1.f) * 0.03f - 0.1f * Angry; Side = FMath::Sin(T * 0.7f + 0.5f) * 0.12f; break;
		// The mesh is sculpted with its mouth wide open.
		case EAnimalGroup::Jaw: Bend = FMath::DegreesToRadians(-P.MeshPitchOffset) - (0.16f + FMath::Sin(T * 1.6f) * 0.05f + 0.5f * Angry); break;
		case EAnimalGroup::Tail: Side = FMath::Sin(T * 1.3f - ++Link * 0.8f) * 0.18f; break;
		case EAnimalGroup::Arm: Bend = FMath::Sin(T * 1.6f + 0.3f) * 0.015f; break;
		default: break;
		}
		const int32 Bone = Skeleton.FindBoneIndex(P.Bone);
		const int32 Parent = Skeleton.GetParentIndex(Bone);
		if (Parent == INDEX_NONE)
		{
			continue;
		}
		// Turn about the mesh's own axes: it faces +Y, so nose up is about +X.
		const FQuat Turned = FQuat(FVector::UpVector, Side) * FQuat(FVector::ForwardVector, Bend) * Whole[Bone].GetRotation();
		Bones[Bone].SetRotation(Whole[Parent].GetRotation().Inverse() * Turned);
	}
	S.Body->MarkRefreshTransformDirty();
	S.Body->RefreshBoneTransforms();
}

void APortraitStudio::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	Age += FMath::Min(float(FApp::GetDeltaTime()), 0.1f);
	++Turn;
	if (Seated < Sitters.Num() && UFightSession::Get(this)->IsLoaded(UFightSession::Order()[Seated]))
	{
		Seat(Seated++);
	}
	const int32 Round = FMath::Max(8, Sitters.Num());
	for (int32 i = 0; i < Seated; ++i)
	{
		// The one being looked at every frame, the others in turn.
		FSitter& S = Sitters[i];
		if (Roar[i] < 0.05f && Turn % Round != i && S.Shots > 2) // Three in a row to begin with: lamps and shadows need a moment.
		{
			continue;
		}
		++S.Shots;
		Pose(S, Roar[i]);
		const float A = FMath::DegreesToRadians(S.Species->MouthLength > 20.f ? 24.f : 16.f) + FMath::Sin(Age * 0.5f + i) * 0.12f;
		const FVector Eye = S.Face + FVector(FMath::Cos(A) * S.Distance, FMath::Sin(A) * S.Distance, 12);
		// The face sits left of the middle: what it is good at is written on the right.
		const FRotator Look = (S.Face - Eye).Rotation();
		S.Lens->SetRelativeLocationAndRotation(Eye + FRotationMatrix(Look).GetUnitAxis(EAxis::Y) * S.Distance * 0.115f, Look);
		S.Lens->CaptureScene();
	}
}

bool APortraitStudio::IsReady() const
{
	return Seated == Sitters.Num() && !Sitters.ContainsByPredicate([](const FSitter& S) { return S.Shots < 3; })
		&& !Paints.ContainsByPredicate([](const TObjectPtr<UTexture2D>& T) { return T && !T->IsFullyStreamedIn(); });
}

void APortraitStudio::EndPlay(const EEndPlayReason::Type Reason)
{
	for (UTexture2D* T : Paints) { if (T) { T->SetForceMipLevelsToBeResident(0.5f, 0); } }
	Super::EndPlay(Reason);
}
