#pragma once

#include "CoreMinimal.h"
#include "Game/AnimalSettings.h"
#include "Widgets/SCompoundWidget.h"

class AAnimalPlayerController;
class APortraitStudio;

/** What a screen's buttons can ask the game to do. */
struct FMenuActions
{
	TFunction<void()> Title, Select, Fight, Rematch, Resume, Settings, Quit;
};

/** Every full screen: keeps its first button ready for the keyboard. */
class SAnimalScreen : public SCompoundWidget
{
public:
	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual FReply OnFocusReceived(const FGeometry& Geometry, const FFocusEvent& Event) override;
	/** Escape, or B on a pad. */
	virtual void Back() {}
	virtual FReply OnKeyDown(const FGeometry& Geometry, const FKeyEvent& Event) override;

protected:
	TWeakPtr<SWidget> First;
	float Age() const { return FPlatformTime::Seconds() - Born; }
	double Born = FPlatformTime::Seconds();
};

/** Title. The brawl behind it is the real game playing itself. */
class STitleScreen : public SAnimalScreen
{
public:
	SLATE_BEGIN_ARGS(STitleScreen) {}
		SLATE_ARGUMENT(FMenuActions, Actions)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
};

/** Pick a beast for each side, pick the crowd, start the fight. */
class SSelectScreen : public SAnimalScreen
{
public:
	SLATE_BEGIN_ARGS(SSelectScreen) {}
		SLATE_ARGUMENT(FMenuActions, Actions)
		SLATE_ARGUMENT(TWeakObjectPtr<UObject>, World)
		SLATE_ARGUMENT(TWeakObjectPtr<APortraitStudio>, Studio)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual void Back() override;
	virtual void Tick(const FGeometry& Geometry, double Now, float Dt) override;
	void Pick(int32 Which);

private:
	FMenuActions Actions;
	TWeakObjectPtr<UObject> World;
	TWeakObjectPtr<APortraitStudio> Studio;
	/** Which side the next poster is for. */
	int32 Side = 0;
	/** Shows how an animal is played instead of the posters: the one last looked at. */
	bool bMoves = false;
	int32 Last = INDEX_NONE;
	static constexpr int32 MaxCards = 10;
	/** Four to a row. */
	static FVector2f CardAt(int32 i) { return FVector2f(25 + (i % 5) * 310, 122 + (i / 5) * 287); }
	static constexpr float CardWide = 300.f, CardHigh = 274.f;
	TWeakPtr<SWidget> Cards[MaxCards];
	TWeakPtr<SWidget> FightButton;
	float Hot[MaxCards] = {};
	FSlateBrush Films[MaxCards];

	void Draw(class FInkPen& Pen);
	void DrawCard(FInkPen& Pen, int32 i);
	int32 Looking() const;
};

/** Options and key rebinding, over whatever opened it. */
class SSettingsPanel : public SAnimalScreen
{
public:
	SLATE_BEGIN_ARGS(SSettingsPanel) {}
		SLATE_ARGUMENT(TWeakObjectPtr<UObject>, World)
		SLATE_ARGUMENT(TFunction<void()>, OnDone)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual void Back() override;
	virtual FReply OnPreviewKeyDown(const FGeometry& Geometry, const FKeyEvent& Event) override;

private:
	TWeakObjectPtr<UObject> World;
	TFunction<void()> OnDone;
	EKeyProfile Profile = EKeyProfile::Solo;
	int32 Waiting = INDEX_NONE;
	FString Hint;

	UAnimalSettings& Settings() const;
	TSharedRef<SWidget> Slider(const TCHAR* Name, float UAnimalSettings::*Value);
	TSharedRef<SWidget> Toggle(const TCHAR* Name, bool UAnimalSettings::*Value);
	TSharedRef<SWidget> Choice(const TCHAR* Name, int32 UAnimalSettings::*Value, int32 Count, const TCHAR* (*Word)(int32));
	TSharedRef<SWidget> KeyRow(int32 Action);
};

class SPauseScreen : public SAnimalScreen
{
public:
	SLATE_BEGIN_ARGS(SPauseScreen) {}
		SLATE_ARGUMENT(FMenuActions, Actions)
		SLATE_ARGUMENT(TWeakObjectPtr<UObject>, World)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual void Back() override { Actions.Resume(); }

private:
	FMenuActions Actions;
};

/** The buttons under the verdict; the HUD draws the verdict itself. */
class SResultScreen : public SAnimalScreen
{
public:
	SLATE_BEGIN_ARGS(SResultScreen) {}
		SLATE_ARGUMENT(FMenuActions, Actions)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	virtual void Back() override { Actions.Title(); }

private:
	FMenuActions Actions;
};

/** F3: every number in the tuning as a live slider, built from the struct itself. */
class STuningPanel : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(STuningPanel) {}
		SLATE_ARGUMENT(TWeakObjectPtr<UObject>, World)
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
};

/** The claw-wipe between screens: ink sweeps in, the change happens, ink sweeps out. */
class SWipe : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SWipe) {}
	SLATE_END_ARGS()
	void Construct(const FArguments& Args);
	void Start() { Began = FPlatformTime::Seconds(); }
	/** Keeps the picture covered for as long as it takes to have the next one ready. */
	void Hold(bool bOn)
	{
		if (bHeld && !bOn) { Began = FPlatformTime::Seconds() - In - 0.1; }
		bHeld = bOn;
	}
	static constexpr float In = 0.22f;
	static constexpr float Out = 0.26f;

private:
	double Began = -100.0;
	bool bHeld = false;
};
