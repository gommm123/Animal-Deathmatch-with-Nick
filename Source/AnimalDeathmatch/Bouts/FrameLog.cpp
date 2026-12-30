#include "Bouts/FrameLog.h"
#include "AnimalDeathmatch.h"
#include "DynamicRHI.h"
#include "Engine/Engine.h"
#include "GameFramework/GameUserSettings.h"
#include "HAL/IConsoleManager.h"
#include "HAL/PlatformMemory.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "RenderTimer.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "UObject/UObjectIterator.h"
#include "RHIGlobals.h"
#include "UnrealClient.h"
#if PLATFORM_WINDOWS
#include "Windows/AllowWindowsPlatformTypes.h"
#include <dxgi1_4.h>
#include "Windows/HideWindowsPlatformTypes.h"
#endif

namespace
{
	/** What this program itself has on the graphics card, MB. */
	double OnTheCard()
	{
		double Most = 0.0;
#if PLATFORM_WINDOWS
		IDXGIFactory1* Factory = nullptr;
		if (SUCCEEDED(CreateDXGIFactory1(__uuidof(IDXGIFactory1), reinterpret_cast<void**>(&Factory))))
		{
			IDXGIAdapter1* Adapter = nullptr;
			for (UINT i = 0; Factory->EnumAdapters1(i, &Adapter) == S_OK; ++i)
			{
				IDXGIAdapter3* Newer = nullptr;
				if (SUCCEEDED(Adapter->QueryInterface(__uuidof(IDXGIAdapter3), reinterpret_cast<void**>(&Newer))))
				{
					DXGI_QUERY_VIDEO_MEMORY_INFO Info = {};
					Newer->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &Info);
					Most = FMath::Max(Most, double(Info.CurrentUsage) / 1048576.0);
					Newer->Release();
				}
				Adapter->Release();
			}
			Factory->Release();
		}
#endif
		return Most;
	}

	float Ms(uint32 Cycles) { return FPlatformTime::ToMilliseconds(Cycles); }

	/** The frame rate that the slowest Share of all frames average. */
	float Low(const TArray<float>& Sorted, double Share)
	{
		const int32 N = FMath::Max(1, FMath::RoundToInt(Sorted.Num() * Share));
		double Sum = 0.0;
		for (int32 i = 0; i < N; ++i) { Sum += Sorted[Sorted.Num() - 1 - i]; }
		return 1000.0 * N / Sum;
	}
}

void FFrameLog::Prepare(int32 Quality)
{
	auto Set = [](const TCHAR* Name, float Value)
	{
		if (IConsoleVariable* V = IConsoleManager::Get().FindConsoleVariable(Name)) { V->Set(Value, ECVF_SetByCode); }
	};
	if (UGameUserSettings* User = GEngine ? GEngine->GetGameUserSettings() : nullptr)
	{
		User->SetOverallScalabilityLevel(Quality); // As UAnimalSettings does for a player.
		User->ApplyNonResolutionSettings();
	}
	Set(TEXT("r.VSync"), 0);
	Set(TEXT("t.MaxFPS"), 0);
}

void FFrameLog::Start(const FString& InName)
{
	Name = InName;
	Rows.Reset();
	Rows.Reserve(20000);
	Began = Last = FPlatformTime::Seconds();
}

bool FFrameLog::HasTrials()
{
	FString List;
	if (Try.IsEmpty() && FParse::Value(FCommandLine::Get(), TEXT("BenchTry="), List, false))
	{
		List.ParseIntoArray(Try, TEXT(";"));
		With.SetNum(Try.Num());
		Without.SetNum(Try.Num());
	}
	return Try.Num() > 0;
}

void FFrameLog::Trial()
{
	constexpr double Each = 1.6, Settling = 0.5;
	const double T = Seconds() - 1.5;
	if (T < 0.0) { return; }
	const int32 Now = int32(T / Each);
	const int32 Which = (Now / 2) % Try.Num();
	const bool bOn = Now % 2 == 1;
	if (Now != Slot)
	{
		Slot = Now;
		for (const TPair<FString, FString>& W : Was)
		{
			if (W.Key.StartsWith(TEXT("hide."))) { Show(W.Key.Mid(5), true); }
			else if (IConsoleVariable* V = IConsoleManager::Get().FindConsoleVariable(*W.Key)) { V->Set(*W.Value, ECVF_SetByCode); }
		}
		Was.Reset();
		if (bOn)
		{
			TArray<FString> Pairs;
			Try[Which].ParseIntoArray(Pairs, TEXT("+"));
			for (const FString& P : Pairs)
			{
				FString Key, Value;
				P.Split(TEXT(":"), &Key, &Value);
				if (Key.StartsWith(TEXT("hide."))) { Was.Add(Key, FString()); Show(Key.Mid(5), false); }
				else if (IConsoleVariable* V = IConsoleManager::Get().FindConsoleVariable(*Key))
				{
					Was.Add(Key, V->GetString());
					V->Set(*Value, ECVF_SetByCode);
				}
			}
		}
	}
	if (FMath::Fmod(T, Each) > Settling && Rows.Num())
	{
		FSum& S = (bOn ? With : Without)[Which];
		S.Ms += Rows.Last().Ms;
		S.Gpu += Rows.Last().Gpu;
		++S.N;
	}
}

TArray<FString> FFrameLog::TrialResults() const
{
	TArray<FString> Out;
	for (int32 i = 0; i < Try.Num(); ++i)
	{
		const FSum& A = Without[i];
		const FSum& B = With[i];
		const double Na = FMath::Max(A.N, 1), Nb = FMath::Max(B.N, 1);
		Out.Add(FString::Printf(TEXT("TRY %-60s frame %.2f to %.2f (%+.2f)  gpu %.2f to %.2f (%+.2f)"), *Try[i], A.Ms / Na, B.Ms / Nb, B.Ms / Nb - A.Ms / Na, A.Gpu / Na, B.Gpu / Nb, B.Gpu / Nb - A.Gpu / Na));
	}
	return Out;
}

/** Shows or hides everything whose mesh or first material has this in its name, to see what it costs. */
void FFrameLog::Show(const FString& What, bool bOn)
{
	for (TObjectIterator<UMeshComponent> It; It; ++It)
	{
		const UStaticMeshComponent* S = Cast<UStaticMeshComponent>(*It);
		const USkeletalMeshComponent* K = Cast<USkeletalMeshComponent>(*It);
		const UObject* Mesh = S ? static_cast<const UObject*>(S->GetStaticMesh()) : K ? static_cast<const UObject*>(K->GetSkeletalMeshAsset()) : nullptr;
		if (!It->GetWorld() || !It->GetWorld()->IsGameWorld() || !Mesh || (K && !bOn && !It->IsVisible()) || It->GetName().Contains(TEXT("Bones")) || It->GetName().Contains(TEXT("Ghost")))
		{
			continue;
		}
		const UMaterialInterface* M = It->GetMaterial(0);
		if ((Mesh->GetName() + (M ? M->GetName() : FString()) + It->GetName()).Contains(What)) { It->SetVisibility(bOn); }
	}
}

double FFrameLog::Seconds() const
{
	return FPlatformTime::Seconds() - Began;
}

void FFrameLog::Frame(float FightTime, double SimMs, int32 SimSteps, const TCHAR* What)
{
	const double Now = FPlatformTime::Seconds();
	Rows.Add({ float((Now - Last) * 1000.0), Ms(GGameThreadTime), Ms(GGameThreadWaitTime), Ms(GRenderThreadTime), Ms(GRHIThreadTime), Ms(RHIGetGPUFrameCycles()), float(SimMs), FightTime, SimSteps, What });
	Last = Now;
}

FString FFrameLog::Finish()
{
	FString File = TEXT("bench");
	FParse::Value(FCommandLine::Get(), TEXT("ResultName="), File);
	FString Csv = TEXT("ms,game,gamewait,render,rhi,gpu,sim,steps,fight,what\n");
	double Arrive = 0.0, Past = 0.0, Sum = 0.0, Game = 0.0, Render = 0.0, Rhi = 0.0, Gpu = 0.0, Sim = 0.0;
	int64 Steps = 0;
	TArray<float> Sorted;
	int32 Over16 = 0, Spikes = 0;
	for (const FRow& R : Rows)
	{
		Csv += FString::Printf(TEXT("%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%.2f,%s\n"), R.Ms, R.Game, R.GameWait, R.Render, R.Rhi, R.Gpu, R.Sim, R.Steps, R.Fight, R.What);
		// What happens behind the wipe is a cost of its own: nobody sees it, but they wait for it.
		if (R.What[0] == TEXT('c') || Past == 0.0) { Arrive = FMath::Max<double>(Arrive, R.Ms); Past += R.Ms; continue; }
		Sorted.Add(R.Ms);
		Sum += R.Ms; Game += R.Game; Render += R.Render; Rhi += R.Rhi; Gpu += R.Gpu; Sim += R.Sim; Steps += R.Steps;
	}
	FFileHelper::SaveStringToFile(Csv, *(FPaths::ProjectSavedDir() / TEXT("Bench") / File + TEXT("_") + Name + TEXT(".csv")));
	if (Sorted.IsEmpty())
	{
		return TEXT("nothing measured");
	}
	Sorted.Sort();
	const float Median = Sorted[Sorted.Num() / 2];
	for (const float F : Sorted) { Over16 += F > 16.67f; Spikes += F > FMath::Max(2.f * Median, 12.f); }
	const int32 N = Sorted.Num();
	const FPlatformMemoryStats M = FPlatformMemory::GetStats();
	const IConsoleVariable* Percent = IConsoleManager::Get().FindConsoleVariable(TEXT("r.ScreenPercentage"));
	const FIntPoint Size = GEngine && GEngine->GameViewport && GEngine->GameViewport->Viewport ? GEngine->GameViewport->Viewport->GetSizeXY() : FIntPoint::ZeroValue;
	return FString::Printf(TEXT("BENCH %s frames %d avg %.1f low1 %.1f low01 %.1f median_ms %.2f p99_ms %.2f worst_ms %.1f over16 %d spikes %d game %.2f render %.2f rhi %.2f gpu %.2f sim_step %.3f loading_s %.2f loading_worst_ms %.1f ram_mb %.0f vram_mb %.0f size %dx%d percent %.0f"),
		*Name, N, 1000.0 * N / Sum, Low(Sorted, 0.01), Low(Sorted, 0.001), Median, Sorted[FMath::Min(N - 1, int32(N * 0.99))], Sorted.Last(), Over16, Spikes, Game / N, Render / N, Rhi / N, Gpu / N, Steps ? Sim / Steps : 0.0, Past / 1000.0, Arrive,
		M.UsedPhysical / 1048576.0, OnTheCard(), Size.X, Size.Y, Percent ? Percent->GetFloat() : 0.f);
}
