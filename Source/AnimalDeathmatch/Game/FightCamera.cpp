#include "Game/FightCamera.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "UnrealClient.h"
#include "Camera/CameraComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Data/AnimalSpecies.h"
#include "Engine/World.h"
#include "Game/AnimalFighter.h"
#include "Game/FightDirector.h"
#include "Game/FightEffects.h"
#include "Kismet/GameplayStatics.h"

AFightCamera::AFightCamera()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickGroup = TG_PostPhysics;
	GetCameraComponent()->bConstrainAspectRatio = false;
	Fill = CreateDefaultSubobject<UDirectionalLightComponent>(TEXT("Fill"));
	Fill->SetupAttachment(GetCameraComponent());
	Fill->SetRelativeRotation(FRotator(-14, 26, 0));
	Fill->SetMobility(EComponentMobility::Movable);
	Fill->Intensity = 1.5f;
	Fill->LightColor = FColor(255, 233, 208);
	Fill->CastShadows = false;
	Fill->bAtmosphereSunLight = false;
	Fill->VolumetricScatteringIntensity = 0.f;
	Fill->ForwardShadingPriority = -1;
}

void AFightCamera::Follow(AFightDirector* InDirector, AFightEffects* InEffects)
{
	Director = InDirector;
	Effects = InEffects;
	Orbit = Aloof = Finale = ShiftX = 0.f;
	bPlaced = false; // A new fight is framed afresh, whichever way the last one ended.
	Emphasis = Shake = 0.f;
	Director->OnFightEvent.AddWeakLambda(this, [this](const FFightEvent& E)
	{
		if (E.IsBlow() && E.Type != EFightEvent::Ground)
		{
			Punch(E.Position, E.Weight() * 0.8f);
		}
	});
}

void AFightCamera::Punch(const FVector& At, float Power)
{
	if (Power > Emphasis)
	{
		Focus = At;
	}
	Emphasis = FMath::Max(Emphasis, Power);
	Shake = FMath::Max(Shake, Power * 0.7f);
}

void AFightCamera::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Director || Director->View.NumAnimals == 0)
	{
		return;
	}
	Age += DeltaSeconds;
	Emphasis = FMath::Max(0.f, Emphasis - DeltaSeconds * 1.5f);
	Shake = FMath::Max(0.f, Shake - DeltaSeconds * 2.2f);
	if (!bPlaced)
	{
		bPlaced = true;
		Frame(1.f, 1.f);
		return;
	}
	Frame(1.f - FMath::Exp(-DeltaSeconds * 5.5f), 1.f - FMath::Exp(-DeltaSeconds * 3.2f));
	LookInside();
	Reel(DeltaSeconds);
}

/** Points that must stay in shot: noses, backs, hips, hands and feet; tails count
    for less, so a crocodile does not push the camera into the next jungle. */
void AFightCamera::Marks(TArray<FMark>& Out) const
{
	for (int32 i = 0; i < Director->View.NumAnimals; ++i)
	{
		const UAnimalSpecies& S = *Director->Fighters[i]->Species;
		const FAnimalView& A = Director->View.Animals[i];
		int32 TailLink = 0;
		const float Rush = FMath::GetMappedRangeValueClamped(FVector2f(300.f, 600.f), FVector2f(0.f, 0.22f), float(A.Velocity.Size2D()));
		const FVector Ahead(A.Velocity.X * Rush, A.Velocity.Y * Rush, 0);
		for (int32 p = 0; p < A.Parts.Num(); ++p)
		{
			const FAnimalPart& Part = S.Parts[p];
			const bool bTail = Part.Group == EAnimalGroup::Tail;
			if (bTail && ++TailLink > 2)
			{
				continue;
			}
			const float R = Part.Shapes[0].Radius * (bTail ? 0.4f : 0.9f);
			Out.Add({ A.Parts[p].Frame.GetLocation(), R });
			// A wolf at full stretch covers a metre while the camera makes up its mind: leave room ahead of it.
			if (Rush > 0.f)
			{
				Out.Add({ A.Parts[p].Frame.GetLocation() + Ahead, R, true });
			}
			for (const FAnimalShape& Shape : Part.Shapes)
			{
				Out.Add({ A.Parts[p].Frame.TransformPosition(Shape.To), R });
			}
		}
	}
}

void AFightCamera::Frame(float Weight, float Slow)
{
	const FFightView& View = Director->View;
	const FVector A = View.Animals[0].Center;
	const FVector B = View.NumAnimals > 1 ? View.Animals[1].Center : A + FVector(100, 0, 0);
	FVector Line = B - A;
	Line.Z = 0;
	// Yaw is the direction from the pivot out to the camera, before the lean.
	if (Line.Size() > 70.0)
	{
		// Square to the fighters, on whichever side the camera already is.
		float Want = FMath::Atan2(Line.Y, Line.X) + UE_HALF_PI;
		Side = 1.f;
		if (Weight < 1.f && FMath::Abs(FMath::UnwindRadians(Want - Yaw)) > UE_HALF_PI)
		{
			Want += UE_PI;
			Side = -1.f;
		}
		Yaw = Weight >= 1.f ? Want : FMath::UnwindRadians(Yaw + FMath::UnwindRadians(Want - Yaw) * Slow);
	}
	Swung = Weight >= 1.f ? Side : FMath::Lerp(Swung, Side, Slow);
	Director->ScreenRight = FVector(FMath::Sin(Yaw), -FMath::Cos(Yaw), 0);

	const float Turned = Yaw - FMath::DegreesToRadians(ThreeQuarter) * Swung - Orbit + Finale * 0.42f;
	const FVector Back(FMath::Cos(Turned), FMath::Sin(Turned), 0);
	const FVector Right(FMath::Sin(Turned), -FMath::Cos(Turned), 0);
	TArray<FMark> Points;
	Marks(Points);
	FBox Extent(ForceInit);
	for (const FMark& M : Points)
	{
		const FVector V(M.At | Right, M.At | Back, M.At.Z);
		Extent += FBox(V - FVector(M.Radius), V + FVector(M.Radius));
	}
	const FVector Middle = Extent.GetCenter();
	FVector NewPivot = Right * Middle.X + Back * Middle.Y;
	NewPivot.Z = Pivot.Z;
	Pivot = FMath::Lerp(Pivot, NewPivot, Weight);

	// Nearest distance at which every point still fits. The ground is planted low in
	// the frame, so spare height goes above the fighters; when one rears up the view
	// climbs, and backs off until the other one's feet are still in it.
	const float TanV = FMath::Tan(FMath::DegreesToRadians(Lens * 0.5f));
	// The engine keeps the height of the picture and cuts the sides of a window that is narrower than 16:9.
	const FIntPoint Window = GEngine && GEngine->GameViewport && GEngine->GameViewport->Viewport ? GEngine->GameViewport->Viewport->GetSizeXY() : FIntPoint::ZeroValue;
	const float TanH = TanV * (Window.X > 0 && Window.Y > 0 ? FMath::Clamp(float(Window.X) / Window.Y, 1.f, 16.f / 9.f) : 16.f / 9.f);
	float Need = MinDistance + Aloof;
	for (const FMark& M : Points)
	{
		const FVector Q = M.At - Pivot;
		Need = FMath::Max(Need, (FMath::Abs(Q | Right) + M.Radius) / (TanH * Room.X) + (Q | Back));
		Need = FMath::Max(Need, (M.At.Z + M.Radius) / (TanV * (Room.Y + Room.Z)) + (Q | Back));
	}
	float Aim = Pivot.Z;
	for (int32 Pass = 0; Pass < 4; ++Pass)
	{
		Need = FMath::Min(Need, MaxDistance);
		Aim = TanV * Need * Room.Z * 0.94f;
		for (const FMark& M : Points)
		{
			Aim = FMath::Max(Aim, M.At.Z + M.Radius - TanV * (Need - ((M.At - Pivot) | Back)) * Room.Y);
		}
		Aim = FMath::Clamp(Aim, 80.f, 400.f);
		for (const FMark& M : Points)
		{
			Need = FMath::Max(Need, (Aim - M.At.Z + M.Radius) / (TanV * 0.95f) + ((M.At - Pivot) | Back));
		}
	}
	Need = FMath::Min(Need, MaxDistance);
	Pivot.Z = FMath::Lerp(Pivot.Z, Aim, Weight);
	// Pull back quickly so nobody is cut off, creep in slowly.
	Distance = FMath::Lerp(Distance, Need, Weight >= 1.f || Need > Distance ? Weight : Slow * 1.1f);

	const float Drama = FMath::Clamp(Emphasis, 0.f, 1.f) * LeanIn + Finale * 0.16f;
	const FVector Look = FMath::Lerp(Pivot, Focus, Emphasis > 0.f ? FMath::Clamp(Emphasis * 0.4f, 0.f, 0.5f) : 0.f);
	// Whatever the smoothing and the lean-in would like, nobody is cut off.
	float Least = 0.f;
	for (const FMark& M : Points)
	{
		const FVector Q = M.At - Look;
		Least = FMath::Max(Least, FMath::Max((FMath::Abs(Q | Right) + M.Radius) / (TanH * 0.97f), (FMath::Abs(Q.Z) + M.Radius) / (TanV * 0.95f)) + (Q | Back));
	}
	Closest = Weight >= 1.f || Least < Closest ? FMath::Lerp(Closest, Least, Weight) : FMath::Lerp(Closest, Least, FMath::Min(1.f, Weight * 5.f));
	FVector Eye = Look + Back * FMath::Max(Distance * (1.f - Drama), FMath::Min(Closest, MaxDistance));
	Eye.Z = FMath::Max<double>(Height, Look.Z + 22.0);
	const float K = FMath::Pow(Shake, 1.6f) * 14.f * ShakeScale;
	const FVector Jolt = Right * FMath::PerlinNoise1D(Age * 21.f) * K + FVector::UpVector * FMath::PerlinNoise1D(Age * 21.f + 91.f) * K;
	const FVector Aside = Right * -ShiftX * FVector::Dist(Eye, Look) * TanH;
	SetActorLocationAndRotation(Eye + Jolt + Aside, (Look - FVector(0, 0, 5) - Eye).Rotation());

	ClearView();

	// The engine's field of view is horizontal at 16:9; ours is vertical.
	const float Vertical = FMath::DegreesToRadians(Lens - Emphasis * 3.f);
	GetCameraComponent()->SetFieldOfView(FMath::RadiansToDegrees(2.f * FMath::Atan(FMath::Tan(Vertical * 0.5f) * 16.f / 9.f)));
	const FTransform Lensed = GetActorTransform();
	Shown = FBox2D(ForceInit);
	for (const FMark& M : Points)
	{
		if (M.bLead)
		{
			continue;
		}
		const FVector V = Lensed.InverseTransformPosition(M.At);
		const FVector2D At(V.Y / (V.X * TanH), V.Z / (V.X * TanV));
		const FVector2D R(M.Radius / (V.X * TanH), M.Radius / (V.X * TanV));
		Shown += FBox2D(At - R, At + R);
	}
}

FVector AFightCamera::OutOfFlesh(FVector Eye) const
{
	constexpr float Fur = 14.f; // Hair, and a little air.
	for (int32 Pass = 0; Pass < 4; ++Pass)
	{
		float Worst = 0.f;
		FVector Out = FVector::ZeroVector;
		for (int32 i = 0; i < 2 && i < Director->View.NumAnimals && Director->Fighters[i]; ++i)
		{
			const TArray<FAnimalPart>& Parts = Director->Fighters[i]->Species->Parts;
			const TArray<FPartView>& Seen = Director->View.Animals[i].Parts;
			for (int32 p = 0; p < Parts.Num() && p < Seen.Num(); ++p)
			{
				for (int32 s = 0; s < Parts[p].NumSolid(); ++s)
				{
					const FAnimalShape& C = Parts[p].Solid(s);
					const FVector Near = FMath::ClosestPointOnSegment(Eye, Seen[p].Frame.TransformPosition(C.From), Seen[p].Frame.TransformPosition(C.To));
					const float Deep = C.Radius + Fur - FVector::Dist(Eye, Near);
					if (Deep > Worst)
					{
						Worst = Deep;
						Out = (Eye - Near).GetSafeNormal(UE_SMALL_NUMBER, FVector::UpVector);
					}
				}
			}
		}
		if (Worst <= 0.f)
		{
			break;
		}
		Eye += Out * (Worst + 1.f);
		Eye.Z = FMath::Max(Eye.Z, 30.0);
	}
	return Eye;
}

float AFightCamera::PixelsPerCm(float Away) const
{
	const FIntPoint Size = GEngine && GEngine->GameViewport && GEngine->GameViewport->Viewport ? GEngine->GameViewport->Viewport->GetSizeXY() : FIntPoint(1920, 1080);
	return Size.Y / (2.f * FMath::Max(Away, 10.f) * FMath::Tan(FMath::DegreesToRadians(Lens * 0.5f)));
}

/** While a bone is on show the lens goes right up to it, on the side it was already
    watching from, and drifts a little so the break has depth. */
void AFightCamera::LookInside()
{
	const float K = Effects ? Effects->CloseUp() : 0.f;
	if (K <= 0.001f)
	{
		return;
	}
	const FVector At = Effects->Focus();
	FVector From = GetActorLocation() - At;
	From.Z = FMath::Clamp(From.Z, 15.0, 70.0);
	const FVector Away = From.GetSafeNormal().RotateAngleAxisRad(Effects->Swing() + 0.10f - Effects->XrayAge() * 0.16f, FVector::UpVector);
	FVector Eye = At + Away * Effects->Radius() * (3.9f - Effects->XrayAge() * 0.32f);
	Eye.Z = FMath::Max(Eye.Z, 30.0);
	const FTransform There((At - Eye).ToOrientationQuat(), Eye);
	FTransform Here = GetActorTransform();
	Here.BlendWith(There, K);
	const FVector Clear = OutOfFlesh(Here.GetLocation());
	if (!Clear.Equals(Here.GetLocation(), 0.1))
	{
		Here.SetLocation(Clear);
		Here.SetRotation(FQuat::Slerp(Here.GetRotation(), (At - Clear).ToOrientationQuat(), K));
	}
	SetActorTransform(Here);
	Swallowed += !OutOfFlesh(Clear).Equals(Clear, 13.0); // Past the fur and into the skin.
	const float Vertical = FMath::DegreesToRadians(34.f);
	const float Close = FMath::RadiansToDegrees(2.f * FMath::Atan(FMath::Tan(Vertical * 0.5f) * 16.f / 9.f));
	GetCameraComponent()->SetFieldOfView(FMath::Lerp(GetCameraComponent()->FieldOfView, Close, K));
}

/** The player's own concussion, and only that, gets at the lens. */
void AFightCamera::Reel(float Dt)
{
	const FAnimalView& Me = Director->View.Animals[0];
	const float Want = Effects && Effects->bCinematic && !Me.bDead ? Me.Reeling : 0.f;
	Daze = FMath::FInterpConstantTo(Daze, Want, Dt, 1.6f);
	FPostProcessSettings& P = GetCameraComponent()->PostProcessSettings;
	P.bOverride_SceneFringeIntensity = P.bOverride_VignetteIntensity = P.bOverride_ColorSaturation = Daze > 0.01f;
	P.SceneFringeIntensity = Daze * 4.f;
	// It can last half a minute: felt all the time, but nobody may lose sight of the fight.
	P.VignetteIntensity = 0.35f + Daze * 0.22f;
	P.ColorSaturation = FVector4(1, 1, 1, 1.f - Daze * 0.28f);
}

/** The low wall round the arena must never stand between the lens and the fight.
    The camera is free to back out over it; whatever part is in the way goes. */
void AFightCamera::ClearView()
{
	if (Scenery.IsEmpty())
	{
		TArray<AActor*> Found;
		UGameplayStatics::GetAllActorsWithTag(this, TEXT("Scenery"), Found);
		for (AActor* A : Found)
		{
			Scenery.Add(A);
		}
	}
	const FVector2D Eye(GetActorLocation());
	const FVector2D Look(Pivot);
	for (const TWeakObjectPtr<AActor>& Weak : Scenery)
	{
		if (AActor* A = Weak.Get())
		{
			const FVector2D At(A->GetActorLocation());
			const FVector2D Way = (Look - Eye).GetSafeNormal();
			const double Ahead = (At - Eye) | Way;
			// Wider the further it is, like the view itself.
			const bool bInWay = Ahead > -300.0 && Ahead < FVector2D::Distance(Eye, Look) * 0.75 && FMath::Abs((At - Eye) ^ Way) < 320.0 + FMath::Max(Ahead, 0.0) * 0.7;
			A->SetActorHiddenInGame(bInWay);
		}
	}
}
