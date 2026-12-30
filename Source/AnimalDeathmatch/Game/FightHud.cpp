#include "Game/FightHud.h"
#include "CanvasItem.h"
#include "Data/AnimalSpecies.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/Font.h"
#include "Game/AnimalFighter.h"
#include "Game/AnimalGameMode.h"
#include "Game/AnimalPlayerController.h"
#include "Game/FightDirector.h"
#include "Game/FightEffects.h"
#include "Game/FightMatch.h"
#include "Game/FightSession.h"
#include "Game/AnimalSettings.h"
#include "Game/MoveList.h"
#include "RenderResource.h"
#include "Sim/AnimalActions.h"
#include "Fonts/SlateFontInfo.h"
#include "Misc/App.h"
#include "UObject/ConstructorHelpers.h"

namespace
{
	const FVector2D Chart(176, 116);
	const FLinearColor Ink(0.012f, 0.012f, 0.016f, 1.f);

	FLinearColor Hex(const TCHAR* Text) { return FLinearColor(FColor::FromHex(Text)); }

	/** The Godot game's own injury colours. */
	FLinearColor Tint(float D)
	{
		static const FLinearColor Sound = Hex(TEXT("9ed08f")), Hurt = Hex(TEXT("ffcf45")), Bad = Hex(TEXT("e8402c")), Ruined = Hex(TEXT("4a1018"));
		FLinearColor C = FMath::Lerp(Sound, Hurt, FMath::Clamp(D * 3.f, 0.f, 1.f));
		C = FMath::Lerp(C, Bad, FMath::Clamp((D - 0.3f) * 2.6f, 0.f, 1.f));
		return FMath::Lerp(C, Ruined, FMath::Clamp((D - 0.72f) * 3.4f, 0.f, 1.f));
	}

	int32 Depth(const FAnimalPart& P)
	{
		const bool bLimb = P.Group == EAnimalGroup::Arm || P.Group == EAnimalGroup::Leg;
		return P.Side == EAnimalSide::Left ? 0 : bLimb ? 2 : 1;
	}
}

void AFightHud::DrawHUD()
{
	Super::DrawHUD();
	const AAnimalGameMode* Mode = GetWorld()->GetAuthGameMode<AAnimalGameMode>();
	AFightDirector* Director = Mode ? Mode->Director.Get() : nullptr;
	const AFightMatch* Match = Mode ? Mode->Match.Get() : nullptr;
	const AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(GetOwningPlayerController());
	if (!Canvas)
	{
		return;
	}
	if (Mode && (Mode->Screen() == EAnimalScreen::Title || Mode->Screen() == EAnimalScreen::Select))
	{
		return; // The menus draw themselves.
	}
	const float Scale = Canvas->ClipY / 900.f;
	if (Director && Director != Heard)
	{
		Heard = Director;
		for (int32 i = 0; i < 2; ++i)
		{
			Seen[i] = Director->Fighters[i] ? Director->Fighters[i]->Species : nullptr;
			Flash[i].Init(0.f, Seen[i] ? Seen[i]->Parts.Num() : 0);
		}
		Director->OnFightEvent.AddWeakLambda(this, [this](const FFightEvent& E)
		{
			if (E.IsBlow() && Flash[E.Victim].IsValidIndex(E.VictimPart))
			{
				Flash[E.Victim][E.VictimPart] = 1.f;
			}
		});
	}
	for (TArray<float>& Each : Flash)
	{
		for (float& F : Each)
		{
			F = FMath::Max(0.f, F - float(FApp::GetDeltaTime()) * 2.f);
		}
	}
	if (Match && Match->Stage() == EMatchStage::Result && Seen[0] && Seen[1])
	{
		Result(*Match, *Seen[0], *Seen[1], Scale);
		return;
	}
	if (Director)
	{
		for (int32 i = 0; i < Director->View.NumAnimals; ++i)
		{
			const float X = i == 0 ? 24.f * Scale : Canvas->ClipX - (24.f + Chart.X) * Scale;
			Silhouette(*Director->Fighters[i]->Species, Director->View.Animals[i], FVector2D(X, 24.f * Scale), i == 1, Scale);
			if (Match && !Match->IsPractice())
			{
				Tally(*Match, i, FVector2D(X, (34.f + Chart.Y) * Scale), Scale);
			}
		}
	}
	const bool bLooking = Mode->Effects && Mode->Effects->CloseUp() > 0.5f; // Nothing is written over a breaking bone.
	if (Match && !(bLooking && Match->Stage() == EMatchStage::Fight))
	{
		Banner(*Match, Director, Scale);
	}
	if (Director && Director->View.NumAnimals && Player && !bLooking && !Player->HasScreen())
	{
		const bool bFighting = !Match || Match->Stage() == EMatchStage::Fight || Match->Stage() == EMatchStage::Intro;
		const FAnimalView* Both = Director->View.Animals;
		const bool bHeld = Both[0].bGripping || Both[0].bHolding || Both[1].bGripping || Both[1].bHolding; // The prompt goes first.
		if (Match && Player->AreLabelsShown() && bFighting && !bHeld)
		{
			Labels(*Director, Scale);
		}
		if (Player->IsHelpShown())
		{
			Guide(*Director, Scale);
		}
		if (Match && Match->IsPractice())
		{
			Moves(*Director, Scale);
		}
		if (Match && Player->IsRestartAsked())
		{
			Ink(TEXT("F5 AGAIN TO START THE MATCH OVER"), FVector2D(Canvas->ClipX * 0.5f, 200.f * Scale), 26, Hex(TEXT("f6e7c1")), Scale, false);
		}
		if (bFighting && !(Match && Match->Stage() == EMatchStage::Intro))
		{
			Prompt(*Director, Scale);
		}
	}
	if (Director && Player && Player->IsDebugShown())
	{
		Debug(*Director, Scale);
	}
}

AFightHud::AFightHud()
{
	Letters = ConstructorHelpers::FObjectFinder<UFont>(TEXT("/Engine/EngineFonts/Roboto.Roboto")).Object;
}

void AFightHud::Ink(const FString& Text, FVector2D At, float Size, const FLinearColor& Color, float Scale, bool bHeavy)
{
	const FSlateFontInfo Font(Letters, FMath::Max(6, FMath::RoundToInt(Size * Scale * 0.75f)), TEXT("Bold"));
	const float Edge = FMath::Max(1.f, Size * Scale * (bHeavy ? 0.055f : 0.075f));
	auto Draw = [&](FVector2D Offset, const FLinearColor& Tone)
	{
		FCanvasTextItem Item(At + Offset, FText::FromString(Text), Font, Tone);
		Item.Font = Letters; // Tells the canvas to draw from outlines, not from a fixed-size sheet.
		Item.bCentreX = Item.bCentreY = true;
		Canvas->DrawItem(Item);
	};
	for (int32 i = 0; i < 12; ++i)
	{
		const float T = UE_TWO_PI * i / 12;
		Draw(FVector2D(FMath::Cos(T), FMath::Sin(T)) * Edge, FLinearColor(0.006f, 0.0045f, 0.0045f, Color.A));
	}
	Draw(FVector2D::ZeroVector, Color);
}

void AFightHud::Tally(const AFightMatch& Match, int32 Fighter, FVector2D At, float Scale)
{
	const FLinearColor Won = Hex(TEXT("e8402c"));
	for (int32 i = 0; i < Match.RoundsToWin; ++i)
	{
		const float Step = (Fighter == 0 ? 10.f + i * 30.f : Chart.X - 10.f - i * 30.f) * Scale;
		const FVector2D Top = At + FVector2D(Step + 6.f * Scale, 0);
		const FVector2D Bottom = At + FVector2D(Step - 6.f * Scale, 22.f * Scale);
		Capsule(Top, Bottom, 5.f * Scale, ::Ink);
		Capsule(Top, Bottom, 3.f * Scale, i < Match.Wins(Fighter) ? Won : FLinearColor(0.05f, 0.05f, 0.05f, 1.f));
	}
}

void AFightHud::Banner(const AFightMatch& Match, const AFightDirector* Director, float Scale)
{
	const FVector2D Middle(Canvas->ClipX * 0.5f, 330.f * Scale);
	const FLinearColor Paper = Hex(TEXT("f6e7c1")), Gold = Hex(TEXT("ffc23d")), Blood = Hex(TEXT("e8402c"));
	const float T = Match.Clock();
	switch (Match.Stage())
	{
	case EMatchStage::Intro:
	{
		if (Match.IsPractice())
		{
			Ink(TEXT("PRACTICE"), Middle, 88, Gold, Scale);
			return;
		}
		const bool bLast = Match.Wins(0) == Match.RoundsToWin - 1 && Match.Wins(1) == Match.RoundsToWin - 1;
		const TCHAR* Names[3] = { TEXT("ROUND ONE"), TEXT("ROUND TWO"), TEXT("ROUND THREE") };
		if (Match.Round() == 1 && T < 1.1f && Seen[0] && Seen[1])
		{
			Ink(Seen[0]->DisplayName.ToString() + TEXT(" VS ") + Seen[1]->DisplayName.ToString(), Middle, 88, Paper, Scale);
			return;
		}
		Ink(bLast ? TEXT("LAST ROUND") : Names[FMath::Clamp(Match.Round() - 1, 0, 2)], Middle, 96, Gold, Scale);
		if (!Match.IsShared())
		{
			Ink(TEXT("CPU ") + Match.SkillName() + TEXT("   (F4 to change)"), Middle + FVector2D(0, 74.f * Scale), 26, Paper, Scale, false);
		}
		break;
	}
	case EMatchStage::Fight:
		if (T < 0.8f && !Match.IsPractice())
		{
			Ink(TEXT("MAUL!"), Middle, 170.f - T * 40.f, Blood, Scale);
		}
		else if (Director)
		{
			for (int32 i = 0; i < Director->View.NumAnimals; ++i)
			{
				if (Director->View.Animals[i].Knockout > 0.f)
				{
					Ink(TEXT("LIGHTS OUT!"), FVector2D(Canvas->ClipX * (i == 0 ? 0.33f : 0.67f), Middle.Y), 54, Gold, Scale);
				}
			}
		}
		break;
	case EMatchStage::Finish:
		Ink(Match.CauseText(), Middle, 100, Blood, Scale);
		break;
	default:
		break;
	}
}

/** Who won, how, and what it cost: in words, not scores. */
void AFightHud::Result(const AFightMatch& Match, const UAnimalSpecies& Left, const UAnimalSpecies& Right, float Scale)
{
	const FLinearColor Paper = Hex(TEXT("f6e7c1")), Gold = Hex(TEXT("ffc23d")), Blood = Hex(TEXT("e8402c"));
	const int32 Winner = Match.Winner();
	const bool bGood = Match.IsShared() || Winner == 0;
	const float K = FMath::Clamp(Match.Clock() * 3.f, 0.f, 1.f);
	FCanvasTileItem Shade(FVector2D::ZeroVector, FVector2D(Canvas->ClipX, Canvas->ClipY), (bGood ? Hex(TEXT("0c2320")) : Hex(TEXT("2b0d10"))).CopyWithNewOpacity(0.86f * K));
	Shade.BlendMode = SE_BLEND_Translucent;
	Canvas->DrawItem(Shade);
	const float Mid = Canvas->ClipX * 0.5f;
	const FString Head = Match.IsShared() ? (Winner == 0 ? TEXT("PLAYER ONE WINS") : TEXT("PLAYER TWO WINS")) : bGood ? TEXT("VICTORY") : TEXT("DEFEAT");
	Ink(Head, FVector2D(Mid, 130.f * Scale), 128.f * (1.f + FMath::Square(1.f - K) * 1.2f), bGood ? Gold : Blood, Scale);
	Ink((Winner == 0 ? Right : Left).DisplayName.ToString() + TEXT(": ") + Match.CauseText(), FVector2D(Mid, 224.f * Scale), 34, Paper, Scale);
	bPlainFlash = true;
	for (int32 i = 0; i < 2; ++i)
	{
		const float X = Mid + (i == 0 ? -330.f : 330.f) * Scale;
		const float Big = Scale * 2.1f;
		Ink(i == Winner ? TEXT("WINNER") : TEXT("LUNCH"), FVector2D(X, 300.f * Scale), 40, i == Winner ? Gold : Blood, Scale);
		Silhouette(i == 0 ? Left : Right, Match.Last.Animals[i], FVector2D(X - Chart.X * 0.5f * Big, 330.f * Scale), i == 1, Big);
		const TArray<FString>& List = Match.Broken(i);
		float Y = 604.f;
		Ink(List.IsEmpty() ? TEXT("not a bone broken") : TEXT("it cost"), FVector2D(X, Y * Scale), 22, Gold, Scale, false);
		for (int32 n = FMath::Max(0, List.Num() - 6); n < List.Num() && Match.Clock() > 0.4f; ++n)
		{
			Y += 28.f;
			Ink(List[n], FVector2D(X, Y * Scale), 22, Paper, Scale, false);
		}
	}
	bPlainFlash = false;
}

void AFightHud::Silhouette(const UAnimalSpecies& Species, const FAnimalView& Animal, FVector2D At, bool bFlip, float Scale)
{
	const FVector2D Size = Chart * Scale;
	FCanvasTileItem Panel(At, Size, FLinearColor(0.002f, 0.007f, 0.009f, 0.5f));
	Panel.BlendMode = SE_BLEND_Translucent;
	Canvas->DrawItem(Panel);

	// Fit whatever shape this animal is, seen from its side in its resting stance.
	FBox2D Box(ForceInit);
	auto Flat = [](const FAnimalPart& P, const FVector& Local)
	{
		const FVector W = UAnimalSpecies::RestTransform(P).TransformPosition(Local);
		return FVector2D(W.X, -W.Z);
	};
	TArray<const FAnimalPart*> Order;
	for (const FAnimalPart& P : Species.Parts)
	{
		Order.Add(&P);
		for (const FAnimalShape& S : P.Shapes)
		{
			for (const FVector& End : { S.From, S.To })
			{
				Box += FBox2D(Flat(P, End) - FVector2D(S.Radius), Flat(P, End) + FVector2D(S.Radius));
			}
		}
	}
	Order.StableSort([](const FAnimalPart& A, const FAnimalPart& B) { return Depth(A) < Depth(B); });
	const float Fit = FMath::Min((Chart.X - 20.f) / Box.GetSize().X, (Chart.Y - 16.f) / Box.GetSize().Y) * Scale;
	const float Dir = bFlip ? -1.f : 1.f;
	auto ToChart = [&](const FAnimalPart& P, const FVector& Local)
	{
		const FVector2D Q = Flat(P, Local) - Box.GetCenter();
		return At + Size * 0.5 + FVector2D(Q.X * Dir, Q.Y) * Fit;
	};
	for (const FAnimalPart* P : Order)
	{
		const FPartView& Part = Animal.Parts[Species.FindPart(P->Bone)];
		const bool bEnds = (P->Group == EAnimalGroup::Arm || P->Group == EAnimalGroup::Leg) && P->Shapes.Num() > 1;
		TArray<FLinearColor, TInlineAllocator<2>> Tones;
		for (const FZoneView& Z : Part.Zones)
		{
			FLinearColor C = Tint(Z.Severity / 100.f);
			if (!bPlainFlash && Flash[bFlip].IsValidIndex(Species.FindPart(P->Bone)))
			{
				C = FMath::Lerp(C, FLinearColor::White, Flash[bFlip][Species.FindPart(P->Bone)]);
			}
			Tones.Add(P->Side == EAnimalSide::Left ? C * FLinearColor(0.6f, 0.6f, 0.6f, 1.f) : C);
		}
		for (int32 Pass = 0; Pass < 2; ++Pass)
		{
			for (int32 s = 0; s < P->Shapes.Num(); ++s)
			{
				const FAnimalShape& S = P->Shapes[s];
				if (S.Tag == EAnimalShapeTag::Claw)
				{
					continue;
				}
				const FVector2D A = ToChart(*P, S.From);
				const FVector2D B = ToChart(*P, S.To);
				const float R = S.Radius * Fit;
				Capsule(A, B, Pass == 0 ? R + 1.8f * Scale : R, Pass == 0 ? ::Ink : bEnds && s > 0 ? Tones.Last() : Tones[0]);
				if (Pass == 1 && Tones.Num() > 1 && !bEnds) // Shoulder or hip.
				{
					Capsule(A, A, R, Tones[1]);
				}
			}
		}
	}
	const float Now = GetWorld()->GetRealTimeSeconds();
	for (const FAnimalPart* P : Order) // Open wounds drip.
	{
		if (Animal.Parts[Species.FindPart(P->Bone)].Bleeding > 0.12f && !bPlainFlash)
		{
			const FVector2D C = ToChart(*P, P->CenterOfMass);
			const float Bob = FMath::Frac(Now * 1.6f + C.X * 0.1f);
			const FVector2D Q = C + FVector2D(5.f, 3.f + Bob * 8.f) * Scale;
			Capsule(Q, Q, 4.2f * Scale, ::Ink.CopyWithNewOpacity(1.f - Bob));
			Capsule(Q, Q, 2.9f * Scale, FLinearColor(0.35f, 0.01f, 0.01f, 1.f - Bob));
		}
	}
	for (const FAnimalPart* P : Order)
	{
		for (const FZoneView& Z : Animal.Parts[Species.FindPart(P->Bone)].Zones)
		{
			if (Z.Fracture == EFracture::None)
			{
				continue;
			}
			const FVector2D C = ToChart(*P, P->CenterOfMass);
			const FVector2D Crack[4] = { C + FVector2D(-9, -4) * Scale, C + FVector2D(-2, 3) * Scale, C + FVector2D(2, -4) * Scale, C + FVector2D(9, 3) * Scale };
			for (int32 Pass = 0; Pass < 2; ++Pass)
			{
				for (int32 k = 0; k < 3; ++k)
				{
					Capsule(Crack[k], Crack[k + 1], (Pass == 0 ? 3.5f : 1.5f) * Scale, Pass == 0 ? ::Ink : FLinearColor::White);
				}
			}
		}
	}
}

void AFightHud::Triangle(FVector2D A, FVector2D B, FVector2D C, const FLinearColor& Color)
{
	FCanvasTriangleItem Item(A, B, C, GWhiteTexture);
	Item.SetColor(Color);
	Item.BlendMode = SE_BLEND_Translucent;
	Canvas->DrawItem(Item);
}

void AFightHud::Capsule(FVector2D A, FVector2D B, float Radius, const FLinearColor& Color)
{
	constexpr int32 Steps = 20;
	const FVector2D Along = A.Equals(B) ? FVector2D(1, 0) : (B - A).GetSafeNormal();
	const float Start = FMath::Atan2(Along.Y, Along.X) - UE_HALF_PI;
	const FVector2D Middle = (A + B) * 0.5;
	auto Rim = [&](int32 i)
	{
		const float T = Start + UE_TWO_PI * i / Steps;
		return (i <= Steps / 2 ? B : A) + FVector2D(FMath::Cos(T), FMath::Sin(T)) * Radius;
	};
	FVector2D Last = Rim(0);
	for (int32 i = 1; i <= Steps; ++i)
	{
		const FVector2D Next = i == Steps ? Rim(0) : Rim(i);
		Triangle(Middle, Last, Next, Color);
		if (i == Steps / 2) // Across from the far end to the near one.
		{
			const FVector2D Near = A + (Next - B);
			Triangle(Middle, Next, Near, Color);
			Last = Near;
			continue;
		}
		Last = Next;
	}
}

void AFightHud::Small(const FString& Text, FVector2D At, float Size, const FLinearColor& Color, float Scale)
{
	FCanvasTextItem Item(At, FText::FromString(Text), FSlateFontInfo(Letters, FMath::Max(5, FMath::RoundToInt(Size * Scale * 0.75f)), TEXT("Bold")), Color);
	Item.Font = Letters;
	Item.bCentreX = Item.bCentreY = true;
	Canvas->DrawItem(Item);
}

void AFightHud::KeyCap(const FString& Key, FVector2D At, FVector2D Size, const FLinearColor& Tone, bool bHeld, float Scale)
{
	const FVector2D Sunk(0, bHeld ? 2.f * Scale : 0.f);
	DrawRect(::Ink, At.X - 2 * Scale, At.Y - 2 * Scale, Size.X + 4 * Scale, Size.Y + 5 * Scale);
	DrawRect(bHeld ? Tone * 1.4f : FMath::Lerp(Tone, Hex(TEXT("f6e7c1")), 0.72f), At.X, At.Y + Sunk.Y, Size.X, Size.Y);
	Small(Key, At + Size * 0.5 + Sunk, FMath::Min(16.f, 26.f - Key.Len() * 3.f), bHeld ? FLinearColor::White : ::Ink, Scale);
}

void AFightHud::Guide(const AFightDirector& Director, float Scale)
{
	const AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(GetOwningPlayerController());
	const UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	struct FColumn { const TCHAR* Caption; int32 Up, Down; };
	struct FCard { const TCHAR* Title; TArray<FColumn, TInlineAllocator<2>> Columns; float Wide; };
	auto K = [](EAnimalAction A) { return static_cast<int32>(A); };
	using enum EAnimalAction;
	static const TArray<FCard> Ordinary = {
		{ TEXT("LEFT ARM"), { { TEXT("SHLDR"), K(ShoulderLUp), K(ShoulderLDown) }, { TEXT("ELBOW"), K(ElbowLUp), K(ElbowLDown) } }, 88 },
		{ TEXT("RIGHT ARM"), { { TEXT("SHLDR"), K(ShoulderRUp), K(ShoulderRDown) }, { TEXT("ELBOW"), K(ElbowRUp), K(ElbowRDown) } }, 88 },
		{ TEXT("NECK"), { { TEXT("UP DOWN"), K(NeckUp), K(NeckDown) } }, 58 },
		{ TEXT("HEAD"), { { TEXT("UP DOWN"), K(HeadUp), K(HeadDown) } }, 58 },
		{ TEXT("JAW"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 88 },
		{ TEXT("LEFT LEG"), { { TEXT("HIP"), K(HipLUp), K(HipLDown) }, { TEXT("KNEE"), K(KneeLUp), K(KneeLDown) } }, 88 },
		{ TEXT("RIGHT LEG"), { { TEXT("HIP"), K(HipRUp), K(HipRDown) }, { TEXT("KNEE"), K(KneeRUp), K(KneeRDown) } }, 88 },
		{ TEXT("TORSO"), { { TEXT("REAR, LEAN"), K(TorsoUp), K(TorsoDown) } }, 70 },
		{ TEXT("SHUFFLE"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 88 },
		{ TEXT("STEP"), { { TEXT("ROUND"), K(StepIn), K(StepOut) } }, 58 },
		{ TEXT("LEAP"), { { TEXT("HOLD, GO"), K(Leap), -1 } }, 62 },
		{ TEXT("TURN"), { { TEXT("AROUND"), K(EAnimalAction::Turn), -1 } }, 58 },
		{ TEXT("TAIL"), { { TEXT("SWING"), K(TailUp), K(TailDown) } }, 58 },
		{ TEXT("GRAB"), { { TEXT("HOLD ON"), K(Grab), -1 } }, 62 },
	};
	static const TArray<FCard> Boxer = {
		{ TEXT("LEFT FIST"), { { TEXT("PUNCH"), K(ShoulderLUp), K(ShoulderLDown) }, { TEXT("HOOK"), K(ElbowLUp), K(ElbowLDown) } }, 88 },
		{ TEXT("RIGHT FIST"), { { TEXT("PUNCH"), K(ShoulderRUp), K(ShoulderRDown) }, { TEXT("HOOK"), K(ElbowRUp), K(ElbowRDown) } }, 92 },
		{ TEXT("KICK"), { { TEXT("LOAD, GO"), K(Grab), -1 } }, 66 },
		{ TEXT("SLIP"), { { TEXT("IN  OUT"), K(StepIn), K(StepOut) } }, 58 },
		{ TEXT("BODY"), { { TEXT("SWAY, DUCK"), K(TorsoUp), K(TorsoDown) } }, 78 },
		{ TEXT("MOVE"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 88 },
		{ TEXT("LEAP"), { { TEXT("HOLD, GO"), K(Leap), -1 } }, 62 },
		{ TEXT("NECK"), { { TEXT("UP DOWN"), K(NeckUp), K(NeckDown) } }, 58 },
		{ TEXT("HEAD"), { { TEXT("UP DOWN"), K(HeadUp), K(HeadDown) } }, 58 },
		{ TEXT("JAW"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 82 },
		{ TEXT("LEFT LEG"), { { TEXT("HIP"), K(HipLUp), K(HipLDown) }, { TEXT("KNEE"), K(KneeLUp), K(KneeLDown) } }, 88 },
		{ TEXT("RIGHT LEG"), { { TEXT("HIP"), K(HipRUp), K(HipRDown) }, { TEXT("KNEE"), K(KneeRUp), K(KneeRDown) } }, 88 },
		{ TEXT("TURN"), { { TEXT("AROUND"), K(EAnimalAction::Turn), -1 } }, 58 },
		{ TEXT("TAIL"), { { TEXT("SWING"), K(TailUp), K(TailDown) } }, 58 },
	};
	static const TArray<FCard> Runner = {
		{ TEXT("FRONT LEFT"), { { TEXT("REACH/PUSH"), K(ShoulderLUp), K(ShoulderLDown) }, { TEXT("OUT/IN"), K(ElbowLUp), K(ElbowLDown) } }, 122 },
		{ TEXT("FRONT RIGHT"), { { TEXT("REACH/PUSH"), K(ShoulderRUp), K(ShoulderRDown) }, { TEXT("OUT/IN"), K(ElbowRUp), K(ElbowRDown) } }, 122 },
		{ TEXT("HIND LEFT"), { { TEXT("REACH/PUSH"), K(HipLUp), K(HipLDown) }, { TEXT("OUT/IN"), K(KneeLUp), K(KneeLDown) } }, 122 },
		{ TEXT("HIND RIGHT"), { { TEXT("REACH/PUSH"), K(HipRUp), K(HipRDown) }, { TEXT("OUT/IN"), K(KneeRUp), K(KneeRDown) } }, 122 },
		{ TEXT("STEER"), { { TEXT("LEFT RIGHT"), K(StepIn), K(StepOut) } }, 74 },
		{ TEXT("JAW"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 82 },
		{ TEXT("NECK"), { { TEXT("UP DOWN"), K(NeckUp), K(NeckDown) } }, 58 },
		{ TEXT("HEAD"), { { TEXT("UP DOWN"), K(HeadUp), K(HeadDown) } }, 58 },
		{ TEXT("WALK"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 88 },
		{ TEXT("BODY"), { { TEXT("REAR, LOW"), K(TorsoUp), K(TorsoDown) } }, 70 },
		{ TEXT("LEAP"), { { TEXT("HOLD, GO"), K(Leap), -1 } }, 62 },
		{ TEXT("TURN"), { { TEXT("AROUND"), K(EAnimalAction::Turn), -1 } }, 58 },
	};
	static const TArray<FCard> Beaked = {
		{ TEXT("BEAK"), { { TEXT("DRAW, STRIKE"), K(Grab), -1 } }, 92 },
		{ TEXT("BEAK: HOW"), { { TEXT("THRUST, DOWN"), K(TorsoUp), K(TorsoDown) }, { TEXT("SWEEP"), K(StepIn), K(StepOut) } }, 150 },
		{ TEXT("FEET"), { { TEXT("KICK, STOMP"), K(TailUp), K(TailDown) } }, 86 },
		{ TEXT("RUSH"), { { TEXT("LOAD, GO"), K(Leap), -1 } }, 70 },
		{ TEXT("WALK"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 88 },
		{ TEXT("CLAMP"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 82 },
		{ TEXT("NECK"), { { TEXT("UP DOWN"), K(NeckUp), K(NeckDown) } }, 58 },
		{ TEXT("HEAD"), { { TEXT("UP DOWN"), K(HeadUp), K(HeadDown) } }, 58 },
		{ TEXT("LEFT LEG"), { { TEXT("HIP"), K(HipLUp), K(HipLDown) }, { TEXT("HOCK"), K(KneeLUp), K(KneeLDown) } }, 88 },
		{ TEXT("RIGHT LEG"), { { TEXT("HIP"), K(HipRUp), K(HipRDown) }, { TEXT("HOCK"), K(KneeRUp), K(KneeRDown) } }, 88 },
		{ TEXT("TURN"), { { TEXT("AROUND"), K(EAnimalAction::Turn), -1 } }, 58 },
	};
	static const TArray<FCard> Winged = {
		{ TEXT("TAKE OFF"), { { TEXT("TAP, THEN BEAT"), K(Leap), -1 } }, 100 },
		{ TEXT("STRIKE"), { { TEXT("WINGS, TALONS"), K(TailUp), K(TailDown) } }, 98 },
		{ TEXT("WALK"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 88 },
		{ TEXT("STEP"), { { TEXT("ROUND"), K(StepIn), K(StepOut) } }, 58 },
		{ TEXT("BODY"), { { TEXT("REAR, LOW"), K(TorsoUp), K(TorsoDown) } }, 70 },
		{ TEXT("BEAK"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 82 },
		{ TEXT("NECK"), { { TEXT("UP DOWN"), K(NeckUp), K(NeckDown) } }, 58 },
		{ TEXT("HEAD"), { { TEXT("UP DOWN"), K(HeadUp), K(HeadDown) } }, 58 },
		{ TEXT("LEFT WING"), { { TEXT("SHLDR"), K(ShoulderLUp), K(ShoulderLDown) }, { TEXT("ELBOW"), K(ElbowLUp), K(ElbowLDown) } }, 92 },
		{ TEXT("RIGHT WING"), { { TEXT("SHLDR"), K(ShoulderRUp), K(ShoulderRDown) }, { TEXT("ELBOW"), K(ElbowRUp), K(ElbowRDown) } }, 92 },
		{ TEXT("LEFT LEG"), { { TEXT("HIP"), K(HipLUp), K(HipLDown) }, { TEXT("HOCK"), K(KneeLUp), K(KneeLDown) } }, 88 },
		{ TEXT("RIGHT LEG"), { { TEXT("HIP"), K(HipRUp), K(HipRDown) }, { TEXT("HOCK"), K(KneeRUp), K(KneeRDown) } }, 88 },
		{ TEXT("TURN"), { { TEXT("AROUND"), K(EAnimalAction::Turn), -1 } }, 58 },
	};
	static const TArray<FCard> Flying = { // Off the ground the same keys fly. Fewer of them, and larger.
		{ TEXT("WINGS"), { { TEXT("BEAT AT THE TOP"), K(Leap), -1 } }, 112 },
		{ TEXT("FLY"), { { TEXT("LEFT"), K(WalkLeft), -1 }, { TEXT("RIGHT"), K(WalkRight), -1 } }, 96 },
		{ TEXT("BANK"), { { TEXT("AWAY, NEAR"), K(StepIn), K(StepOut) } }, 82 },
		{ TEXT("NOSE"), { { TEXT("BRAKE, DIVE"), K(TorsoUp), K(TorsoDown) } }, 88 },
		{ TEXT("TALONS"), { { TEXT("HOLD: SEIZE"), K(Grab), -1 } }, 92 },
		{ TEXT("BUFFET"), { { TEXT("WINGS"), K(TailUp), -1 } }, 74 },
		{ TEXT("BEAK"), { { TEXT("HOLD: OPEN"), K(JawOpen), -1 } }, 82 },
	};
	const bool bSolo = !Player->IsShared();
	for (int32 Fighter = 0; Fighter < Director.View.NumAnimals; ++Fighter)
	{
		EKeyProfile Profile;
		if (!Player->ProfileOf(Fighter, Profile))
		{
			continue;
		}
		const UAnimalSpecies& S = *Director.Fighters[Fighter]->Species;
		// The same keys, but what comes out of them is this animal's own.
		static const FCard Claws = { TEXT("CLAWS"), { { TEXT("HOLD: HOOK"), K(Grab), -1 } }, 84 };
		static const FCard Hug = { TEXT("HUG"), { { TEXT("HOLD: CRUSH"), K(Grab), -1 } }, 88 };
		static const FCard Ram = { TEXT("CHARGE"), { { TEXT("LOAD, GO"), K(Leap), -1 } }, 70 };
		static const FCard Swing = { TEXT("HEAD SWING"), { { TEXT("SWING, SHAKE"), K(Grab), -1 } }, 100 };
		TArray<const FCard*> Mine;
		float Total = -9.f;
		for (const FCard& C : S.Weave > 0.f ? Boxer : S.Footwork > 0.f ? Runner : S.Beak > 0.f ? Beaked : S.Wings > 0.f ? (Director.View.Animals[Fighter].bAloft ? Flying : Winged) : Ordinary)
		{
			const int32 A = C.Columns[0].Up;
			if (S.Hock <= 0.f && ((A == K(TailUp) && !S.HasTail()) || (A == K(Grab) && !S.CanGrab() && S.KickPower <= 0.f && S.HeadSwing <= 0.f)))
			{
				continue;
			}
			const FCard& Mean = A == K(Grab) && S.ClawHook > 0.f ? Claws : A == K(Grab) && S.Hug > 0.f ? Hug : A == K(Grab) && S.HeadSwing > 0.f ? Swing : A == K(Leap) && S.Charge > 0.f && S.Hock <= 0.f ? Ram : C;
			Mine.Add(&Mean);
			Total += Mean.Wide + 9.f;
		}
		const float Fit = FMath::Min(bSolo ? 1.f : 0.9f, (bSolo ? 1500.f : 780.f) / Total) * Scale;
		const float Middle = Canvas->ClipX * (bSolo ? 0.5f : Fighter == 0 ? 0.25f : 0.75f);
		FVector2D At(Middle - Total * 0.5f * Fit, Canvas->ClipY - 112.f * Fit);
		for (const FCard* C : Mine)
		{
			const FLinearColor Tone = Hex(UAnimalSettings::ActionColor(C->Columns[0].Up));
			DrawRect(FLinearColor(0.003f, 0.014f, 0.012f, 0.74f), At.X, At.Y, C->Wide * Fit, 104 * Fit);
			DrawRect(Tone * 0.8f, At.X, At.Y, C->Wide * Fit, 19 * Fit);
			Small(C->Title, At + FVector2D(C->Wide * 0.5f, 9.5f) * Fit, 13, FLinearColor::White, Fit);
			const float Each = C->Wide / C->Columns.Num();
			for (int32 c = 0; c < C->Columns.Num(); ++c)
			{
				const FColumn& Col = C->Columns[c];
				const float Cap = FMath::Min(Each - 8.f, Col.Down < 0 && C->Columns.Num() == 1 ? 76.f : 36.f);
				auto Key = [&](int32 Action, float Y, float High)
				{
					KeyCap(UAnimalSettings::Label(Settings.KeyFor(Profile, Action)), At + FVector2D(Each * (c + 0.5f) - Cap * 0.5f, Y) * Fit, FVector2D(Cap, High) * Fit, Tone, Director.Commands[Fighter].Value[Action] > 0.5f, Fit);
				};
				if (Col.Down < 0)
				{
					Key(Col.Up, 34, 30);
					Small(Col.Caption, At + FVector2D(Each * (c + 0.5f), 82) * Fit, 11, Hex(TEXT("f6e7c1")), Fit);
					continue;
				}
				Key(Col.Up, 25, 25);
				Small(Col.Caption, At + FVector2D(Each * (c + 0.5f), 61.5f) * Fit, 11, Hex(TEXT("f6e7c1")), Fit);
				Key(Col.Down, 72, 25);
			}
			At.X += (C->Wide + 9.f) * Fit;
		}
	}
	Ink(TEXT("TAB  keys on body      F1  hide guide      ESC  pause"), FVector2D(Canvas->ClipX * 0.5f, Canvas->ClipY - 124.f * Scale), 14, Hex(TEXT("f6e7c1")).CopyWithNewOpacity(0.85f), Scale, false);
}

void AFightHud::Labels(const AFightDirector& Director, float Scale)
{
	const AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(GetOwningPlayerController());
	const UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	for (int32 Fighter = 0; Fighter < Director.View.NumAnimals; ++Fighter)
	{
		EKeyProfile Profile;
		const FAnimalView& A = Director.View.Animals[Fighter];
		if (!Player->ProfileOf(Fighter, Profile) || !A.bConscious)
		{
			continue;
		}
		const UAnimalSpecies& S = *Director.Fighters[Fighter]->Species;
		const float Facing = FMath::Cos(A.Heading) * Director.ScreenRight.X + FMath::Sin(A.Heading) * Director.ScreenRight.Y >= 0.f ? 1.f : -1.f;
		for (int32 i = 0; i < NumJointActions; ++i)
		{
			const int32 Part = S.FindPart(AnimalActionInfo(i).Bone);
			const bool bSecond = i > 0 && FCString::Strcmp(AnimalActionInfo(i).Bone, AnimalActionInfo(i - 1).Bone) == 0;
			if (Part == INDEX_NONE || bSecond)
			{
				continue;
			}
			const FVector Spot = Project(A.Parts[Part].Frame.GetLocation());
			if (Spot.Z <= 0.0)
			{
				continue;
			}
			const FAnimalPart& P = S.Parts[Part];
			FVector2D Push((P.Side == EAnimalSide::Right ? -30 : 30) * Facing, 0);
			switch (P.Group)
			{
			case EAnimalGroup::Neck: Push = FVector2D(-20 * Facing, -58); break;
			case EAnimalGroup::Head: Push = FVector2D(34 * Facing, -74); break;
			case EAnimalGroup::Jaw: Push = FVector2D(74 * Facing, 42); break;
			default: break;
			}
			const FVector2D At(Spot);
			const FVector2D End = At + Push * Scale;
			const FLinearColor Tone = Hex(UAnimalSettings::ActionColor(i));
			Capsule(At, End, 2.5f * Scale, ::Ink);
			Capsule(At, End, 1.3f * Scale, Tone);
			Capsule(At, At, 7.f * Scale, ::Ink);
			Capsule(At, At, 5.f * Scale, Tone);
			const bool bPair = i + 1 < NumJointActions && FCString::Strcmp(AnimalActionInfo(i + 1).Bone, AnimalActionInfo(i).Bone) == 0;
			for (int32 k = 0; k < (bPair ? 2 : 1); ++k)
			{
				const FString Key = UAnimalSettings::Label(Settings.KeyFor(Profile, i + k));
				const float W = Key.Len() < 3 ? 27.f : 52.f;
				KeyCap(Key, End + FVector2D(-W * 0.5f, bPair ? (k == 0 ? -25 : 1) : -12) * Scale, FVector2D(W, 22) * Scale, Tone, Director.Commands[Fighter].Value[i + k] > 0.5f, Scale);
			}
		}
	}
}

void AFightHud::Moves(const AFightDirector& Director, float Scale)
{
	const UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	const TArray<FMove> List = MovesOf(*Director.Fighters[0]->Species, Settings, EKeyProfile::Solo);
	auto Line = [&](const FString& Text, FVector2D At, float Size, const FLinearColor& Color)
	{
		FCanvasTextItem Item(At * Scale, FText::FromString(Text), FSlateFontInfo(Letters, FMath::Max(5, FMath::RoundToInt(Size * Scale * 0.75f)), TEXT("Bold")), Color);
		Item.Font = Letters;
		Canvas->DrawItem(Item);
	};
	constexpr float Top = 156.f, Each = 58.f;
	DrawRect(FLinearColor(0.003f, 0.014f, 0.012f, 0.74f), 24.f * Scale, Top * Scale, 330.f * Scale, (List.Num() * Each + 38.f) * Scale);
	float Y = Top + 8.f;
	for (const FMove& M : List)
	{
		Line(M.Keys, FVector2D(36, Y), 15, Hex(TEXT("ffc23d")));
		// Two short lines, broken at a space.
		int32 Cut = M.What.Len();
		if (Cut > 44)
		{
			Cut = 44;
			while (Cut > 20 && M.What[Cut] != TEXT(' ')) { --Cut; }
		}
		Line(M.What.Left(Cut), FVector2D(36, Y + 19), 13, Hex(TEXT("f6e7c1")));
		Line(M.What.Mid(Cut).TrimStart(), FVector2D(36, Y + 34), 13, Hex(TEXT("f6e7c1")));
		Y += Each;
	}
	Line(TEXT("F5 start over     F6 F7 F8 break your own bones"), FVector2D(36, Y + 2), 13, Hex(TEXT("9ed08f")));
}

/** What has hold of whom, and what to do about it. Words, not a meter. */
void AFightHud::Prompt(const AFightDirector& Director, float Scale)
{
	const AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(GetOwningPlayerController());
	for (int32 i = 0; i < Director.View.NumAnimals; ++i)
	{
		const FAnimalView& A = Director.View.Animals[i];
		if (!A.bGripping && !A.bHolding)
		{
			continue;
		}
		const FVector Head = Project(A.Mouth + FVector(0, 0, 75));
		const FVector2D At(FMath::Clamp(Head.X, 200.0 * Scale, Canvas->ClipX - 200.0 * Scale), FMath::Clamp(Head.Y, 230.0 * Scale, 620.0 * Scale));
		// Slipping shows in the lettering itself: it shakes loose.
		const float Loose = FMath::Clamp(0.5f - A.Grip, 0.f, 0.5f) * 14.f * Scale;
		const FVector2D Shake(FMath::Sin(GetWorld()->GetRealTimeSeconds() * 47.f) * Loose, FMath::Cos(GetWorld()->GetRealTimeSeconds() * 39.f) * Loose);
		Ink(A.bRolling ? TEXT("DEATH ROLL") : A.bHugging ? TEXT("BEAR HUG") : A.bCarrying ? TEXT("CARRIED OFF") : A.bHolding && Director.Fighters[i]->Species->Wings > 0.f && !A.bGripping ? TEXT("TALONS IN") : A.bCaught ? TEXT("HOOKED") : A.bShaking ? TEXT("SHAKING") : A.bHolding && !A.bGripping && !A.bPinning && Director.Fighters[i]->Species->ClawHook > 0.f ? TEXT("HOOKED") : A.bGripping ? TEXT("CLAMPED") : A.bPinning ? TEXT("PINNED") : TEXT("HOLDING"), At + Shake, 28, A.bGripping ? Hex(TEXT("e8402c")) : Hex(TEXT("c9b68a")), Scale);
		EKeyProfile Unused;
		if (Player->ProfileOf(1 - i, Unused))
		{
			Ink(TEXT("MASH KEYS TO BREAK FREE!"), At + FVector2D(0, 30) * Scale, 20, Hex(TEXT("f6e7c1")), Scale, false);
		}
		EKeyProfile Own;
		if (!Player->ProfileOf(i, Own))
		{
			continue;
		}
		const UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
		auto Named = [&](EAnimalAction Act) { return UAnimalSettings::Label(Settings.KeyFor(Own, static_cast<int32>(Act))); };
		const UAnimalSpecies& Me = *Director.Fighters[i]->Species;
		const FVector2D Below = At + FVector2D(0, Player->ProfileOf(1 - i, Unused) ? 58 : 30) * Scale; // Under what the other player is told.
		if (A.bGripping && !A.bRolling && Me.RollPower > 0.f)
		{
			Ink(FString::Printf(TEXT("HOLD %s TO ROLL!"), *Named(EAnimalAction::TorsoDown)), Below, 20, Hex(TEXT("f6e7c1")), Scale, false);
		}
		else if (A.bGripping && !A.bShaking && Me.HeadSwing > 0.f)
		{
			Ink(FString::Printf(TEXT("HOLD %s TO SHAKE!"), *Named(EAnimalAction::Grab)), Below, 20, Hex(TEXT("f6e7c1")), Scale, false);
		}
		else if (A.bHolding && !A.bGripping && Me.ClawHook > 0.f)
		{
			const bool bUp = Director.View.Animals[1 - i].Posture == EPosture::Standing;
			Ink(bUp ? FString::Printf(TEXT("WALK BACK: HAUL     %s + FORWARD: THROW     %s: BITE"), *Named(EAnimalAction::TorsoUp), *Named(EAnimalAction::JawOpen)) : FString::Printf(TEXT("IT IS DOWN.  %s: BITE"), *Named(EAnimalAction::JawOpen)), Below, 18, Hex(TEXT("f6e7c1")), Scale, false);
		}
		else if (A.bHugging)
		{
			Ink(FString::Printf(TEXT("KEEP HOLDING %s: CRUSH"), *Named(EAnimalAction::Grab)), Below, 18, Hex(TEXT("f6e7c1")), Scale, false);
		}
		else if (A.bCaught)
		{
			Ink(FString::Printf(TEXT("KEEP HOLDING %s     WALK BACK: DRAG"), *Named(EAnimalAction::Grab)), Below, 18, Hex(TEXT("f6e7c1")), Scale, false);
		}
		else if (A.bHolding && !A.bGripping && Me.Wings > 0.f)
		{
			Ink(A.bCarrying ? FString::Printf(TEXT("LET GO OF %s: DROP     %s: SLAM"), *Named(EAnimalAction::Grab), *Named(EAnimalAction::TorsoDown)) : FString::Printf(TEXT("%s: LIFT     %s: TEAR     LET GO: AWAY"), *Named(EAnimalAction::Leap), *Named(EAnimalAction::TorsoDown)), Below, 18, Hex(TEXT("f6e7c1")), Scale, false);
		}
	}
}

/** For development only: what the simulation is thinking. Off unless asked for. */
void AFightHud::Debug(const AFightDirector& Director, float Scale)
{
	UFont* Font = GEngine->GetSmallFont();
	const UEnum* Groups = StaticEnum<EAnimalGroup>();
	for (int32 i = 0; i < Director.View.NumAnimals; ++i)
	{
		const FAnimalView& A = Director.View.Animals[i];
		const TCHAR* Postures[3] = { TEXT("standing"), TEXT("down"), TEXT("getting up") };
		TArray<FString> Lines;
		Lines.Add(FString::Printf(TEXT("%s   footing %.2f   lean %.0f"), Postures[static_cast<int32>(A.Posture)], A.Footing, FMath::RadiansToDegrees(A.Lean)));
		for (int32 p = 1; p < A.Parts.Num(); ++p)
		{
			const FPartView& P = A.Parts[p];
			Lines.Add(FString::Printf(TEXT("%-12s %5.0f > %5.0f   strength %3.0f%%%s"), *Director.Fighters[i]->Species->Parts[p].Bone.ToString(), FMath::RadiansToDegrees(P.Angle), FMath::RadiansToDegrees(P.Target), P.Hold * 100.f, P.bGrounded ? TEXT("  ground") : TEXT("")));
		}
		if (Director.Fighters[i]->Species->Footwork > 0.f)
		{
			Lines.Insert(FString::Printf(TEXT("%.0f cm/s   %+.0f cm/s2   turning %+.0f deg/s"), A.Run.Speed, A.Run.Accel, FMath::RadiansToDegrees(A.Run.TurnRate)), 1);
			Lines.Insert(FString::Printf(TEXT("strides %.0f%% well placed   gait %.0f%% efficient   %s"), A.Run.Placement * 100.f, A.Run.Efficiency * 100.f, A.bRunning ? TEXT("RUNNING") : TEXT("walking")), 2);
			const TCHAR* Names[4] = { TEXT("HL"), TEXT("HR"), TEXT("FL"), TEXT("FR") };
			FString Feet;
			for (int32 f = 0; f < 4; ++f) { Feet += FString::Printf(TEXT("%s %s %.0f%%   "), Names[f], A.Feet[f].bDriving ? TEXT("push") : A.Feet[f].bLifted ? TEXT("air ") : A.Feet[f].bDown ? TEXT("down") : TEXT("-   "), A.Feet[f].Quality * 100.f); }
			Lines.Insert(Feet, 3);
		}
		float Y = 160.f * Scale;
		for (const FString& Line : Lines)
		{
			FCanvasTextItem Text(FVector2D(i == 0 ? 24.f * Scale : Canvas->ClipX - 340.f * Scale, Y), FText::FromString(Line), Font, FLinearColor::White);
			Text.Scale = FVector2D(Scale);
			Text.EnableShadow(::Ink);
			Canvas->DrawItem(Text);
			Y += 16.f * Scale;
		}
	}
}
