#include "Game/Menus.h"
#include "Brushes/SlateColorBrush.h"
#include "Brushes/SlateNoResource.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"
#include "Engine/TextureRenderTarget2D.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/AnimalGameMode.h"
#include "Game/FightDirector.h"
#include "Game/FightSession.h"
#include "Game/MoveList.h"
#include "Game/PortraitStudio.h"
#include "Game/UiKit.h"
#include "Sim/AnimalActions.h"
#include "Sim/FightSim.h"
#include "Styling/CoreStyle.h"
#include "Styling/SlateTypes.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SSlider.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SGridPanel.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SCanvas.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

using namespace UiKit;

namespace
{
	FText T(const FString& S) { return FText::FromString(S); }

	SCanvas::FSlot::FSlotArguments At(float X, float Y, float W, float H)
	{
		return MoveTemp(SCanvas::Slot().Position(FVector2D(X, Y)).Size(FVector2D(W, H)));
	}

	/** The colour a joint is known by everywhere in the interface. */
	FLinearColor ActionColor(int32 Action) { return Hex(UAnimalSettings::ActionColor(Action)); }

	TSharedRef<SWidget> Words(const TAttribute<FText>& Text, float Size, const FLinearColor& Color, int32 Outline = 2)
	{
		return SNew(STextBlock).Text(Text).Font(Font(Size, Outline)).ColorAndOpacity(Color);
	}

	/** How an animal is played, in the keys of whoever plays it. */
	void DrawMoves(FInkPen& Pen, const UFightSession& Session, const UAnimalSpecies& Species, int32 Fighter, FVector2f Corner, float Wide)
	{
		const EKeyProfile Profile = !Session.bVersus ? EKeyProfile::Solo : Fighter == 0 ? EKeyProfile::SharedLeft : EKeyProfile::SharedRight;
		const TArray<FMove> List = MovesOf(Species, *Session.Settings, Profile);
		Pen.Panel(Corner, FVector2f(Wide, 74.f + List.Num() * 66.f), Ink.CopyWithNewOpacity(0.92f), 5, 10);
		Pen.Text(Species.DisplayName.ToString(), Corner + FVector2f(24, 36), 34, Species.Accent, 4, 0.f);
		float Y = 84.f;
		for (const FMove& M : List)
		{
			Pen.Text(M.Keys, Corner + FVector2f(24, Y), 21, Gold, 0, 0.f);
			const float Fits = FMath::Min(1.f, (Wide - 48.f) / FMath::Max(1.f, FInkPen::Measure(M.What, 18)));
			Pen.Text(M.What, Corner + FVector2f(24, Y + 25.f), 18 * Fits, Paper, 0, 0.f);
			Y += 66.f;
		}
	}
}

// ---------------------------------------------------------------- common

FReply SAnimalScreen::OnFocusReceived(const FGeometry& Geometry, const FFocusEvent& Event)
{
	if (const TSharedPtr<SWidget> Start = First.Pin())
	{
		return FReply::Handled().SetUserFocus(Start.ToSharedRef(), EFocusCause::Navigation);
	}
	return FReply::Handled();
}

FReply SAnimalScreen::OnKeyDown(const FGeometry& Geometry, const FKeyEvent& Event)
{
	if (Event.GetKey() == EKeys::Escape || Event.GetKey() == EKeys::Gamepad_FaceButton_Right)
	{
		Back();
		return FReply::Handled();
	}
	return FReply::Unhandled();
}

// ---------------------------------------------------------------- title

void STitleScreen::Construct(const FArguments& Args)
{
	const FMenuActions A = Args._Actions;
	auto Draw = [this](FInkPen& Pen)
	{
		// An ink wash, so the lettering owns the left side.
		const FLinearColor Edge = Deep.CopyWithNewOpacity(0.93f), Clear = Deep.CopyWithNewOpacity(0.f);
		const FVector2f Solid[4] = { { -800, 0 }, { 640, 0 }, { 520, 900 }, { -800, 900 } };
		Pen.Shape(Solid, Edge);
		const FVector2f Fade[4] = { { 640, 0 }, { 860, 0 }, { 740, 900 }, { 520, 900 } };
		const FLinearColor Tones[4] = { Edge, Clear, Clear, Edge };
		Pen.Shape(Fade, Tones);
		const float Now = Age();
		auto Letters = [&](const FString& Word, float X, float Y, float Size, const FLinearColor& Color, float Seed)
		{
			for (int32 i = 0; i < Word.Len(); ++i)
			{
				const FString One = Word.Mid(i, 1);
				const float W = FInkPen::Measure(One, Size);
				Pen.Text(One, FVector2f(X + W * 0.5f, Y + FMath::Sin(Now * 2.3f + i + Seed) * 4.f), Size, Color, 9, 0.5f, FMath::Sin(Now * 1.9f + i * 1.3f + Seed) * 0.035f);
				X += W + 2.f;
			}
		};
		Letters(TEXT("ANIMAL"), 80, 160, 150, Paper, 0.f);
		Letters(TEXT("DEATHMATCH"), 80, 312, 128, Blood, 1.f);
		for (int32 i = 0; i < 3; ++i) // A claw rake through the word.
		{
			Pen.Spike(FVector2f(556 + i * 46, 190), FVector2f(462 + i * 46, 408), 17.f, 12.f, Ink);
		}
		Pen.Text(TEXT("EVERY JOINT IS YOURS. GOOD LUCK."), FVector2f(96, 424), 25, Gold, 2, 0.f);
	};
	const TSharedRef<SWidget> Play = Button(T(TEXT("PLAY")), A.Select, 56);
	First = Play;
	ChildSlot[SNew(SOverlay)
		+ SOverlay::Slot()[Stage(SNew(SInk).OnDraw(Draw))]
		+ SOverlay::Slot()[Stage(SNew(SCanvas)
			+ At(96, 480, 380, 100)[Play]
			+ At(96, 598, 380, 74)[Button(T(TEXT("SETTINGS")), A.Settings, 40, Green)]
			+ At(96, 690, 380, 74)[Button(T(TEXT("EXIT")), A.Quit, 40, Blue)])]];
}

// ---------------------------------------------------------------- character select

void SSelectScreen::Construct(const FArguments& Args)
{
	Actions = Args._Actions;
	World = Args._World;
	Studio = Args._Studio;
	UFightSession* Session = UFightSession::Get(World.Get());
	TSharedRef<SCanvas> Board = SNew(SCanvas);
	for (int32 i = 0; i < FMath::Min(MaxCards, UFightSession::Order().Num()); ++i)
	{
		if (UTextureRenderTarget2D* Film = Studio.IsValid() ? Studio->Picture(i) : nullptr)
		{
			Films[i].SetResourceObject(Film);
			Films[i].ImageSize = FVector2D(760, 540);
			Films[i].SetUVRegion(FBox2f(FVector2f(0.08f, 0.f), FVector2f(0.08f + 0.782f, 1.f))); // As much of it as a card this narrow shows without squeezing anybody.
		}
		// The poster is drawn below; this is only the part that can be pressed.
		const TSharedRef<SWidget> Card = Bare([this, i] { Pick(i); });
		Card->SetVisibility(TAttribute<EVisibility>::CreateLambda([this] { return bMoves ? EVisibility::Collapsed : EVisibility::Visible; }));
		Cards[i] = Card;
		Board->AddSlot().Position(FVector2D(CardAt(i))).Size(FVector2D(CardWide, CardHigh))[Card];
	}
	auto Tone = [this](int32 i) { return TAttribute<FLinearColor>::CreateLambda([this, i] { return Side == i ? (i == 0 ? Blood : Blue) : Hex(TEXT("4b5a55")); }); };
	auto Name = [this, Session](int32 i)
	{
		return TAttribute<FText>::CreateLambda([this, Session, i]
		{
			return T(FString(i == 0 ? TEXT("P1: ") : Session->bVersus ? TEXT("P2: ") : Session->bPractice ? TEXT("DUMMY: ") : TEXT("CPU: ")) + Session->Species(Session->Picks[i])->DisplayName.ToString());
		});
	};
	Board->AddSlot().Position(FVector2D(40, 716)).Size(FVector2D(270, 62))[Button(Name(0), [this] { Side = 0; }, 26, Tone(0))];
	Board->AddSlot().Position(FVector2D(1290, 716)).Size(FVector2D(270, 62))[Button(Name(1), [this] { Side = 1; }, 26, Tone(1))];
	Board->AddSlot().Position(FVector2D(40, 806)).Size(FVector2D(270, 62))[Button(TAttribute<FText>::CreateLambda([Session] { return T(Session->bVersus ? TEXT("2 PLAYERS") : Session->bPractice ? TEXT("PRACTICE") : TEXT("VS CPU")); }), [Session] { Session->NextCrowd(); }, 26, Blue)];
	const TSharedRef<SWidget> Level = Button(TAttribute<FText>::CreateLambda([Session] { return T(FString(TEXT("CPU: ")) + UAnimalSettings::DifficultyName(Session->Settings->Difficulty)); }), [Session, this]
	{
		Session->Settings->Difficulty = (Session->Settings->Difficulty + 1) % 3;
		Session->Settings->Commit(World.Get());
	}, 26, Blue);
	Level->SetVisibility(TAttribute<EVisibility>::CreateLambda([Session] { return Session->bVersus || Session->bPractice ? EVisibility::Hidden : EVisibility::Visible; }));
	Board->AddSlot().Position(FVector2D(1290, 806)).Size(FVector2D(270, 62))[Level];
	const TSharedRef<SWidget> Go = Button(T(TEXT("FIGHT!")), Actions.Fight, 60);
	FightButton = Go;
	Board->AddSlot().Position(FVector2D(655, 776)).Size(FVector2D(290, 96))[Go];
	Board->AddSlot().Position(FVector2D(34, 28)).Size(FVector2D(150, 56))[Button(T(TEXT("BACK")), Actions.Title, 26, Green)];
	Board->AddSlot().Position(FVector2D(1386, 28)).Size(FVector2D(180, 56))[Button(TAttribute<FText>::CreateLambda([this] { return T(bMoves ? TEXT("POSTERS") : TEXT("MOVES")); }), [this] { bMoves = !bMoves; }, 26, Green)];
	First = Cards[FMath::Max(0, UFightSession::Order().Find(Session->Picks[0]))];
	ChildSlot[SNew(SOverlay)
		+ SOverlay::Slot()[SNew(SInk).OnDraw([](FInkPen& Pen) { Pen.Rect(FVector2f(-50, -50), FVector2f(9000, 6000), Hex(TEXT("0c2320"))); })]
		+ SOverlay::Slot()[Stage(SNew(SInk).OnDraw([this](FInkPen& Pen) { Draw(Pen); }))]
		+ SOverlay::Slot()[Stage(Board)]];
}

void SSelectScreen::Back()
{
	if (bMoves)
	{
		bMoves = false;
		return;
	}
	Actions.Title();
}

int32 SSelectScreen::Looking() const
{
	for (int32 i = 0; i < FMath::Min(MaxCards, UFightSession::Order().Num()); ++i)
	{
		const TSharedPtr<SWidget> C = Cards[i].Pin();
		if (C && (C->HasKeyboardFocus() || C->IsHovered()))
		{
			return i;
		}
	}
	return INDEX_NONE;
}

void SSelectScreen::Tick(const FGeometry& Geometry, double Now, float Dt)
{
	SCompoundWidget::Tick(Geometry, Now, Dt);
	const int32 On = Looking();
	Last = On != INDEX_NONE ? On : Last;
	for (int32 i = 0; i < FMath::Min(MaxCards, UFightSession::Order().Num()); ++i)
	{
		Hot[i] = FMath::FInterpConstantTo(Hot[i], i == On ? 1.f : 0.f, Dt, 6.f);
		if (Studio.IsValid())
		{
			Studio->Roar[i] = Hot[i] * 0.8f;
		}
	}
}

void SSelectScreen::Pick(int32 Which)
{
	UFightSession* Session = UFightSession::Get(World.Get());
	Session->Picks[Side] = UFightSession::Order()[Which];
	if (Sound)
	{
		Sound(*(TEXT("roar_") + Session->Picks[Side].ToString()), 0.7f);
	}
	if (Side == 0)
	{
		Side = 1;
		return;
	}
	Side = 0;
	if (const TSharedPtr<SWidget> Go = FightButton.Pin())
	{
		FSlateApplication::Get().SetKeyboardFocus(Go, EFocusCause::Navigation);
	}
}

void SSelectScreen::Draw(FInkPen& Pen)
{
	UFightSession* Session = UFightSession::Get(World.Get());
	if (!Session)
	{
		return;
	}
	const float Now = Age();
	Pen.Rect(FVector2f(0, 0), FVector2f(1600, 900), Hex(TEXT("123a33")));
	for (int32 i = 0; i < 15; ++i) // Leaves hanging into the picture.
	{
		const float X = i * 128.f - 60.f + FMath::Sin(Now * 0.5f + i) * 6.f;
		for (int32 k = 0; k < 5; ++k)
		{
			const float A = UE_HALF_PI + (k - 2) * 0.34f;
			const FVector2f Top(X, -20);
			Pen.Spike(Top, Top + FVector2f(FMath::Cos(A), FMath::Sin(A)) * (150.f + (i % 3) * 40.f), 30.f, (k - 2) * 7.f, i % 2 ? Hex(TEXT("0f2f2a")) : Hex(TEXT("195046")));
		}
	}
	Pen.Rect(FVector2f(0, 700), FVector2f(1600, 200), Deep);
	Pen.Rect(FVector2f(0, 696), FVector2f(1600, 8), Ink);
	Pen.Text(Side == 0 ? TEXT("CHOOSE YOUR BEAST") : Session->bVersus ? TEXT("PLAYER 2, CHOOSE") : TEXT("CHOOSE YOUR VICTIM"), FVector2f(800, 62), 72, Side == 0 ? Gold : Hex(TEXT("7fd8ff")), 6);
	for (int32 i = 0; i < FMath::Min(MaxCards, UFightSession::Order().Num()) && !bMoves; ++i)
	{
		DrawCard(Pen, i);
	}
	if (bMoves)
	{
		DrawMoves(Pen, *Session, *Session->Species(Last != INDEX_NONE ? UFightSession::Order()[Last] : Session->Picks[0]), Side, FVector2f(330, 120), 940.f);
	}
	Pen.Text(TEXT("ARENA:  THE JUNGLE"), FVector2f(800, 744), 26, Hex(TEXT("9ed08f")), 3);
	const int32 On = Looking();
	const UAnimalSpecies& S = *Session->Species(On != INDEX_NONE ? UFightSession::Order()[On] : bMoves && Last != INDEX_NONE ? UFightSession::Order()[Last] : Session->Picks[Side]);
	for (int32 i = 0; i < S.Traits.Num(); ++i)
	{
		Pen.Text(TEXT("\u2022 ") + S.Traits[i], FVector2f(336, 742 + i * 36), 18, Paper, 0, 0.f);
	}
	TArray<FString> Lines;
	S.Blurb.ParseIntoArrayLines(Lines);
	float Y = 742;
	for (const FString& Line : Lines) // Wrapped by hand: the column is narrow.
	{
		TArray<FString> Parts;
		Line.ParseIntoArray(Parts, TEXT(" "));
		FString Row;
		for (const FString& W : Parts)
		{
			if (FInkPen::Measure(Row + W, 18) > 290.f)
			{
				Pen.Text(Row, FVector2f(972, Y), 18, Paper, 0, 0.f);
				Row.Reset();
				Y += 25;
			}
			Row += W + TEXT(" ");
		}
		Pen.Text(Row, FVector2f(972, Y), 18, Paper, 0, 0.f);
		Y += 30;
	}
}

/** A fighter poster: big scowling face, name, what it is good at. */
void SSelectScreen::DrawCard(FInkPen& Pen, int32 i)
{
	UFightSession* Session = UFightSession::Get(World.Get());
	const FName Id = UFightSession::Order()[i];
	const UAnimalSpecies& S = *Session->Species(Id);
	const FVector2f Lift = CardAt(i) - FVector2f(0, 6.f * Hot[i]);
	const FLinearColor Deepest(0.008f, 0.007f, 0.006f, 1.f);
	Pen.Panel(Lift, FVector2f(CardWide, CardHigh), FMath::Lerp(S.Accent * 0.18f, Paper, Hot[i] * 0.8f).CopyWithNewOpacity(1.f), 6, 12);
	if (Films[i].GetResourceObject())
	{
		Pen.Picture(Lift + FVector2f(8, 8), FVector2f(CardWide - 16, CardHigh - 16), &Films[i]);
	}
	// Name along the foot, what it is good at down the side; the face has the rest.
	Pen.Rect(Lift + FVector2f(8, CardHigh - 66), FVector2f(CardWide - 16, 58), Deepest.CopyWithNewOpacity(0.86f));
	const FString Name = S.DisplayName.ToString();
	Pen.Text(Name, Lift + FVector2f(CardWide * 0.5f, CardHigh - 47), Name.Len() > 12 ? 25 : Name.Len() > 9 ? 29 : 36, S.Accent, 5);
	Pen.Text(S.Title.ToString(), Lift + FVector2f(CardWide * 0.5f, CardHigh - 20), 17, Paper, 2);
	const float Column = CardWide - 106;
	Pen.Rect(Lift + FVector2f(Column - 8, 8), FVector2f(106, CardHigh - 74), Deepest.CopyWithNewOpacity(0.62f));
	int32 Row = 0;
	for (const TPair<FString, float>& Stat : S.Stats)
	{
		const FVector2f P = Lift + FVector2f(Column, 16 + Row++ * 37);
		Pen.Text(Stat.Key, P + FVector2f(0, 8), 14, Paper, 0, 0.f);
		for (int32 k = 0; k < 8; ++k)
		{
			Pen.Rect(P + FVector2f(k * 11.6f, 18), FVector2f(9.8f, 9), k < FMath::RoundToInt(Stat.Value * 8.f) ? S.Accent : FLinearColor(1, 1, 1, 0.14f));
		}
	}
	for (int32 b = 0; b < 2; ++b)
	{
		if (Session->Picks[b] == Id)
		{
			const FVector2f P = Lift + FVector2f(b == 0 ? 12 : 104, 14);
			Pen.Panel(P, FVector2f(84, 36), b == 0 ? Blood : Blue, 4, 8);
			Pen.Text(b == 0 ? TEXT("P1") : Session->bVersus ? TEXT("P2") : TEXT("CPU"), P + FVector2f(42, 18), 23, FLinearColor::White, 3);
		}
	}
}

// ---------------------------------------------------------------- settings

UAnimalSettings& SSettingsPanel::Settings() const
{
	return *UFightSession::Get(World.Get())->Settings;
}

TSharedRef<SWidget> SSettingsPanel::Slider(const TCHAR* Name, float UAnimalSettings::*Value)
{
	static const FSliderStyle Style = FSliderStyle()
		.SetNormalBarImage(FSlateColorBrush(FLinearColor(0.25f, 0.03f, 0.02f))).SetHoveredBarImage(FSlateColorBrush(FLinearColor(0.45f, 0.05f, 0.03f))).SetDisabledBarImage(FSlateColorBrush(Ink))
		.SetNormalThumbImage(FSlateRoundedBoxBrush(Gold, 6.f, Ink, 3.f, FVector2f(18, 26))).SetHoveredThumbImage(FSlateRoundedBoxBrush(FLinearColor::White, 6.f, Ink, 3.f, FVector2f(18, 26)))
		.SetBarThickness(12.f);
	return SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight()[Words(T(Name), 21, Paper)]
		+ SVerticalBox::Slot().AutoHeight()[SNew(SBox).HeightOverride(28)[SNew(SSlider).Style(&Style).StepSize(0.05f).MouseUsesStep(true).Value(Settings().*Value)
			.OnValueChanged_Lambda([this, Value](float V)
			{
				Settings().*Value = V;
				Settings().Commit(World.Get());
				if (Sound)
				{
					Sound(TEXT("tick"), 0.7f);
				}
			})]];
}

TSharedRef<SWidget> SSettingsPanel::Toggle(const TCHAR* Name, bool UAnimalSettings::*Value)
{
	return Button(TAttribute<FText>::CreateLambda([this, Name, Value] { return T(FString(Name) + (Settings().*Value ? TEXT(":  ON") : TEXT(":  OFF"))); }), [this, Value]
	{
		Settings().*Value = !(Settings().*Value);
		Settings().Commit(World.Get());
	}, 23, Green, true);
}

TSharedRef<SWidget> SSettingsPanel::Choice(const TCHAR* Name, int32 UAnimalSettings::*Value, int32 Count, const TCHAR* (*Word)(int32))
{
	return Button(TAttribute<FText>::CreateLambda([this, Name, Value, Word] { return T(FString(Name) + TEXT(":  ") + Word(Settings().*Value)); }), [this, Value, Count]
	{
		Settings().*Value = (Settings().*Value + 1) % Count;
		Settings().Commit(World.Get());
	}, 23, Blue, true);
}

TSharedRef<SWidget> SSettingsPanel::KeyRow(int32 Action)
{
	const FLinearColor Tone = ActionColor(Action);
	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Words(T(AnimalActionInfo(Action).Label), 17, FMath::Lerp(Tone, FLinearColor::White, 0.45f), 0)]
		+ SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(108).HeightOverride(38)[Button(TAttribute<FText>::CreateLambda([this, Action]
		{
			return T(Waiting == Action ? TEXT("...") : UAnimalSettings::Label(Settings().KeyFor(Profile, Action)));
		}), [this, Action]
		{
			Waiting = Action;
			Hint = FString::Printf(TEXT("Press a key for \"%s\"  (Esc cancels)"), AnimalActionInfo(Action).Label);
		}, 18, Tone)]];
}

void SSettingsPanel::Construct(const FArguments& Args)
{
	World = Args._World;
	OnDone = Args._OnDone;
	const FString Usual = TEXT("Click a key, then press the new one. Duplicates swap places.");
	Hint = Usual;
	TSharedRef<SVerticalBox> Left = SNew(SVerticalBox);
	auto Add = [&Left](TSharedRef<SWidget> W) { Left->AddSlot().AutoHeight().Padding(0, 3)[W]; };
	Add(Slider(TEXT("VOLUME"), &UAnimalSettings::MasterVolume));
	Add(Slider(TEXT("JUNGLE AMBIENCE"), &UAnimalSettings::AmbienceVolume));
	Add(Slider(TEXT("SCREEN SHAKE"), &UAnimalSettings::ScreenShake));
	Add(Toggle(TEXT("HIT-STOP"), &UAnimalSettings::bHitStop));
	Add(Toggle(TEXT("X-RAY IMPACTS"), &UAnimalSettings::bXray));
	Add(Toggle(TEXT("BLOOD"), &UAnimalSettings::bGore));
	Add(Toggle(TEXT("FULLSCREEN"), &UAnimalSettings::bFullscreen));
	Add(Toggle(TEXT("LIGHTNING FLASHES"), &UAnimalSettings::bFlashes));
	Add(Choice(TEXT("GRAPHICS"), &UAnimalSettings::Quality, 4, &UAnimalSettings::QualityName));
	Add(Choice(TEXT("WEATHER"), &UAnimalSettings::Weather, 5, &UAnimalSettings::WeatherName));
	Add(Choice(TEXT("CPU"), &UAnimalSettings::Difficulty, 3, &UAnimalSettings::DifficultyName));
	const TSharedRef<SWidget> Done = Button(T(TEXT("DONE")), [this] { Back(); }, 34);
	Add(Done);
	First = Done;

	TSharedRef<SHorizontalBox> Tabs = SNew(SHorizontalBox);
	for (int32 p = 0; p < static_cast<int32>(EKeyProfile::Count); ++p)
	{
		const EKeyProfile Which = static_cast<EKeyProfile>(p);
		Tabs->AddSlot().AutoWidth().Padding(0, 0, 12, 0)[Button(T(UAnimalSettings::ProfileName(Which)), [this, Which, Usual]
		{
			Profile = Which;
			Waiting = INDEX_NONE;
			Hint = Usual;
		}, 20, TAttribute<FLinearColor>::CreateLambda([this, Which] { return Profile == Which ? Hex(TEXT("c08a20")) : Blue; }))];
	}
	TSharedRef<SGridPanel> Grid = SNew(SGridPanel).FillColumn(0, 1.f).FillColumn(1, 1.f);
	const int32 Half = (NumAnimalActions + 1) / 2;
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		Grid->AddSlot(i / Half, i % Half).Padding(0, 1, 24, 1)[KeyRow(i)];
	}
	ChildSlot[SNew(SOverlay)
		+ SOverlay::Slot()[SNew(SInk).OnDraw([](FInkPen& Pen) { Pen.Rect(FVector2f(-50, -50), FVector2f(9000, 6000), Deep.CopyWithNewOpacity(0.95f)); })]
		+ SOverlay::Slot()[Stage(SNew(SCanvas)
			+ At(70, 14, 700, 100)[Words(T(TEXT("SETTINGS")), 66, Gold, 6)]
			+ At(70, 112, 500, 780)[Left]
			+ At(640, 60, 940, 48)[Tabs]
			+ At(640, 116, 940, 34)[Words(TAttribute<FText>::CreateLambda([this] { return T(Hint); }), 19, Paper, 0)]
			+ At(640, 150, 940, 680)[Grid]
			+ At(1290, 838, 280, 50)[Button(T(TEXT("RESET THESE KEYS")), [this] { Settings().ResetKeys(Profile); Settings().Commit(World.Get()); }, 21)])]];
}

void SSettingsPanel::Back()
{
	OnDone();
}

/** While waiting for a key every press belongs to the binding, even Space and the arrows. */
FReply SSettingsPanel::OnPreviewKeyDown(const FGeometry& Geometry, const FKeyEvent& Event)
{
	if (Waiting == INDEX_NONE)
	{
		return FReply::Unhandled();
	}
	if (Event.GetKey() != EKeys::Escape && !Settings().Rebind(Profile, Waiting, Event.GetKey()))
	{
		Hint = TEXT("The game needs that key. Pick another.");
		return FReply::Handled();
	}
	Waiting = INDEX_NONE;
	Hint = TEXT("Click a key, then press the new one. Duplicates swap places.");
	Settings().Commit(World.Get());
	if (Sound)
	{
		Sound(TEXT("select"), 0.7f);
	}
	return FReply::Handled();
}

// ---------------------------------------------------------------- pause and result

void SPauseScreen::Construct(const FArguments& Args)
{
	Actions = Args._Actions;
	const TSharedRef<SWidget> Go = Button(T(TEXT("KEEP MAULING")), Actions.Resume, 34);
	const TWeakObjectPtr<UObject> World = Args._World;
	First = Go;
	ChildSlot[SNew(SOverlay)
		+ SOverlay::Slot()[SNew(SInk).OnDraw([](FInkPen& Pen) { Pen.Rect(FVector2f(-50, -50), FVector2f(9000, 6000), Deep.CopyWithNewOpacity(0.8f)); })]
		+ SOverlay::Slot()[Stage(SNew(SInk).OnDraw([World](FInkPen& Pen)
		{
			Pen.Text(TEXT("HOLD STILL"), FVector2f(290, 150), 72, Gold, 8);
			UFightSession* Session = UFightSession::Get(World.Get());
			for (int32 i = 0; Session && i < (Session->bVersus ? 2 : 1); ++i)
			{
				DrawMoves(Pen, *Session, *Session->Species(Session->Picks[i]), i, FVector2f(i == 0 ? 520.f : 1050.f, 190.f), Session->bVersus ? 510.f : 1020.f);
			}
		}))]
		+ SOverlay::Slot()[Stage(SNew(SCanvas)
			+ At(90, 310, 400, 68)[Go]
			+ At(90, 394, 400, 68)[Button(T(TEXT("RESTART")), Actions.Rematch, 34)]
			+ At(90, 478, 400, 68)[Button(T(TEXT("SETTINGS")), Actions.Settings, 34, Green)]
			+ At(90, 562, 400, 68)[Button(T(TEXT("CHARACTER SELECT")), Actions.Select, 34, Green)]
			+ At(90, 646, 400, 68)[Button(T(TEXT("MAIN MENU")), Actions.Title, 34, Blue)])]];
}

void SResultScreen::Construct(const FArguments& Args)
{
	Actions = Args._Actions;
	const TSharedRef<SWidget> Go = Button(T(TEXT("REMATCH")), Actions.Rematch, 36);
	First = Go;
	ChildSlot[Stage(SNew(SCanvas)
		+ At(330, 806, 280, 70)[Go]
		+ At(640, 806, 380, 70)[Button(T(TEXT("CHARACTER SELECT")), Actions.Select, 36, Green)]
		+ At(1050, 806, 260, 70)[Button(T(TEXT("MAIN MENU")), Actions.Title, 36, Blue)])];
}

// ---------------------------------------------------------------- tuning

void STuningPanel::Construct(const FArguments& Args)
{
	const TWeakObjectPtr<UObject> World = Args._World;
	auto Live = [World]() -> AFightDirector*
	{
		const AAnimalGameMode* Mode = World.IsValid() ? World->GetWorld()->GetAuthGameMode<AAnimalGameMode>() : nullptr;
		return Mode ? Mode->Director.Get() : nullptr;
	};
	TSharedRef<SVerticalBox> List = SNew(SVerticalBox);
	const FAnimalTuning Now = Live() ? Live()->InUse : FAnimalTuning();
	const FAnimalTuning Plain;
	for (TFieldIterator<FFloatProperty> It(FAnimalTuning::StaticStruct()); It; ++It)
	{
		const FFloatProperty* Property = *It;
		const float Usual = FMath::Max(Property->GetPropertyValue_InContainer(&Plain), 0.01f);
		const float Start = Property->GetPropertyValue_InContainer(&Now);
		const float Top = FMath::Max(Usual * 3.f, Start);
		const TSharedRef<float> Shown = MakeShared<float>(Start);
		List->AddSlot().AutoHeight().Padding(0, 1)[SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f)[Words(T(FName::NameToDisplayString(Property->GetName(), false)), 15, Paper, 0)]
			+ SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(140)[SNew(SSlider).IsFocusable(false).Value(Start / Top).OnValueChanged_Lambda([Live, Property, Top, Shown](float V)
			{
				*Shown = V * Top;
				if (AFightDirector* D = Live())
				{
					Property->SetPropertyValue_InContainer(&D->InUse, *Shown);
					D->Retune();
				}
			})]]
			+ SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(62).HAlign(HAlign_Right)[Words(TAttribute<FText>::CreateLambda([Shown] { return T(FString::Printf(TEXT("%.2f"), *Shown)); }), 15, Paper, 0)]]];
	}
	ChildSlot[Stage(SNew(SCanvas) + At(1130, 200, 450, 500)
		[SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("GenericWhiteBox")).BorderBackgroundColor(Deep.CopyWithNewOpacity(0.95f)).Padding(12)
			[SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight()[Words(T(TEXT("PHYSICS AND DAMAGE, LIVE  (F3)")), 18, Gold)]
				+ SVerticalBox::Slot().FillHeight(1.f)[SNew(SScrollBox) + SScrollBox::Slot()[List]]
				+ SVerticalBox::Slot().AutoHeight()[Words(T(TEXT("Lasts until you leave the match. To keep a number, put it in DA_Tuning.")), 13, Paper, 0)]]])];
}

// ---------------------------------------------------------------- the wipe

void SWipe::Construct(const FArguments& Args)
{
	SetVisibility(EVisibility::HitTestInvisible);
	ChildSlot[Stage(SNew(SInk).OnDraw([this](FInkPen& Pen)
	{
		const float Since = FPlatformTime::Seconds() - Began;
		const float Age = bHeld ? FMath::Min(Since, In + 0.1f) : Since;
		if (Age > In + Out + 0.2f)
		{
			return;
		}
		// Covers the picture for a moment longer than the change takes.
		const float X = Age < In ? FMath::Lerp(-3600.f, -700.f, 1.f - FMath::Square(1.f - Age / In)) : Age < In + 0.2f ? -700.f : FMath::Lerp(-700.f, 3000.f, FMath::Square((Age - In - 0.2f) / Out));
		for (int32 i = 0; i < 5; ++i) // Five claws abreast.
		{
			const FVector2f Slash[4] = { { X, i * 190.f - 40.f }, { X + 3000.f, i * 190.f - 60.f }, { X + 3250.f + (i % 2) * 90.f, i * 190.f + 60.f }, { X - 200.f, i * 190.f + 200.f } };
			Pen.Shape(Slash, Ink);
		}
		Pen.Rect(FVector2f(X + 100.f, -60.f), FVector2f(2800.f, 1020.f), Ink);
	}))];
}
