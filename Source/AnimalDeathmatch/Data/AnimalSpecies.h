#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "AnimalSpecies.generated.h"

class USkeletalMesh;
class UPhysicsAsset;
class UMaterialInterface;

/** What kind of body part this is. Behaviour is chosen by group, never by animal. */
UENUM(BlueprintType)
enum class EAnimalGroup : uint8
{
	Torso,
	Neck,
	Head,
	Jaw,
	Arm,
	Leg,
	Tail
};

UENUM(BlueprintType)
enum class EAnimalSide : uint8
{
	Middle,
	Left,
	Right
};

/** What a collision capsule stands for: decides whether a touch bruises or cuts. */
UENUM(BlueprintType)
enum class EAnimalShapeTag : uint8
{
	Body,
	Snout,
	Paw,
	Foot,
	Claw,
	Fist
};

/** One collision capsule, in the part's own space: X forward, Y right, Z up, cm. */
USTRUCT(BlueprintType)
struct ANIMALDEATHMATCH_API FAnimalShape
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Shape) EAnimalShapeTag Tag = EAnimalShapeTag::Body;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Shape) FVector From = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Shape) FVector To = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Shape) float Radius = 10.f;
};

/** One anatomical region that can be hurt on its own (a paw, a hip, a neck). */
USTRUCT(BlueprintType)
struct ANIMALDEATHMATCH_API FAnimalRegion
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Region) FName Id;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Region) FString Label;
	/** Bones differ: a paw is a bag of small ones, a hip is a girder. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Region) float BoneFactor = 1.f;
	/** Deep parts of the trunk stiffen and weaken but never go limp. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Region) bool bCore = false;
};

/** One simulated body and the joint that ties it to its parent. */
USTRUCT(BlueprintType)
struct ANIMALDEATHMATCH_API FAnimalPart
{
	GENERATED_BODY()

	/** Bone name; also the part's id. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Part) FName Bone;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Part) FName Parent;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Part) FString Label;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Part) EAnimalGroup Group = EAnimalGroup::Torso;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Part) EAnimalSide Side = EAnimalSide::Middle;

	/** Where the joint is and how the part sits in the resting stance, animal space. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) FVector RestLocation = FVector::ZeroVector;
	/** Degrees, + is nose up. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float RestPitch = 0.f;

	/** How far the mesh was modelled away from that stance, degrees, + nose up (a jaw sculpted open). */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float MeshPitchOffset = 0.f;

	/** This part's frame inside its bone's. Worked out from the mesh by the rig builder. */
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = Stance) FTransform PartInBone;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Body) float Mass = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Body) FVector CenterOfMass = FVector::ZeroVector;
	/** kg cm2, the same about every axis. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Body) float Inertia = 1000.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Body) float Friction = 0.35f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Body) TArray<FAnimalShape> Shapes;
	/** Extra solid shapes where the visible skin sticks out of those above: humps, bellies,
	    haunches, chins. Fitted to the mesh by the rig builder; only collision knows them. */
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = Body) TArray<FAnimalShape> Flesh;

	int32 NumSolid() const { return Shapes.Num() + Flesh.Num(); }
	const FAnimalShape& Solid(int32 i) const { return i < Shapes.Num() ? Shapes[i] : Flesh[i - Shapes.Num()]; }

	/** Joint range from the resting stance, degrees, + is nose up / limb forward. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float PitchMin = -30.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float PitchMax = 30.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float YawHalfRange = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float RollHalfRange = 0.f;
	/** kg cm2 / s2 (divide by 10,000 for N m). */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float MaxTorque = 0.f;
	/** Degrees per second. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Joint) float MaxSpeed = 600.f;

	/** Blunt damage multiplier when this part is what lands. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float Weapon = 0.6f;
	/** Force needed to break this bone. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float BoneStrength = 6.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float Toughness = 1.f;
	/** Losing this part entirely is fatal. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) bool bVital = false;
	/** [0] is the part itself; [1], if any, is the shoulder, hip, paw or foot. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) TArray<FAnimalRegion> Regions;
};

/**
 * Everything that makes one animal different from another. Nothing in the
 * simulation knows what a bear is; a new animal is a new one of these.
 */
UCLASS(BlueprintType)
class ANIMALDEATHMATCH_API UAnimalSpecies : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) FName Id;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) FText DisplayName;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) FText Title;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) FLinearColor Accent = FLinearColor::White;
	/** For its poster: a line or two, what it is good at, and how good, 0..1. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) FString Blurb;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) TArray<FString> Traits;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Identity) TMap<FString, float> Stats;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<USkeletalMesh> Mesh;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<UPhysicsAsset> Physics;

	/** Hair as ribbons on the same bones (Tools/make_fur.py). Optional. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<USkeletalMesh> FurMesh;
	/** The same fur with fewer hairs, for when a hair is thinner than a pixel anyway. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<USkeletalMesh> FurFarMesh;
	/** The skeleton inside, on the same bones; only seen in an X-ray moment. Optional. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<USkeletalMesh> BonesMesh;
	/** What is left of the flesh while the bones show. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<UMaterialInterface> GhostMaterial;
	/** Tufts knocked loose are this colour. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) FLinearColor HairColor = FLinearColor(0.042f, 0.023f, 0.012f);

	/** Which way the mesh was modelled facing, degrees. Worked out by the rig builder. */
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = Assets) float MeshYaw = 0.f;

	/** Parents always come before their children. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Anatomy) TArray<FAnimalPart> Parts;

	/** Paws and feet as bodies of their own. Each rides rigidly on the limb that
	    carries it (its Parent) until the bones in it break; then it hangs. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Anatomy) TArray<FAnimalPart> Ends;

	/** Degrees, negative rears up, positive leans down. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float RearUp = -60.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float LeanDown = 22.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float RightingTorque = 4.0e6f;
	/** 1 plants like a boulder, 0 tips over at a touch. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float Stability = 1.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float GaitHz = 1.5f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float HipSwing = 24.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float KneeLift = 45.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float ShoulderSwing = 20.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float ElbowLift = 40.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float WalkSpeedScale = 1.f;
	/** Degrees the limbs swing outward as they step, for animals that crawl rather than trot. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float Sprawl = 0.f;
	/** How much weight the front limbs can take over from a bad hind leg. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float FrontCarry = 0.25f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Leap) float LeapSpeed = 420.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Leap) float LeapAngle = 38.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Leap) float LeapChargeTime = 0.5f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Leap) bool bLeapReach = false;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float BitePower = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float JawGrip = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float JawHoldTime = 1.5f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float JawForce = 60000.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float CrushPower = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float RollPower = 0.f;
	/** Centre of the teeth, in the head part's space. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) FVector Mouth = FVector(40, 0, -10);
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float MouthRadius = 22.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float MouthLength = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float PawGrip = 0.f;
	/** How hard its arms close round somebody it has in both of them. 0: they only hold on. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float Hug = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float ClawPower = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float BluntPower = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float FracturePower = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float OverhandBonus = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float Blood = 100.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float Skull = 1.f;

	/** Boxers: degrees the upper body can slip to either side. 0: does not box. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Boxing) float Weave = 0.f;
	/** How much harder than an ordinary blow the two-footed kick lands. 0: has none. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Boxing) float KickPower = 0.f;
	/** cm/s the tail and back throw the body forward behind a kick. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Boxing) float KickDrive = 260.f;
	/** cm/s upward at every step, for animals that hop on both feet at once. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float HopLift = 0.f;
	/** How much of a leg the tail is, 0..1. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Stance) float TailStand = 0.f;
	/** Runs foot by foot: cm/s a perfect stride can reach. 0: only shuffles, like everybody else. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float Footwork = 0.f;
	/** Claws that hook and stay in: how much weight one good paw holds. 0: paws only press and hold on. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Combat) float ClawHook = 0.f;
	/** cm/s of a full charge; the Leap key loads it. 0: leaps like everybody else. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bulk) float Charge = 0.f;
	/** How much of the shoulders goes into swinging the head, and into shaking what is in the mouth. 0: neither. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bulk) float HeadSwing = 0.f;
	/** 1: the lower jaw is as solid as the rest and really closes on things. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float SolidJaw = 0.f;
	/** How quickly it can bring its body round; 1 is everybody else. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Gait) float TurnPace = 1.f;
	/** 1: a bird's leg, whose lower joint folds forward instead of back. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bird) float Hock = 0.f;
	/** How hard it strikes with one leg: kicks and stamps, or a rake with talons. 0: does not. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bird) float LegKick = 0.f;
	/** A hooked beak on a long neck, swung like an axe; how much of the body goes into it. 0: has none. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bird) float Beak = 0.f;
	/** Kilograms its wings can hold up in all, itself included, when beaten well. 0: does not fly. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bird) float Wings = 0.f;
	/** Flight feathers of wings and tail, on the same bones; the material opens and folds them. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Assets) TObjectPtr<USkeletalMesh> FeatherMesh;
	/** How badly its bites bleed. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Bite) float BleedPower = 1.f;

	int32 FindPart(FName Bone) const { return Parts.IndexOfByPredicate([Bone](const FAnimalPart& P) { return P.Bone == Bone; }); }
	bool HasTail() const { return Parts.ContainsByPredicate([](const FAnimalPart& P) { return P.Group == EAnimalGroup::Tail; }); }
	bool CanGrab() const { return PawGrip > 0.f; }
	/** Whether it stands on its front limbs. Fists and stumps carry nothing, so losing one tips nobody over. */
	bool ArmsCarry() const { return Beak <= 0.f && Weave <= 0.f; }
	float TotalMass() const;
	/** A part's resting transform in animal space (origin between the feet, on the ground). */
	static FTransform RestTransform(const FAnimalPart& Part);

	virtual FPrimaryAssetId GetPrimaryAssetId() const override { return FPrimaryAssetId(TEXT("AnimalSpecies"), GetFName()); }
};
