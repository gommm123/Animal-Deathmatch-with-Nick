#include "Bouts/ClipProbe.h"
#include "Async/ParallelFor.h"
#include "Components/SkeletalMeshComponent.h"
#include "Data/AnimalSpecies.h"
#include "Engine/SkeletalMesh.h"
#include "Game/AnimalFighter.h"
#if WITH_EDITORONLY_DATA
#include "Rendering/SkeletalMeshLODModel.h"
#include "Rendering/SkeletalMeshModel.h"
#endif

float FClipProbe::FVolume::At(const FVector3f& P) const
{
	if (Cells.IsEmpty() || !Box.IsInside(P))
	{
		return 100.f;
	}
	const FVector3f Q = (P - Box.Min) / Cell;
	const FIntVector C(FMath::Clamp(FMath::FloorToInt(Q.X), 0, Size.X - 2), FMath::Clamp(FMath::FloorToInt(Q.Y), 0, Size.Y - 2), FMath::Clamp(FMath::FloorToInt(Q.Z), 0, Size.Z - 2));
	const FVector3f F = Q - FVector3f(C.X, C.Y, C.Z);
	auto V = [this, &C](int32 x, int32 y, int32 z) { return Cells[(C.X + x) + Size.X * ((C.Y + y) + Size.Y * (C.Z + z))]; };
	const float Low = FMath::BiLerp(V(0, 0, 0), V(1, 0, 0), V(0, 1, 0), V(1, 1, 0), F.X, F.Y);
	const float High = FMath::BiLerp(V(0, 0, 1), V(1, 0, 1), V(0, 1, 1), V(1, 1, 1), F.X, F.Y);
	return FMath::Lerp(Low, High, F.Z);
}

bool FClipProbe::Setup(AAnimalFighter& Left, AAnimalFighter* Right)
{
#if WITH_EDITORONLY_DATA
	Subjects.Reset();
	for (AAnimalFighter* Actor : { &Left, Right })
	{
		if (!Actor)
		{
			continue;
		}
		const UAnimalSpecies& Species = *Actor->Species;
		const USkeletalMesh* Mesh = Species.Mesh;
		const FSkeletalMeshModel* Model = Mesh->GetImportedModel();
		if (!Model || Model->LODModels.IsEmpty())
		{
			return false;
		}
		FSubject& S = Subjects.AddDefaulted_GetRef();
		S.Actor = Actor;
		const FReferenceSkeleton& Skeleton = Mesh->GetRefSkeleton();
		S.Bind = Skeleton.GetRefBonePose();
		for (int32 i = 1; i < S.Bind.Num(); ++i)
		{
			S.Bind[i] = S.Bind[i] * S.Bind[Skeleton.GetParentIndex(i)];
		}
		TArray<int32> PartOf;
		PartOf.Init(0, S.Bind.Num());
		for (int32 p = 0; p < Species.Parts.Num(); ++p)
		{
			S.PartBone.Add(Skeleton.FindBoneIndex(Species.Parts[p].Bone));
			PartOf[S.PartBone[p]] = p;
		}
		for (const FAnimalPart& E : Species.Ends)
		{
			PartOf[Skeleton.FindBoneIndex(E.Bone)] = Species.FindPart(E.Parent);
		}
		// Every vertex and triangle, for the volumes; a sample of points to follow about.
		TArray<TArray<FVector3f>> At, Tris;
		At.SetNum(Species.Parts.Num());
		Tris.SetNum(Species.Parts.Num());
		int32 Count = 0;
		const FSkeletalMeshLODModel& Lod = Model->LODModels[0];
		int32 Total = 0;
		for (const FSkelMeshSection& Section : Lod.Sections)
		{
			Total += Section.SoftVertices.Num();
		}
		const int32 Every = FMath::Max(1, Total / 5000);
		TArray<int32> PartOfVertex;
		TArray<FVector3f> Position;
		for (const FSkelMeshSection& Section : Lod.Sections)
		{
			for (const FSoftSkinVertex& V : Section.SoftVertices)
			{
				FPoint P;
				P.Bind = V.Position;
				float Sum = 0.f, Most = -1.f;
				int32 Order[MAX_TOTAL_INFLUENCES];
				for (int32 i = 0; i < MAX_TOTAL_INFLUENCES; ++i) { Order[i] = i; }
				Algo::Sort(Order, [&V](int32 A, int32 B) { return V.InfluenceWeights[A] > V.InfluenceWeights[B]; });
				float Share[64] = {};
				for (int32 i = 0; i < 4; ++i)
				{
					P.Bones[i] = Section.BoneMap[V.InfluenceBones[Order[i]]];
					P.Weights[i] = V.InfluenceWeights[Order[i]];
					Sum += P.Weights[i];
					float& Mine = Share[PartOf[P.Bones[i]]]; // A foot and its shin count as one.
					Mine += P.Weights[i];
					if (Mine > Most)
					{
						Most = Mine;
						P.Part = PartOf[P.Bones[i]];
					}
				}
				for (float& W : P.Weights) { W /= FMath::Max(Sum, 1.f); }
				At[P.Part].Add(V.Position);
				PartOfVertex.Add(P.Part);
				Position.Add(V.Position);
				if (Count++ % Every == 0)
				{
					S.Points.Add(P);
				}
			}
		}
		for (int32 i = 0; i + 2 < Lod.IndexBuffer.Num(); i += 3)
		{
			const int32 V[3] = { int32(Lod.IndexBuffer[i]), int32(Lod.IndexBuffer[i + 1]), int32(Lod.IndexBuffer[i + 2]) };
			Tris[PartOfVertex[V[0]]].Append({ Position[V[0]], Position[V[1]], Position[V[2]] });
		}
		S.Volumes.SetNum(Species.Parts.Num());
		ParallelFor(Species.Parts.Num(), [&](int32 p)
		{
			FVolume& Volume = S.Volumes[p];
			const TArray<FVector3f>& Verts = At[p];
			if (Verts.Num() < 20)
			{
				return;
			}
			Volume.Box = FBox3f(Verts).ExpandBy(Cell);
			Volume.Size = FIntVector(FMath::CeilToInt(Volume.Box.GetSize().X / Cell) + 1, FMath::CeilToInt(Volume.Box.GetSize().Y / Cell) + 1, FMath::CeilToInt(Volume.Box.GetSize().Z / Cell) + 1);
			Volume.Cells.SetNum(Volume.Size.X * Volume.Size.Y * Volume.Size.Z);
			const TArray<FVector3f>& T = Tris[p];
			TArray<FVector3f> Middle, Area;
			for (int32 i = 0; i < T.Num(); i += 3)
			{
				Middle.Add((T[i] + T[i + 1] + T[i + 2]) / 3.f);
				Area.Add(((T[i + 1] - T[i]) ^ (T[i + 2] - T[i])) * 0.5f);
			}
			const int32 Step = FMath::Max(1, Verts.Num() / 2500);
			for (int32 z = 0; z < Volume.Size.Z; ++z)
			{
				for (int32 y = 0; y < Volume.Size.Y; ++y)
				{
					for (int32 x = 0; x < Volume.Size.X; ++x)
					{
						const FVector3f Q = Volume.Box.Min + FVector3f(x, y, z) * Cell;
						float Near = 1e9f;
						for (int32 v = 0; v < Verts.Num(); v += Step)
						{
							Near = FMath::Min(Near, FVector3f::DistSquared(Q, Verts[v]));
						}
						// How much of the view all round is skin seen from within: more than half
						// is inside, whatever holes the shell has where its neighbours begin.
						float Seen = 0.f;
						for (int32 i = 0; i < Middle.Num(); ++i)
						{
							const FVector3f D = Middle[i] - Q;
							const float R2 = FMath::Max(D.SizeSquared(), 0.6f);
							Seen += (Area[i] | D) / (R2 * FMath::Sqrt(R2));
						}
						Volume.Cells[x + Volume.Size.X * (y + Volume.Size.Y * z)] = FMath::Sqrt(Near) * (FMath::Abs(Seen) > UE_TWO_PI ? -1.f : 1.f);
					}
				}
			}
		});
		for (FPoint& P : S.Points)
		{
			for (const FVolume& V : S.Volumes)
			{
				P.Already.Add(FMath::Max(0.f, -V.At(P.Bind)));
			}
		}
	}
	return true;
#else
	return false;
#endif
}

void FClipProbe::Pose(FSubject& S) const
{
	const USkeletalMeshComponent* Mesh = S.Actor->Mesh;
	TArray<FTransform> Skin;
	Skin.SetNum(S.Bind.Num());
	for (int32 i = 0; i < Skin.Num(); ++i)
	{
		Skin[i] = S.Bind[i].Inverse() * Mesh->GetBoneTransform(i);
	}
	S.Now.SetNum(S.Points.Num());
	for (int32 i = 0; i < S.Points.Num(); ++i)
	{
		const FPoint& P = S.Points[i];
		FVector At = FVector::ZeroVector;
		for (int32 k = 0; k < 4; ++k)
		{
			if (P.Weights[k] > 0.f)
			{
				At += Skin[P.Bones[k]].TransformPosition(FVector(P.Bind)) * P.Weights[k];
			}
		}
		S.Now[i] = At;
	}
	S.ToBind.SetNum(S.PartBone.Num());
	for (int32 p = 0; p < S.PartBone.Num(); ++p)
	{
		S.ToBind[p] = Skin[S.PartBone[p]].Inverse();
	}
}

void FClipProbe::Note(const FString& What, float Depth)
{
	FTrouble& T = Troubles.FindOrAdd(What);
	T.Worst = FMath::Max(T.Worst, Depth);
	T.Seen += Depth > 4.f;
	T.Sum += Depth;
}

void FClipProbe::Look()
{
	++Looks;
	for (FSubject& S : Subjects)
	{
		if (!S.Actor.IsValid())
		{
			return;
		}
		Pose(S);
	}
	FSubject& Me = Subjects[0];
	const UAnimalSpecies& Mine = *Me.Actor->Species;
	const int32 N = Mine.Parts.Num();
	TArray<float> Under;
	Under.Init(0.f, N);
	TArray<float> Own;
	Own.Init(0.f, N * N);
	const int32 M = Subjects.Num() > 1 ? Subjects[1].Actor->Species->Parts.Num() : 0;
	TArray<float> Other;
	Other.Init(0.f, N * M);
	for (int32 i = 0; i < Me.Points.Num(); ++i)
	{
		const FPoint& P = Me.Points[i];
		const FVector& At = Me.Now[i];
		Under[P.Part] = FMath::Max<float>(Under[P.Part], -At.Z);
		for (int32 p = 0; p < N; ++p)
		{
			if (p != P.Part)
			{
				const float Deep = -Me.Volumes[p].At(FVector3f(Me.ToBind[p].TransformPosition(At))) - P.Already[p];
				float& Worst = Own[P.Part * N + p];
				Worst = FMath::Max(Worst, Deep);
			}
		}
		for (int32 p = 0; p < M; ++p)
		{
			float& Worst = Other[P.Part * M + p];
			Worst = FMath::Max(Worst, -Subjects[1].Volumes[p].At(FVector3f(Subjects[1].ToBind[p].TransformPosition(At))));
		}
	}
	float Most[3] = {};
	for (int32 a = 0; a < N; ++a)
	{
		const FString Name = Mine.Parts[a].Bone.ToString();
		if (Under[a] > 0.5f)
		{
			Note(Name + TEXT(" under the ground"), Under[a]);
			Most[0] = FMath::Max(Most[0], Under[a]);
		}
		for (int32 b = 0; b < N; ++b)
		{
			// Skin that joins two neighbours folds at the joint; that is what skin does.
			const bool bJoined = Mine.Parts[a].Parent == Mine.Parts[b].Bone || Mine.Parts[b].Parent == Mine.Parts[a].Bone;
			const float Deep = Own[a * N + b] - (bJoined ? 10.f : 2.f);
			if (Deep > 0.5f)
			{
				Note(Name + TEXT(" in its own ") + Mine.Parts[b].Bone.ToString(), Deep);
				Most[1] = FMath::Max(Most[1], Deep);
			}
		}
		for (int32 b = 0; b < M; ++b)
		{
			if (Other[a * M + b] > 0.5f)
			{
				Note(Name + TEXT(" in the other's ") + Subjects[1].Actor->Species->Parts[b].Bone.ToString(), Other[a * M + b]);
				Most[2] = FMath::Max(Most[2], Other[a * M + b]);
			}
		}
	}
	FScore* Scores[3] = { &Ground, &Self, &Foe };
	for (int32 k = 0; k < 3; ++k)
	{
		Scores[k]->Depth = FMath::Max(Scores[k]->Depth, Most[k]);
		Bad[k] += Most[k] > 4.f;
		Scores[k]->Share = float(Bad[k]) / Looks;
	}
}

TArray<FString> FClipProbe::Report(int32 Lines, float Least)
{
	Troubles.ValueSort([](const FTrouble& A, const FTrouble& B) { return A.Sum > B.Sum; });
	TArray<FString> Out;
	for (const TPair<FString, FTrouble>& T : Troubles)
	{
		if (T.Value.Worst >= Least && Out.Num() < Lines)
		{
			Out.Add(FString::Printf(TEXT("%s: %.0f cm at worst, %.0f%% of the time over 4"), *T.Key, T.Value.Worst, 100.f * T.Value.Seen / FMath::Max(Looks, 1)));
		}
	}
	Troubles.Reset();
	Looks = 0;
	FMemory::Memzero(Bad);
	Ground = Self = Foe = FScore();
	return Out;
}

FString FClipProbe::FitReport() const
{
	FString Out;
	const FSubject& S = Subjects[0];
	const UAnimalSpecies& Species = *S.Actor->Species;
	for (int32 p = 0; p < Species.Parts.Num(); ++p)
	{
		const FAnimalPart& Part = Species.Parts[p];
		const FTransform ToPart = (Part.PartInBone * S.Bind[S.PartBone[p]]).Inverse();
		float Most = 0.f;
		FVector Where = FVector::ZeroVector;
		for (const FPoint& P : S.Points)
		{
			if (P.Part != p)
			{
				continue;
			}
			// Nobody minds skin that a neighbour's shape covers.
			float Gap = 1e9f;
			for (int32 q = 0; q < Species.Parts.Num(); ++q)
			{
				const FTransform To = (Species.Parts[q].PartInBone * S.Bind[S.PartBone[q]]).Inverse();
				const FVector L = To.TransformPosition(FVector(P.Bind));
				for (const FAnimalShape& Shape : Species.Parts[q].Shapes)
				{
					Gap = FMath::Min<float>(Gap, FMath::PointDistToSegment(L, Shape.From, Shape.To) - Shape.Radius);
				}
			}
			if (Gap > Most)
			{
				Most = Gap;
				Where = ToPart.TransformPosition(FVector(P.Bind));
			}
		}
		Out += FString::Printf(TEXT("%s%s +%.0f at (%.0f %.0f %.0f)"), p ? TEXT(", ") : TEXT(""), *Part.Bone.ToString(), Most, Where.X, Where.Y, Where.Z);
	}
	return Out;
}
