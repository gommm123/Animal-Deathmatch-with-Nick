#include "Game/BodyPaint.h"
#include "Data/AnimalSpecies.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/Texture2D.h"
#include "Misc/App.h"
#include "TextureResource.h"
#include "Sim/FightTypes.h"

namespace
{
	uint8& Channel(FColor& C, EPaint What)
	{
		switch (What)
		{
		case EPaint::Blood: return C.R;
		case EPaint::Bruise: return C.G;
		case EPaint::Torn: return C.B;
		default: return C.A;
		}
	}
}

void FBodyPaint::Setup(const UAnimalSpecies& InSpecies)
{
	Species = &InSpecies;
	const FReferenceSkeleton& Skeleton = Species->Mesh->GetRefSkeleton();
	TArray<FTransform> Bones = Skeleton.GetRefBonePose();
	for (int32 i = 1; i < Bones.Num(); ++i)
	{
		Bones[i] = Bones[i] * Bones[Skeleton.GetParentIndex(i)];
	}
	FBox Box(ForceInit);
	for (const FAnimalPart& P : Species->Parts)
	{
		FTransform Pose = P.PartInBone * Bones[Skeleton.FindBoneIndex(P.Bone)];
		Pose.SetScale3D(FVector::OneVector);
		PartToMesh.Add(Pose);
		for (const FAnimalShape& S : P.Shapes)
		{
			for (const FVector& End : { S.From, S.To })
			{
				Box += FBox::BuildAABB(Pose.TransformPosition(End), FVector(S.Radius + 28.f));
			}
		}
	}
	Lo = Box.Min;
	const FVector Size = Box.GetSize();
	Cell = FMath::Max(2.4f, float(Size.GetMax()) / 240.f);
	Slices = FMath::CeilToInt(Size.X / Cell) + 1;
	Wide = FMath::CeilToInt(Size.Y / Cell) + 1;
	High = FMath::CeilToInt(Size.Z / Cell) + 1;
	Columns = FMath::CeilToInt(FMath::Sqrt(float(Slices) * High / Wide));
	const int32 Rows = FMath::DivideAndRoundUp(Slices, Columns);
	Cells.Init(FColor(0, 0, 0, 0), Columns * Wide * Rows * High);
	Dirty.Init(true, Slices);
	UTexture2D* T = UTexture2D::CreateTransient(Columns * Wide, Rows * High, PF_B8G8R8A8);
	T->SRGB = false;
	T->Filter = TF_Bilinear;
	T->AddressX = T->AddressY = TA_Clamp;
	T->NeverStream = true;
	T->UpdateResource();
	Picture.Reset(T);
	Send();
}

void FBodyPaint::Stamp(const FVector& At, float Radius, float Amount, EPaint What)
{
	const FVector C = (At - Lo) / Cell - FVector(0.5);
	const float R = FMath::Max(Radius / Cell, 0.8f);
	const FIntVector Most(Slices - 1, Wide - 1, High - 1);
	FIntVector A, B;
	for (int32 i = 0; i < 3; ++i)
	{
		A[i] = FMath::Clamp(FMath::CeilToInt(C[i] - R), 0, Most[i]);
		B[i] = FMath::Clamp(FMath::FloorToInt(C[i] + R), 0, Most[i]);
	}
	for (int32 x = A.X; x <= B.X; ++x)
	{
		for (int32 z = A.Z; z <= B.Z; ++z)
		{
			for (int32 y = A.Y; y <= B.Y; ++y)
			{
				const float D = FVector::Dist(FVector(x, y, z), C) / R;
				if (D >= 1.f)
				{
					continue;
				}
				uint8& Value = Channel(Cells[Index(x, y, z)], What);
				const float Full = 0.92f * 255.f;
				Value = static_cast<uint8>(FMath::Max<float>(Value, FMath::Min(Value + Amount * (1.f - D * D) * 255.f, Full)));
			}
		}
		Dirty[x] = true;
	}
}

void FBodyPaint::Smear(const FVector& From, const FVector& To, float Radius, float Amount, EPaint What)
{
	const int32 N = FMath::Max(1, FMath::CeilToInt(FVector::Dist(From, To) / (Radius * 0.7f)));
	for (int32 i = 0; i <= N; ++i)
	{
		const float K = float(i) / N;
		Stamp(FMath::Lerp(From, To, K), Radius * FMath::Lerp(1.f, 0.7f, K), Amount, What);
	}
}

void FBodyPaint::Swell(const FVector& At, float Radius, float Amount)
{
	Swellings.Add({ At, Radius, Amount, 0.f });
}

void FBodyPaint::RunFrom(int32 Part, const FVector& Local, float Reach, float Width)
{
	const FAnimalShape& S = Species->Parts[Part].Shapes[0];
	Runs.Add({ Part, Local, S.From, S.To, Reach, Width, 0.f, Between(10.f, 22.f), Between(0.f, 1.f) * UE_TWO_PI });
	if (Runs.Num() > 40)
	{
		Runs.RemoveAt(0);
	}
}

float FBodyPaint::Read(const FVector& At, EPaint What) const
{
	const FVector C = (At - Lo) / Cell;
	const int32 X = FMath::FloorToInt(C.X), Y = FMath::FloorToInt(C.Y), Z = FMath::FloorToInt(C.Z);
	if (X < 0 || Y < 0 || Z < 0 || X >= Slices || Y >= Wide || Z >= High)
	{
		return 0.f;
	}
	FColor Here = Cells[Index(X, Y, Z)];
	return Channel(Here, What) / 255.f;
}

float FBodyPaint::Covered(EPaint What) const
{
	int32 N = 0;
	for (FColor C : Cells)
	{
		N += Channel(C, What) > 50;
	}
	return float(N) / Cells.Num();
}

bool FBodyPaint::Flow(FRun& R, float Dt, const FAnimalView& Animal)
{
	const FQuat Turn = Animal.Parts[R.Part].Frame.GetRotation();
	const FVector Down = Turn.UnrotateVector(FVector::DownVector);
	FVector Core = FMath::ClosestPointOnSegment(R.At, R.A, R.B);
	const FVector Out = R.At - Core;
	const float Radius = FMath::Max<float>(Out.Size(), 3.f);
	// A wound can sit almost on the bone line, where "outward" means nothing.
	const FVector N = Out.Size() > 0.1 ? Out.GetSafeNormal() : Turn.UnrotateVector(FVector::ForwardVector);
	const FVector Slide = FVector::VectorPlaneProject(Down, N);
	if (Slide.Size() < 0.25) // Nowhere further down to go: it drips off here.
	{
		return false;
	}
	R.Sway += Dt * 5.f;
	const FVector Go = (Slide.GetSafeNormal() + (N ^ Slide).GetSafeNormal() * FMath::Sin(R.Sway) * 0.3) * R.Pace * Dt;
	R.At += Go;
	Core = FMath::ClosestPointOnSegment(R.At, R.A, R.B);
	R.At = Core + (R.At - Core).GetSafeNormal(UE_SMALL_NUMBER, N) * Radius;
	R.Left -= Go.Size();
	R.Since += Go.Size();
	if (R.Since > Cell * 0.8f)
	{
		R.Since = 0.f;
		Stamp(ToMesh(R.Part, R.At), R.Width, 0.8f);
	}
	return R.Left > 0.f;
}

void FBodyPaint::Step(float Dt, const FAnimalView& Animal)
{
	if (Animal.Parts.Num() != PartToMesh.Num())
	{
		return;
	}
	for (int32 i = Swellings.Num() - 1; i >= 0; --i)
	{
		FSwelling& S = Swellings[i];
		S.Wait -= Dt;
		if (S.Wait <= 0.f)
		{
			S.Wait = 0.25f;
			const float Add = FMath::Min(0.09f, S.Left);
			Stamp(S.At, S.Radius, Add, EPaint::Swollen);
			S.Left -= Add;
			if (S.Left <= 0.f)
			{
				Swellings.RemoveAt(i);
			}
		}
	}
	for (int32 i = Runs.Num() - 1; i >= 0; --i)
	{
		if (!Flow(Runs[i], Dt, Animal))
		{
			Runs.RemoveAt(i);
		}
	}
	Wait -= Dt;
	if (Wait <= 0.f && Dirty.Contains(true))
	{
		Wait = 0.05f;
		Send();
	}
}

void FBodyPaint::Send()
{
	// With nothing to draw on (a test without a window) the engine drops the update
	// and never gives the copy back.
	if (!FApp::CanEverRender() || !Picture->GetResource() || !Picture->GetResource()->GetTexture2DResource())
	{
		Dirty.Init(false, Slices);
		return;
	}
	TArray<FUpdateTextureRegion2D>* Regions = new TArray<FUpdateTextureRegion2D>();
	for (int32 x = 0; x < Slices; ++x)
	{
		if (Dirty[x])
		{
			Dirty[x] = false;
			const int32 U = (x % Columns) * Wide, V = (x / Columns) * High;
			Regions->Add(FUpdateTextureRegion2D(U, V, U, V, Wide, High));
		}
	}
	const int32 Pitch = Picture->GetSizeX() * 4;
	uint8* Copy = static_cast<uint8*>(FMemory::Malloc(Cells.Num() * 4));
	FMemory::Memcpy(Copy, Cells.GetData(), Cells.Num() * 4);
	Picture->UpdateTextureRegions(0, Regions->Num(), Regions->GetData(), Pitch, 4, Copy, [Regions](uint8* Data, const FUpdateTextureRegion2D*)
	{
		FMemory::Free(Data);
		delete Regions;
	});
}
