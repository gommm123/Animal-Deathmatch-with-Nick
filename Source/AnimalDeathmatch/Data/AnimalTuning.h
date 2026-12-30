#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "AnimalTuning.generated.h"

/** Every global gameplay number in one place, with the Godot game's values. */
USTRUCT(BlueprintType)
struct ANIMALDEATHMATCH_API FAnimalTuning
{
	GENERATED_BODY()

	/** Scales every joint motor on every animal. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Joints) float JointStrength = 1.0f;
	/** Share of full motor torque used to hold the resting stance. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Joints) float HoldStrength = 0.8f;
	/** Scales how fast every joint can move. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Joints) float JointSpeed = 1.0f;
	/** Scales the reflex that keeps the trunk upright. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float RightingStrength = 1.25f;
	/** Lean, in degrees, past which an animal counts as falling. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float FallAngle = 62.0f;
	/** Footing lost per unit of blow taken. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float BalanceLossPerForce = 0.085f;
	/** Footing regained per second. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float BalanceRecovery = 0.4f;
	/** Footing lost per second by putting weight on a leg that cannot take it. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float BadLegDrain = 1.15f;
	/** Shortest time on the ground, seconds. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float DownTime = 0.7f;
	/** How much faster working your joints gets you back up. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Balance) float FlailRecovery = 1.2f;
	/** Push given to planted feet while walking. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Walking) float WalkAssist = 0.8f;
	/** cm/s. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Walking) float WalkSpeed = 175.0f;
	/** Scales every step rate. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Walking) float GaitRate = 1.0f;
	/** Extra muscle for a hind leg driven by hand while its foot is planted. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Walking) float PlantedLegBoost = 2.4f;
	/** Body weight thrown in behind a downward swing, m/s2. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Walking) float SwingLunge = 34.0f;
	/** Contacts closing slower than this (cm/s) never hurt. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float MinImpactSpeed = 280.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float MinImpactForce = 1.3f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float BluntDamage = 2.8f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float ClawDamage = 0.8f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float BiteDamage = 1.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float BoneStrength = 1.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float Knockback = 1.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float GroundDamage = 0.3f;
	/** Seconds before the same two parts can hurt each other again. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float HitCooldown = 0.26f;
	/** Extra damage taken by an already ruined part. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Damage) float InjuryVulnerability = 0.7f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float BleedRate = 0.52f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float Clotting = 0.07f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float HeadTrauma = 1.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float ConsciousnessRecovery = 5.0f;
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float ConcussionRecovery = 0.06f;
	/** Seconds out cold that end the fight. */
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = Injury) float KnockoutCount = 6.0f;
};

/** The tuning asset the designer edits. */
UCLASS(BlueprintType)
class ANIMALDEATHMATCH_API UAnimalTuningAsset : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = Tuning, meta = (ShowOnlyInnerProperties)) FAnimalTuning Values;
};
