#pragma once

#include "CoreMinimal.h"
#include "Camera/CameraActor.h"
#include "FightCamera.generated.h"

class AFightDirector;
class AFightEffects;

/**
 * The fighting-game camera: waist-high and nearly level, square to the line
 * between the fighters but swung off it so both have depth, close enough that
 * they fill most of the frame, orbiting as they circle, leaning in on heavy blows.
 */
UCLASS()
class ANIMALDEATHMATCH_API AFightCamera : public ACameraActor
{
	GENERATED_BODY()

public:
	AFightCamera();

	/** Degrees off square-on; the source of the three-quarter view. */
	UPROPERTY(EditAnywhere, Category = Framing) float ThreeQuarter = 27.f;
	UPROPERTY(EditAnywhere, Category = Framing) float Height = 135.f;
	/** Vertical field of view, degrees. */
	UPROPERTY(EditAnywhere, Category = Framing) float Lens = 37.f;
	/** How large a centimetre is on the screen at this distance. */
	float PixelsPerCm(float Away) const;
	UPROPERTY(EditAnywhere, Category = Framing) float MinDistance = 400.f;
	UPROPERTY(EditAnywhere, Category = Framing) float MaxDistance = 1900.f;
	/** Share of the frame the animals may use: left and right, above and below centre. */
	UPROPERTY(EditAnywhere, Category = Framing) FVector Room = FVector(0.90, 0.70, 0.80);

	/** How much closer a heavy blow pulls the lens, as a share of the distance. */
	UPROPERTY(EditAnywhere, Category = Framing) float LeanIn = 0.13f;

	/** Travels with the lens, so the side we see is never just a shape against the sun. */
	UPROPERTY(VisibleAnywhere, Category = Light) TObjectPtr<class UDirectionalLightComponent> Fill;

	void Follow(AFightDirector* InDirector, AFightEffects* InEffects = nullptr);
	/** Leans in on a blow: At is where it landed, Power 0..1. */
	void Punch(const FVector& At, float Power);
	/** 0..1: how much of a moment this is. */
	float Drama() const { return Emphasis; }
	virtual void Tick(float DeltaSeconds) override;

	/** For the opening sweep: radians round to the side, and cm further out. */
	float Orbit = 0.f;
	float Aloof = 0.f;
	/** 0..1: the finishing moment, closer and drifting round. */
	float Finale = 0.f;
	/** Shifts the picture sideways, in half-screens: room for a menu. */
	float ShiftX = 0.f;
	float ShakeScale = 1.f;

	/** The part of the picture the fighters cover, -1..1 from edge to edge; for tests. */
	FBox2D Shown = FBox2D(ForceInit);

private:
	struct FMark { FVector At; float Radius; bool bLead = false; };

	UPROPERTY(Transient) TObjectPtr<AFightDirector> Director;
	UPROPERTY(Transient) TObjectPtr<AFightEffects> Effects;
	float Daze = 0.f;
	float Yaw = 0.f;
	float Side = 1.f;
	/** Side, eased: when they pass each other the lens swings over instead of jumping. */
	float Swung = 1.f;
	float Distance = 900.f;
	/** Nearest the lens may be right now with everyone still inside the frame. */
	float Closest = 0.f;
	FVector Pivot = FVector(0, 0, 100);
	FVector Focus = FVector::ZeroVector;
	float Emphasis = 0.f;
	float Shake = 0.f;
	float Age = 0.f;
	bool bPlaced = false;
	TArray<TWeakObjectPtr<AActor>> Scenery;

	void Marks(TArray<FMark>& Out) const;
	void Frame(float Weight, float Slow);
	void ClearView();
	void LookInside();
	/** The nearest place to this one that is not inside anybody. */
	FVector OutOfFlesh(FVector Eye) const;
	/** Times the lens was found inside a body after all that. For the tests. */
public:
	int32 Swallowed = 0;
private:
	void Reel(float Dt);
};
