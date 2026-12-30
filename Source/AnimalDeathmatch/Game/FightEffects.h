#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Sim/FightTypes.h"
#include "FightEffects.generated.h"

class AFightCamera;
class AFightDirector;
class UAnimalLook;
class UAudioComponent;
class UInstancedStaticMeshComponent;
class UMaterialInterface;
class UMaterialParameterCollection;
class USoundBase;
class UStaticMesh;

enum class EXrayKind : uint8 { None, Glance, Full };

/**
 * Makes contact visible and audible: fur comes loose, blood flies the way the blow
 * went, soaks into whoever it lands on, drips and pools; and the instant a heavy
 * blow lights up the bone it broke. Everything here is a reaction to something the
 * simulation reports. Nothing here can start, change or fake a hit.
 */
UCLASS()
class ANIMALDEATHMATCH_API AFightEffects : public AActor
{
	GENERATED_BODY()

public:
	AFightEffects();

	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UStaticMesh> DropMesh;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UStaticMesh> ChipMesh;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UStaticMesh> FlatMesh;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UMaterialInterface> DropMaterial;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UMaterialInterface> ChipMaterial;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UMaterialInterface> SplatMaterial;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UMaterialInterface> PuffMaterial;
	UPROPERTY(EditAnywhere, Category = Look) TObjectPtr<UMaterialParameterCollection> Shared;
	/** Slow motion, hit-stop and the lens moving in. Off for scripted tests. */
	UPROPERTY(EditAnywhere, Category = Look) bool bCinematic = true;
	UPROPERTY(EditAnywhere, Category = Look) bool bXray = true;
	UPROPERTY(EditAnywhere, Category = Look) bool bHitStop = true;
	/** Off: gold sparks instead of blood. */
	UPROPERTY(EditAnywhere, Category = Look) bool bGore = true;
	/** Loudness of everything but the music of the forest; and of the forest. */
	float Loudness = 1.f;
	float AmbienceLevel = 0.6f;
	void SetAmbienceLevel(float Level);
	/** The match's own slow motion, at the end of a round. */
	float Slow = 1.f;

	/** Off: blood on the ground, in the air and on the bodies is gold, from this moment. */
	void SetGore(bool bOn);
	/** Frames left in which everything hidden is drawn out of sight, to have it ready. */
	int32 Warming = 0;
	/** Drops, chips and puffs drawn last time. */
	int32 Drawn[3] = {};
	void Watch(AFightDirector* InDirector, AFightCamera* InCamera);
	virtual void Tick(float DeltaSeconds) override;
	void Play(FName Sound, float Volume = 1.f, float Pitch = 1.f, const FVector* At = nullptr);
	/** For the menus: as loud whatever is going on behind them. */
	void PlayFlat(FName Sound, float Volume, float Pitch = 1.f);
	/** The animal's own voice. Brief: cut short after so many seconds, a cry instead of a roar. */
	void Roar(int32 Fighter, float Volume = 1.f, float Pitch = 1.f, float Brief = 0.f);
	/** Everything that belongs to a fight in progress stops: slow motion, the X-ray, the dark round it. */
	void Calm();
	void Ambience(bool bOn);

	// What the camera and the tests want to know about an X-ray moment.
	EXrayKind Kind() const { return Xray; }
	FVector Focus() const;
	float Radius() const { return XrayRadius; }
	float CloseUp() const;
	float Swing() const { return XraySwing; }
	float XrayAge() const { return Age; }
	int32 NumFull = 0;
	int32 NumGlances = 0;
	int32 NumBits() const { return Bits.Num(); }
	int32 NumSplats() const { return Splats.Num(); }
	/** Which treatment a blow has earned. */
	static EXrayKind Verdict(const FFightEvent& E, EAnimalGroup Hit);

protected:
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

private:
	enum class EBit : uint8 { Wet, Hair, Chip };
	struct FBit { FVector At, Speed, Size, Axis; FLinearColor Color; EBit Kind; float Age, Rate, Spun; };
	struct FSplat { FVector At, Way; float Radius, Long, Seed; FLinearColor Color; };
	struct FPuff { FVector At, Speed; float Size, Life, Age, Seed; FLinearColor Color; };
	struct FWound { int32 Part; FVector Local; };

	UPROPERTY(VisibleAnywhere, Category = Look) TObjectPtr<UInstancedStaticMeshComponent> Drops;
	UPROPERTY(VisibleAnywhere, Category = Look) TObjectPtr<UInstancedStaticMeshComponent> Chips;
	UPROPERTY(VisibleAnywhere, Category = Look) TObjectPtr<UInstancedStaticMeshComponent> Stains;
	UPROPERTY(VisibleAnywhere, Category = Look) TObjectPtr<UInstancedStaticMeshComponent> Haze;
	UPROPERTY(Transient) TObjectPtr<AFightDirector> Director;
	UPROPERTY(Transient) TObjectPtr<AFightCamera> Camera;
	/** The director's, kept: the menus still click when the last fight is long gone. */
	UPROPERTY(Transient) TMap<FName, TObjectPtr<USoundBase>> Sounds;
	/** Heard from where it happens, as loud from everywhere; and never more than a few of one kind at once. */
	UPROPERTY(Transient) TObjectPtr<class USoundAttenuation> Placed;
	UPROPERTY(Transient) TMap<FName, TObjectPtr<class USoundConcurrency>> Crowds;
	/** Until when each of them has no breath for another cry, in real seconds. */
	double CryRest[2] = {};
	void Cry(const FFightEvent& E);
	UPROPERTY(Transient) TObjectPtr<UAudioComponent> AmbienceVoice;
	UPROPERTY(Transient) TObjectPtr<UAudioComponent> RingVoice;
	/** Keeps a bite, a break and a roar at once from clipping. */
	UPROPERTY(Transient) TObjectPtr<class USubmixEffectDynamicsProcessorPreset> Ceiling;
	FDelegateHandle Listening;

	TArray<FBit> Bits;
	TArray<FSplat> Splats;
	TArray<FPuff> Puffs;
	TArray<FWound> Wounds[2];
	TMap<int32, float> DripIn;
	float Ink[2][4] = {};
	bool bWasDown[2][4] = {};
	bool bSplatsMoved = false;
	double FrozenUntil = 0.0;
	FRandomStream Random{ 3 };
	float Between(float A, float B) { return static_cast<float>(Random.FRandRange(A, B)); }

	// The X-ray moment.
	EXrayKind Xray = EXrayKind::None;
	FFightEvent Hit;
	FVector XrayLocal = FVector::ZeroVector;
	float XrayRadius = 50.f;
	float XraySwing = 0.f;
	float Age = 0.f;
	float Level = 0.f;
	float Rest = 0.f;
	int32 Broken = INDEX_NONE;
	float BrokenHow = 0.f;
	bool bSnapped = false;
	/** Light sources in the level and how bright they were, to dim the world with. */
	TArray<TPair<TWeakObjectPtr<class ULightComponentBase>, float>> Lights;
	float Dark = 0.f;

	UAnimalLook* LookOf(int32 Fighter) const;
	EAnimalGroup GroupOf(const FFightEvent& E) const;
	const FPartView& PartOf(int32 Fighter, int32 Part) const;
	/** A place on a part as it is drawn. In slow motion the simulation moves on four times a second; what is on the screen glides in between. */
	FVector DrawnAt(int32 Fighter, int32 Part, const FVector& Local) const;
	FVector Loose(float Size) { return Random.GetUnitVector() * Size; }
	FLinearColor Red(float Shade = 0.f) const { return (bGore ? FLinearColor(0.09f, 0.0022f, 0.0035f) : FLinearColor(1.f, 0.46f, 0.03f)) * (1.f - Shade); }

	void OnEvent(const FFightEvent& E);
	void OnBlow(const FFightEvent& E);
	void Batter(const FFightEvent& E, float W);
	void Rake(const FFightEvent& E, float W);
	void Maul(const FFightEvent& E, float W);
	void MarkFlesh(const FFightEvent& E);
	void OnBroke(const FFightEvent& E, const FVector& At);
	/** Blood on whoever drew it. */
	void Bloody(int32 Fighter, int32 Part, const FVector& At, float Size, float Amount);

	void Spray(const FVector& At, const FVector& Way, int32 Count, float Speed, float Spread = 0.65f);
	void Tufts(int32 Fighter, const FVector& At, const FVector& Way, int32 Count);
	void Dust(const FVector& At, int32 Count);
	void Mist(const FVector& At, const FVector& Way, int32 Count);
	void Splat(const FVector& At, float Size, const FVector& Way = FVector::ForwardVector, float Long = 1.f);
	void AddBit(const FBit& B);

	void Fly(float Dt);
	void DrawAll();
	/** Every stroke of a wing is heard, and low down it stirs the ground. */
	void Wings(int32 Fighter);
	int32 BeatsHeard[2] = {};
	void Drip(int32 Fighter, float Dt);
	void Track(int32 Fighter);
	void Freeze(float Seconds);

	bool Consider(const FFightEvent& E);
	void StepXray(float Real);
	void EndXray();
	float ClearestSide(const FVector& At) const;
	void Dim(float Amount);
	float Length() const { return Xray == EXrayKind::Full ? 1.22f : 0.46f; }
};
