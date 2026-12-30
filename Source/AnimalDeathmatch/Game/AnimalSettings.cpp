#include "Game/AnimalSettings.h"
#include "AudioDevice.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "GameFramework/GameUserSettings.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Sim/AnimalActions.h"
#include "Widgets/SWindow.h"

namespace
{
	const TCHAR* SlotName = TEXT("Settings");

	FKey DefaultKey(EKeyProfile Profile, int32 Action)
	{
		const FAnimalActionInfo& Info = AnimalActionInfo(Action);
		return FKey(Profile == EKeyProfile::Solo ? Info.SoloKey : Profile == EKeyProfile::SharedLeft ? Info.P1Key : Info.P2Key);
	}
}

int32 UAnimalSettings::Slot(EKeyProfile Profile, int32 Action)
{
	return static_cast<int32>(Profile) * NumAnimalActions + Action;
}

UAnimalSettings* UAnimalSettings::Load(bool bInReadOnly)
{
	UAnimalSettings* S = bInReadOnly ? nullptr : Cast<UAnimalSettings>(UGameplayStatics::LoadGameFromSlot(SlotName, 0));
	if (!S)
	{
		S = NewObject<UAnimalSettings>();
	}
	S->bReadOnly = bInReadOnly;
	S->Check();
	return S;
}

/** A file from an older version, or one that was tampered with, must not break anything. */
void UAnimalSettings::Check()
{
	MasterVolume = FMath::Clamp(MasterVolume, 0.f, 1.f);
	AmbienceVolume = FMath::Clamp(AmbienceVolume, 0.f, 1.f);
	ScreenShake = FMath::Clamp(ScreenShake, 0.f, 1.f);
	Difficulty = FMath::Clamp(Difficulty, 0, 2);
	Quality = FMath::Clamp(Quality, 0, 3);
	Weather = FMath::Clamp(Weather, 0, 4);
	Keys.SetNum(static_cast<int32>(EKeyProfile::Count) * NumAnimalActions);
	for (int32 p = 0; p < static_cast<int32>(EKeyProfile::Count); ++p)
	{
		TSet<FKey> Used;
		for (int32 i = 0; i < NumAnimalActions; ++i)
		{
			const FKey Key = Keys[p * NumAnimalActions + i];
			if (Key.IsValid())
			{
				Used.Add(Key);
			}
		}
		if (Used.Num() != NumAnimalActions) // Missing or doubled-up keys.
		{
			for (int32 i = 0; i < NumAnimalActions; ++i)
			{
				Keys[p * NumAnimalActions + i] = DefaultKey(static_cast<EKeyProfile>(p), i);
			}
		}
	}
}

void UAnimalSettings::Apply(const UObject* World) const
{
	if (FAudioDeviceHandle Audio = GEngine ? GEngine->GetActiveAudioDevice() : FAudioDeviceHandle())
	{
		Audio->SetTransientPrimaryVolume(MasterVolume);
	}
	if (bReadOnly || !FApp::CanEverRender())
	{
		return;
	}
	if (UGameUserSettings* User = GEngine->GetGameUserSettings())
	{
		// The scalability groups: shadows, textures, effects, reflections and so on.
		if (User->GetOverallScalabilityLevel() != Quality)
		{
			User->SetOverallScalabilityLevel(Quality);
			User->ApplyNonResolutionSettings();
		}
		// What the window is, not what the engine wrote down last: Alt+Enter and the command line change one without the other.
		const TSharedPtr<SWindow> Frame = GEngine->GameViewport ? GEngine->GameViewport->GetWindow() : nullptr;
		const bool bNow = (Frame ? Frame->GetWindowMode() : User->GetFullscreenMode()) != EWindowMode::Windowed;
		if (bNow != bFullscreen && !GIsEditor)
		{
			User->SetFullscreenMode(bFullscreen ? EWindowMode::WindowedFullscreen : EWindowMode::Windowed);
			User->SetScreenResolution(bFullscreen ? User->GetDesktopResolution() : FIntPoint(1600, 900));
			User->ApplyResolutionSettings(false);
		}
	}
}

void UAnimalSettings::Commit(const UObject* World)
{
	Check();
	Apply(World);
	OnChanged.Broadcast();
	Keep();
}

void UAnimalSettings::Keep()
{
	if (!bReadOnly)
	{
		UGameplayStatics::SaveGameToSlot(this, SlotName, 0);
	}
}

FKey UAnimalSettings::KeyFor(EKeyProfile Profile, int32 Action) const
{
	return Keys[Slot(Profile, Action)];
}

bool UAnimalSettings::Rebind(EKeyProfile Profile, int32 Action, const FKey& Key)
{
	static const FKey Reserved[] = { EKeys::Escape, EKeys::F1, EKeys::F2, EKeys::F3, EKeys::F4, EKeys::F5, EKeys::F6, EKeys::F7, EKeys::F8, EKeys::F9, EKeys::F11, EKeys::Tab };
	if (!Key.IsValid() || Key.IsMouseButton() || Key.IsGamepadKey() || Key.IsAnalog() || MakeArrayView(Reserved).Contains(Key))
	{
		return false;
	}
	const FKey Old = KeyFor(Profile, Action);
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		if (i != Action && KeyFor(Profile, i) == Key)
		{
			Keys[Slot(Profile, i)] = Old;
		}
	}
	Keys[Slot(Profile, Action)] = Key;
	return true;
}

void UAnimalSettings::ResetKeys(EKeyProfile Profile)
{
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		Keys[Slot(Profile, i)] = DefaultKey(Profile, i);
	}
}

FString UAnimalSettings::Label(const FKey& Key)
{
	static const TMap<FKey, FString> Short = {
		{ EKeys::SpaceBar, TEXT("SPACE") }, { EKeys::Up, TEXT("\u2191") }, { EKeys::Down, TEXT("\u2193") }, { EKeys::Left, TEXT("\u2190") }, { EKeys::Right, TEXT("\u2192") },
		{ EKeys::NumPadZero, TEXT("N0") }, { EKeys::NumPadOne, TEXT("N1") }, { EKeys::NumPadTwo, TEXT("N2") }, { EKeys::NumPadThree, TEXT("N3") }, { EKeys::NumPadFour, TEXT("N4") },
		{ EKeys::NumPadFive, TEXT("N5") }, { EKeys::NumPadSix, TEXT("N6") }, { EKeys::NumPadSeven, TEXT("N7") }, { EKeys::NumPadEight, TEXT("N8") }, { EKeys::NumPadNine, TEXT("N9") },
		{ EKeys::Add, TEXT("N+") }, { EKeys::Subtract, TEXT("N-") }, { EKeys::Multiply, TEXT("N*") }, { EKeys::Divide, TEXT("N/") }, { EKeys::Decimal, TEXT("N.") },
		{ EKeys::Enter, TEXT("Enter") }, { EKeys::BackSpace, TEXT("Bksp") }, { EKeys::Insert, TEXT("Ins") }, { EKeys::PageUp, TEXT("PgUp") }, { EKeys::PageDown, TEXT("PgDn") }, { EKeys::Delete, TEXT("Del") },
	};
	const FString* Found = Short.Find(Key);
	return Found ? *Found : Key.GetDisplayName(false).ToString();
}

const TCHAR* UAnimalSettings::ActionColor(int32 Action)
{
	const EAnimalAction A = static_cast<EAnimalAction>(Action);
	if (A <= EAnimalAction::ElbowLDown) { return TEXT("e8773c"); }
	if (A <= EAnimalAction::ElbowRDown) { return TEXT("e8402c"); }
	if (A <= EAnimalAction::KneeLDown) { return TEXT("3f9fd8"); }
	if (A <= EAnimalAction::KneeRDown) { return TEXT("2f6fd0"); }
	if (A <= EAnimalAction::HeadDown) { return TEXT("c06be0"); }
	switch (A)
	{
	case EAnimalAction::JawOpen:
	case EAnimalAction::Grab: return TEXT("ff5d8f");
	case EAnimalAction::TailUp:
	case EAnimalAction::TailDown: return TEXT("2fb3a0");
	case EAnimalAction::Leap:
	case EAnimalAction::Turn: return TEXT("ff9f2e");
	default: return TEXT("4fae58");
	}
}

const TCHAR* UAnimalSettings::DifficultyName(int32 i)
{
	static const TCHAR* Names[3] = { TEXT("CUB"), TEXT("BRUTE"), TEXT("APEX") };
	return Names[FMath::Clamp(i, 0, 2)];
}

const TCHAR* UAnimalSettings::QualityName(int32 i)
{
	static const TCHAR* Names[4] = { TEXT("LOW"), TEXT("MEDIUM"), TEXT("HIGH"), TEXT("ULTRA") };
	return Names[FMath::Clamp(i, 0, 3)];
}

const TCHAR* UAnimalSettings::WeatherName(int32 i)
{
	static const TCHAR* Names[5] = { TEXT("CHANGING"), TEXT("CLEAR"), TEXT("MIST"), TEXT("RAIN"), TEXT("STORM") };
	return Names[FMath::Clamp(i, 0, 4)];
}

const TCHAR* UAnimalSettings::ProfileName(EKeyProfile Profile)
{
	static const TCHAR* Names[3] = { TEXT("SOLO"), TEXT("PLAYER 1 (SHARED)"), TEXT("PLAYER 2 (SHARED)") };
	return Names[FMath::Clamp(static_cast<int32>(Profile), 0, 2)];
}
