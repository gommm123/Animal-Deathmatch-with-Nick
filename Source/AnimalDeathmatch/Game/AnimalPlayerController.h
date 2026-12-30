#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "Game/AnimalSettings.h"
#include "Sim/AnimalActions.h"
#include "AnimalPlayerController.generated.h"

class AFightDirector;
class APortraitStudio;
class SWidget;
class SWipe;
class UInputAction;
class UInputMappingContext;
struct FMenuActions;

/**
 * Keyboard to joints, and the screens laid over the game. Every key is one Enhanced
 * Input action; which key it is comes from the player's settings.
 */
UCLASS()
class ANIMALDEATHMATCH_API AAnimalPlayerController : public APlayerController
{
	GENERATED_BODY()

public:
	AAnimalPlayerController();

	void Drive(AFightDirector* InDirector);
	bool IsShared() const;
	bool IsHelpShown() const;
	bool IsDebugShown() const { return bDebug; }
	/** Key pairs floating on the joints: for the first moments of a match, then with Tab. */
	bool AreLabelsShown() const;
	/** The keys a fighter is played with; false when nobody's. */
	bool ProfileOf(int32 Fighter, EKeyProfile& Out) const;

	void ApplyContexts();

	// Screens. Present(nullptr) hands the keyboard back to the animals.
	void Present(TSharedPtr<SWidget> Widget);
	void ShowTitle();
	void ShowSelect(APortraitStudio* Studio);
	void ShowResult();
	void Pause();
	void Resume();
	void Wipe();
	/** The wipe stays shut until this is called with false. */
	void HoldWipe(bool bOn);
	bool HasScreen() const { return Screen.IsValid(); }
	/** F5 was pressed once and is waiting to be meant. */
	bool IsRestartAsked() const { return FPlatformTime::Seconds() - RestartAsked < 2.0; }
	bool HasSettingsOpen() const { return Over.IsValid(); }
	void OpenSettings();

	virtual void PlayerTick(float DeltaTime) override;

protected:
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void SetupInputComponent() override;

private:
	/** [fighter][action]. The second set only has keys in shared mode. */
	UPROPERTY() TArray<TObjectPtr<UInputAction>> Actions;
	UPROPERTY(Transient) TObjectPtr<UInputMappingContext> Live;
	UPROPERTY(Transient) TObjectPtr<AFightDirector> Director;
	bool bDebug = false;
	bool bLabelsPinned = false;
	float LabelTime = 0.f;
	double RestartAsked = -100.0;
	/** The player went to another window; the fight waits as soon as it can. */
	bool bAway = false;
	FDelegateHandle Leaving;

	TSharedPtr<SWidget> Screen;
	/** How visible the screen was before the settings covered it. */
	EVisibility Beneath = EVisibility::Visible;
	/** Settings, over whatever screen opened them. */
	TSharedPtr<SWidget> Over;
	TSharedPtr<SWidget> Tuner;
	TSharedPtr<SWipe> Ink;

	class AAnimalGameMode* Mode() const;
	FMenuActions Menu();
	void CloseSettings();

	void Restart();
	void Escape();
	void ToggleShared();
	void NextSkill();
	void ToggleHelp();
	void ToggleLabels();
	void ToggleTuning();
	void ToggleDebug() { bDebug = !bDebug; }
	/** Practice injuries, to feel what each one does to the body. */
	void BreakHindLeg();
	void BreakForeleg();
	void BreakNeck();
	void Injure(FName Bone, int32 Zone);
};
