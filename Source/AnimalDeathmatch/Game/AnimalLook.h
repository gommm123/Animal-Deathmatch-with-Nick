#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "Game/BodyPaint.h"
#include "AnimalLook.generated.h"

class AAnimalFighter;
class UMaterialInstanceDynamic;
class USkeletalMeshComponent;
struct FFightEvent;

/** What an animal's flesh does while an X-ray moment is on. Matches the materials. */
enum class EXrayRole : uint8 { Off, Struck, Other, Biting };

/**
 * What a fight does to the look of one animal: fur, blood, bruises, torn flesh,
 * swelling, limbs bent where the bone went, and the skeleton that shows through in
 * an X-ray moment. It only draws what the simulation says happened.
 */
UCLASS()
class ANIMALDEATHMATCH_API UAnimalLook : public UActorComponent
{
	GENERATED_BODY()

public:
	/** Broken places the materials can show at once. */
	static constexpr int32 MaxBreaks = 4;

	UAnimalLook();
	void Setup(AAnimalFighter& Fighter);
	void Refresh(float Dt, const FAnimalView& Animal);

	FBodyPaint Paint;

	/** Flesh gives under a blow and the shock runs outward through it. */
	void TakeBlow(const FFightEvent& E, float Power);
	/** Opens a break where this blow landed. Returns which one it is. */
	int32 AddBreak(const FFightEvent& E, float How);
	/** 0 whole, 1 broken, 2 shattered. */
	void SetBreak(int32 Which, float How);
	void SetXray(EXrayRole Role);
	void SetGore(bool bOn);
	/** Blood pooling inside, seen only through the X-ray. World space. */
	void SetBleedInside(const FVector& At, float Amount);
	/** Has everything that is hidden drawn a few times where nobody can see it, so that the first
	    X-ray of a fight finds its shaders and buffers ready. */
	void Warm(bool bOn);
	/** How many pixels a centimetre of this animal is on the screen. Picks the fur that is worth drawing. */
	void SetSharpness(float PixelsPerCm);

	/** Its skin is in the graphics card's memory at full size. Until then a close-up would have to fetch it,
	    and making room for that stops the picture for a fiftieth of a second. */
	bool IsSharp() const;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

	bool HasFur() const { return Fur != nullptr; }
	bool HasBones() const { return Bones != nullptr; }
	int32 NumBreaks() const { return Breaks.Num(); }

private:
	struct FBreak
	{
		int32 Part;
		FVector At;    // Mesh space.
		FVector Axis;  // Along a long bone, or zero for small and flat ones.
		FVector Push;  // The way the blow went, mesh space.
		float Half;    // How much of the bone it can bend, cm.
		float Wide;
		float Far;     // How far out of line the limb ends up, cm.
		float How;
	};

	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> Body;
	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> Fur;
	/** Quills, coverts and tail of a bird: real blades, folded by their material. */
	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> Feathers;
	FVector2D QuillBend = FVector2D::ZeroVector;
	void MoveFeathers(float Dt, const FAnimalView& Animal);
	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> FurFar;
	bool bFar = false;
	bool bWarming = false;
	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> Bones;
	UPROPERTY(Transient) TObjectPtr<USkeletalMeshComponent> Ghost;
	/** Everything soft: skin, claws, eyes, fur and the ghost of the flesh. */
	UPROPERTY(Transient) TArray<TObjectPtr<UMaterialInstanceDynamic>> Soft;
	UPROPERTY(Transient) TArray<TObjectPtr<UMaterialInstanceDynamic>> Hard;
	UPROPERTY(Transient) TArray<TObjectPtr<class UTexture2D>> Skins;
	TArray<FBreak> Breaks;
	float RecoilTime = 10.f;
	FVector Mane = FVector::ZeroVector;
	FVector ManeSpeed = FVector::ZeroVector;
	FVector ManeWas = FVector::ZeroVector;
	bool bManeReady = false;
	FVector RecoilPush = FVector::ZeroVector;
	EXrayRole Now = EXrayRole::Off;

	USkeletalMeshComponent* Follow(class USkeletalMesh* Mesh, const TCHAR* Name);
	void SetAll(FName Name, const FLinearColor& Value);
	void MoveMane(float Dt, const FAnimalView& Animal);
	void WriteBreaks(const FAnimalView& Animal);
};
