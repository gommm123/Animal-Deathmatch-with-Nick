#pragma once

#include "CoreMinimal.h"
#include "UObject/StrongObjectPtr.h"

class UAnimalSpecies;
class UTexture2D;
struct FAnimalPart;
struct FAnimalView;

/** The four things a body can be stained with, in the texture's red to alpha. */
enum class EPaint : uint8 { Blood, Bruise, Torn, Swollen };

/**
 * Where an animal is bloody, bruised, torn and swollen: a small 3D picture of its
 * body in the pose it was modelled in, kept as slices side by side in one texture.
 * Skin and fur both read it, so blood soaks in, runs down with gravity and stays
 * for the fight. Places are given in the mesh's own space, cm.
 */
class FBodyPaint
{
public:
	void Setup(const UAnimalSpecies& InSpecies);
	/** Lets blood run, swelling rise, and sends what changed to the picture. */
	void Step(float Dt, const FAnimalView& Animal);

	void Stamp(const FVector& At, float Radius, float Amount, EPaint What = EPaint::Blood);
	/** Overlapping stamps from one place to another, thinning out. */
	void Smear(const FVector& From, const FVector& To, float Radius, float Amount, EPaint What = EPaint::Blood);
	/** Swelling comes up over a few seconds, the way it does. */
	void Swell(const FVector& At, float Radius, float Amount);
	/** Blood runs from a wound on a part, following gravity over it. */
	void RunFrom(int32 Part, const FVector& Local, float Reach, float Width);
	/** 0..1. */
	float Read(const FVector& At, EPaint What = EPaint::Blood) const;
	/** Share of the body's cells with any of this on them, for tests. */
	float Covered(EPaint What) const;

	/** From a part's own space to the mesh's. */
	FVector ToMesh(int32 Part, const FVector& Local) const { return PartToMesh[Part].TransformPositionNoScale(Local); }
	const FTransform& Pose(int32 Part) const { return PartToMesh[Part]; }

	UTexture2D* Texture() const { return Picture.Get(); }
	/** For the materials: the near corner and cell size, then the layout. */
	FLinearColor Corner() const { return FLinearColor(Lo.X, Lo.Y, Lo.Z, Cell); }
	FLinearColor Layout() const { return FLinearColor(Wide, High, Slices, Columns); }

private:
	struct FRun { int32 Part; FVector At, A, B; float Left, Width, Since, Pace, Sway; };
	struct FSwelling { FVector At; float Radius, Left, Wait; };

	const UAnimalSpecies* Species = nullptr;
	TArray<FTransform> PartToMesh;
	TStrongObjectPtr<UTexture2D> Picture;
	TArray<FColor> Cells; // Laid out like the texture.
	TArray<bool> Dirty;   // Per slice.
	TArray<FRun> Runs;
	TArray<FSwelling> Swellings;
	FVector Lo = FVector::ZeroVector;
	float Cell = 2.4f;
	int32 Wide = 1, High = 1, Slices = 1, Columns = 1;
	float Wait = 0.f;
	FRandomStream Random{ 9 };
	float Between(float A, float B) { return static_cast<float>(Random.FRandRange(A, B)); }

	int32 Index(int32 X, int32 Y, int32 Z) const { return (X % Columns) * Wide + Y + ((X / Columns) * High + Z) * Columns * Wide; }
	bool Flow(FRun& R, float Dt, const FAnimalView& Animal);
	void Send();
};
