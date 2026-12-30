#pragma once

#include "CoreMinimal.h"

class AAnimalFighter;

/**
 * Measures clipping on the visible skin itself, not on the collision shapes: skins a
 * sample of the mesh the way the graphics card does and asks how deep each point is
 * under the ground, inside another part of the same animal, or inside the opponent.
 * Only in editor builds, which still have the imported mesh to read.
 */
class FClipProbe
{
public:
	/** False when this build has no mesh data to read. */
	bool Setup(AAnimalFighter& Left, AAnimalFighter* Right);
	/** Looks at the pose both animals are in right now. */
	void Look();
	/** The worst of what it saw, one line per offender; and starts afresh. */
	TArray<FString> Report(int32 Lines, float Least);
	/** Deepest in cm, share of looks deeper than 4 cm: ground, self, foe. For the left animal. */
	struct FScore { float Depth = 0.f; float Share = 0.f; };
	FScore Ground, Self, Foe;
	/** How far the skin sticks out of the collision shapes at rest, per part. */
	FString FitReport() const;

private:
	/** Signed distance to one part's skin, in the pose the mesh was made in. */
	struct FVolume
	{
		FBox3f Box = FBox3f(ForceInit);
		FIntVector Size = FIntVector::ZeroValue;
		TArray<float> Cells;
		float At(const FVector3f& P) const;
	};
	struct FPoint
	{
		FVector3f Bind;
		int32 Part = 0;
		int32 Bones[4] = {};
		float Weights[4] = {};
		/** How deep it sat in each other part to begin with. */
		TArray<float> Already;
	};
	struct FSubject
	{
		TWeakObjectPtr<AAnimalFighter> Actor;
		TArray<FPoint> Points;
		TArray<FVolume> Volumes;   // By part.
		TArray<int32> PartBone;    // Mesh bone of each part.
		TArray<FTransform> Bind;   // Bone in mesh space, by bone.
		TArray<FVector> Now;       // Points in the world.
		TArray<FTransform> ToBind; // World back to the made pose, by part.
	};
	struct FTrouble { float Worst = 0.f; int32 Seen = 0; double Sum = 0.0; };
	TArray<FSubject> Subjects;
	TMap<FString, FTrouble> Troubles;
	int32 Looks = 0;
	int32 Bad[3] = {};

	static constexpr float Cell = 4.f;
	void Pose(FSubject& S) const;
	void Note(const FString& What, float Depth);
};
