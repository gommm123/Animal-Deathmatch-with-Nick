#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "ArenaWeather.generated.h"

class AFightDirector;
class UDirectionalLightComponent;
class UExponentialHeightFogComponent;
class UInstancedStaticMeshComponent;
class UMaterialInstanceDynamic;
class UMaterialInterface;
class UMaterialParameterCollection;
class UPointLightComponent;
class UPostProcessComponent;
class USkyLightComponent;
class UStaticMesh;
class UStaticMeshComponent;

/** One condition of the sky, as numbers. The weather is always between two of these. */
struct FArenaSky
{
	float Sun, Ambient, Cover, Disc, HazeDepth, HazeAmount, Mist, Beam, Wet, Rain, Wind, Exposure, Fill, Rim, Torch, Saturation;
	FLinearColor SunColor, AmbientColor, Zenith, Horizon, CloudLit, CloudDark, Haze;

	static FArenaSky Blend(const FArenaSky& A, const FArenaSky& B, float K);
};

/**
 * Sun, sky, haze, rain and storms of the arena, and every light in it. One of these stands
 * in the level. Everything it drives is a component of its own, except the torches, which
 * are the point lights of all actors tagged "Torch".
 */
UCLASS()
class ANIMALDEATHMATCH_API AArenaWeather : public AActor
{
	GENERATED_BODY()

public:
	AArenaWeather();

	/** The weather of this world, or null where there is none. */
	static AArenaWeather* Find(const UObject* World);

	/** 0 changes during the match, 1 clear, 2 mist, 3 rain, 4 storm. */
	void SetWeather(int32 Kind);
	/** 0 low, 1 medium, 2 high, 3 ultra. */
	void SetQuality(int32 Level);
	/** Off: no bolts and no flashes, only thunder far away. */
	void SetFlashes(bool bOn);
	/** 0..1: lights down to a quarter for a look inside a body. */
	void SetDark(float Amount);
	/** Rain and lightning drawn, faintly, before there is any: see UAnimalLook::Warm. */
	void Warm(bool bOn) { bWarming = bOn; }
	/** 0..1: everything behind the fighters falls away into haze. */
	void SetDrama(float Amount);
	/** 0 dry .. 1 soaked, right now. */
	float Wetness() const { return Now.Wet; }
	/** What it is heading for or has reached, 1..4 as in SetWeather. */
	int32 Kind() const { return Toward + 1; }

	/** When a strike is heard, not when it is seen. Argument: how far off it was, cm. */
	DECLARE_MULTICAST_DELEGATE_OneParam(FOnThunder, float);
	FOnThunder OnThunder;

	/** A bolt beyond the trees, in view behind the fight. */
	void Strike();

	virtual void OnConstruction(const FTransform& Transform) override;
	virtual void Tick(float DeltaSeconds) override;

	// ---- What it is made of; Tools/build_jungle.py fills these in.
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UStaticMesh> CardMesh;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> SkyMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> HazeMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> RainMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> SplashMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> BeamMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> FireflyMaterial;
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialInterface> BoltMaterial;
	/** Wetness, Wind and Dark, for anybody's materials. */
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialParameterCollection> Shared;
	/** Rain, flash and where the fight is, for the arena's own materials. */
	UPROPERTY(EditAnywhere, Category = Weather) TObjectPtr<UMaterialParameterCollection> Arena;
	/** What the level opens with: 0 changes during the match. */
	UPROPERTY(EditAnywhere, Category = Weather, meta = (ClampMin = 0, ClampMax = 4)) int32 StartKind = 0;
	UPROPERTY(EditAnywhere, Category = Weather, meta = (ClampMin = 0, ClampMax = 3)) int32 StartQuality = 2;

	/** Overall strengths, on top of each condition's own numbers. */
	UPROPERTY(EditAnywhere, Category = Balance) float SunScale = 3.1f;
	UPROPERTY(EditAnywhere, Category = Balance) float SkyScale = 1.6f;
	UPROPERTY(EditAnywhere, Category = Balance) float RimScale = 2.2f;
	/** Comes from beside the lens and touches only the fighters, like the rim light. */
	UPROPERTY(EditAnywhere, Category = Balance) float FillScale = 2.6f;
	UPROPERTY(EditAnywhere, Category = Balance) float TorchScale = 6.f;
	UPROPERTY(EditAnywhere, Category = Balance) float ExposureScale = 1.f;

protected:
	virtual void BeginPlay() override;

private:
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UDirectionalLightComponent> Sun;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UDirectionalLightComponent> Rim;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UDirectionalLightComponent> Fill;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UDirectionalLightComponent> Flare;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<USkyLightComponent> Sky;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UExponentialHeightFogComponent> Air;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UPostProcessComponent> Lens;
	bool bWarming = false;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UStaticMeshComponent> Dome;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UInstancedStaticMeshComponent> Drops;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UInstancedStaticMeshComponent> Splashes;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UInstancedStaticMeshComponent> Beams;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UInstancedStaticMeshComponent> Fireflies;
	UPROPERTY(VisibleAnywhere, Category = Parts) TObjectPtr<UInstancedStaticMeshComponent> Bolt;

	UPROPERTY(Transient) TObjectPtr<UMaterialInstanceDynamic> DomeSkin;
	UPROPERTY(Transient) TObjectPtr<UMaterialInstanceDynamic> HazeSkin;
	UPROPERTY(Transient) TObjectPtr<UMaterialInstanceDynamic> BeamSkin;
	UPROPERTY(Transient) TObjectPtr<UMaterialInstanceDynamic> BoltSkin;
	UPROPERTY(Transient) TArray<TObjectPtr<UPointLightComponent>> Torches;
	TWeakObjectPtr<AFightDirector> Director;

	struct FRumble { float Wait; float Distance; };
	TArray<FRumble> Rumbles;
	FRandomStream Dice;
	FArenaSky Now, From, To;
	int32 Toward = 1;
	int32 Quality = 2;
	float Blend = 1.f;
	float BlendTime = 1.f;
	/** Seconds until the weather turns, and until lightning. */
	float Hold = 30.f;
	float NextStrike = 6.f;
	bool bChanging = false;
	bool bFlashes = true;
	float Dark = 0.f;
	float Drama = 0.f;
	/** Brightness of the current strike, 0..1. */
	float Flash = 0.f;
	float FlashAge = 9.f;
	float FlashPower = 1.f;
	float Clock = 0.f;
	FVector FlashFrom = FVector(0, -1, 0.5);
	/** How far the wind has carried the rain, cm. */
	FVector2D Drift = FVector2D::ZeroVector;
	FVector Eye = FVector(0, 800, 135);
	FVector Fight = FVector(0, 0, 90);

	void GoTo(int32 Next, float Seconds);
	void Turn(float Dt);
	void Look();
	void Write();
	void Scatter();
	void Grow(const FVector& A, const FVector& B, float Spread, float Width, int32 Depth, TArray<TPair<TArray<FVector>, float>>& Out);
};
