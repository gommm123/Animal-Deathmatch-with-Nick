#include "Game/AnimalLook.h"
#include "HAL/IConsoleManager.h"
#include "Components/SkeletalMeshComponent.h"
#include "Data/AnimalSpecies.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/Texture2D.h"
#include "Game/AnimalFighter.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Sim/FightTypes.h"

namespace
{
	TAutoConsoleVariable<int32> WhichFur(TEXT("fight.Fur"), 0, TEXT("0 whichever the distance calls for, 1 every hair, 2 the light one."));

	FLinearColor Pack(const FVector& V, float W) { return FLinearColor(V.X, V.Y, V.Z, W); }

	FName Slot(const TCHAR* Name, int32 i)
	{
		return FName(*FString::Printf(TEXT("%s%d"), Name, i));
	}
}

UAnimalLook::UAnimalLook()
{
	PrimaryComponentTick.bCanEverTick = false; // The effects actor decides when.
}

USkeletalMeshComponent* UAnimalLook::Follow(USkeletalMesh* Mesh, const TCHAR* Name)
{
	USkeletalMeshComponent* C = NewObject<USkeletalMeshComponent>(GetOwner(), Name);
	C->SetupAttachment(Body);
	C->SetSkeletalMeshAsset(Mesh);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetGenerateOverlapEvents(false);
	C->bUseAttachParentBound = true;
	C->RegisterComponent();
	C->SetLeaderPoseComponent(Body);
	return C;
}

void UAnimalLook::Setup(AAnimalFighter& Fighter)
{
	const UAnimalSpecies& S = *Fighter.Species;
	Body = Fighter.Mesh;
	Paint.Setup(S);
	auto Own = [this](USkeletalMeshComponent* C, TArray<TObjectPtr<UMaterialInstanceDynamic>>& List)
	{
		for (int32 i = 0; i < C->GetNumMaterials(); ++i)
		{
			if (UMaterialInstanceDynamic* M = C->CreateDynamicMaterialInstance(i))
			{
				List.Add(M);
			}
		}
	};
	Own(Body, Soft);
	if (S.FurMesh)
	{
		Fur = Follow(S.FurMesh, TEXT("Fur"));
		Fur->SetCastShadow(false);
		Own(Fur, Soft);
	}
	if (S.FurFarMesh)
	{
		FurFar = Follow(S.FurFarMesh, TEXT("FurFar"));
		FurFar->SetCastShadow(false);
		FurFar->SetVisibility(false);
		Own(FurFar, Soft);
	}
	if (S.FeatherMesh)
	{
		Feathers = Follow(S.FeatherMesh, TEXT("Feathers"));
		Feathers->bUseAttachParentBound = false; // Open wings reach far beyond the body.
		Feathers->SetBoundsScale(2.2f);
		Own(Feathers, Soft);
	}
	if (S.BonesMesh)
	{
		Bones = Follow(S.BonesMesh, TEXT("Bones"));
		Bones->SetCastShadow(false);
		Bones->SetVisibility(false);
		Own(Bones, Hard);
	}
	if (S.GhostMaterial)
	{
		Ghost = Follow(S.Mesh, TEXT("Ghost"));
		Ghost->SetCastShadow(false);
		Ghost->SetVisibility(false);
		for (int32 i = 0; i < Ghost->GetNumMaterials(); ++i)
		{
			Ghost->SetMaterial(i, S.GhostMaterial);
		}
		Own(Ghost, Soft);
	}
	for (UMaterialInstanceDynamic* M : Soft)
	{
		M->SetTextureParameterValue(TEXT("Soak"), Paint.Texture());
	}
	for (const UMaterialInstanceDynamic* M : Soft)
	{
		TArray<UTexture*> Used;
		M->GetUsedTextures(Used);
		for (UTexture* T : Used)
		{
			UTexture2D* Flat = Cast<UTexture2D>(T);
			if (Flat && !Flat->NeverStream && !Skins.Contains(Flat))
			{
				Flat->SetForceMipLevelsToBeResident(1.0e6f, 0);
				Skins.Add(Flat);
			}
		}
	}
	SetAll(TEXT("SoakLo"), Paint.Corner());
	SetAll(TEXT("SoakDim"), Paint.Layout());
}

bool UAnimalLook::IsSharp() const
{
	return !Skins.ContainsByPredicate([](const TObjectPtr<UTexture2D>& T) { return T && !T->IsFullyStreamedIn(); });
}

void UAnimalLook::EndPlay(const EEndPlayReason::Type Reason)
{
	for (UTexture2D* T : Skins)
	{
		if (T) { T->SetForceMipLevelsToBeResident(2.f, 0); } // The next pair may well be the same two.
	}
	Super::EndPlay(Reason);
}

void UAnimalLook::SetAll(FName Name, const FLinearColor& Value)
{
	for (UMaterialInstanceDynamic* M : Soft)
	{
		M->SetVectorParameterValue(Name, Value);
	}
	for (UMaterialInstanceDynamic* M : Hard)
	{
		M->SetVectorParameterValue(Name, Value);
	}
}

void UAnimalLook::Refresh(float Dt, const FAnimalView& Animal)
{
	if (!Body)
	{
		return;
	}
	Paint.Step(Dt, Animal);
	if (RecoilTime < 1.5f)
	{
		RecoilTime += Dt;
		SetAll(TEXT("RecoilPush"), Pack(RecoilPush, RecoilTime));
	}
	WriteBreaks(Animal);
	MoveMane(Dt, Animal);
	MoveFeathers(Dt, Animal);
	// Blood loss shows: the bare skin greys, and exhaustion with it.
	const float Pale = FMath::Clamp((0.75f - Animal.BloodRatio) * 1.1f, 0.f, 0.6f);
	for (UMaterialInstanceDynamic* M : Soft)
	{
		M->SetScalarParameterValue(TEXT("Pale"), Pale);
		// The eyes say it before anything else does. Only the eye material knows these names.
		M->SetScalarParameterValue(TEXT("Mood"), !Animal.bConscious || Animal.bDead ? 3.f : Animal.Gape > 0.4f || Animal.bGripping ? 1.f : 0.f);
		M->SetScalarParameterValue(TEXT("Daze"), FMath::SmoothStep(0.22f, 1.f, Animal.Concussion));
		M->SetScalarParameterValue(TEXT("Droop"), 0.8f * FMath::Max(1.f - FMath::SmoothStep(0.10f, 0.65f, Animal.BloodRatio), 1.f - FMath::SmoothStep(0.12f, 0.55f, Animal.Awake)));
	}
}

/** Wings fold and spread as the arms in them do; the quills give under the air they push. */
void UAnimalLook::MoveFeathers(float Dt, const FAnimalView& Animal)
{
	if (!Feathers)
	{
		return;
	}
	for (int32 i = 0; i < 2; ++i)
	{
		// Up at the tips on the beat, a little down while they come up again.
		const float Want = FMath::Clamp(Animal.WingLoad[i] / 980.f * 0.42f, -7.f, 26.f);
		QuillBend[i] = FMath::FInterpTo(float(QuillBend[i]), Want, Dt, 22.f);
		SetAll(i == 0 ? TEXT("WingL") : TEXT("WingR"), FLinearColor(0, 0, 0, FMath::SmoothStep(0.f, 1.f, Animal.Fold[i])));
	}
	SetAll(TEXT("WingBend"), FLinearColor(QuillBend.X, QuillBend.Y, 0, 0));
	for (UMaterialInstanceDynamic* M : Soft) { M->SetScalarParameterValue(TEXT("TailFan"), Animal.TailFan); }
}

/** Claws slide out of their sheaths, and long hair comes after the body that carries it:
    it is thrown back by a lunge, forward by a stop, and shaken by a blow. */
void UAnimalLook::MoveMane(float Dt, const FAnimalView& Animal)
{
	const UAnimalSpecies& S = *CastChecked<AAnimalFighter>(GetOwner())->Species;
	if (S.ClawHook <= 0.f)
	{
		return;
	}
	for (int32 i = 0; i < 2; ++i)
	{
		const int32 Part = S.FindPart(i == 0 ? TEXT("forearm_l") : TEXT("forearm_r"));
		if (Part == INDEX_NONE || S.Parts[Part].Shapes.Num() < 3) { continue; }
		const FAnimalShape& Claw = S.Parts[Part].Shapes[2];
		const FVector In = Animal.Parts[Part].Frame.TransformVectorNoScale((Claw.From - Claw.To).GetSafeNormal());
		SetAll(i == 0 ? TEXT("ClawL") : TEXT("ClawR"), Pack(In * 11.5 * (1.f - Animal.Claws[i]), 0.f));
	}
	const int32 Neck = S.FindPart(TEXT("neck"));
	const FVector V = Animal.Parts[Neck].Velocity;
	if (Dt > 0.f && Dt < 0.2f)
	{
		// A weight on a spring, dragged along by the neck.
		const FVector Pull = bManeReady ? (ManeWas - V).GetClampedToMaxSize(420.0) : FVector::ZeroVector;
		bManeReady = true;
		ManeSpeed += Pull * 0.55;
		const int32 Steps = FMath::CeilToInt(Dt / 0.008f);
		for (int32 k = 0; k < Steps; ++k)
		{
			const float H = Dt / Steps;
			ManeSpeed += (-Mane * 95.0 - ManeSpeed * 7.5) * H;
			Mane += ManeSpeed * H;
		}
		Mane = Mane.GetClampedToMaxSize(15.0);
	}
	ManeWas = V;
	const FVector Drag = (-V * 0.016).GetClampedToMaxSize(8.0);
	SetAll(TEXT("Sway"), Pack(Mane + Drag, 1.f));
}

void UAnimalLook::TakeBlow(const FFightEvent& E, float Power)
{
	SetAll(TEXT("RecoilAt"), Pack(Paint.ToMesh(E.VictimPart, E.Local), Power));
	RecoilPush = E.Direction;
	RecoilTime = 0.f;
}

int32 UAnimalLook::AddBreak(const FFightEvent& E, float How)
{
	const UAnimalSpecies& Species = *CastChecked<AAnimalFighter>(GetOwner())->Species;
	const FAnimalPart& P = Species.Parts[E.VictimPart];
	const FAnimalShape& S = P.Shapes[0];
	const FTransform& Pose = Paint.Pose(E.VictimPart);
	const FVector Core = FMath::ClosestPointOnSegment(E.Local, S.From, S.To);
	const bool bLimb = P.Group == EAnimalGroup::Arm || P.Group == EAnimalGroup::Leg;
	FBreak B;
	B.Part = E.VictimPart;
	B.Axis = FVector::ZeroVector;
	B.Push = Pose.TransformVectorNoScale(E.LocalDirection);
	B.Half = 1.f;
	B.Wide = P.Group == EAnimalGroup::Torso ? 2.2f : 1.f;
	B.Far = 0.f;
	B.How = How;
	FVector Where;
	if (bLimb && E.bJointZone)
	{
		// A joint, a paw, a foot: many small bones, crushed rather than snapped.
		Where = P.Shapes.Num() > 1 ? FMath::Lerp(P.Shapes[1].From, P.Shapes[1].To, 0.45) : FMath::Lerp(S.From, S.To, 0.06);
	}
	else if (bLimb)
	{
		const FVector Along = S.To - S.From;
		const float T = FMath::Clamp(float(((Core - S.From) | Along) / Along.SizeSquared()), 0.22f, 0.78f);
		Where = FMath::Lerp(S.From, S.To, T);
		B.Axis = Pose.TransformVectorNoScale(Along.GetSafeNormal());
		B.Half = Along.Size() * 0.62f;
		B.Far = S.Radius * (How < 1.5f ? 0.32f : 0.55f);
		B.Push = FVector::VectorPlaneProject(B.Push, B.Axis).GetSafeNormal(0.1, FVector::VectorPlaneProject(FVector::ForwardVector, B.Axis).GetSafeNormal());
	}
	else
	{
		const FVector Out = E.Local - Core;
		Where = Core + Out.GetClampedToMaxSize(S.Radius * 0.66);
	}
	B.At = Pose.TransformPositionNoScale(Where);
	// The same bone broken worse is still one break.
	const int32 Same = Breaks.IndexOfByPredicate([&B](const FBreak& O) { return O.Part == B.Part && O.Axis.IsNearlyZero() == B.Axis.IsNearlyZero() && FVector::Dist(O.At, B.At) < 25.0; });
	if (Same != INDEX_NONE)
	{
		B.At = Breaks[Same].At;
		B.Push = Breaks[Same].Push;
		Breaks[Same] = B;
		return Same;
	}
	if (Breaks.Num() == MaxBreaks)
	{
		Breaks.RemoveAt(0);
	}
	return Breaks.Add(B);
}

void UAnimalLook::SetBreak(int32 Which, float How)
{
	if (Breaks.IsValidIndex(Which))
	{
		Breaks[Which].How = How;
	}
}

void UAnimalLook::WriteBreaks(const FAnimalView& Animal)
{
	for (int32 i = 0; i < Breaks.Num(); ++i)
	{
		const FBreak& B = Breaks[i];
		const FQuat ToWorld = Animal.Parts[B.Part].Frame.GetRotation() * Paint.Pose(B.Part).GetRotation().Inverse();
		SetAll(Slot(TEXT("BreakAt"), i), Pack(B.At, B.Half));
		SetAll(Slot(TEXT("BreakAxis"), i), Pack(B.Axis, B.How));
		SetAll(Slot(TEXT("BreakPush"), i), Pack(ToWorld.RotateVector(B.Push), B.Wide));
		SetAll(Slot(TEXT("BreakFar"), i), FLinearColor(B.Far * FMath::Min(B.How, 1.f), 0, 0, 0));
	}
}

void UAnimalLook::SetXray(EXrayRole Role)
{
	if (Role == Now)
	{
		return;
	}
	Now = Role;
	for (UMaterialInstanceDynamic* M : Soft)
	{
		M->SetScalarParameterValue(TEXT("XrayRole"), static_cast<float>(Role));
	}
	if (Bones)
	{
		Bones->SetVisibility(Role == EXrayRole::Struck);
	}
	if (Ghost)
	{
		Ghost->SetVisibility(Role == EXrayRole::Struck);
	}
}

void UAnimalLook::Warm(bool bOn)
{
	if (bWarming == bOn)
	{
		return;
	}
	bWarming = bOn;
	// The opening has no size yet: the bones are cut away to nothing, but everything about drawing them happens.
	for (USkeletalMeshComponent* C : { Bones.Get(), Ghost.Get() })
	{
		if (C) { C->SetVisibility(bOn || Now == EXrayRole::Struck); }
	}
	if (Fur && FurFar)
	{
		Fur->SetVisibility(bOn || !bFar);
		FurFar->SetVisibility(bOn || bFar);
	}
}

void UAnimalLook::SetSharpness(float PixelsPerCm)
{
	// A little apart, or it would flicker between the two on the border.
	const int32 Forced = WhichFur.GetValueOnGameThread();
	const bool bWant = FurFar && (Forced == 0 ? PixelsPerCm < (bFar ? 3.0f : 2.7f) : Forced == 2);
	if (bWant != bFar)
	{
		bFar = bWant;
		if (!bWarming)
		{
			Fur->SetVisibility(!bFar);
			FurFar->SetVisibility(bFar);
		}
	}
}

void UAnimalLook::SetGore(bool bOn)
{
	for (UMaterialInstanceDynamic* M : Soft)
	{
		M->SetScalarParameterValue(TEXT("Clean"), bOn ? 0.f : 1.f);
	}
}

void UAnimalLook::SetBleedInside(const FVector& At, float Amount)
{
	for (UMaterialInstanceDynamic* M : Hard)
	{
		M->SetVectorParameterValue(TEXT("InsideAt"), Pack(At, Amount));
	}
}
