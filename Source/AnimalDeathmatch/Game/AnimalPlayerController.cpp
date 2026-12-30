#include "Game/AnimalPlayerController.h"
#include "AnimalDeathmatch.h"
#include "Components/InputComponent.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "EnhancedInputSubsystems.h"
#include "EnhancedPlayerInput.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/AnimalGameMode.h"
#include "Game/FightDirector.h"
#include "Game/FightMatch.h"
#include "Game/FightSession.h"
#include "Game/Menus.h"
#include "Game/PortraitStudio.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Sim/FightSim.h"
#include "UObject/ConstructorHelpers.h"

AAnimalPlayerController::AAnimalPlayerController()
{
	bAutoManageActiveCameraTarget = false;
	for (const TCHAR* Prefix : { TEXT("IA_"), TEXT("IA_P2_") })
	{
		for (int32 i = 0; i < NumAnimalActions; ++i)
		{
			ConstructorHelpers::FObjectFinder<UInputAction> Found(*FString::Printf(TEXT("/Game/AnimalDeathmatch/Input/Actions/%s%s"), Prefix, AnimalActionInfo(i).Name));
			Actions.Add(Found.Object);
		}
	}
}

AAnimalGameMode* AAnimalPlayerController::Mode() const
{
	return GetWorld()->GetAuthGameMode<AAnimalGameMode>();
}

void AAnimalPlayerController::BeginPlay()
{
	Super::BeginPlay();
	SetInputMode(FInputModeGameOnly());
	ApplyContexts();
	if (GEngine && GEngine->GameViewport)
	{
		SAssignNew(Ink, SWipe);
		GEngine->GameViewport->AddViewportWidgetContent(Ink.ToSharedRef(), 100);
	}
	if (FSlateApplication::IsInitialized() && !FString(FCommandLine::Get()).Contains(TEXT("AnimalTest=")))
	{
		Leaving = FSlateApplication::Get().OnApplicationActivationStateChanged().AddWeakLambda(this, [this](const bool bActive) { bAway = !bActive; });
	}
}

void AAnimalPlayerController::EndPlay(const EEndPlayReason::Type Reason)
{
	if (Leaving.IsValid() && FSlateApplication::IsInitialized())
	{
		FSlateApplication::Get().OnApplicationActivationStateChanged().Remove(Leaving);
	}
	if (UGameViewportClient* View = GEngine ? GEngine->GameViewport.Get() : nullptr)
	{
		for (TSharedPtr<SWidget> W : { Screen, Over, Tuner, TSharedPtr<SWidget>(Ink) })
		{
			if (W)
			{
				View->RemoveViewportWidgetContent(W.ToSharedRef());
			}
		}
	}
	Screen.Reset();
	Over.Reset();
	Tuner.Reset();
	Ink.Reset();
	Super::EndPlay(Reason);
}

void AAnimalPlayerController::SetupInputComponent()
{
	Super::SetupInputComponent();
	auto Bind = [this](const FKey& Key, void (AAnimalPlayerController::*What)())
	{
		InputComponent->BindKey(Key, IE_Pressed, this, What);
	};
	Bind(EKeys::Escape, &AAnimalPlayerController::Escape);
	Bind(EKeys::Tab, &AAnimalPlayerController::ToggleLabels);
	Bind(EKeys::F1, &AAnimalPlayerController::ToggleHelp);
	Bind(EKeys::F2, &AAnimalPlayerController::ToggleShared);
	Bind(EKeys::F3, &AAnimalPlayerController::ToggleTuning);
	Bind(EKeys::F4, &AAnimalPlayerController::NextSkill);
	Bind(EKeys::F5, &AAnimalPlayerController::Restart);
	Bind(EKeys::F6, &AAnimalPlayerController::BreakHindLeg);
	Bind(EKeys::F7, &AAnimalPlayerController::BreakForeleg);
	Bind(EKeys::F8, &AAnimalPlayerController::BreakNeck);
	Bind(EKeys::F9, &AAnimalPlayerController::ToggleDebug);
}

// ---------------------------------------------------------------- joints

void AAnimalPlayerController::Drive(AFightDirector* InDirector)
{
	Director = InDirector;
	LabelTime = 0.f;
	bLabelsPinned = false;
}

bool AAnimalPlayerController::IsShared() const
{
	return UFightSession::Get(this)->bVersus;
}

bool AAnimalPlayerController::IsHelpShown() const
{
	return UFightSession::Get(this)->Settings->bShowGuide;
}

bool AAnimalPlayerController::AreLabelsShown() const
{
	return bLabelsPinned || LabelTime < 9.f;
}

bool AAnimalPlayerController::ProfileOf(int32 Fighter, EKeyProfile& Out) const
{
	Out = !IsShared() ? EKeyProfile::Solo : Fighter == 0 ? EKeyProfile::SharedLeft : EKeyProfile::SharedRight;
	return Fighter == 0 || IsShared();
}

void AAnimalPlayerController::ApplyContexts()
{
	UEnhancedInputLocalPlayerSubsystem* Input = ULocalPlayer::GetSubsystem<UEnhancedInputLocalPlayerSubsystem>(GetLocalPlayer());
	const UAnimalSettings* Settings = UFightSession::Get(this) ? UFightSession::Get(this)->Settings.Get() : nullptr;
	if (!Input || !Settings)
	{
		return;
	}
	Input->ClearAllMappings();
	Live = NewObject<UInputMappingContext>(this);
	for (int32 Fighter = 0; Fighter < 2; ++Fighter)
	{
		EKeyProfile Profile;
		if (!ProfileOf(Fighter, Profile))
		{
			continue;
		}
		for (int32 i = 0; i < NumAnimalActions; ++i)
		{
			Live->MapKey(Actions[Fighter * NumAnimalActions + i], Settings->KeyFor(Profile, i));
		}
	}
	Input->AddMappingContext(Live, 0);
}

void AAnimalPlayerController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	LabelTime += FMath::Min(float(FApp::GetDeltaTime()), 0.1f);
	const UEnhancedPlayerInput* Input = Cast<UEnhancedPlayerInput>(PlayerInput);
	if (!Director || !Input)
	{
		return;
	}
	const UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	const bool bPlaying = Mode()->Screen() == EAnimalScreen::Match || Mode()->Screen() == EAnimalScreen::None;
	if (bAway && Mode()->Match && Mode()->Match->Stage() != EMatchStage::Result)
	{
		Pause(); // The CPU would go on without them.
	}
	bool bAny = false;
	for (int32 Fighter = 0; Fighter < 2; ++Fighter)
	{
		EKeyProfile Profile;
		const bool bPlays = ProfileOf(Fighter, Profile) && bPlaying;
		for (int32 i = 0; i < NumAnimalActions; ++i)
		{
			const UInputAction* Action = Actions[Fighter * NumAnimalActions + i];
			// An action whose key was held while the key map changed never hears the release: ask the key too.
			const FKey Key = Settings.KeyFor(Profile, i);
			const bool bOn = bPlays && Action && Input->GetActionValue(Action).Get<bool>() && Input->IsPressed(Key);
			Director->Commands[Fighter].Value[i] = bOn ? 1.f : 0.f;
			if (bPlays && Input->WasJustPressed(Key))
			{
				Director->Taps[Fighter] |= 1ull << i;
				bAny = true;
			}
		}
	}
	if (bAny && Mode()->Match)
	{
		Mode()->Match->Hurry();
	}
}

// ---------------------------------------------------------------- screens

FMenuActions AAnimalPlayerController::Menu()
{
	FMenuActions A;
	A.Title = [this] { Mode()->GoTo(EAnimalScreen::Title); };
	A.Select = [this] { Mode()->GoTo(EAnimalScreen::Select); };
	A.Fight = A.Rematch = [this] { Mode()->GoTo(EAnimalScreen::Match); };
	A.Resume = [this] { Resume(); };
	A.Settings = [this] { OpenSettings(); };
	A.Quit = [this] { UKismetSystemLibrary::QuitGame(this, this, EQuitPreference::Quit, false); };
	return A;
}

void AAnimalPlayerController::Present(TSharedPtr<SWidget> Widget)
{
	UGameViewportClient* View = GEngine ? GEngine->GameViewport.Get() : nullptr;
	if (!View)
	{
		return;
	}
	CloseSettings();
	if (Screen)
	{
		View->RemoveViewportWidgetContent(Screen.ToSharedRef());
	}
	Screen = Widget;
	if (!Screen)
	{
		SetInputMode(FInputModeGameOnly());
		bShowMouseCursor = false;
		return;
	}
	View->AddViewportWidgetContent(Screen.ToSharedRef(), 10);
	bShowMouseCursor = true;
	SetInputMode(FInputModeUIOnly().SetWidgetToFocus(Screen).SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock));
	FlushPressedKeys();
}

void AAnimalPlayerController::ShowTitle()
{
	Present(SNew(STitleScreen).Actions(Menu()));
}

void AAnimalPlayerController::ShowSelect(APortraitStudio* Studio)
{
	Present(SNew(SSelectScreen).Actions(Menu()).World(this).Studio(Studio));
}

void AAnimalPlayerController::ShowResult()
{
	Present(SNew(SResultScreen).Actions(Menu()));
}

void AAnimalPlayerController::Pause()
{
	if (Mode()->IsChanging() || Mode()->IsCovered() || Screen)
	{
		return;
	}
	UGameplayStatics::SetGamePaused(this, true);
	Present(SNew(SPauseScreen).Actions(Menu()).World(this));
}

void AAnimalPlayerController::Resume()
{
	Present(nullptr);
	UGameplayStatics::SetGamePaused(this, false);
}

void AAnimalPlayerController::Wipe()
{
	if (Ink)
	{
		Ink->Start();
	}
}

void AAnimalPlayerController::HoldWipe(bool bOn)
{
	if (Ink)
	{
		Ink->Hold(bOn);
	}
}

void AAnimalPlayerController::OpenSettings()
{
	UGameViewportClient* View = GEngine ? GEngine->GameViewport.Get() : nullptr;
	if (!View || Over)
	{
		return;
	}
	Over = SNew(SSettingsPanel).World(this).OnDone([this]
	{
		CloseSettings();
		if (Screen)
		{
			FSlateApplication::Get().SetKeyboardFocus(Screen, EFocusCause::Navigation);
		}
	});
	View->AddViewportWidgetContent(Over.ToSharedRef(), 20);
	if (Screen) // Or the arrow keys would wander off to the buttons underneath.
	{
		Beneath = Screen->GetVisibility();
		Screen->SetVisibility(EVisibility::HitTestInvisible);
	}
	FSlateApplication::Get().SetKeyboardFocus(Over, EFocusCause::Navigation);
}

void AAnimalPlayerController::CloseSettings()
{
	if (Over && GEngine && GEngine->GameViewport)
	{
		GEngine->GameViewport->RemoveViewportWidgetContent(Over.ToSharedRef());
	}
	if (Over && Screen)
	{
		Screen->SetVisibility(Beneath);
	}
	Over.Reset();
}

// ---------------------------------------------------------------- the F keys

void AAnimalPlayerController::Escape()
{
	if (Mode()->Match)
	{
		Pause();
	}
}

void AAnimalPlayerController::Restart()
{
	if (!Mode()->Match)
	{
		return;
	}
	// It lies between keys that are pressed in the middle of a fight, and throws the score away.
	if (!UFightSession::Get(this)->bPractice && !IsRestartAsked())
	{
		RestartAsked = FPlatformTime::Seconds();
		return;
	}
	RestartAsked = -100.0;
	Mode()->GoTo(EAnimalScreen::Match);
}

void AAnimalPlayerController::ToggleShared()
{
	UFightSession* Session = UFightSession::Get(this);
	Session->bVersus = !Session->bVersus;
	Session->bPractice = false;
	ApplyContexts();
	if (Mode()->Match)
	{
		Mode()->Match->Drive();
	}
}

void AAnimalPlayerController::NextSkill()
{
	UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	Settings.Difficulty = (Settings.Difficulty + 1) % 3;
	Settings.Commit(this);
}

void AAnimalPlayerController::ToggleHelp()
{
	UAnimalSettings& Settings = *UFightSession::Get(this)->Settings;
	Settings.bShowGuide = !Settings.bShowGuide;
	Settings.Commit(this);
}

void AAnimalPlayerController::ToggleLabels()
{
	bLabelsPinned = !AreLabelsShown();
	LabelTime = 100.f;
}

void AAnimalPlayerController::ToggleTuning()
{
	UGameViewportClient* View = GEngine ? GEngine->GameViewport.Get() : nullptr;
	if (!View)
	{
		return;
	}
	if (Tuner)
	{
		View->RemoveViewportWidgetContent(Tuner.ToSharedRef());
		Tuner.Reset();
		bShowMouseCursor = false;
		SetInputMode(FInputModeGameOnly());
		return;
	}
	Tuner = SNew(STuningPanel).World(this);
	View->AddViewportWidgetContent(Tuner.ToSharedRef(), 5);
	bShowMouseCursor = true;
	SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false)); // Play on while tuning.
}

void AAnimalPlayerController::BreakHindLeg() { Injure(TEXT("thigh_l"), 0); }
void AAnimalPlayerController::BreakForeleg() { Injure(TEXT("forearm_r"), 0); }
void AAnimalPlayerController::BreakNeck() { Injure(TEXT("neck"), 0); }

void AAnimalPlayerController::Injure(FName Bone, int32 Zone)
{
	if (Director && (!Mode()->Match || UFightSession::Get(this)->bPractice)) // Not in a fight that counts.
	{
		Director->Order([Bone, Zone](FFightSim& Sim) { Sim.BreakBone(0, Bone, Zone); });
	}
}
