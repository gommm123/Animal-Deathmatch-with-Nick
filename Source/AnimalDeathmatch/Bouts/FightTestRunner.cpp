#include "Bouts/FightTestRunner.h"
#include "Bouts/FrameLog.h"
#include "AnimalDeathmatch.h"
#include "Data/AnimalSpecies.h"
#include "Algo/Count.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/AnimalGameMode.h"
#include "Game/AnimalPlayerController.h"
#include "Game/AnimalSettings.h"
#include "Game/PortraitStudio.h"
#include "Bouts/ClipProbe.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/FileHelper.h"
#include "Game/FightCamera.h"
#include "EngineUtils.h"
#include "Game/AnimalFighter.h"
#include "Game/AnimalLook.h"
#include "Game/FightDirector.h"
#include "Game/FightEffects.h"
#include "Game/FightMatch.h"
#include "Game/FightSession.h"
#include "GameFramework/PlayerController.h"
#include "HAL/PlatformMisc.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "Sim/FightSim.h"
#include "UnrealClient.h"

namespace
{
	void Press(FFightSim& Sim, int32 Animal, EAnimalAction A, float Amount = 1.f)
	{
		Sim.Animals[Animal]->Commands[A] = Amount;
	}

	bool Between(float T, float From, float To) { return T >= From && T < To; }

	void Watch(FFightSim& Sim, float T, FFightRecord& R)
	{
		for (int32 i = 0; i < Sim.Animals.Num(); ++i)
		{
			const FAnimalSim& A = *Sim.Animals[i];
			if (R.Steps == 0)
			{
				R.Start[i] = A.TorsoCenter();
			}
			R.End[i] = A.TorsoCenter();
			for (const FAnimalBody& B : A.Bodies)
			{
				R.bBroken |= B.Frame.ContainsNaN() || B.V.ContainsNaN() || B.W.ContainsNaN() || B.Com.Size() > 5000.0;
				R.TopSpeed = FMath::Max<float>(R.TopSpeed, B.V.Size());
				R.TopSpin = FMath::Max<float>(R.TopSpin, B.W.Size());
				R.SpinSum += B.W.Size() / A.Bodies.Num() / Sim.Animals.Num();
			}
			for (const FJointMotor& M : A.Motors)
			{
				if (M.Separation() > R.WorstGap)
				{
					R.WorstGap = M.Separation();
					R.GapWhere = FString::Printf(TEXT("%s of %d at %.2f s, %s%s, tilted %.0f, hips at %.0f falling %.0f, tip at %.0f"), *M.Child->Part->Bone.ToString(), i, R.Steps / 120.f, A.Balance.IsStanding() ? TEXT("up") : TEXT("down"), A.Leap.bLeaping ? TEXT(" leaping") : TEXT(""), FMath::RadiansToDegrees(A.Balance.TrunkAngles(*A.Trunk[0]).Pitch), A.Trunk[0]->Com.Z, -A.Trunk[0]->V.Z, M.Child->Tip().Z);
					// What had hold of it: against whom, the ground, or itself.
					for (const FBodyContact& C : M.Child->Contacts) { R.GapWhere += FString::Printf(TEXT(", on %s"), C.Other ? *((C.Other->Animal == &A ? FString(TEXT("own ")) : FString(TEXT("their "))) + C.Other->Part->Bone.ToString()) : TEXT("ground")); }
					if (M.Child->Pressed > 0.f) { R.GapWhere += FString::Printf(TEXT(", %.0f into itself"), M.Child->Pressed); }
				}
			}
		}
		const FAnimalSim& Me = *Sim.Animals[0];
		R.WorstLean = FMath::Max(R.WorstLean, FMath::RadiansToDegrees(Me.Balance.FallError()));
		R.LowestHips = FMath::Min<float>(R.LowestHips, Me.Trunk[0]->Frame.GetLocation().Z);
		const bool bUp = Me.Balance.IsStanding();
		if (!bUp && R.FirstDown < 0.f)
		{
			R.FirstDown = T;
		}
		if (bUp && R.FirstDown >= 0.f && R.BackUp < 0.f)
		{
			R.BackUp = T;
		}
		++R.Steps;
	}
}

AFightTestRunner::AFightTestRunner()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.bTickEvenWhenPaused = true;
}

void AFightTestRunner::Run(AAnimalGameMode* InMode, const FString& Names)
{
	Mode = InMode;
	AddAll();
	if (Names != TEXT("all"))
	{
		TArray<FString> Wanted;
		Names.ParseIntoArray(Wanted, TEXT("+"));
		Bouts.RemoveAll([&Wanted](const FBout& B)
		{
			return !Wanted.ContainsByPredicate([&B](const FString& W) { return B.Name.StartsWith(W); });
		});
	}
	UE_LOG(LogAnimal, Display, TEXT("TEST %d bouts"), Bouts.Num());
}

void AFightTestRunner::Check(bool bOk, const FString& What)
{
	++(bOk ? Passed : Failed);
	UE_LOG(LogAnimal, Display, TEXT("%s [%s] %s"), bOk ? TEXT("PASS") : TEXT("FAIL"), *Bouts[Current].Name, *What);
	Written += FString::Printf(TEXT("%s [%s] %s\n"), bOk ? TEXT("PASS") : TEXT("FAIL"), *Bouts[Current].Name, *What);
}

/** A Shipping build keeps no log and always exits with 0, so the results go to a file as well. */
void AFightTestRunner::Leave()
{
	UE_LOG(LogAnimal, Display, TEXT("TEST RESULT: %d passed, %d failed"), Passed, Failed);
	FString Name = TEXT("TestResult");
	FParse::Value(FCommandLine::Get(), TEXT("ResultName="), Name);
	Written += FString::Printf(TEXT("TEST RESULT: %d passed, %d failed\n"), Passed, Failed);
	FFileHelper::SaveStringToFile(Written, *(FPaths::ProjectSavedDir() / Name + TEXT(".txt")));
	Mode = nullptr;
	FPlatformMisc::RequestExitWithStatus(false, Failed == 0 && Passed > 0 ? 0 : 1);
}

void AFightTestRunner::Begin()
{
	Record = MakeShared<FFightRecord, ESPMode::ThreadSafe>();
	NextShot = 0;
	Frames = Cropped = 0;
	FramesDrawn = 0;
	Began = FPlatformTime::Seconds();
	WorstOver = 0.f;
	Log.Reset();
	if (Bouts[Current].bBench)
	{
		int32 Quality = 2;
		FParse::Value(FCommandLine::Get(), TEXT("BenchQuality="), Quality);
		FFrameLog::Prepare(Quality);
		UFightSession::Get(this)->Settings->Quality = Quality;
		Log = MakeShared<FFrameLog>();
		Log->Start(Bouts[Current].Name);
		bBenchCovered = false;
		SimWas = StepWas = 0;
		if (Bouts[Current].bSelect)
		{
			Mode->GoTo(EAnimalScreen::Select);
			return;
		}
	}
	if (Bouts[Current].bMenus)
	{
		Step = 0;
		StepTime = 0.f;
		Mode->GoTo(EAnimalScreen::Title);
		return;
	}
	if (Bouts[Current].bMatch)
	{
		Stages.Reset();
		StageSeen = -1;
		Rematches = 0;
		Mode->StartMatch();
		Mode->Effects->bCinematic = Bouts[Current].bCinematic;
		if (Bouts[Current].bFilm)
		{
			UAudioMixerBlueprintLibrary::StartRecordingOutput(this, Bouts[Current].Length);
		}
		return;
	}
	AFightDirector* Director = Mode->SpawnFight(Bouts[Current].bAlone);
	Mode->Effects->bCinematic = Bouts[Current].bCinematic;
	if (Bouts[Current].bSound)
	{
		UAudioMixerBlueprintLibrary::StartRecordingOutput(this, Bouts[Current].Length);
		Mode->Effects->Ambience(true);
	}
	if (Bouts[Current].bBox)
	{
		BoxStart = FVector(-420, 0, 36);
		AStaticMeshActor* Made = GetWorld()->SpawnActor<AStaticMeshActor>(BoxStart, FRotator::ZeroRotator);
		UStaticMeshComponent* Mesh = Made->GetStaticMeshComponent();
		Mesh->SetMobility(EComponentMobility::Movable);
		Mesh->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
		Mesh->SetWorldScale3D(FVector(0.7));
		Mesh->SetCollisionProfileName(TEXT("PhysicsActor"));
		Mesh->SetSimulatePhysics(true);
		Mesh->SetMassOverrideInKg(NAME_None, 25.f);
		Box = Made;
	}
	Probe.Reset();
	if (Bouts[Current].bClip)
	{
		float Round = 0.f; // Seen from another side: -Orbit=90.
		if (Mode->Camera && FParse::Value(FCommandLine::Get(), TEXT("Orbit="), Round))
		{
			Mode->Camera->Orbit = FMath::DegreesToRadians(Round);
		}
		Probe = MakeShared<FClipProbe>();
		if (!Probe->Setup(*Director->Fighters[0], Director->Fighters[1]))
		{
			Probe.Reset();
		}
	}
	const TSharedRef<FFightMailbox, ESPMode::ThreadSafe> Mail = Director->GetMailbox();
	TSharedPtr<FFightRecord, ESPMode::ThreadSafe> R = Record;
	Director->OnFightEvent.AddLambda([R](const FFightEvent& E) { R->Events.Add(E); });
	FScopeLock Guard(&Mail->Lock);
	Mail->Script = [R, Script = Bouts[Current].Script, Length = Bouts[Current].Length](FFightSim& Sim, float T)
	{
		if (T >= Length)
		{
			return;
		}
		Watch(Sim, T, *R);
		static const bool bPress = FParse::Param(FCommandLine::Get(), TEXT("PressLog"));
		if (bPress)
		{
			Sim.bLogPress = true;
			if (T + 1.f / 60.f >= Length && Sim.PressLog.Num())
			{
				Sim.PressLog.ValueSort([](float A, float B) { return A > B; });
				FString Line;
				for (const TPair<FString, float>& P : Sim.PressLog) { Line += FString::Printf(TEXT("%s %.0f; "), *P.Key, P.Value); }
				UE_LOG(LogAnimal, Display, TEXT("INFO pressed: %s"), *Line.Left(600));
				Sim.PressLog.Reset();
			}
		}
		Script(Sim, T, *R);
	};
}

void AFightTestRunner::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Mode)
	{
		return;
	}
	if (Settle > 0) // Let the last pair leave the world before the next arrives.
	{
		--Settle;
		return;
	}
	if (Current >= 0 && Current < Bouts.Num() && Bouts[Current].bMenus)
	{
		WalkMenus();
		return;
	}
	if (Current >= 0 && Current < Bouts.Num() && Bouts[Current].bMatch && (Mode->Match || Rematches > 0))
	{
		WatchMatch();
		return;
	}
	if (Log && Bouts[Current].bSelect)
	{
		Log->Frame(0.f, 0.0, 0, Mode->IsChanging() || Mode->IsCovered() ? TEXT("covered") : TEXT("select"));
		if (Log->Seconds() < Bouts[Current].Length)
		{
			return;
		}
		Check(true, Log->Finish());
		Log.Reset();
		Leave(); // Always the last one.
		return;
	}
	if (Current >= 0 && Mode->Director)
	{
		AFightDirector* Director = Mode->Director;
		const FBout& B = Bouts[Current];
		++FramesDrawn;
		if (Log)
		{
			const uint64 Sim = Director->GetMailbox()->Cycles.load(std::memory_order_relaxed);
			if (!bBenchCovered)
			{
				bBenchCovered = true;
				Mode->Cover(); // As when a player gets here.
			}
			const TCHAR* What = Mode->IsCovered() ? TEXT("covered") : Mode->Effects->Kind() == EXrayKind::Full ? TEXT("xray") : Mode->Effects->Kind() != EXrayKind::None ? TEXT("glance") : TEXT("fight");
			Log->Frame(Director->View.Time, FPlatformTime::ToMilliseconds64(Sim - SimWas), int32(Director->View.Step - StepWas), What);
			SimWas = Sim;
			if (Log->HasTrials())
			{
				Log->Trial();
			}
			StepWas = Director->View.Step;
			if (B.bUnseen && FramesDrawn == 1)
			{
				for (AAnimalFighter* F : Director->Fighters) { if (F) { F->SetActorHiddenInGame(true); } }
			}
		}
		if (B.Shots.IsValidIndex(NextShot) && Director->View.Time >= B.Shots[NextShot])
		{
			FString Label;
			FParse::Value(FCommandLine::Get(), TEXT("ShotLabel="), Label);
			FScreenshotRequest::RequestScreenshot(FPaths::ProjectSavedDir() / FString::Printf(TEXT("Shots/%s%s_%d.png"), *Label, *B.Name, NextShot), true, false);
			if (const AFightCamera* Camera = Mode->Camera)
			{
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: camera %.0f cm away, fighters from %.2f to %.2f across and %.2f to %.2f up"), *B.Name, FVector::Dist(Camera->GetActorLocation(), Director->View.Animals[0].Center), Camera->Shown.Min.X, Camera->Shown.Max.X, Camera->Shown.Min.Y, Camera->Shown.Max.Y);
			}
			++NextShot;
		}
		if (B.bCinematic && !B.bBench && Mode->Effects->Kind() == EXrayKind::Full) // Saving a picture takes a quarter of a second.
		{
			static const float At[3] = { 0.30f, 0.62f, 0.95f };
			const int32 Phase = NextShot % 3;
			if (NextShot < 6 && Mode->Effects->XrayAge() >= At[Phase])
			{
				FScreenshotRequest::RequestScreenshot(FPaths::ProjectSavedDir() / FString::Printf(TEXT("Shots/%s_%d.png"), *B.Name, NextShot), true, false);
				++NextShot;
			}
		}
		if (Mode->Camera && !B.bCinematic && Director->View.Time > 0.5f && Director->View.Time < B.Length)
		{
			const FBox2D& S = Mode->Camera->Shown;
			const float Over = FMath::Max(FMath::Max(S.Max.X, -S.Min.X), FMath::Max(S.Max.Y, -S.Min.Y));
			++Frames;
			Cropped += Over > 1.f;
			WorstOver = FMath::Max(WorstOver, Over);
		}
		if (B.bKeys)
		{
			TryKeys(*Director);
		}
		if (Probe && FramesDrawn % 3 == 0 && Director->View.Time > 0.7f)
		{
			Probe->Look();
		}
		const bool bOver = B.bToTheEnd && (Director->View.Animals[0].bDead || Director->View.Animals[1].bDead);
		if (!bOver && Director->View.Time < B.Length + 0.05f)
		{
			return;
		}
		{
			FScopeLock Guard(&Director->GetMailbox()->Lock);
			Director->GetMailbox()->Script = nullptr;
		}
		if (!FApp::IsBenchmarking())
		{
			const double Took = FPlatformTime::Seconds() - Began;
			UE_LOG(LogAnimal, Display, TEXT("INFO %s: live, %.0f frames a second, %.1f s of fight in %.1f s"), *B.Name, FramesDrawn / Took, Director->View.Time, Took);
		}
		if (B.bSound)
		{
			UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this, EAudioRecordingExportType::WavFile, B.Name, FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir() / TEXT("Sound")));
			Mode->Effects->Ambience(false);
			Settle = 60;
		}
		Check(!Record->bBroken, FString::Printf(TEXT("simulation stays sane: top speed %.0f cm/s, top spin %.1f rad/s, widest joint gap %.2f cm"), Record->TopSpeed, Record->TopSpin, Record->WorstGap));
		Check(Cropped <= Frames / 20, FString::Printf(TEXT("camera keeps everyone in the picture: cropped %d of %d frames, worst %.0f%% of the way to the edge"), Cropped, Frames, WorstOver * 100.f));
		if (Log)
		{
			Check(true, Log->Finish());
			for (const FString& Line : Log->TrialResults()) { Check(true, Line); }
			Log.Reset();
			Settle = 20;
		}
		B.Judge(*Record);
		Director->Destroy();
		if (Box)
		{
			Box->Destroy();
			Box = nullptr;
		}
		Mode->Director = nullptr;
		Settle = FMath::Max(Settle, 3);
		if (Settle > 3)
		{
			return; // The recording is still being written.
		}
	}
	if (++Current < Bouts.Num())
	{
		Begin();
		return;
	}
	Leave();
}

/** Presses every key on the player's keyboard in turn, through the engine's own
    input path, and sees whether the right joint command comes out. */
void AFightTestRunner::TryKeys(AFightDirector& Director)
{
	APlayerController* Player = GetWorld()->GetFirstPlayerController();
	constexpr int32 FramesEach = 5;
	const int32 Set = KeyFrame / (FramesEach * NumAnimalActions); // 0 solo, 1 and 2 the shared halves.
	const int32 Action = (KeyFrame / FramesEach) % NumAnimalActions;
	const int32 Beat = KeyFrame % FramesEach;
	if (Set > 2)
	{
		return;
	}
	++KeyFrame;
	auto Send = [Player](const TCHAR* Key, EInputEvent Event)
	{
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(FKey(Key), Event, Event == IE_Pressed ? 1.f : 0.f));
	};
	if (Set == 1 && Action == 0 && Beat == 0) // F2: two players on one keyboard.
	{
		Send(TEXT("F2"), IE_Pressed);
		return;
	}
	if (Set == 1 && Action == 1 && Beat == 0)
	{
		Send(TEXT("F2"), IE_Released);
	}
	const FAnimalActionInfo& Info = AnimalActionInfo(Action);
	const TCHAR* Key = Set == 0 ? Info.SoloKey : Set == 1 ? Info.P1Key : Info.P2Key;
	const int32 Fighter = Set == 2 ? 1 : 0;
	if (Beat == 1)
	{
		Send(Key, IE_Pressed);
	}
	else if (Beat == 3)
	{
		int32 Others = 0;
		for (int32 f = 0; f < 2; ++f)
		{
			for (int32 i = 0; i < NumAnimalActions; ++i)
			{
				Others += Director.Commands[f].Value[i] > 0.5f && !(f == Fighter && i == Action);
			}
		}
		const bool bHeard = Director.Commands[Fighter].Value[Action] > 0.5f;
		KeysHeard += bHeard && Others == 0;
		if (!bHeard || Others > 0)
		{
			UE_LOG(LogAnimal, Display, TEXT("INFO key %s for %s: %s, %d other commands"), Key, Info.Name, bHeard ? TEXT("heard") : TEXT("NOT HEARD"), Others);
		}
		Send(Key, IE_Released);
	}
}

// ---------------------------------------------------------------- the bouts

void AFightTestRunner::AddAll()
{
	AddStand();
	AddJoints();
	AddMoving();
	AddFalling();
	AddInjuries();
	AddFighting();
	AddLong();
	AddCpu();
	AddLooks();
	AddClipping();
	AddBoxing();
	AddRunning();
	AddHooks();
	AddBulk();
	AddSpecials();
	AddDuels();
	AddBeak();
	AddFlight();
	AddBench();
}

namespace
{
	/** An animal that is already nearly on the ground has little way to fall. */
	bool IsLow(const UAnimalSpecies& S) { return S.Parts[0].RestLocation.Z < 90.0; }
}

const UAnimalSpecies& AFightTestRunner::Mine() const
{
	UFightSession& Session = *UFightSession::Get(this);
	return *Session.Species(Session.Picks[0]);
}

const AFightTestRunner::FGodot& AFightTestRunner::Godot() const
{
	// From tests/scenario.gd in the Godot project, walks in cm/s.
	static const TMap<FName, FGodot> Table = {
		{ TEXT("bear"), { { 279, 165, 134, 197, 45 }, { 17, 53 }, { -63, 4 }, { 165, 1650 }, { 84, 900 } } },
		{ TEXT("gorilla"), { { 206, 42, 25, 68, -41 }, { 28, 16 }, { -27, 10 }, { 180, 2420 }, { 101, 1200 } } },
		{ TEXT("tiger"), { { 333, 243, 246, 351, -23 }, { 26, 36 }, { -53, 5 }, { 168, 2080 }, { 89, 1090 } } },
		{ TEXT("crocodile"), { { 178, 115, 93, 117, 8 }, { 4, 67 }, { -26, -4 }, { 105, 900 }, { 52, 570 } } },
		// These two never lived in Godot: what they are meant to do, in the same terms.
		{ TEXT("kangaroo"), { { 250, 140, 100, 160, 20 }, { 28, 20 }, { -30, 6 }, { 95, 1300 }, { 50, 700 } } },
		{ TEXT("direwolf"), { { 240, 170, 150, 190, 10 }, { 26, 36 }, { -45, 6 }, { 40, 1200 }, { 26, 760 } } },
		{ TEXT("lion"), { { 260, 170, 150, 230, 10 }, { 24, 36 }, { -50, 6 }, { 165, 1900 }, { 88, 1000 } } },
		{ TEXT("hippo"), { { 170, 105, 85, 120, 5 }, { -6, 92 }, { -68, 2 }, { 60, 950 }, { 32, 500 } } },
		{ TEXT("titanis"), { { 300, 110, 90, 180, 5 }, { 72, 26 }, { -78, 6 }, { 90, 1220 }, { 44, 590 } } },
		{ TEXT("eagle"), { { 190, 120, 90, 130, 10 }, { 18, 30 }, { -30, 4 }, { 110, 2370 }, { 54, 560 } } },
	};
	return Table[Mine().Id];
}

void AFightTestRunner::AddStand()
{
	Bouts.Add({ TEXT("stand"), 6.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (T > 2.f) // Settled: from here it should hardly move at all.
			{
				for (const FAnimalBody& B : Sim.Animals[0]->Bodies)
				{
					// A tail sways on purpose; it only must not whip.
					const int32 Which = B.Part->Group == EAnimalGroup::Tail ? 4 : 0;
					if (B.W.Size() > R.Mark[Which + 1])
					{
						R.Notes[Which / 4] = B.Part->Bone.ToString();
					}
					R.Mark[Which] = FMath::Max<float>(R.Mark[Which], B.V.Size());
					R.Mark[Which + 1] = FMath::Max<float>(R.Mark[Which + 1], B.W.Size());
				}
			}
			if (R.Steps % 40 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
			{
				const FAnimalSim& A = *Sim.Animals[0];
				FString Feet;
				for (const FLimb& L : A.Limbs)
				{
					Feet += FString::Printf(TEXT(" %d/%.2f/%.1f"), L.Lower->Child->bGrounded, L.Lower->Child->Friction, float(L.Lower->Child->V.X));
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO trace %.2f other x %.1f y %.1f nose %.1f up %d footing %.2f | x %.1f v %.1f feet%s heading off %.3f"), T, float(Sim.Animals.Last()->TorsoCenter().X), float(Sim.Animals.Last()->TorsoCenter().Y), float(Sim.Animals.Last()->Head->Com.X), Sim.Animals.Last()->Balance.IsStanding(), Sim.Animals.Last()->Balance.Footing, float(A.TorsoCenter().X), float(A.Trunk[0]->V.X), *Feet, FMath::UnwindRadians(A.Heading - FAnimalSim::YawOf(*A.Trunk[0])));
			}
			R.Mark[6] = FMath::Max(R.Mark[6], FMath::RadiansToDegrees(Sim.Animals.Last()->Balance.FallError()));
			R.Mark[7] += !Sim.Animals.Last()->Balance.IsStanding();
			if (T > 5.f)
			{
				R.Mark[2] += (Sim.Animals[0]->FeetPlanted() - R.Mark[2]) / ++R.Mark[9]; // On average: a contact at rest can blink.
				for (int32 i = 0; i < 4; ++i)
				{
					const FAnimalBody& Foot = *Sim.Animals[0]->Limbs[i].Lower->Child;
					R.Mark[8] = float(int32(R.Mark[8]) | (Foot.bGrounded || Foot.bPropped ? 1 << i : 0));
				}
				for (const FJointMotor& M : Sim.Animals[0]->Motors)
				{
					R.Mark[3] = FMath::Max(R.Mark[3], FMath::Abs(M.Angle));
				}
			}
		},
		[this](const FFightRecord& R)
		{
			Check(R.Falls == 0 && R.FirstDown < 0.f, FString::Printf(TEXT("stands for six seconds without falling (worst lean %.1f degrees)"), R.WorstLean));
			const float Hips = Mine().Parts[0].RestLocation.Z;
			Check(R.LowestHips > Hips * 0.85f, FString::Printf(TEXT("holds its hips up: lowest %.0f cm, modelled at %.0f"), R.LowestHips, Hips));
			Check(R.Mark[7] == 0.f, FString::Printf(TEXT("so does the one facing it from the right (worst lean %.1f degrees)"), R.Mark[6]));
			const float Drift = FVector::Dist2D(R.Start[0], R.End[0]);
			Check(Drift < 30.f, FString::Printf(TEXT("stays where it is: drifts %.0f cm in six seconds"), Drift));
			const int32 Stands = Mine().TailStand > 0.f || Mine().Beak > 0.f ? 2 : 4; // And a tail, or nothing at all.
			const int32 Touch = FMath::CountBits(uint64(R.Mark[8]));
			Check(Touch >= FMath::Min(3, Stands), FString::Printf(TEXT("%d of %d feet on the ground (%.1f at any moment)"), Touch, Stands, R.Mark[2]));
			Check(R.Mark[0] < 35.f && R.Mark[1] < 1.5f, FString::Printf(TEXT("no jitter once settled: fastest part %.1f cm/s, %.2f rad/s (%s)"), R.Mark[0], R.Mark[1], *R.Notes[0]));
			Check(R.Mark[5] < 2.5f, FString::Printf(TEXT("the tail sways, it does not twitch: %.1f cm/s, %.2f rad/s (%s)"), R.Mark[4], R.Mark[5], *R.Notes[1]));
			Check(R.Mark[3] < 0.35f, FString::Printf(TEXT("keeps its stance: furthest joint %.1f degrees from rest"), FMath::RadiansToDegrees(R.Mark[3])));
			Check(R.WorstGap < 3.f, FString::Printf(TEXT("joints hold together (%.2f cm)"), R.WorstGap));
		},
		{ 0.5f, 5.5f } });
}

/** Every joint key, one at a time: the right joint moves the right way. */
void AFightTestRunner::AddJoints()
{
	for (int32 i = 0; i < NumJointActions; ++i)
	{
		const FAnimalActionInfo& Info = AnimalActionInfo(i);
		if (Mine().Footwork > 0.f && i < static_cast<int32>(EAnimalAction::NeckUp))
		{
			continue; // Its leg keys work feet, not joints: see AddRunning.
		}
		Bouts.Add({ FString(TEXT("joint_")) + Info.Name, 1.6f,
			[i, &Info](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& A = *Sim.Animals[0];
				const FJointMotor& M = *A.MotorOf(A.Bodies[A.Species->FindPart(Info.Bone)]);
				if (T < 0.8f)
				{
					R.Mark[0] = M.Angle;
					return;
				}
				Press(Sim, 0, static_cast<EAnimalAction>(i));
				const float Moved = (M.Angle - R.Mark[0]) * Info.Direction;
				R.Mark[1] = FMath::Max(R.Mark[1], Moved);
				R.Mark[2] = FMath::Max(R.Mark[2], -Moved);
				R.Mark[3] = (Info.Direction < 0.f ? M.Lo : M.Hi) * Info.Direction;
			},
			[this, &Info](const FFightRecord& R)
			{
				const float Want = R.Mark[3];
				// Joints with next to no room that way (a straight knee, a shut jaw) only have to try.
				Check(R.Mark[1] > FMath::Min(Want * 0.35f, 0.35f), FString::Printf(TEXT("%s: %s turns %.0f degrees the right way (range %.0f), %.0f the wrong way"), Info.Label, Info.Bone,
					FMath::RadiansToDegrees(R.Mark[1]), FMath::RadiansToDegrees(Want), FMath::RadiansToDegrees(R.Mark[2])));
			} });
	}
}

void AFightTestRunner::AddMoving()
{
	Bouts.Add({ TEXT("walk_back"), 5.f,
		[](FFightSim& Sim, float T, FFightRecord&) { if (T > 1.f) { Press(Sim, 0, EAnimalAction::WalkLeft); } },
		[this](const FFightRecord& R)
		{
			const float D = R.Start[0].X - R.End[0].X;
			Check(D > Godot().Walk[0] * 0.5f, FString::Printf(TEXT("backs away %.0f cm in four seconds"), D));
			Check(R.FirstDown < 0.f, TEXT("without falling over"));
		} });
	Bouts.Add({ TEXT("walk_forward"), 3.6f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (T > 1.f)
			{
				Press(Sim, 0, EAnimalAction::WalkRight);
			}
			R.Mark[0] = FMath::Max<float>(R.Mark[0], Sim.Animals[0]->Trunk[0]->V.X);
		},
		[this](const FFightRecord& R)
		{
			const float D = R.End[0].X - R.Start[0].X;
			Check(D > 120.f, FString::Printf(TEXT("walks %.0f cm forward, top %.0f cm/s"), D, R.Mark[0]));
			Check(R.FirstDown < 0.f, TEXT("without falling over"));
		},
		{ 2.0f, 2.3f, 2.6f, 3.4f } });
	Bouts.Add({ TEXT("sidestep"), 4.f,
		[](FFightSim& Sim, float T, FFightRecord&) { if (T > 1.f) { Press(Sim, 0, EAnimalAction::StepOut); } },
		[this](const FFightRecord& R)
		{
			Check(FMath::Abs(R.End[0].Y - R.Start[0].Y) > 100.f, FString::Printf(TEXT("circles %.0f cm sideways"), R.End[0].Y - R.Start[0].Y));
		} });
	Bouts.Add({ TEXT("rear_up"), 3.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (T > 1.f)
			{
				Press(Sim, 0, EAnimalAction::TorsoUp);
			}
			R.Mark[0] = FMath::Min(R.Mark[0], Sim.Animals[0]->Balance.TrunkAngles(*Sim.Animals[0]->Trunk.Last()).Pitch);
			R.Mark[1] = FMath::Max<float>(R.Mark[1], Sim.Animals[0]->Head->Com.Z);
		},
		[this](const FFightRecord& R)
		{
			Check(R.Mark[0] < FMath::DegreesToRadians(Mine().RearUp) * 0.65f, FString::Printf(TEXT("rears up %.0f degrees, head to %.0f cm"), -FMath::RadiansToDegrees(R.Mark[0]), R.Mark[1]));
			Check(R.FirstDown < 0.f, TEXT("and stays on its hind legs"));
		},
		{ 2.8f } });
	Bouts.Add({ TEXT("hand_walk"), 5.f, // No walking keys at all: hips and knees by hand.
		[](FFightSim& Sim, float T, FFightRecord&)
		{
			if (T < 1.f)
			{
				return;
			}
			const bool bLeft = FMath::Fmod(T, 0.9f) < 0.45f;
			Press(Sim, 0, bLeft ? EAnimalAction::HipLDown : EAnimalAction::HipRDown);
			Press(Sim, 0, bLeft ? EAnimalAction::KneeLDown : EAnimalAction::KneeRDown);
			Press(Sim, 0, bLeft ? EAnimalAction::HipRUp : EAnimalAction::HipLUp);
			Press(Sim, 0, bLeft ? EAnimalAction::KneeRUp : EAnimalAction::KneeLUp);
		},
		[this](const FFightRecord& R)
		{
			const float D = R.End[0].X - R.Start[0].X;
			Check(D > 40.f, FString::Printf(TEXT("walks %.0f cm using only the hip and knee keys"), D));
		} });
	if (Mine().Charge <= 0.f && Mine().Wings <= 0.f) // That key loads a charge instead: see AddBulk. Or it flies: see AddFlight.
	Bouts.Add({ TEXT("leap"), 3.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (Between(T, 1.f, 1.55f))
			{
				Press(Sim, 0, EAnimalAction::Leap);
			}
			R.Mark[0] = FMath::Max<float>(R.Mark[0], Sim.Animals[0]->CenterOfMass().Z);
			if (T < 1.f)
			{
				R.Mark[1] = Sim.Animals[0]->CenterOfMass().Z;
			}
		},
		[this](const FFightRecord& R)
		{
			Check(R.End[0].X - R.Start[0].X > 120.f && R.Mark[0] - R.Mark[1] > 10.f, FString::Printf(TEXT("leaps %.0f cm forward, body rises %.0f cm"), R.End[0].X - R.Start[0].X, R.Mark[0] - R.Mark[1]));
		},
		{ 1.5f, 1.75f, 2.0f } });
}

void AFightTestRunner::AddFalling()
{
	for (const TCHAR* Name : { TEXT("shove_side"), TEXT("shove_front") })
	{
		const bool bSide = FString(Name).EndsWith(TEXT("side"));
		Bouts.Add({ Name, 9.f,
			[bSide](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& A = *Sim.Animals[0];
				if (T >= 1.f && R.Mark[0] == 0.f)
				{
					R.Mark[0] = 1.f;
					// A crocodile takes a bigger truck.
					const float Hard = FMath::Max(1.f, A.Species->Stability / 1.55f);
					const FVector Way = bSide ? FVector(0, 1, 0.1) : FVector(-1, 0, 0.35);
					for (FAnimalBody* B : A.Trunk) // High on the back, like being hit by a truck.
					{
						B->AddImpulseAt(Way * B->Part->Mass * 620.f * Hard, B->Com + FVector(0, 0, 30));
					}
					A.Balance.Shake(20.f * Hard * Hard);
				}
			},
			[this](const FFightRecord& R)
			{
				Check(R.FirstDown > 0.f && R.WorstLean > (IsLow(Mine()) ? 8.f : 35.f), FString::Printf(TEXT("a big shove knocks it down (leaned %.0f degrees, hips down to %.0f cm)"), R.WorstLean, R.LowestHips));
				Check(R.BackUp > 0.f, FString::Printf(TEXT("it gets back on its feet after %.1f s"), R.BackUp - R.FirstDown));
			},
			{ 1.3f, 1.8f, 2.6f, 4.0f } });
	}
	Bouts.Add({ TEXT("nudge"), 3.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (T >= 1.f && R.Mark[0] == 0.f)
			{
				R.Mark[0] = 1.f;
				for (FAnimalBody* B : Sim.Animals[0]->Trunk)
				{
					B->AddImpulse(FVector(0, 120, 0) * B->Part->Mass);
				}
			}
		},
		[this](const FFightRecord& R)
		{
			// The broadest and heaviest of them hardly notices.
			const float Slid = FVector::Dist2D(R.Start[0], R.End[0]);
			Check(R.FirstDown < 0.f && (R.WorstLean > 1.f || (R.WorstLean > 0.5f && Mine().Stability >= 2.f)), FString::Printf(TEXT("a small shove only rocks it (%.1f degrees, %.0f cm)"), R.WorstLean, Slid));
		} });
}

/**
 * The Godot game's own injury scenarios (tests/scenario.gd), repeated move for
 * move, beside the numbers that game gives. The bear should lose about the same
 * share of what it could do.
 */
void AFightTestRunner::AddInjuries()
{
	struct FHurt { const TCHAR* Bone; int32 Zone; EFracture How; };
	auto Hurt = [](FFightSim& Sim, FFightRecord& R, const TArray<FHurt>& What)
	{
		if (R.Steps != 1)
		{
			return;
		}
		for (const FHurt& H : What)
		{
			FAnimalSim& A = *Sim.Animals[0];
			Sim.BreakBone(0, H.Bone, H.Zone, H.How);
			A.Bodies[A.Species->FindPart(H.Bone)].Injury.Zones[H.Zone].Trauma = 25.f;
		}
	};

	const FGodot& G = Godot();
	struct FWalk { const TCHAR* Name; TArray<FHurt> What; float Godot; };
	const FWalk Walks[] = {
		{ TEXT("hurt_walk_healthy"), {}, G.Walk[0] },
		{ TEXT("hurt_walk_foot_broken"), { { TEXT("shin_r"), 1, EFracture::Broken } }, G.Walk[1] },
		{ TEXT("hurt_walk_foot_shattered"), { { TEXT("shin_r"), 1, EFracture::Shattered } }, G.Walk[2] },
		{ TEXT("hurt_walk_thigh_broken"), { { TEXT("thigh_l"), 0, EFracture::Broken } }, G.Walk[3] },
		{ TEXT("hurt_walk_no_feet"), { { TEXT("shin_r"), 1, EFracture::Shattered }, { TEXT("shin_l"), 1, EFracture::Shattered } }, G.Walk[4] },
	};
	for (const FWalk& W : Walks)
	{
		Bouts.Add({ W.Name, 6.6f,
			[Hurt, What = W.What](FFightSim& Sim, float T, FFightRecord& R)
			{
				Hurt(Sim, R, What);
				FAnimalSim& A = *Sim.Animals[0];
				if (T < 1.6f)
				{
					R.Mark[4] = A.TorsoCenter().X;
					return;
				}
				Press(Sim, 0, EAnimalAction::WalkRight);
				const bool bUp = A.Balance.IsStanding();
				R.Falls += !bUp && R.Mark[7] == 0.f;
				R.Mark[7] = bUp ? 0.f : 1.f;
				R.Mark[0] += bUp ? 1.f / 600.f : 0.f;
				R.Mark[3] += FMath::Abs(A.Balance.TrunkAngles(*A.Trunk[0]).Roll) / 600.f;
			},
			[this, W, G](const FFightRecord& R)
			{
				const float Speed = (R.End[0].X - R.Mark[4]) / 5.f;
				const FString Line = FString::Printf(TEXT("%.0f cm/s (Godot %.0f), %d falls, on its feet %.0f%%, leaning %.1f degrees"), Speed, W.Godot, R.Falls, R.Mark[0] * 100.f, FMath::RadiansToDegrees(R.Mark[3]));
				if (W.What.IsEmpty())
				{
					Kept.Add(TEXT("walk"), Speed);
					Check(R.Falls == 0 && Speed > G.Walk[0] * 0.75f, TEXT("walks ") + Line);
					return;
				}
				const float Share = Speed / (Kept.Contains(TEXT("walk")) ? Kept[TEXT("walk")] : G.Walk[0]);
				// Hurt must cost something, more than in Godot if need be, and never help.
				const bool bLegs = FString(W.Name).EndsWith(TEXT("no_feet"));
				Check(bLegs ? Share > (Mine().Hock > 0.f ? -0.3f : 0.f) && Share < 0.4f : Share < FMath::Min(W.Godot / G.Walk[0] + 0.25f, 0.85f) && Share > W.Godot / G.Walk[0] * 0.35f, FString::Printf(TEXT("%s: keeps %.0f%% of its pace, Godot %.0f%%"), *Line, Share * 100.f, W.Godot / G.Walk[0] * 100.f));
			},
			{ 3.f, 4.5f, 6.f }, true });
	}

	struct FPaw { const TCHAR* Name; const TCHAR* Bone; int32 End; EFracture How; };
	const FPaw Paws[] = {
		{ TEXT("paw_healthy"), TEXT("forearm_r"), 0, EFracture::None },
		{ TEXT("paw_broken"), TEXT("forearm_r"), 0, EFracture::Broken },
		{ TEXT("paw_shattered"), TEXT("forearm_r"), 0, EFracture::Shattered },
		{ TEXT("foot_shattered"), TEXT("shin_r"), 0, EFracture::Shattered },
	};
	for (const FPaw& P : Paws)
	{
		Bouts.Add({ P.Name, 5.f,
			[Hurt, P](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (P.How != EFracture::None)
				{
					Hurt(Sim, R, { { P.Bone, 1, P.How } });
				}
				FAnimalSim& A = *Sim.Animals[0];
				const FEndJoint& E = *A.Ends.FindByPredicate([&](const FEndJoint& J) { return J.Carrier->Part->Bone == FName(P.Bone); });
				if (T > 0.5f)
				{
					const float Turn = FMath::RadiansToDegrees(E.Swing());
					R.Mark[0] = FMath::Max(R.Mark[0], Turn);
					const float Off = FVector::Dist(E.Body.Frame.GetLocation(), E.Carrier->ToWorld(UAnimalSpecies::RestTransform(*E.Carrier->Part).InverseTransformPosition(E.Body.Part->RestLocation)));
					if (Off > R.Mark[1])
					{
						R.Mark[1] = Off;
						R.Mark[2] = T;
					}
				}
				if (T > 1.5f) // Lift the limb and shake it.
				{
					const bool bUp = FMath::Fmod(T, 0.8f) < 0.4f;
					const bool bArm = E.Carrier->Part->Group == EAnimalGroup::Arm;
					Press(Sim, 0, bArm ? (bUp ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderRDown) : (bUp ? EAnimalAction::HipRUp : EAnimalAction::HipRDown));
				}
			},
			[this, P](const FFightRecord& R)
			{
				const float Least = P.How == EFracture::None ? 0.f : P.How == EFracture::Broken ? 12.f : 40.f;
				const float Most = P.How == EFracture::None ? 39.f : P.How == EFracture::Broken ? 70.f : 130.f;
				Check(R.Mark[0] >= Least && R.Mark[0] <= Most, FString::Printf(TEXT("the paw swings up to %.0f degrees on its limb (wanted %.0f to %.0f)"), R.Mark[0], Least, Most));
				Check(R.Mark[1] < 4.f, FString::Printf(TEXT("and stays attached (%.1f cm, at %.2f s)"), R.Mark[1], R.Mark[2]));
			},
			{ 1.4f, 2.0f, 3.0f }, true });
	}
	for (const EFracture How : { EFracture::None, EFracture::Broken })
	{
		Bouts.Add({ How == EFracture::None ? TEXT("jaw_healthy") : TEXT("jaw_broken"), 3.f,
			[How](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& A = *Sim.Animals[0];
				if (R.Steps == 1)
				{
					FAnimalBody& Chin = *A.Jaw->Child;
					R.Mark[0] = &A.Struck(*A.Head, Chin.ToWorld(FVector(35, 0, -16))) == &Chin;
					R.Mark[1] = &A.Struck(*A.Head, A.Head->ToWorld(FVector(20, 0, 43))) == A.Head;
					if (How != EFracture::None)
					{
						Sim.BreakBone(0, TEXT("jaw"), 0, How);
					}
				}
				if (Between(T, 1.0f, 2.0f))
				{
					R.Mark[2] = A.Bite.JawOpenRatio(); // At rest.
				}
				if (T > 2.f)
				{
					Press(Sim, 0, EAnimalAction::JawOpen, T < 2.6f ? 1.f : 0.f);
					R.Mark[3] = FMath::Max(R.Mark[3], T > 2.6f ? -A.Jaw->Velocity() : 0.f);
					R.Mark[4] = A.Jaw->Power;
				}
			},
			[this, How](const FFightRecord& R)
			{
				Check(R.Mark[0] > 0.f && R.Mark[1] > 0.f, TEXT("a blow under the muzzle lands on the jaw, one on the crown on the skull"));
				if (How == EFracture::None)
				{
					Kept.Add(TEXT("snap"), R.Mark[3]);
					Check(R.Mark[2] < 0.12f && R.Mark[4] > 0.9f, FString::Printf(TEXT("a sound jaw stays shut (%.2f open) and snaps at %.1f rad/s"), R.Mark[2], R.Mark[3]));
					return;
				}
				Check(R.Mark[2] > 0.15f, FString::Printf(TEXT("a broken jaw hangs %.2f open"), R.Mark[2]));
				Check(R.Mark[4] < 0.4f, FString::Printf(TEXT("and bites with %.0f%% of its strength, snapping at %.1f rad/s"), R.Mark[4] * 100.f, R.Mark[3]));
			},
			{ 1.8f }, true });
	}

	struct FHead { const TCHAR* Name; TArray<FHurt> What; float GodotRest; float GodotLift; };
	const FHead Heads[] = {
		{ TEXT("neck_healthy"), {}, G.Neck[0], G.Neck[1] },
		{ TEXT("neck_broken"), { { TEXT("neck"), 0, EFracture::Broken } }, G.NeckBroken[0], G.NeckBroken[1] },
	};
	for (const FHead& H : Heads)
	{
		Bouts.Add({ H.Name, 4.1f,
			[Hurt, What = H.What](FFightSim& Sim, float T, FFightRecord& R)
			{
				Hurt(Sim, R, What);
				FAnimalSim& A = *Sim.Animals[0];
				const float Up = A.Head->Com.Z - A.Neck->Child->Frame.GetLocation().Z;
				if (T < 3.f)
				{
					R.Mark[0] = Up;
					return;
				}
				Press(Sim, 0, EAnimalAction::NeckUp);
				Press(Sim, 0, EAnimalAction::HeadUp);
				R.Mark[1] = Up - R.Mark[0];
			},
			[this, H](const FFightRecord& R)
			{
				Check(FMath::Abs(R.Mark[0] - H.GodotRest) < 18.f, FString::Printf(TEXT("head rests %.0f cm above the neck joint (Godot %.0f)"), R.Mark[0], H.GodotRest));
				Check(FMath::Abs(R.Mark[1] - H.GodotLift) < 18.f, FString::Printf(TEXT("and lifts another %.0f cm when told to (Godot %.0f)"), R.Mark[1], H.GodotLift));
			},
			{ 2.9f, 4.f }, true });
	}

	struct FSwing { const TCHAR* Name; TArray<FHurt> What; float GodotRaise; float GodotSpeed; };
	const FSwing Swings[] = {
		{ TEXT("swing_healthy"), {}, G.Arm[0], G.Arm[1] },
		{ TEXT("swing_shoulder_broken"), { { TEXT("upper_arm_r"), 1, EFracture::Broken } }, G.ArmBroken[0], G.ArmBroken[1] },
	};
	for (const FSwing& S : Swings)
	{
		Bouts.Add({ S.Name, 2.7f,
			[Hurt, What = S.What](FFightSim& Sim, float T, FFightRecord& R)
			{
				Hurt(Sim, R, What);
				FAnimalSim& A = *Sim.Animals[0];
				if (T < 1.1f)
				{
					return;
				}
				if (T < 1.1f + 130.f / 120.f)
				{
					Press(Sim, 0, EAnimalAction::ShoulderRUp);
					R.Mark[0] = FMath::Max(R.Mark[0], FMath::RadiansToDegrees(-A.Limbs[3].Upper->Angle));
					return;
				}
				Press(Sim, 0, EAnimalAction::ShoulderRDown);
				Press(Sim, 0, EAnimalAction::ElbowRDown);
				const FAnimalBody& Paw = *A.Limbs[3].Lower->Child;
				R.Mark[1] = FMath::Max<float>(R.Mark[1], (Paw.VelocityAt(Paw.Tip()) - A.Trunk.Last()->V).Size());
			},
			[this, S](const FFightRecord& R)
			{
				Check(FMath::Abs(R.Mark[0] - S.GodotRaise) < 20.f, FString::Printf(TEXT("raises its arm %.0f degrees (Godot %.0f)"), R.Mark[0], S.GodotRaise));
				Check(FMath::Abs(R.Mark[1] - S.GodotSpeed) < FMath::Max(S.GodotSpeed * 0.3f, 250.f), FString::Printf(TEXT("swings its paw at %.0f cm/s (Godot %.0f)"), R.Mark[1], S.GodotSpeed));
			},
			{ 2.1f, 2.35f }, true });
	}
}

void AFightTestRunner::AddFighting()
{
	FBout& Crate = Bouts.Add_GetRef({ TEXT("fight_box"), 4.5f,
		[](FFightSim& Sim, float T, FFightRecord&) { if (T > 0.8f) { Press(Sim, 0, EAnimalAction::WalkRight); } },
		[this](const FFightRecord& R)
		{
			const float Pushed = Box->GetActorLocation().X - BoxStart.X;
			const float Bear = R.End[0].X;
			Check(Pushed > 40.f, FString::Printf(TEXT("a 25 kg box in the way is shoved %.0f cm by the bear's own weight"), Pushed));
			Check(R.FirstDown < 0.f && Box->GetActorLocation().Z > 20.f, FString::Printf(TEXT("the bear keeps its feet (now at %.0f) and the box stays on the floor"), Bear));
		},
		{ 2.4f, 3.6f }, true });
	Crate.bBox = true;
	Bouts.Add({ TEXT("fight_push"), 6.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (T > 0.8f)
			{
				Press(Sim, 0, EAnimalAction::WalkRight);
			}
			for (const FAnimalBody& B : Sim.Animals[0]->Bodies)
			{
				for (const FBodyContact& C : B.Contacts)
				{
					if (C.Other)
					{
						R.Mark[0] += 1.f;
						// How far the two capsules overlap, along the line between them.
						for (const FAnimalShape& Mine : B.Part->Shapes)
						{
							for (const FAnimalShape& Theirs : C.Other->Part->Shapes)
							{
								FVector P, Q;
								FMath::SegmentDistToSegmentSafe(B.ToWorld(Mine.From), B.ToWorld(Mine.To), C.Other->ToWorld(Theirs.From), C.Other->ToWorld(Theirs.To), P, Q);
								R.Mark[1] = FMath::Max<float>(R.Mark[1], Mine.Radius + Theirs.Radius - FVector::Dist(P, Q));
							}
						}
					}
				}
			}
		},
		[this](const FFightRecord& R)
		{
			Check(R.Mark[0] > 20.f, FString::Printf(TEXT("the bears meet: %.0f touches"), R.Mark[0]));
			Check(R.Mark[1] < 12.f, FString::Printf(TEXT("and do not pass through each other (deepest %.1f cm)"), R.Mark[1]));
			Check(R.End[1].X - R.Start[1].X > 15.f, FString::Printf(TEXT("the other bear is pushed back %.0f cm by body weight"), R.End[1].X - R.Start[1].X));
		},
		{ 3.f, 5.5f } });
	Bouts.Add({ TEXT("fight_claw"), 7.f,
		[](FFightSim& Sim, float T, FFightRecord&)
		{
			const FAnimalSim& A = *Sim.Animals[0];
			const float Apart = FVector::Dist2D(A.TorsoCenter(), Sim.Animals[1]->TorsoCenter());
			if (Apart > 260.f)
			{
				Press(Sim, 0, EAnimalAction::WalkRight);
			}
			const float Beat = FMath::Fmod(T, 0.95f);
			const bool bLeft = FMath::Fmod(T, 1.9f) < 0.95f;
			Press(Sim, 0, Beat < 0.5f ? (bLeft ? EAnimalAction::ShoulderLUp : EAnimalAction::ShoulderRUp) : (bLeft ? EAnimalAction::ShoulderLDown : EAnimalAction::ShoulderRDown));
			if (Beat >= 0.5f)
			{
				Press(Sim, 0, bLeft ? EAnimalAction::ElbowLDown : EAnimalAction::ElbowRDown);
			}
		},
		[this](const FFightRecord& R)
		{
			int32 Slashes = 0, Blunt = 0;
			float Damage = 0.f, Hardest = 0.f;
			for (const FFightEvent& E : R.Events)
			{
				if (E.Attacker == 0 && E.Victim == 1)
				{
					Slashes += E.Type == EFightEvent::Slash;
					Blunt += E.Type == EFightEvent::Blunt;
					Damage += E.Damage;
					Hardest = FMath::Max(Hardest, E.Force);
				}
			}
			Check(Slashes > 0, FString::Printf(TEXT("claws land by contact: %d slashes, %d blows, %.0f damage, hardest %.1f"), Slashes, Blunt, Damage, Hardest));
		},
		{ 2.4f, 3.4f, 5.0f } });
	Bouts.Add({ TEXT("fight_bite"), 7.f,
		[](FFightSim& Sim, float T, FFightRecord& R)
		{
			FAnimalSim& A = *Sim.Animals[0];
			Press(Sim, 0, EAnimalAction::WalkRight);
			// Open until something is between the teeth, then let the jaw snap shut.
			if (A.Bite.Gripped)
			{
				R.Mark[0] += 1.f / 120.f;
				return;
			}
			R.Mark[2] += A.Bite.TargetInMouth() ? 1.f / 120.f : 0.f;
			const bool bMeal = A.Bite.TargetInMouth() != nullptr && A.Bite.JawOpenRatio() > 0.7f;
			R.Mark[1] = bMeal ? 0.3f : FMath::Max(0.f, R.Mark[1] - 1.f / 120.f);
			if (R.Mark[1] <= 0.f)
			{
				Press(Sim, 0, EAnimalAction::JawOpen);
			}
		},
		[this](const FFightRecord& R)
		{
			int32 Bites = 0, Misses = 0;
			for (const FFightEvent& E : R.Events)
			{
				Bites += E.Type == EFightEvent::Bite && E.Attacker == 0;
				Misses += E.Type == EFightEvent::BiteMissed && E.Attacker == 0;
			}
			Check(Bites > 0, FString::Printf(TEXT("bites land: %d, held on for %.1f s, %d snaps at nothing, mouth on target for %.1f s"), Bites, R.Mark[0], Misses, R.Mark[2]));
		},
		{ 3.5f, 5.f } });
}

/** CPU against CPU, to the death: it has to fight, and get better with difficulty. */
void AFightTestRunner::AddCpu()
{
	struct FPair { const TCHAR* Name; int32 Left; int32 Right; int32 Seeds; };
	const FPair Pairs[] = { { TEXT("cpu_apex_cub"), 2, 0, 8 }, { TEXT("cpu_brute_brute"), 1, 1, 4 }, { TEXT("cpu_apex_brute"), 2, 1, 8 }, { TEXT("cpu_brute_cub"), 1, 0, 8 }, { TEXT("cpu_brute_nobody"), 1, -1, 2 } };
	int32 Shift = 0; // -Seed= also gives the CPUs other habits.
	FParse::Value(FCommandLine::Get(), TEXT("Seed="), Shift);
	for (const FPair& P : Pairs)
	{
		for (int32 Seed = 1; Seed <= P.Seeds; ++Seed)
		{
			FBout& B = Bouts.Add_GetRef({ FString::Printf(TEXT("%s_%d"), P.Name, Seed), 200.f,
				[P, Seed, Shift](FFightSim& Sim, float T, FFightRecord& R)
				{
					const int32 Side = Seed % 2; // They swap corners every other fight.
					if (R.Steps == 1)
					{
						Sim.SetDriver(Side, P.Left, Seed * 7 + Shift * 1000);
						FString Traits;
						if (P.Left == 2 && FParse::Value(FCommandLine::Get(), TEXT("AITrait="), Traits))
						{
							Sim.Drivers[Side]->Tweak(Traits);
						}
						Sim.SetDriver(1 - Side, P.Right, Seed * 7 + 1 + Shift * 1000);
					}
					R.Mark[0] = T;
					if (R.Steps % 60 == 0)
					{
						for (int32 i = 0; i < 2; ++i)
						{
							R.Notes[i] = Sim.Drivers[i] ? Sim.Drivers[i]->Report() : FString();
						}
					}
				},
				[this, P, Seed](const FFightRecord& R)
				{
					const int32 Side = Seed % 2;
					int32 Hits[2] = {}, Bites[2] = {}, Slashes[2] = {}, Misses[2] = {}, Breaks[2] = {}, Falls[2] = {};
					float Damage[2] = {};
					int32 Loser = INDEX_NONE;
					for (const FFightEvent& E : R.Events)
					{
						if (E.Attacker == INDEX_NONE) { continue; }
						const int32 Who = E.Attacker == Side ? 0 : 1;
						if (E.IsBlow() && E.Victim != E.Attacker)
						{
							++Hits[Who];
							Damage[Who] += E.Damage;
							Bites[Who] += E.Type == EFightEvent::Bite;
							Slashes[Who] += E.Type == EFightEvent::Slash;
							Breaks[Who] += E.Fracture != EFracture::None;
						}
						Misses[Who] += E.Type == EFightEvent::Whiffed || E.Type == EFightEvent::BiteMissed;
						Falls[Who] += E.Type == EFightEvent::Fell;
						if (E.Type == EFightEvent::Defeated && Loser == INDEX_NONE)
						{
							Loser = Who;
						}
					}
					for (int32 i = 0; i < 2; ++i)
					{
						UE_LOG(LogAnimal, Display, TEXT("INFO %s_%d %s: %d hits (%d slashes, %d bites), %.0f damage, %d breaks, %d misses, fell %d"), P.Name, Seed, i == 0 ? TEXT("first") : TEXT("second"), Hits[i], Slashes[i], Bites[i], Damage[i], Breaks[i], Misses[i], Falls[i]);
						UE_LOG(LogAnimal, Display, TEXT("INFO   %s"), *R.Notes[i == 0 ? Side : 1 - Side]);
					}
					const bool bFirst = Loser == 1;
					Check(Loser != INDEX_NONE && Hits[0] > 3, FString::Printf(TEXT("%s wins after %.0f s"), Loser == INDEX_NONE ? TEXT("nobody") : bFirst ? TEXT("the first") : TEXT("the second"), R.Mark[0]));
					Kept.FindOrAdd(FString(P.Name) + TEXT("_wins")) += bFirst;
					if (Seed == P.Seeds && P.Left > P.Right)
					{
						const float Wins = Kept[FString(P.Name) + TEXT("_wins")];
						UE_LOG(LogAnimal, Display, TEXT("INFO %s: the better one won %.0f of %d"), P.Name, Wins, P.Seeds);
						Check(Wins > P.Seeds * 0.5f, FString::Printf(TEXT("the better CPU wins most of its fights: %.0f of %d"), Wins, P.Seeds));
					}
				} });
			B.bToTheEnd = true;
		}
	}
}

/** What only some animals can do: hold on with their paws, whip with a tail, roll. */
void AFightTestRunner::AddSpecials()
{
	const UAnimalSpecies& S = Mine();
	if (S.CanGrab() && S.Hug <= 0.f)
	{
		Bouts.Add({ TEXT("special_grab"), 7.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				const FAnimalSim& A = *Sim.Animals[0];
				Press(Sim, 0, EAnimalAction::WalkRight);
				if (T > 1.f)
				{
					Press(Sim, 0, EAnimalAction::Grab);
					const float Beat = FMath::Fmod(T, 1.f);
					if (!A.Paws.IsHolding())
					{
						Press(Sim, 0, Beat < 0.5f ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderRDown);
						Press(Sim, 0, Beat < 0.5f ? EAnimalAction::ShoulderLUp : EAnimalAction::ShoulderLDown);
					}
				}
				R.Mark[0] += (A.Paws.IsHolding() ? 1.f : 0.f) / 120.f;
				if (T > 5.5f) // Fighting it off has to work.
				{
					Press(Sim, 1, FMath::Fmod(T, 0.1f) < 0.05f ? EAnimalAction::ShoulderLUp : EAnimalAction::ElbowRUp);
					Press(Sim, 1, FMath::Fmod(T, 0.12f) < 0.06f ? EAnimalAction::HipLUp : EAnimalAction::NeckUp);
				}
				R.Mark[1] = FMath::Max(R.Mark[1], T > 5.4f && T < 5.5f ? A.Paws.Grip : 0.f);
				R.Mark[2] = A.Paws.Grip;
			},
			[this](const FFightRecord& R)
			{
				const int32 Grabs = Algo::CountIf(R.Events, [](const FFightEvent& E) { return E.Type == EFightEvent::Grabbed && E.Attacker == 0; });
				Check(Grabs > 0 && R.Mark[0] > 0.5f, FString::Printf(TEXT("its paws close on the opponent %d times and hold for %.1f s"), Grabs, R.Mark[0]));
			},
			{ 3.f, 5.f } });
	}
	if (S.Hug > 0.f)
	{
		// Up close it closes both arms and crushes; struggling gets out of it; from too far off it hugs the air.
		for (const bool bStruggle : { false, true })
		{
			Bouts.Add({ bStruggle ? TEXT("special_hug_struggle") : TEXT("special_hug"), 7.f,
				[bStruggle](FFightSim& Sim, float T, FFightRecord& R)
				{
					const FAnimalSim& A = *Sim.Animals[0];
					const float Gap = FAISenses::Gap(A, *Sim.Animals[1]);
					if (R.Mark[0] <= 0.f && Gap < -5.f && T > 0.5f) { R.Mark[0] = T; }
					if (R.Mark[0] <= 0.f || !A.Paws.IsHolding()) { Press(Sim, 0, EAnimalAction::WalkRight); }
					if (R.Mark[0] > 0.f && FMath::Fmod(T - R.Mark[0], 1.7f) < 1.6f) { Press(Sim, 0, EAnimalAction::Grab); }
					R.Mark[1] += (A.Paws.IsHugging() ? 1.f : 0.f) / 120.f;
					R.Mark[5] = A.Paws.IsHolding() ? R.Mark[5] + 1.f / 120.f : 0.f;
					R.Mark[6] = FMath::Max(R.Mark[6], R.Mark[5]);
					R.Mark[2] = FMath::Max(R.Mark[2], A.Paws.Squeeze);
					R.Mark[3] = float(A.Paws.Crushes);
					R.Mark[4] = FMath::Max(R.Mark[4], Sim.Animals[1]->Trunk.Last()->Injury.Total());
					if (bStruggle && A.Paws.IsHolding())
					{
						Press(Sim, 1, FMath::Fmod(T, 0.1f) < 0.05f ? EAnimalAction::ShoulderLUp : EAnimalAction::ElbowRUp);
						Press(Sim, 1, FMath::Fmod(T, 0.12f) < 0.06f ? EAnimalAction::HipLUp : EAnimalAction::NeckUp);
					}
				},
				[this, bStruggle](const FFightRecord& R)
				{
					if (!bStruggle)
					{
						Check(R.Mark[1] > 1.f && R.Mark[3] >= 2.f, FString::Printf(TEXT("both arms round it for %.1f s, %.0f crushes, squeeze %.2f"), R.Mark[1], R.Mark[3], R.Mark[2]));
						Check(R.Mark[4] > 5.f && R.Mark[4] < 70.f, FString::Printf(TEXT("the ribs feel it: %.0f"), R.Mark[4]));
						return;
					}
					Check(R.Mark[6] < 2.2f, FString::Printf(TEXT("struggling gets out of it: the longest lasts %.1f s, %.1f s in all"), R.Mark[6], R.Mark[1]));
				},
				{ 2.f, 2.6f, 3.2f, 4.f } });
		}
		Bouts.Add({ TEXT("special_hug_air"), 3.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (T > 0.3f && T < 2.f) { Press(Sim, 0, EAnimalAction::Grab); }
				R.Mark[0] = FMath::Max(R.Mark[0], Sim.Animals[0]->Paws.IsSpent() ? 1.f : 0.f);
				R.Mark[1] = FMath::Max(R.Mark[1], Sim.Animals[0]->Paws.IsHolding() ? 1.f : 0.f);
			},
			[this](const FFightRecord& R)
			{
				const int32 Misses = Algo::CountIf(R.Events, [](const FFightEvent& E) { return E.Type == EFightEvent::Whiffed; });
				Check(R.Mark[1] < 0.5f && R.Mark[0] > 0.5f && Misses == 1, FString::Printf(TEXT("arms that close on air: %d miss, and it stands there open"), Misses));
			} });
	}
	if (S.HasTail())
	{
		Bouts.Add({ TEXT("special_tail"), 9.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				const FAnimalSim& A = *Sim.Animals[0];
				const float Beat = FMath::Fmod(T, 3.f);
				if (FAISenses::Gap(A, *Sim.Animals[1]) > 20.f && !A.IsTurned())
				{
					Press(Sim, 0, EAnimalAction::WalkRight);
				}
				Press(Sim, 0, EAnimalAction::Turn, Beat > 2.f && Beat < 2.1f ? 1.f : 0.f);
				Press(Sim, 0, Beat > 2.f && Beat < 2.6f ? EAnimalAction::TailUp : EAnimalAction::TailDown, A.IsTurned() ? 1.f : 0.f);
				for (const FJointMotor* M : A.Tail)
				{
					R.Mark[0] = FMath::Max<float>(R.Mark[0], M->Child->VelocityAt(M->Child->ToWorld(M->Child->Part->Shapes[0].To)).Size());
				}
				R.Mark[1] = FMath::Max(R.Mark[1], FMath::Abs(FMath::UnwindRadians(A.Heading)));
			},
			[this](const FFightRecord& R)
			{
				const UAnimalSpecies& Me = Mine();
				int32 Whips = 0;
				float Hardest = 0.f;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Type == EFightEvent::Blunt && E.Attacker == 0 && E.AttackerPart != INDEX_NONE && Me.Parts[E.AttackerPart].Group == EAnimalGroup::Tail)
					{
						++Whips;
						Hardest = FMath::Max(Hardest, E.Force);
					}
				}
				Check(R.Mark[0] > 500.f && R.Mark[1] > 2.f, FString::Printf(TEXT("it spins round and its tail whips at %.0f cm/s"), R.Mark[0]));
				if (Me.Parts[Me.FindPart(TEXT("tail_1"))].Mass > 3.f) // Only a heavy one is a weapon.
				{
					Check(Whips > 0, FString::Printf(TEXT("the tail lands %d times, hardest %.1f"), Whips, Hardest));
				}
			},
			{ 2.3f, 2.6f, 5.4f } });
	}
	if (S.RollPower > 0.f)
	{
		Bouts.Add({ TEXT("special_roll"), 10.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& A = *Sim.Animals[0];
				if (A.Bite.Gripped)
				{
					Press(Sim, 0, EAnimalAction::TorsoDown);
					Press(Sim, 0, EAnimalAction::TailDown);
					R.Mark[0] += (A.Bite.bRolling ? 1.f : 0.f) / 120.f;
					const FVector Axis = (A.Head->Frame.GetLocation() - A.Trunk[0]->Frame.GetLocation()).GetSafeNormal();
					R.Mark[1] += FMath::Abs(float(A.Trunk[0]->W | Axis)) / 120.f;
					R.Mark[2] += !Sim.Animals[1]->Balance.IsStanding() && A.Bite.bRolling ? 1.f / 120.f : 0.f;
					R.Mark[4] = 0.4f;
					R.Mark[5] = FMath::Max<float>(R.Mark[5], A.Trunk[0]->Com.Z);
					R.Mark[6] = FMath::Max<float>(R.Mark[6], A.Bite.HoldGap());
					return;
				}
				R.Mark[4] -= 1.f / 120.f;
				Press(Sim, 0, EAnimalAction::WalkRight);
				if (!(A.Bite.TargetInMouth(-3.f) && A.Bite.IsArmed()))
				{
					Press(Sim, 0, EAnimalAction::JawOpen);
				}
			},
			[this](const FFightRecord& R)
			{
				const int32 Rolls = Algo::CountIf(R.Events, [](const FFightEvent& E) { return E.Type == EFightEvent::RollStarted; });
				const int32 Wrenches = Algo::CountIf(R.Events, [](const FFightEvent& E) { return E.Type == EFightEvent::Wrench; });
				UE_LOG(LogAnimal, Display, TEXT("INFO roll: hips up to %.0f, hold up to %.0f cm loose, the other one falls %d times"), R.Mark[5], R.Mark[6], int32(Algo::CountIf(R.Events, [](const FFightEvent& E) { return E.Type == EFightEvent::Fell && E.Attacker == 1; })));
				Check(Rolls > 0 && R.Mark[1] > UE_TWO_PI, FString::Printf(TEXT("death roll: %d started, %.1f s, %.1f turns about its spine"), Rolls, R.Mark[0], R.Mark[1] / UE_TWO_PI));
				Check(Wrenches > 0 && R.Mark[2] > 0.3f, FString::Printf(TEXT("it wrenches the held limb %d times and takes the other one off its feet for %.1f s"), Wrenches, R.Mark[2]));
			},
			{ 3.f, 4.f, 5.f } });
	}
}

namespace
{
	int32 Rattle(const TArray<FFightEvent>& Events, FString& What);
}

/** Any two animals, both played by the best CPU, to the death: -Left=tiger -Right=bear. */
void AFightTestRunner::AddDuels()
{
	int32 Skill = 2, Shift = 0;
	FParse::Value(FCommandLine::Get(), TEXT("Skill="), Skill);
	FParse::Value(FCommandLine::Get(), TEXT("Seed="), Shift);
	for (int32 Seed = 1; Seed <= 4; ++Seed)
	{
		FBout& B = Bouts.Add_GetRef({ FString::Printf(TEXT("duel_%d"), Seed), 200.f,
			[Skill, Seed, Shift](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (R.Steps == 1)
				{
					Sim.SetDriver(0, Skill, Seed * 7 + Shift * 1000);
					Sim.SetDriver(1, Skill, Seed * 7 + 3 + Shift * 1000);
				}
				R.Mark[0] = T;
				const float Gap = FAISenses::Gap(*Sim.Animals[0], *Sim.Animals[1]);
				R.Mark[9] += Gap / 120.f;
				R.Mark[10] += Gap > 150.f ? 1.f / 120.f : 0.f;
				if (R.Steps % 30 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					for (int32 i = 0; i < 2; ++i)
					{
						const FAnimalSim& A = *Sim.Animals[i];
						if (!A.Flight.Has())
						{
							if (R.Steps % 600 == 0) { UE_LOG(LogAnimal, Display, TEXT("INFO %.0f %s %s at %.0f %.0f, gap %.0f, legs %.2f, footing %.2f, blood %.2f, awake %.0f, neck %.2f"), T, *A.Species->Id.ToString(), A.Balance.IsStanding() ? TEXT("up") : TEXT("DOWN"), A.Trunk[0]->Com.X, A.Trunk[0]->Com.Y, FAISenses::Gap(A, *Sim.Animals[1 - i]), A.Health.LegSupport(), A.Balance.Footing, A.Health.BloodRatio(), A.Health.Consciousness, A.Neck->Power); }
							continue;
						}
						UE_LOG(LogAnimal, Display, TEXT("INFO %.2f %s high %.0f, %.0f away, v %.0f %.0f %.0f, nose %.0f, breath %.2f, grip %d, blood %.2f awake %.0f, wings %.2f %.2f gap %.0f %s"), T, A.Flight.IsTumbling() ? TEXT("TUMBLING") : A.Flight.IsAloft() ? TEXT("aloft") : A.Balance.IsStanding() ? TEXT("ground") : TEXT("DOWN"),
							A.Flight.Height(), FVector::Dist2D(A.Trunk[0]->Com, Sim.Animals[1 - i]->Trunk[0]->Com), A.Trunk[0]->V.X, A.Trunk[0]->V.Y, A.Trunk[0]->V.Z, FMath::RadiansToDegrees(-FMath::Asin(A.Trunk[0]->Forward().Z)), A.Flight.Breath, A.Flight.IsHolding(), A.Health.BloodRatio(), A.Health.Consciousness, A.Flight.Wings[0].Good, A.Flight.Wings[1].Good, FAISenses::Gap(A, *Sim.Animals[1 - i]), *Sim.Drivers[i]->Report().RightChop(FMath::Max(0, Sim.Drivers[i]->Report().Find(TEXT("; mode")))).Left(16));
					}
				}
				for (int32 i = 0; i < 2; ++i)
				{
					R.Mark[1 + i] += (Sim.Animals[i]->Paws.IsHolding() ? 1.f : 0.f) / 120.f;
					R.Mark[3 + i] += (Sim.Animals[i]->Paws.IsPinning() ? 1.f : 0.f) / 120.f;
					R.Mark[5 + i] += (Sim.Animals[i]->Balance.IsStanding() ? 0.f : 1.f) / 120.f;
					R.Mark[7 + i] += (Sim.Animals[i]->Bite.Gripped ? 1.f : 0.f) / 120.f;
					if (R.Steps % 60 == 0)
					{
						R.Notes[i] = Sim.Drivers[i]->Report();
					}
				}
			},
			[this, Seed](const FFightRecord& R)
			{
				UFightSession& Session = *UFightSession::Get(this);
				int32 Loser = INDEX_NONE, Breaks[2] = {}, Bites[2] = {}, Rolls[2] = {}, Pounces[2] = {}, Blows[2] = {}, Slashes[2] = {};
				const TCHAR* Causes[5] = { TEXT("?"), TEXT("bled out"), TEXT("knocked out"), TEXT("fatal injury"), TEXT("crippled") };
				for (const FFightEvent& E : R.Events)
				{
					if (E.Type == EFightEvent::Defeated && Loser == INDEX_NONE) { Loser = E.Victim; }
					if (E.Attacker < 0) { continue; }
					Breaks[E.Attacker] += E.IsBlow() && E.Fracture != EFracture::None;
					Bites[E.Attacker] += E.Type == EFightEvent::Bite;
					Rolls[E.Attacker] += E.Type == EFightEvent::RollStarted;
					Pounces[E.Attacker] += E.Type == EFightEvent::Pounced;
					Blows[E.Attacker] += E.Type == EFightEvent::Blunt;
					Slashes[E.Attacker] += E.Type == EFightEvent::Slash;
				}
				for (int32 i = 0; i < 2; ++i)
				{
					UE_LOG(LogAnimal, Display, TEXT("INFO %s: %d blows, %d slashes, %d bites, %d breaks, %d pounces, %d rolls, held %.1f s, pinned %.1f s | %s"), *Session.Picks[i].ToString(), Blows[i], Slashes[i], Bites[i], Breaks[i], Pounces[i], Rolls[i], R.Mark[1 + i], R.Mark[3 + i], *R.Notes[i]);
				}
				// How the fight went, for Tools/tale.py: what did the harm, what missed, and how long nothing happened.
				float Hit = 0.f, Quiet = 0.f, Longest = 0.f;
				for (const FFightEvent& E : R.Events)
				{
					if (E.IsBlow() && E.Attacker >= 0 && E.Damage > 0.5f)
					{
						Quiet += FMath::Max(0.f, E.Time - Hit - 3.f);
						Longest = FMath::Max(Longest, E.Time - Hit);
						Hit = E.Time;
					}
				}
				for (int32 i = 0; i < 2; ++i)
				{
					float Harm[6] = {};
					int32 Blow[6] = {}, Other[static_cast<int32>(EFightEvent::Takedown) + 1] = {};
					for (const FFightEvent& E : R.Events)
					{
						const bool bOwn = E.Type == EFightEvent::Ground;
						if ((bOwn ? E.Victim : E.Attacker) != i) { continue; }
						if (E.IsBlow()) { Harm[static_cast<int32>(E.Type)] += E.Damage; Blow[static_cast<int32>(E.Type)] += E.Damage > 0.5f; }
						++Other[static_cast<int32>(E.Type)];
					}
					auto N = [&Other](EFightEvent T) { return Other[static_cast<int32>(T)]; };
					UE_LOG(LogAnimal, Display, TEXT("INFO TALE %s v %s time=%.0f won=%d down=%.1f jaws=%.1f paws=%.1f gap=%.0f apart=%.1f quiet=%.1f longest=%.1f blunt=%d/%.0f slash=%d/%.0f bite=%d/%.0f crush=%d/%.0f wrench=%d/%.0f ground=%d/%.0f missed=%d whiffed=%d fell=%d leapt=%d pounced=%d grabbed=%d kicked=%d charged=%d swept=%d lost=%d thrown=%d out=%d"),
						*Session.Picks[i].ToString(), *Session.Picks[1 - i].ToString(), R.Mark[0], Loser == 1 - i ? 1 : 0, R.Mark[5 + i], R.Mark[7 + i], R.Mark[1 + i], R.Mark[9] / FMath::Max(1.f, R.Mark[0]), R.Mark[10], Quiet, Longest,
						Blow[0], Harm[0], Blow[1], Harm[1], Blow[2], Harm[2], Blow[3], Harm[3], Blow[4], Harm[4], Blow[5], Harm[5],
						N(EFightEvent::BiteMissed), N(EFightEvent::Whiffed), N(EFightEvent::Fell), N(EFightEvent::Leapt), N(EFightEvent::Pounced), N(EFightEvent::Grabbed), N(EFightEvent::Kicked), N(EFightEvent::Charged), N(EFightEvent::Swept), N(EFightEvent::LostGrip), N(EFightEvent::Takedown), N(EFightEvent::KnockedOut));
				}
				Check(Loser != INDEX_NONE, FString::Printf(TEXT("DUEL %s %s winner %s after %.0f s, %s"), *Session.Picks[0].ToString(), *Session.Picks[1].ToString(), Loser == INDEX_NONE ? TEXT("nobody") : *Session.Picks[1 - Loser].ToString(), R.Mark[0], Loser == INDEX_NONE ? TEXT("") : Causes[static_cast<int32>(Mode->Director->View.Animals[Loser].Cause)]));
				FString Rattles;
				const int32 Rattled = Rattle(R.Events, Rattles);
				Check(Rattled <= 6, FString::Printf(TEXT("%s against %s: nothing is heard over and over: at most %d times in half a second (%s)"), *Session.Picks[0].ToString(), *Session.Picks[1].ToString(), Rattled, *Rattles));
				Check(R.WorstGap < 12.f, FString::Printf(TEXT("%s against %s: no joint comes apart in the whole fight (%.1f cm, %s)"), *Session.Picks[0].ToString(), *Session.Picks[1].ToString(), R.WorstGap, *R.GapWhere));
			} });
		B.bToTheEnd = true;
	}
}

/** The same scenes every time, for measuring speed: Tools/bench.sh. -Left= and -Right= choose who. */
void AFightTestRunner::AddBench()
{
	auto Add = [this](const TCHAR* Name, float Length, int32 Skill, TFunction<void(FFightSim&, float, FFightRecord&)> Also = nullptr) -> FBout&
	{
		FBout& B = Bouts.Add_GetRef({ Name, Length,
			[Skill, Also](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (R.Steps == 1 && Skill >= 0)
				{
					Sim.SetDriver(0, Skill, 11);
					Sim.SetDriver(1, Skill, 12);
				}
				if (Also) { Also(Sim, T, R); }
				// Nobody dies in here, or the scenes would not be the same length.
				for (const TUniquePtr<FAnimalSim>& A : Sim.Animals)
				{
					A->Health.Blood = FMath::Max(A->Health.Blood, A->Species->Blood * 0.35f);
				}
			},
			[](const FFightRecord&) {} });
		B.bBench = B.bCinematic = true;
		return B;
	};
	Add(TEXT("bench_empty"), 8.f, -1).bUnseen = true;
	Add(TEXT("bench_stand"), 8.f, -1);
	Add(TEXT("ab"), 55.f, -1); // With -BenchTry=: one setting after another on the same scene.
	Add(TEXT("bench_fight"), 25.f, 2);
	// Everything at once: open wounds all over, a bone breaking every other second.
	Add(TEXT("bench_gore"), 18.f, 2, [](FFightSim& Sim, float T, FFightRecord& R)
	{
		if (R.Steps % 240 == 120)
		{
			for (int32 i = 0; i < Sim.Animals.Num(); ++i)
			{
				FAnimalSim& A = *Sim.Animals[i];
				FAnimalBody& B = A.Bodies[(R.Steps / 240 + i * 3) % A.Bodies.Num()];
				B.Injury.Bleeding = FMath::Max(B.Injury.Bleeding, 1.2f);
			}
		}
	});
	FBout& Select = Add(TEXT("bench_select"), 14.f, -1);
	Select.bSelect = true;
}

/** Title, select, fight, pause, settings, and back, by keyboard. */
void AFightTestRunner::WalkMenus()
{
	AAnimalPlayerController* Player = Cast<AAnimalPlayerController>(GetWorld()->GetFirstPlayerController());
	UFightSession& Session = *UFightSession::Get(this);
	StepTime += FMath::Min(float(FApp::GetDeltaTime()), 0.1f);
	if (Mode->IsChanging() || StepTime < 0.5f)
	{
		return;
	}
	auto Key = [](const FKey& K)
	{
		FSlateApplication& Slate = FSlateApplication::Get();
		const FKeyEvent E(K, FModifierKeysState(), 0, false, 0, 0);
		Slate.ProcessKeyDownEvent(E);
		Slate.ProcessKeyUpEvent(E);
	};
	auto Tap = [Player](const FKey& K) // For the keys that work during a fight.
	{
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(K, IE_Pressed, 1.f));
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(K, IE_Released, 0.f));
	};
	auto Shot = [this](const TCHAR* Name)
	{
		if (FApp::CanEverRender())
		{
			FScreenshotRequest::RequestScreenshot(FPaths::ProjectSavedDir() / FString::Printf(TEXT("Shots/screen_%s.png"), Name), true, false);
		}
	};
	auto Done = [this](float Wait = 0.f) { ++Step; StepTime = -Wait; };
	const float Look = FApp::CanEverRender() ? 3.f : 0.f; // Time to see it, when there is something to see.
	switch (Step)
	{
	case 0: Done(Look); break;
	case 1:
		Check(Mode->Screen() == EAnimalScreen::Title && Player->HasScreen() && Mode->Director && !Mode->Match, TEXT("the title opens over a brawl between two CPUs"));
		Shot(TEXT("title"));
		Done(0.3f);
		break;
	case 2:
		Key(EKeys::Enter); // PLAY has the keyboard already.
		Done(0.5f);
		break;
	case 3:
		Check(Mode->Screen() == EAnimalScreen::Select && Mode->Studio && Mode->Studio->Picture(UFightSession::Order().Num() - 1), TEXT("Enter on PLAY opens character select, with a live portrait of all ten"));
		Done(Look);
		break;
	case 4:
		Shot(TEXT("select"));
		Done(0.3f);
		break;
	case 5: // From the bear: right, right is the tiger.
		if (!FApp::CanEverRender()) // Arrows need a drawn screen to know what is beside what.
		{
			Session.Picks[0] = TEXT("tiger");
			Session.Picks[1] = TEXT("hippo");
			Mode->GoTo(EAnimalScreen::Match);
			Step = 7;
			Done(1.f);
			return;
		}
		Key(EKeys::Right);
		Key(EKeys::Right);
		Key(EKeys::Enter);
		Done();
		break;
	case 6: // Below the tiger is the hippo.
		Key(EKeys::Down);
		Key(EKeys::Enter);
		Check(Session.Picks[0] == TEXT("tiger") && Session.Picks[1] == TEXT("hippo"), FString::Printf(TEXT("arrows and Enter pick %s against %s"), *Session.Picks[0].ToString(), *Session.Picks[1].ToString()));
		Done(Look * 0.3f);
		break;
	case 7:
		Key(EKeys::Enter); // FIGHT! has the keyboard after the second pick.
		Done(1.f);
		break;
	case 8:
		if (!Mode->Match || Mode->Match->Stage() != EMatchStage::Fight)
		{
			return;
		}
		Check(Mode->Screen() == EAnimalScreen::Match && !Player->HasScreen() && Mode->Director->Fighters[0]->Species->Id == TEXT("tiger") && Mode->Director->Fighters[1]->Species->Id == TEXT("hippo"), TEXT("the fight starts with the animals that were picked"));
		Done(Look);
		break;
	case 9:
		Shot(TEXT("fight"));
		Done(0.3f);
		break;
	case 10:
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(EKeys::Escape, IE_Pressed, 1.f));
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(EKeys::Escape, IE_Released, 0.f));
		Done(0.3f);
		break;
	case 11:
	{
		Check(UGameplayStatics::IsGamePaused(this) && Player->HasScreen(), TEXT("Escape pauses the fight"));
		BoxStart = Mode->Director->View.Animals[0].Center;
		Shot(TEXT("pause"));
		Done(0.8f);
		break;
	}
	case 12:
		Check(FVector::Dist(BoxStart, Mode->Director->View.Animals[0].Center) < 0.01, TEXT("and nobody moves while it is paused"));
		Player->OpenSettings();
		Done(0.3f + Look * 0.3f);
		break;
	case 13:
		Check(Player->HasSettingsOpen(), TEXT("settings open over the pause screen"));
		if (FApp::CanEverRender())
		{
			// DONE has the keyboard; five up is FULLSCREEN, and nothing underneath is in the way.
			const bool bWas = Session.Settings->bFullscreen;
			for (int32 i = 0; i < 5; ++i)
			{
				Key(EKeys::Up);
			}
			Key(EKeys::Enter);
			Check(Session.Settings->bFullscreen != bWas, TEXT("the arrows step through the settings one by one"));
			Session.Settings->bFullscreen = bWas;
		}
		Shot(TEXT("settings"));
		Done(0.3f);
		break;
	case 14:
	{
		UAnimalSettings& S = *Session.Settings;
		const FKey Old = S.KeyFor(EKeyProfile::Solo, 0), Other = S.KeyFor(EKeyProfile::Solo, 5);
		const bool bSwapped = S.Rebind(EKeyProfile::Solo, 0, Other) && S.KeyFor(EKeyProfile::Solo, 0) == Other && S.KeyFor(EKeyProfile::Solo, 5) == Old;
		Check(bSwapped && !S.Rebind(EKeyProfile::Solo, 0, EKeys::Escape), TEXT("a key that is taken swaps places; keys the game needs are refused"));
		S.Commit(this);
		Key(EKeys::Escape);
		Done(0.3f);
		break;
	}
	case 15:
		Check(!Player->HasSettingsOpen() && Player->HasScreen(), TEXT("Escape goes back to the pause screen"));
		Key(EKeys::Escape);
		Done(0.3f);
		break;
	case 16:
		Check(!UGameplayStatics::IsGamePaused(this) && !Player->HasScreen(), TEXT("and Escape again back to the fight"));
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(Session.Settings->KeyFor(EKeyProfile::Solo, 0), IE_Pressed, 1.f));
		Done(-0.4f);
		break;
	case 17:
		Check(Mode->Director->Commands[0].Value[0] > 0.5f, TEXT("where the newly bound key moves the shoulder"));
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(Session.Settings->KeyFor(EKeyProfile::Solo, 0), IE_Released, 0.f));
		{
			// Saved and read back, in a file of its own: the player's is never touched.
			UAnimalSettings& S = *Session.Settings;
			S.Weather = 3;
			S.ScreenShake = 0.25f;
			const TCHAR* File = TEXT("SettingsTest");
			const bool bSaved = UGameplayStatics::SaveGameToSlot(&S, File, 0);
			const UAnimalSettings* Back = Cast<UAnimalSettings>(UGameplayStatics::LoadGameFromSlot(File, 0));
			Check(bSaved && Back && Back->Weather == 3 && Back->ScreenShake == 0.25f && Back->Keys == S.Keys, TEXT("settings and keys come back from the disk as they were saved"));
			UGameplayStatics::DeleteGameInSlot(File, 0);
			S.Weather = 0;
			S.ScreenShake = 1.f;
			S.bGore = false; // For the next picture.
		}
		Session.Settings->ResetKeys(EKeyProfile::Solo);
		Session.Settings->Commit(this);
		Tap(EKeys::F3);
		Done(1.f + Look);
		break;
	case 18:
	{
		const float Usual = Mode->Director->InUse.WalkSpeed;
		Mode->Director->InUse.WalkSpeed = Usual * 1.5f;
		Check(Mode->Director->Commands[0].Value[0] < 0.5f, TEXT("a key let go while the key map changed does not stay stuck"));
		Mode->Director->Retune();
		Shot(TEXT("tuning_gold"));
		Done(0.3f);
		break;
	}
	case 19:
		Tap(EKeys::F3);
		Tap(EKeys::F2);
		Tap(EKeys::F5);
		Check(!Mode->IsChanging(), TEXT("one F5 only asks"));
		Tap(EKeys::F5);
		Done(1.f);
		break;
	case 20:
		if (!Mode->Match || Mode->Match->Stage() != EMatchStage::Fight)
		{
			return;
		}
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(Session.Settings->KeyFor(EKeyProfile::SharedRight, 0), IE_Pressed, 1.f));
		Done(-0.4f);
		break;
	case 21:
		Check(Mode->Match && Mode->Match->Round() == 1 && Mode->Match->Clock() < 5.f && Mode->Match->IsShared() && Mode->Director->Commands[1].Value[0] > 0.5f && Mode->Director->Commands[0].Value[0] < 0.5f, FString::Printf(TEXT("restarted for two players, the second one's key moves the second animal (round %d, %.1f s, shared %d, commands %.1f %.1f)"), Mode->Match->Round(), Mode->Match->Clock(), Mode->Match->IsShared(), Mode->Director->Commands[0].Value[0], Mode->Director->Commands[1].Value[0]));
		Player->InputKey(FInputKeyEventArgs::CreateSimulated(Session.Settings->KeyFor(EKeyProfile::SharedRight, 0), IE_Released, 0.f));
		Shot(TEXT("two_players"));
		Done(0.3f);
		break;
	case 22:
		Session.bVersus = false; // F2 would only be heard a frame from now, and end the practice again.
		Session.Settings->bGore = true;
		Session.Settings->Commit(this);
		Session.bPractice = true;
		Mode->GoTo(EAnimalScreen::Match);
		Done(0.6f);
		break;
	case 23:
	{
		if (!Mode->Match || Mode->Match->Stage() != EMatchStage::Fight)
		{
			return;
		}
		Tap(EKeys::F6);
		// A key that goes down and up again between two physics steps, as every quick tap does in slow motion.
		const TSharedRef<FFightMailbox, ESPMode::ThreadSafe> Post = Mode->Director->GetMailbox();
		FScopeLock Guard(&Post->Lock);
		Post->Taps[0] |= 1ull << static_cast<int32>(EAnimalAction::NeckUp);
		Post->Orders.Add([Heard = TapHeard](FFightSim& Sim) { *Heard = Sim.Animals[0]->Commands[EAnimalAction::NeckUp] > 0.5f; });
		Done(0.7f + Look);
		break;
	}
	case 24:
	{
		Check(*TapHeard, TEXT("a tap that is over between two physics steps still counts"));
		const int32 Thigh = Mode->Director->Fighters[0]->Species->FindPart(TEXT("thigh_l"));
		Check(Mode->Match->IsPractice() && Mode->Director->View.Animals[0].Parts[Thigh].Zones[0].Fracture != EFracture::None, TEXT("in practice F6 breaks your own leg"));
		Check(Mode->Director->View.Animals[0].BloodRatio > 0.999f, TEXT("and nobody fights back"));
		Shot(TEXT("practice"));
		UGameplayStatics::SetGlobalTimeDilation(this, 0.05f); // As if left in the middle of an X-ray.
		Done(0.3f);
		break;
	}
	case 25:
		Session.bPractice = false;
		Mode->GoTo(EAnimalScreen::Title);
		Done(0.6f);
		break;
	case 26:
		Check(UGameplayStatics::GetGlobalTimeDilation(this) > 0.99f, TEXT("slow motion does not follow the player to the title"));
		Check(Mode->Screen() == EAnimalScreen::Title && !Mode->Match, TEXT("the main menu ends the match"));
		Session.Picks[0] = Session.Picks[1] = TEXT("bear");
		Player->Present(nullptr);
		if (Mode->Director)
		{
			Mode->Director->Destroy();
			Mode->Director = nullptr;
		}
		Mode->GoTo(EAnimalScreen::None);
		Done();
		break;
	default:
		if (++Current < Bouts.Num())
		{
			Begin();
			return;
		}
		Leave();
	}
}

/** The match itself: countdown, rounds, result, rematch. Two CPUs play it. */
void AFightTestRunner::WatchMatch()
{
	if (!Mode->Match)
	{
		return; // Between two matches.
	}
	AFightMatch& Match = *Mode->Match;
	static const TCHAR* Names[] = { TEXT("off"), TEXT("intro"), TEXT("fight"), TEXT("finish"), TEXT("change"), TEXT("result") };
	const int32 Now = static_cast<int32>(Match.Stage());
	if (Mode->Director && Driven != Mode->Director)
	{
		Driven = Mode->Director;
		Driven->Order([](FFightSim& Sim) { Sim.SetDriver(0, 2, 5); });
	}
	++Frames;
	if (Now != StageSeen)
	{
		StageSeen = Now;
		Stages += FString::Printf(TEXT("%s%s %d-%d"), Stages.IsEmpty() ? TEXT("") : TEXT(", "), Names[Now], Match.Wins(0), Match.Wins(1));
		if (Match.Stage() == EMatchStage::Fight && Mode->Director)
		{
			Check(Mode->Director->Commands[0].bEnabled && Mode->Director->Commands[1].bEnabled, FString::Printf(TEXT("round %d begins and both may move"), Match.Round()));
		}
	}
	static const float When[6] = { -1.f, 0.7f, 0.4f, 0.8f, -1.f, -1.f };
	if (!Bouts[Current].Shots.IsEmpty() && When[Now] > 0.f && Match.Clock() >= When[Now] && LastShot != Match.Round() * 10 + Now && Rematches == 0)
	{
		LastShot = Match.Round() * 10 + Now;
		FScreenshotRequest::RequestScreenshot(FPaths::ProjectSavedDir() / FString::Printf(TEXT("Shots/match_round%d_%s.png"), Match.Round(), Names[Now]), true, false);
	}
	auto Finish = [this](bool bOk, const FString& Why)
	{
		Check(bOk, Why + TEXT(": ") + Stages);
		Mode->Match->Destroy();
		Mode->Match = nullptr;
		if (Mode->Director)
		{
			Mode->Director->Destroy();
			Mode->Director = nullptr;
		}
		Settle = 3;
		if (++Current < Bouts.Num())
		{
			Begin();
			return;
		}
		Leave();
	};
	if (Bouts[Current].bFilm)
	{
		if (Frames == FMath::RoundToInt(Bouts[Current].Length * 30.f))
		{
			UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this, EAudioRecordingExportType::WavFile, TEXT("film"), FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir() / TEXT("Sound")));
		}
		else if (Frames > FMath::RoundToInt(Bouts[Current].Length * 30.f) + 45) // The sound is still being written.
		{
			Finish(true, TEXT("filmed"));
		}
		return;
	}
	if (Match.Stage() == EMatchStage::Result)
	{
		if (Bouts[Current].Shots.IsValidIndex(NextShot) && Match.Clock() > 1.2f)
		{
			++NextShot;
			FScreenshotRequest::RequestScreenshot(FPaths::ProjectSavedDir() / TEXT("Shots/match_result.png"), true, false);
			return;
		}
		if (Match.Clock() < 1.5f)
		{
			return;
		}
		if (Rematches == 0)
		{
			Check(FMath::Max(Match.Wins(0), Match.Wins(1)) == Match.RoundsToWin && !Match.CauseText().IsEmpty(), FString::Printf(TEXT("somebody wins two rounds: %d-%d, %s"), Match.Wins(0), Match.Wins(1), *Match.CauseText()));
			++Rematches;
			Mode->GoTo(EAnimalScreen::Match);
		}
		return;
	}
	if (Rematches > 0 && Match.Stage() == EMatchStage::Fight)
	{
		Finish(Match.Wins(0) == 0 && Match.Wins(1) == 0 && Match.Round() == 1, TEXT("fighting again starts a clean match"));
		return;
	}
	if (Frames > 60 * 400)
	{
		Finish(false, TEXT("the match never ends"));
	}
}

/** What is drawn has to follow what happened, and only that. */
/** What a boxer has to be able to do, tried on whoever is on the right. */
void AFightTestRunner::AddBoxing()
{
	if (Mine().Weave <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	// Walks up until its nose is this far from theirs, then stands there.
	auto Close = [](FAnimalSim& Me, float Want) -> bool
	{
		const float Gap = FAISenses::Gap(Me, *Me.Opponent);
		if (Gap > Want + 6.f) { Me.Commands[Me.Facing() > 0.f ? A::WalkRight : A::WalkLeft] = 1.f; }
		return Gap < Want + 14.f;
	};
	struct FPunch { const TCHAR* Name; bool bLeft, bRight, bHook; float Every; float Length; };
	for (const FPunch& P : { FPunch{ TEXT("box_jab_left"), true, false, false, 0.55f, 7.f }, FPunch{ TEXT("box_jab_right"), false, true, false, 0.55f, 7.f }, FPunch{ TEXT("box_hook"), false, true, true, 0.7f, 7.f }, FPunch{ TEXT("box_combo"), true, true, false, 0.23f, 16.f }, FPunch{ TEXT("box_long"), true, true, false, 0.36f, 45.f } })
	{
		FBout& B = Bouts.Add_GetRef({ P.Name, P.Length,
			[P, Close](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				static const float Off = [] { float V = -22.f; FParse::Value(FCommandLine::Get(), TEXT("-PunchGap="), V); return V; }();
				const bool bNear = Close(Me, P.bHook ? Off - 16.f : Off);
				if (T > 1.2f && bNear)
				{
					R.Mark[0] += 1.f / 120.f;
					const int32 Beat = FMath::FloorToInt(R.Mark[0] / P.Every);
					const float In = FMath::Fmod(R.Mark[0], P.Every);
					const bool bRight = P.bLeft && P.bRight ? Beat % 2 == 1 : P.bRight;
					if (In < P.Every * 0.55f)
					{
						Me.Commands[bRight ? A::ShoulderRUp : A::ShoulderLUp] = 1.f;
						if (P.bHook) { Me.Commands[bRight ? A::ElbowRUp : A::ElbowLUp] = 1.f; }
					}
					R.Mark[1] = Beat + 1;
				}
				if (R.Mark[0] > 0.6f && R.Mark[0] < 1.0f && R.Steps % 3 == 0)
				{
					const FLimb& L = Me.Limbs[P.bLeft ? 2 : 3];
					const FVector To = Me.Opponent->Head->Com - L.Upper->Child->Frame.GetLocation();
					const FAnimalBody& Chest = *Me.Trunk.Last();
					R.Notes[0] += FString::Printf(TEXT("%.0f>%.0f/%.0f>%.0f (ahead %.0f right %.0f up %.0f; chest turned %.0f rolled %.0f) "), FMath::RadiansToDegrees(L.Upper->Angle), FMath::RadiansToDegrees(L.Upper->Target), FMath::RadiansToDegrees(L.Lower->Angle), FMath::RadiansToDegrees(L.Lower->Target),
						To | Me.Forward(), To | Me.Rightward(), To.Z, FMath::RadiansToDegrees(FMath::Atan2(float(Chest.Right() | Me.Forward()), float(Chest.Right() | Me.Rightward()))), FMath::RadiansToDegrees(FMath::Asin(float(Chest.Right().Z))));
				}
				for (int32 i = 2; i < 4; ++i)
				{
					const FAnimalBody& Fist = *Me.Limbs[i].Lower->Child;
					R.Mark[2] = FMath::Max<float>(R.Mark[2], (Fist.VelocityAt(Fist.Tip()) - Me.Trunk.Last()->V) | Me.Forward());
					for (const FBodyContact& C : Fist.Contacts)
					{
						if (C.Other) { R.Mark[3] += 1.f; R.Mark[4] = FMath::Max<float>(R.Mark[4], -((Fist.PreVelocityAt(C.Position) - C.Other->PreVelocityAt(C.Position)) | C.Normal)); }
					}
					for (const FAnimalBody& O : Me.Opponent->Bodies) { R.Mark[5] = FMath::Max<float>(R.Mark[5], 300.f - O.DistanceTo(Fist.Tip())); }
				}
			},
			[this, P](const FFightRecord& R)
			{
				int32 Hits = 0, Breaks = 0, First = 0;
				float Hardest = 0.f, Sum = 0.f, When = 0.f, Damage = 0.f;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Type == EFightEvent::Blunt && E.Attacker == 0)
					{
						++Hits;
						Hardest = FMath::Max(Hardest, E.Force);
						Sum += E.Force;
						Damage += E.Damage;
						if (E.Fracture != EFracture::None && ++Breaks == 1) { First = Hits; When = E.Time; }
					}
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO shoulder/elbow %s"), *R.Notes[0]);
				if (P.Length < 30.f) Check(Hits >= R.Mark[1] * 0.45f, FString::Printf(TEXT("%d of %.0f punches land (%.0f touches, closing at up to %.0f, nearest %.0f cm), fist at %.0f cm/s, force %.1f on average, %.1f at most, %.0f damage"), Hits, R.Mark[1], R.Mark[3], R.Mark[4], 300.f - R.Mark[5], R.Mark[2], Sum / FMath::Max(Hits, 1), Hardest, Damage));
				Check(Breaks == 0 || First >= 8, Breaks ? FString::Printf(TEXT("the first bone goes at the %dth punch, after %.1f s; %d breaks in all"), First, When, Breaks) : FString(TEXT("nothing broken yet")));
				Check(R.Falls <= 1, FString::Printf(TEXT("keeps its feet while punching (fell %d times)"), R.Falls));
				if (P.bLeft && P.bRight)
				{
					Check(Damage > 40.f, TEXT("a long combination wears it down"));
					if (P.Length > 30.f) { Check(Breaks > 0, FString::Printf(TEXT("and enough of them break something in the end (%d breaks from %d punches that land)"), Breaks, Hits)); }
				}
			},
			{ 2.2f, 2.32f, 2.44f, 4.f } });
	}
	// The same three gorilla-sized swings at a boxer who stands still, slips, ducks or sways back.
	struct FDodge { const TCHAR* Name; TArray<A> Keys; };
	for (const FDodge& D : { FDodge{ TEXT("box_dodge_none"), {} }, FDodge{ TEXT("box_dodge_slip"), { A::StepOut } }, FDodge{ TEXT("box_dodge_wrong"), { A::StepIn } }, FDodge{ TEXT("box_dodge_duck"), { A::TorsoDown } }, FDodge{ TEXT("box_dodge_sway"), { A::TorsoUp } } })
	{
		Bouts.Add({ D.Name, 12.5f,
			[this, D, Close](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FAnimalSim& Foe = *Sim.Animals[1];
				Close(Me, 22.f);
				// A swing every 1.8 s: up for 0.55, down for 0.45.
				const float In = FMath::Fmod(T - 2.f, 1.8f);
				if (T > 2.f)
				{
					const bool bRight = FMath::FloorToInt((T - 2.f) / 1.8f) % 2 == 0;
					if (In < 0.55f) { Foe.Commands[bRight ? A::ShoulderRUp : A::ShoulderLUp] = 1.f; }
					else if (In < 1.f) { Foe.Commands[bRight ? A::ShoulderRDown : A::ShoulderLDown] = 1.f; Foe.Commands[bRight ? A::ElbowRDown : A::ElbowLDown] = 1.f; }
				}
				if (T > 2.f && In < 1.f / 120.f) { R.Notes[1] += FString::Printf(TEXT("%.0f "), FAISenses::Gap(Me, Foe)); R.Mark[6] += FMath::Max(0.f, FAISenses::Gap(Me, Foe) - 22.f) / 6.f; }
				const FVector Head = Me.Head->Com - Me.Trunk[0]->Com;
				// The blow lands when it lands: long arms on the way up, short ones on the way down.
				// Seen coming, the dodge starts a moment before it does.
				const float Lead = FMath::Fmod(In - (Kept.FindRef(TEXT("box_blow_at")) - 0.24f) + 1.8f, 1.8f);
				const bool bDodge = T > 2.f - 0.2f && Lead < 0.55f;
				if (T > 2.f && In < 0.5f) { Me.Commands[A::WalkLeft] = Me.Commands[A::WalkRight] = 0.f; }
				if (bDodge)
				{
					// Away from the arm that is coming; "wrong" goes to meet it.
					const bool bTheirRight = FMath::FloorToInt((T - 1.8f) / 1.8f) % 2 == 0;
					for (const A K : D.Keys) { Me.Commands[(K == A::StepOut || K == A::StepIn) && !bTheirRight ? (K == A::StepOut ? A::StepIn : A::StepOut) : K] = 1.f; }
					R.Mark[1] = FMath::Max<float>(R.Mark[1], FVector::Dist(Head, FVector(R.Mark[2], R.Mark[3], R.Mark[4])));
				}
				else if (T > 1.5f && Lead > 1.3f)
				{
					R.Mark[2] = Head.X; R.Mark[3] = Head.Y; R.Mark[4] = Head.Z;
				}
			},
			[this, D](const FFightRecord& R)
			{
				float Hurt = 0.f, ToHead = 0.f;
				FString When;
				UFightSession& Session = *UFightSession::Get(this);
				int32 Hits = 0, Heads = 0;
				for (const FFightEvent& E : R.Events)
				{
					if (E.IsBlow() && E.Attacker == 1 && E.Victim == 0)
					{
						++Hits;
						Hurt += E.Damage;
						When += FString::Printf(TEXT("%.2f %s>%s %.0f; "), FMath::Fmod(E.Time - 2.f + 1.8f, 1.8f), *Session.Species(Session.Picks[1])->Parts[E.AttackerPart].Bone.ToString(), *Mine().Parts[E.VictimPart].Bone.ToString(), E.Damage);
						const EAnimalGroup G = Mine().Parts[E.VictimPart].Group;
						if (G == EAnimalGroup::Head || G == EAnimalGroup::Neck || G == EAnimalGroup::Jaw) { ++Heads; ToHead += E.Force; }
					}
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: head moves %.0f cm; hit %d times, %d on the head, %.0f damage: %s; %s cm away as each swing starts"), D.Name, R.Mark[1], Hits, Heads, Hurt, *When, *R.Notes[1]);
				Kept.Add(D.Name, Hurt + ToHead * 2.f);
				if (D.Keys.IsEmpty())
				{
					// Where in its swing most of the harm is done.
					float Most = -1.f;
					for (float At = 0.05f; At < 1.4f; At += 0.05f)
					{
						float Sum = 0.f;
						for (const FFightEvent& E : R.Events)
						{
							if (E.IsBlow() && E.Attacker == 1 && E.Time > 2.f && FMath::Abs(FMath::Fmod(E.Time - 2.f, 1.8f) - At) < 0.12f) { Sum += E.Damage; }
						}
						if (Sum > Most) { Most = Sum; Kept.Add(TEXT("box_blow_at"), At); }
					}
					UE_LOG(LogAnimal, Display, TEXT("INFO its blows land %.2f s into the swing"), Kept[TEXT("box_blow_at")]);
				}
				if (D.Keys.Num())
				{
					Check(R.Mark[1] > 22.f, FString::Printf(TEXT("the head really goes somewhere else: %.0f cm"), R.Mark[1]));
					const float Still = Kept.FindRef(TEXT("box_dodge_none"));
					const FString Which = D.Name;
					if (Which.EndsWith(TEXT("slip")) || Which.EndsWith(TEXT("sway"))) // A duck is for a hook, not for an overhand.
					Check(Still <= 0.f || Hurt + ToHead * 2.f < Still * 0.65f, FString::Printf(TEXT("and it pays: %.0f instead of %.0f"), Hurt + ToHead * 2.f, Still));
					Check(R.Falls == 0, TEXT("without falling over"));
				}
			},
			{ 2.75f, 2.95f, 4.55f } });
	}
	for (const bool bMiss : { false, true })
	{
		Bouts.Add({ bMiss ? TEXT("box_kick_miss") : TEXT("box_kick"), 6.f,
			[bMiss, Close](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FAnimalSim& Foe = *Sim.Animals[1];
				if (bMiss && T < 1.6f) { Me.Commands[Me.Facing() > 0.f ? A::WalkLeft : A::WalkRight] = 1.f; } // Out of reach first.
				if (R.Mark[0] == 0.f && ((bMiss && T > 1.8f) || (!bMiss && Close(Me, 22.f))) && T > 1.f)
				{
					R.Mark[0] = T;
					R.Mark[5] = Foe.Trunk[0]->Com.X;
				}
				if (R.Mark[0] > 0.f && T - R.Mark[0] < 0.46f) { Me.Commands[A::Grab] = 1.f; }
				if (R.Mark[0] > 0.f)
				{
					if (Me.Boxer.IsKicking())
					{
						R.Notes[0] += FString::Printf(TEXT("%.0f/%.0f "), FMath::RadiansToDegrees(Me.Limbs[1].Upper->Angle), FMath::RadiansToDegrees(Me.Limbs[1].Lower->Angle));
						for (int32 i = 0; i < 2; ++i)
						{
							const FAnimalBody& Foot = *Me.Limbs[i].Lower->Child;
							R.Mark[1] = FMath::Max<float>(R.Mark[1], (Foot.VelocityAt(Foot.Tip())) | Me.Forward());
							R.Mark[6] = FMath::Max<float>(R.Mark[6], Foot.Tip().Z);
						}
					}
					if (Me.Boxer.IsSpent()) { R.Mark[2] += 1.f / 120.f; }
					if (!Foe.Balance.IsStanding()) { R.Mark[3] = 1.f; }
					R.Mark[4] = FMath::Max<float>(R.Mark[4], FMath::Abs(Foe.Trunk[0]->Com.X - R.Mark[5]));
				}
			},
			[this, bMiss](const FFightRecord& R)
			{
				float Force = 0.f, Damage = 0.f;
				FString Broke;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Type == EFightEvent::Blunt && E.Attacker == 0)
					{
						Force = FMath::Max(Force, E.Force);
						Damage += E.Damage;
						UE_LOG(LogAnimal, Display, TEXT("INFO   %s on %s at %.2f s: closing %.0f, force %.1f"), *Mine().Parts[E.AttackerPart].Bone.ToString(), *E.Zone.ToString(), E.Time, E.Speed, E.Force);
						if (E.Fracture != EFracture::None) { Broke += TEXT(" ") + E.Zone.ToString(); }
					}
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: feet at %.0f cm/s, up to %.0f cm high; open for %.2f s afterwards; fell %d times; hip/knee %s"), bMiss ? TEXT("miss") : TEXT("kick"), R.Mark[1], R.Mark[6], R.Mark[2], R.Falls, *R.Notes[0]);
				if (bMiss)
				{
					Check(R.Mark[2] > 1.f && Force < 1.f, FString::Printf(TEXT("a kick that hits nothing leaves it open for %.2f s (force %.1f)"), R.Mark[2], Force));
					return;
				}
				Check(Force > 9.f, FString::Printf(TEXT("the kick lands with force %.1f, %.0f damage, breaks:%s"), Force, Damage, Broke.IsEmpty() ? TEXT(" nothing") : *Broke));
				Check(R.Mark[3] > 0.f || R.Mark[4] > 60.f, FString::Printf(TEXT("it goes %s and is driven %.0f cm"), R.Mark[3] > 0.f ? TEXT("down") : TEXT("back"), R.Mark[4]));
			},
			{ 0.f, 2.4f, 2.55f, 2.7f, 2.85f, 3.f } });
	}
}

namespace
{
	/** Walks up until there is this much air between the noses, and stops. */
	bool WalkTo(FAnimalSim& Me, float Want)
	{
		const float Gap = FAISenses::Gap(Me, *Me.Opponent);
		if (Gap > Want + 6.f) { Me.Commands[Me.Facing() > 0.f ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = 1.f; }
		return Gap < Want + 14.f;
	}

	void Thrash(FAnimalSim& A, float T)
	{
		A.Commands[FMath::Fmod(T, 0.20f) < 0.10f ? EAnimalAction::ShoulderLUp : EAnimalAction::ElbowRUp] = 1.f;
		A.Commands[FMath::Fmod(T, 0.24f) < 0.12f ? EAnimalAction::HipLUp : EAnimalAction::NeckUp] = 1.f;
	}

	int32 Count(const FFightRecord& R, EFightEvent Type, int32 By = 0)
	{
		return Algo::CountIf(R.Events, [=](const FFightEvent& E) { return E.Type == Type && E.Attacker == By; });
	}

	/** From a point to the nearest solid part of a body, the padding under its skin included. */
	double SkinGap(const FAnimalBody& B, const FVector& At)
	{
		double Best = 1e9;
		for (int32 i = 0; i < B.Part->NumSolid(); ++i)
		{
			const FAnimalShape& S = B.Part->Solid(i);
			Best = FMath::Min(Best, FMath::PointDistToSegment(At, B.ToWorld(S.From), B.ToWorld(S.To)) - S.Radius);
		}
		return Best;
	}

	/** The most often anything but a blow happened to one of them within half a second: more than a few and it is heard as a rattle. */
	int32 Rattle(const TArray<FFightEvent>& Events, FString& What)
	{
		int32 Most = 0;
		for (int32 i = 0; i < Events.Num(); ++i)
		{
			int32 N = 0;
			for (int32 k = i; k < Events.Num() && Events[k].Time < Events[i].Time + 0.5f; ++k) { N += !Events[k].IsBlow() && Events[k].Type == Events[i].Type && Events[k].Attacker == Events[i].Attacker; }
			if (N > Most) { Most = N; What = FString::Printf(TEXT("event %d of %d at %.1f s"), static_cast<int32>(Events[i].Type), Events[i].Attacker, Events[i].Time); }
		}
		return Most;
	}

	FAnimalBody& PartOf(FAnimalSim& A, const TCHAR* Bone) { return A.Bodies[A.Species->FindPart(Bone)]; }
}

/** Hooks: they go in by touch, hold by strength, and can be fought off. */
void AFightTestRunner::AddHooks()
{
	if (Mine().ClawHook <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	enum EWhat { Hold, Far, Haul, Throw, Struggle, Hurt, Tear, Bite };
	struct FTrial { const TCHAR* Name; EWhat What; float Length; };
	for (const FTrial& X : { FTrial{ TEXT("hook_hold"), Hold, 7.f }, FTrial{ TEXT("hook_far"), Far, 4.f }, FTrial{ TEXT("hook_haul"), Haul, 7.f }, FTrial{ TEXT("hook_throw"), Throw, 8.f }, FTrial{ TEXT("hook_struggle"), Struggle, 7.f },
		FTrial{ TEXT("hook_hurt"), Hurt, 7.f }, FTrial{ TEXT("hook_tear"), Tear, 6.f }, FTrial{ TEXT("hook_bite"), Bite, 8.f } })
	{
		Bouts.Add({ X.Name, X.Length,
			[X](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FAnimalSim& Foe = *Sim.Animals[1];
				const FGrabSystem& P = Me.Paws;
				if (X.What == Hurt && R.Mark[9] == 0.f && FAISenses::Gap(Me, Foe) < 30.f) // Once it is there: on two broken paws it hardly gets anywhere.
				{
					for (const TCHAR* Bone : { TEXT("forearm_l"), TEXT("forearm_r") })
					{
						Sim.BreakBone(0, Bone, 1, EFracture::Broken);
						PartOf(Me, Bone).Injury.Zones[1].Trauma = 40.f;
					}
					R.Mark[9] = 1.f;
				}
				if (T < 1.f)
				{
					R.Mark[0] = FMath::Max3(R.Mark[0], P.Claws[0], P.Claws[1]); // Put away until wanted.
					return;
				}
				const bool bHas = P.IsHolding();
				R.Notes[1] = FString::Printf(TEXT("%d touches (%d still, %d outward, %d off the claws)"), P.Tried[0], P.Tried[1], P.Tried[2], P.Tried[3]);
				R.Notes[0] = FString::Printf(TEXT("time %.2f struggle %.2f twist %.2f pull %.2f stretch %.2f blows %.2f fallen %.2f, torn %.0f"), P.Worn[0], P.Worn[1], P.Worn[2], P.Worn[3], P.Worn[4], P.Worn[5], P.Worn[6], P.Worn[7]);
				if (X.What != Far && !bHas && R.Mark[1] <= 0.f) { WalkTo(Me, 4.f); }
				if (X.What == Far || bHas || R.Mark[1] > 0.f || FAISenses::Gap(Me, Foe) < 26.f)
				{
					// Once is enough for the timing trials: a second try would muddle the first.
					const bool bOnce = X.What == Hold || X.What == Struggle || X.What == Hurt || X.What == Tear;
					if (!bOnce || (P.LostAt < 0.f && (R.Mark[1] <= 0.f || bHas))) { Me.Commands[A::Grab] = 1.f; }
				}
				R.Mark[2] = FMath::Max3(R.Mark[2], P.Claws[0], P.Claws[1]);
				if (!bHas)
				{
					return;
				}
				if (R.Mark[1] <= 0.f)
				{
					R.Mark[3] = Foe.Trunk[0]->Com.X;
					R.Mark[8] = Foe.Balance.Footing;
				}
				R.Mark[1] += 1.f / 120.f;
				for (int32 i = 0; i < 2; ++i)
				{
					if (const FAnimalBody* Held = P.Holds[i].Part)
					{
						const FAnimalBody& Paw = *Me.Limbs[2 + i].Lower->Child;
						if (P.Holds[i].Time < 0.03f) { R.Mark[4] = FMath::Max<float>(R.Mark[4], SkinGap(*Held, P.ClawAt(i)) - 11.f); } // Air between them as it closed.
						R.Mark[5] = FMath::Max<float>(R.Mark[5], FVector::Dist(P.ClawAt(i), Held->ToWorld(P.Holds[i].Spot)));
					}
				}
				R.Mark[6] = FMath::Max<float>(R.Mark[6], R.Mark[3] - Foe.Trunk[0]->Com.X);
				if (Foe.Balance.IsStanding()) { R.Mark[8] = FMath::Min(R.Mark[8], Foe.Balance.Footing); }
				switch (X.What)
				{
				case Haul: Me.Commands[A::WalkLeft] = 1.f; break;
				case Throw:
				case Bite:
					if (Foe.Balance.IsStanding())
					{
						if (R.Mark[1] < 0.8f || (R.Mark[1] < 2.2f && Foe.Balance.Footing > 0.55f)) { Me.Commands[A::WalkLeft] = 1.f; } // Until it stumbles.
						else { Me.Commands[A::TorsoUp] = Me.Commands[A::WalkRight] = 1.f; }
					}
					else { Me.Commands[A::TorsoDown] = 1.f; Me.Commands[A::NeckDown] = 1.f; }
					if (X.What == Bite && !(Me.Bite.IsArmed() && Me.Bite.TargetInMouth(-3.f)) && !Me.Bite.Gripped) { Me.Commands[A::JawOpen] = 1.f; }
					if (Me.Bite.Gripped) { R.Mark[7] += 1.f / 120.f; }
					break;
				case Struggle: Thrash(Foe, T); break;
				case Tear:
					if (R.Mark[1] > 0.6f) // Dragged off by something much stronger than either.
					{
						for (FAnimalBody* B : Foe.Trunk) { B->AddForce(FVector(1, 0, 0) * Me.Species->TotalMass() * 5000.f / Foe.Trunk.Num()); }
					}
					break;
				default: break;
				}
			},
			[this, X](const FFightRecord& R)
			{
				const int32 Hooks = Count(R, EFightEvent::Grabbed), Lost = Count(R, EFightEvent::LostGrip), Downs = Count(R, EFightEvent::Takedown);
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: %d hooks, held %.2f s, lost %d, %d takedowns; claw up to %.0f cm from its hole; opponent pulled %.0f cm, footing down to %.2f; worn by %s; %s"), X.Name, Hooks, R.Mark[1], Lost, Downs, R.Mark[5], R.Mark[6], R.Mark[8], *R.Notes[0], *R.Notes[1]);
				Kept.Add(X.Name, R.Mark[1]);
				if (X.What == Far)
				{
					Check(Hooks == 0 && R.Mark[2] > 0.9f && Count(R, EFightEvent::Whiffed) > 0, FString::Printf(TEXT("out of reach the claws come out (%.0f%%) and close on nothing %d times: no pull, no lock-on"), R.Mark[2] * 100.f, Count(R, EFightEvent::Whiffed)));
					return;
				}
				if (X.What == Hurt)
				{
					Check(Hooks + Count(R, EFightEvent::Whiffed) > 0 && R.Mark[1] < Kept.FindRef(TEXT("hook_hold")) * 0.6f, FString::Printf(TEXT("on broken paws it holds %.2f s instead of %.2f"), R.Mark[1], Kept.FindRef(TEXT("hook_hold"))));
					return;
				}
				Check(Hooks > 0 && R.Mark[0] < 0.05f, FString::Printf(TEXT("the claws stay in until they are wanted, then hook on %d times"), Hooks));
				Check(R.Mark[4] < 12.f, FString::Printf(TEXT("only where a paw is really up against it (claws %.1f cm from the skin at most, still curling in)"), R.Mark[4]));
				Check(R.Mark[5] < 60.f && R.WorstGap < 12.f, FString::Printf(TEXT("nothing stretches: claw %.0f cm from its hole, joints %.1f cm apart (%s)"), R.Mark[5], R.WorstGap, *R.GapWhere));
				switch (X.What)
				{
				case Hold: Check(R.Mark[1] > 1.5f, FString::Printf(TEXT("somebody who stands still stays hooked for %.1f s"), R.Mark[1])); break;
				case Haul: Check(R.Mark[6] > 45.f || Downs > 0, FString::Printf(TEXT("walking back hauls the other one along: %.0f cm, footing down to %.2f%s"), R.Mark[6], R.Mark[8], Downs ? TEXT(", and off its feet") : TEXT(""))); break;
				case Throw: Check(Downs > 0, FString::Printf(TEXT("hauled and then climbed on, it goes down (%d)"), Downs)); break;
				case Struggle: Check(Lost > 0 && R.Mark[1] < Kept.FindRef(TEXT("hook_hold")) * 0.8f, FString::Printf(TEXT("thrashing gets it off after %.2f s instead of %.2f"), R.Mark[1], Kept.FindRef(TEXT("hook_hold")))); break;
				case Tear: Check(Lost > 0 && R.Mark[1] < 2.2f, FString::Printf(TEXT("dragged apart, the hooks tear out after %.2f s"), R.Mark[1])); break;
				case Bite: Check(Count(R, EFightEvent::Bite) > 0, FString::Printf(TEXT("held like that it can be bitten: %d bites, teeth in for %.1f s"), Count(R, EFightEvent::Bite), R.Mark[7])); break;
				default: break;
				}
			},
			{ 2.2f, 2.8f, 3.5f, 4.5f } });
	}
}

/** What two tons can do, and what it costs them. */
void AFightTestRunner::AddBulk()
{
	if (Mine().Charge <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	enum EWhat { Charge, Miss, Bite, Free, Shake, Sweep, Slam, Stomp, Nudge, BadJaw };
	struct FTrial { const TCHAR* Name; EWhat What; float Length; };
	for (const FTrial& X : { FTrial{ TEXT("bulk_charge"), Charge, 8.f }, FTrial{ TEXT("bulk_miss"), Miss, 6.f }, FTrial{ TEXT("bulk_bite"), Bite, 8.f }, FTrial{ TEXT("bulk_free"), Free, 8.f }, FTrial{ TEXT("bulk_shake"), Shake, 7.f },
		FTrial{ TEXT("bulk_sweep"), Sweep, 5.f }, FTrial{ TEXT("bulk_slam"), Slam, 7.f }, FTrial{ TEXT("bulk_stomp"), Stomp, 7.f }, FTrial{ TEXT("bulk_nudge"), Nudge, 3.f }, FTrial{ TEXT("bulk_bad_jaw"), BadJaw, 6.f } })
	{
		FBout& B = Bouts.Add_GetRef({ X.Name, X.Length,
			[X](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				if (X.What == Miss)
				{
					if (Between(T, 1.f, 1.6f)) { Me.Commands[A::Leap] = 1.f; }
					R.Mark[0] = FMath::Max<float>(R.Mark[0], Me.Trunk[0]->V.X);
					R.Mark[1] += Me.Bulk.IsSpent() ? 1.f / 120.f : 0.f;
					if (Me.Bulk.IsSpent() && R.Mark[2] == 0.f) { R.Mark[2] = Me.Trunk[0]->Com.X; }
					R.Mark[3] = Me.Trunk[0]->Com.X - R.Mark[2];
					return;
				}
				FAnimalSim& Foe = *Sim.Animals[1];
				if (R.Steps == 1 && X.What == BadJaw)
				{
					Sim.BreakBone(0, TEXT("jaw"), 0, EFracture::Broken);
					PartOf(Me, TEXT("jaw")).Injury.Zones[0].Trauma = 40.f;
				}
				if (T < 0.9f) { R.Mark[9] = Foe.Trunk[0]->Com.X; R.Mark[8] = Foe.Trunk[0]->Com.Y; R.Mark[0] = R.Mark[1] = R.Mark[7] = 0.f; }
				R.Mark[0] = FMath::Max<float>(R.Mark[0], Me.Trunk[0]->V.X);
				R.Mark[1] = FMath::Max<float>(R.Mark[1], FMath::Abs(Foe.Trunk[0]->Com.X - R.Mark[9]));
				R.Mark[7] = FMath::Max<float>(R.Mark[7], FMath::Abs(Foe.Trunk[0]->Com.Y - R.Mark[8]));
				R.Mark[6] = FMath::Max(R.Mark[6], Foe.Balance.IsStanding() ? 0.f : 1.f);
				switch (X.What)
				{
				case Charge:
				case Slam:
					// Room to run first.
					if (T > 0.9f && R.Mark[3] == 0.f)
					{
						if (FAISenses::Gap(Me, Foe) < (X.What == Slam ? 170.f : 260.f)) { Me.Commands[A::WalkLeft] = 1.f; }
						else { R.Mark[3] = T; }
					}
					if (R.Mark[3] > 0.f && T < R.Mark[3] + 0.6f) { Me.Commands[A::Leap] = 1.f; }
					if (X.What == Slam && R.Mark[3] > 0.f && T > R.Mark[3] + 0.65f && Me.Bulk.IsCharging()) { Me.Commands[A::TorsoUp] = 1.f; }
					R.Mark[2] = FMath::Max<float>(R.Mark[2], Me.Trunk.Last()->Com.Z);
					break;
				case Bite:
				case Free:
				case Shake:
				case BadJaw:
					R.Mark[2] = FMath::Max(R.Mark[2], FMath::RadiansToDegrees(Me.Jaw->Angle));
					if (Me.Bite.Gripped)
					{
						R.Mark[3] += 1.f / 120.f;
						if (R.Mark[4] == 0.f) { R.Mark[4] = FMath::RadiansToDegrees(Me.Jaw->Angle); }
						if (X.What == Free) { Thrash(Foe, T); }
						if (X.What == Shake) { Me.Commands[A::Grab] = 1.f; R.Mark[5] = FMath::Max<float>(R.Mark[5], FMath::Abs((Me.Head->VelocityAt(Me.Bite.MouthPoint()) - Me.Trunk.Last()->V) | Me.Rightward())); }
						return;
					}
					if (R.Steps % 60 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
					{
						const FAnimalBody* In = Me.Bite.TargetInMouth(200.f);
						UE_LOG(LogAnimal, Display, TEXT("INFO %.1f s: gap %.0f, jaw %.0f, nearest %s at %.0f, armed %d, pressed %.1f, target %.0f, touching %s"), T, FAISenses::Gap(Me, Foe), FMath::RadiansToDegrees(Me.Jaw->Angle), In ? *In->Part->Bone.ToString() : TEXT("-"), In ? In->DistanceTo(Me.Bite.MouthPoint()) : 0.0, Me.Bite.IsArmed(), Me.Jaw->Child->Pressed, FMath::RadiansToDegrees(Me.Jaw->Target), *FString::JoinBy(Me.Jaw->Child->Contacts, TEXT(","), [](const FBodyContact& C) { return C.Other ? C.Other->Part->Bone.ToString() : FString(TEXT("ground")); }));
					}
					if (T > 1.f && R.Mark[3] <= 0.f)
					{
						WalkTo(Me, -30.f);
						if (R.Mark[10] < 1e4f && Me.Bite.IsArmed() && Me.Bite.TargetInMouth(-6.f) && Me.Jaw->Angle > 0.7f) { R.Mark[10] = 1e4f + T; }
						if (T > R.Mark[10] - 1e4f + 0.5f && R.Mark[10] >= 1e4f) { R.Mark[10] = 0.f; } // It came to nothing: once more.
						if (R.Mark[10] < 1e4f) { Me.Commands[A::JawOpen] = 1.f; }
					}
					break;
				case Sweep:
					if (T > 1.f && R.Mark[3] == 0.f && (WalkTo(Me, -45.f) || (T > 3.f && FAISenses::Gap(Me, Foe) < 0.f))) { R.Mark[3] = T; } // A light one is pushed along and never gets that close.
					if (R.Mark[3] > 0.f && T < R.Mark[3] + 0.35f) { Me.Commands[A::Grab] = 1.f; }
					if (R.Mark[3] > 0.f) { R.Mark[5] = FMath::Max<float>(R.Mark[5], FMath::Abs((Me.Head->VelocityAt(Me.Bite.MouthPoint()) - Me.Trunk.Last()->V) | Me.Rightward())); }
					break;
				case Stomp:
					// Somebody flat on the ground, and kept there.
					Foe.Balance.KnockDown();
					Foe.Balance.DownTimer = 1.f;
					if (Between(T, 0.5f, 0.62f)) { for (FAnimalBody* P : Foe.Trunk) { P->AddForce(FVector(0, 1, 0) * P->Part->Mass * 4000.f); } } // Over on its side.
					if (T > 1.6f && R.Mark[3] == 0.f && WalkTo(Me, -10.f)) { R.Mark[3] = T; }
					if (X.What == Stomp && R.Steps % 24 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
					{
						UE_LOG(LogAnimal, Display, TEXT("INFO %.1f s: gap %.0f, forefeet %.0f and %.0f up, falling at %.0f; other one chest %.0f ahead of them, top %.0f"), T, FAISenses::Gap(Me, Foe), Me.Limbs[2].Lower->Child->Tip().Z, Me.Limbs[3].Lower->Child->Tip().Z, -Me.Limbs[2].Lower->Child->V.Z, Foe.Trunk.Last()->Com.X - Me.Limbs[2].Lower->Child->Tip().X, Foe.Trunk.Last()->Com.Z);
					}
					if (R.Mark[3] > 0.f) // Up, forward over it, and down.
					{
						const float In = FMath::Fmod(T - R.Mark[3], 1.9f);
						if (In < 1.3f) { Me.Commands[A::TorsoUp] = 1.f; if (In > 0.3f) { Me.Commands[A::WalkRight] = 1.f; } }
						else if (In < 1.7f) { Me.Commands[A::TorsoDown] = 1.f; }
					}
					break;
				case Nudge:
					if (T >= 1.f && R.Mark[3] == 0.f)
					{
						R.Mark[3] = 1.f;
						for (int32 i = 0; i < 2; ++i) // The same blow for both.
						{
							FAnimalSim& One = *Sim.Animals[i];
							for (FAnimalBody* P : One.Trunk) { P->AddImpulse(FVector(0, 9000.0, 0) / One.Trunk.Num()); }
							One.Balance.Shake(5.f);
						}
						R.Mark[4] = Me.Trunk[0]->Com.Y;
						R.Mark[8] = Foe.Trunk[0]->Com.Y;
					}
					if (R.Mark[3] > 0.f) { R.Mark[5] = FMath::Max<float>(R.Mark[5], FMath::Abs(Me.Trunk[0]->Com.Y - R.Mark[4])); }
					break;
				default: break;
				}
			},
			[this, X](const FFightRecord& R)
			{
				float Force = 0.f, Damage = 0.f, Foot = 0.f, Bitten = 0.f;
				FString Broke;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Attacker != 0 || !E.IsBlow()) { continue; }
					Damage += E.Damage;
					if (E.Type == EFightEvent::Bite) { Bitten = FMath::Max(Bitten, E.Damage); }
					if (E.Type == EFightEvent::Blunt)
					{
						Force = FMath::Max(Force, E.Force);
						if (Mine().Parts[E.AttackerPart].Group == EAnimalGroup::Arm) { Foot = FMath::Max(Foot, E.Force); }
					}
					if (E.Fracture != EFracture::None) { Broke += TEXT(" ") + E.Zone.ToString(); }
				}
				const TCHAR* Breaks = Broke.IsEmpty() ? TEXT(" nothing") : *Broke;
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: hardest blow %.1f, %.0f damage, breaks:%s; other one moved %.0f along, %.0f across, %s; marks %.2f %.2f %.2f %.2f; joints %.1f cm (%s)"), X.Name, Force, Damage, Breaks, R.Mark[1], R.Mark[7], R.Mark[6] > 0.f ? TEXT("down") : TEXT("up"), R.Mark[2], R.Mark[3], R.Mark[4], R.Mark[5], R.WorstGap, *R.GapWhere);
				Check(R.WorstGap < 14.f && !R.bBroken, FString::Printf(TEXT("joints hold together (%.1f cm, %s)"), R.WorstGap, *R.GapWhere));
				const float Wrenched = Count(R, EFightEvent::Wrench);
				switch (X.What)
				{
				case Charge:
					Check(R.Mark[0] > 330.f, FString::Printf(TEXT("the charge gets up to %.0f cm/s"), R.Mark[0]));
					Check((Force > 7.f || (Force > 5.f && R.Mark[1] > 250.f)) && (R.Mark[6] > 0.f || R.Mark[1] > 90.f), FString::Printf(TEXT("and hits with force %.1f: the other one goes %.0f cm %s"), Force, R.Mark[1], R.Mark[6] > 0.f ? TEXT("and down") : TEXT("back")));
					break;
				case Miss:
					Check(R.Mark[0] > 430.f && R.Mark[1] > 1.f, FString::Printf(TEXT("a charge into nothing reaches %.0f cm/s, slides on %.0f cm and leaves it open for %.2f s"), R.Mark[0], R.Mark[3], R.Mark[1]));
					Check(R.Falls == 0, TEXT("without falling over"));
					break;
				case Bite:
					Kept.Add(TEXT("bulk_bitten"), Bitten);
					Kept.Add(TEXT("bulk_held"), R.Mark[3]);
					Check(R.Mark[2] > 66.f, FString::Printf(TEXT("the mouth opens %.0f degrees"), R.Mark[2]));
					Check(Bitten > 7.f && R.Mark[3] > 1.5f, FString::Printf(TEXT("the jaws close on something at %.0f degrees, %.0f damage, and stay on it for %.1f s"), R.Mark[4], Bitten, R.Mark[3]));
					break;
				case Free: Check(R.Mark[3] > 0.f && R.Mark[3] < Kept.FindRef(TEXT("bulk_held")) * 0.75f, FString::Printf(TEXT("thrashing gets out of them in %.1f s instead of %.1f"), R.Mark[3], Kept.FindRef(TEXT("bulk_held")))); break;
				case Shake: Check(Wrenched >= 3 && R.Mark[5] > 150.f, FString::Printf(TEXT("it shakes what it holds: head at %.0f cm/s, %.0f wrenches, %.0f damage"), R.Mark[5], Wrenched, Damage)); break;
				case Sweep: Check(R.Mark[5] > 450.f && Force > 4.f, FString::Printf(TEXT("the head swings at %.0f cm/s and lands with force %.1f; the other one goes %.0f cm across"), R.Mark[5], Force, R.Mark[7])); break;
				case Slam: Check(R.Mark[2] > Mine().Parts[1].RestLocation.Z + 18.f && Force > 5.f, FString::Printf(TEXT("it throws itself up to %.0f cm and comes down with force %.1f"), R.Mark[2], Force)); break;
				case Stomp: Check(Foot > 4.f, FString::Printf(TEXT("forefeet come down on somebody lying there with force %.1f, breaking:%s"), Foot, Breaks)); break;
				case Nudge: Check(R.Mark[5] < R.Mark[7] * 0.6f, FString::Printf(TEXT("the same blow moves it %.0f cm and the other one %.0f"), R.Mark[5], R.Mark[7])); break;
				case BadJaw: Check(Count(R, EFightEvent::Bite) + Count(R, EFightEvent::BiteMissed) > 0 && Bitten < Kept.FindRef(TEXT("bulk_bitten")) * 0.65f, FString::Printf(TEXT("with a broken jaw it bites for %.0f instead of %.0f"), Bitten, Kept.FindRef(TEXT("bulk_bitten")))); break;
				}
			},
			{ 1.9f, 2.4f, 3.f, 4.f } });
		B.bAlone = X.What == Miss;
	}
}

/** The beak and the long legs. */
void AFightTestRunner::AddBeak()
{
	if (Mine().Beak <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	enum EWhat { Hook, Down, Thrust, Sweep, Hold, Escape, Miss, Hurt, Kick, Stomp, Mass };
	struct FTrial { const TCHAR* Name; EWhat What; float Length; };
	for (const FTrial& X : { FTrial{ TEXT("beak_hook"), Hook, 6.f }, FTrial{ TEXT("beak_down"), Down, 6.f }, FTrial{ TEXT("beak_thrust"), Thrust, 6.f }, FTrial{ TEXT("beak_sweep"), Sweep, 6.f }, FTrial{ TEXT("beak_pull"), Hold, 7.f }, FTrial{ TEXT("beak_escape"), Escape, 7.f },
		FTrial{ TEXT("beak_miss"), Miss, 4.f }, FTrial{ TEXT("beak_hurt"), Hurt, 6.f }, FTrial{ TEXT("beak_kick"), Kick, 6.f }, FTrial{ TEXT("beak_stomp"), Stomp, 6.f } })
	{
		FBout& B = Bouts.Add_GetRef({ X.Name, X.Length,
			[X](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FAnimalSim* Foe = Sim.Animals.Num() > 1 ? Sim.Animals[1].Get() : nullptr;
				if (X.What == Hurt && R.Steps == 1) { Sim.BreakBone(0, TEXT("neck"), 0, EFracture::Broken); PartOf(Me, TEXT("neck")).Injury.Zones[0].Trauma = 45.f; }
				R.Mark[0] = FMath::Max<float>(R.Mark[0], (Me.Head->VelocityAt(Me.Beak.Point()) - Me.Trunk.Last()->V).Size());
				if (Foe && Me.Beak.IsBusy() && R.Steps % 4 == 0 && T < 4.5f && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					double Near = 1e9; FName Who;
					for (const FAnimalBody& B : Foe->Bodies) { const double D = B.DistanceTo(Me.Beak.Point()); if (D < Near) { Near = D; Who = B.Part->Bone; } }
					const FVector O = Me.Neck->Child->Frame.GetLocation(), P = Me.Beak.Point() - O, M = Me.Beak.Target() - O, H = Foe->Head->Com - O;
					UE_LOG(LogAnimal, Display, TEXT("INFO %.2f drawn %d going %d: point %.0f ahead %.0f up; mark %.0f %.0f; their head %.0f %.0f; %.0f from %s; neck at %.2f of %.2f, head %.2f of %.2f"), T, Me.Beak.IsDrawn(), Me.Beak.IsStriking(), P | Me.Forward(), P.Z, M | Me.Forward(), M.Z, H | Me.Forward(), H.Z, Near, *Who.ToString(), Me.Neck->Angle, Me.Neck->Target, Me.Skull->Angle, Me.Skull->Target);
				}
				if (T < 1.f) { if (Foe) { R.Mark[9] = Foe->Trunk[0]->Com.X; } return; }
				if (Foe)
				{
					R.Mark[1] = FMath::Max<float>(R.Mark[1], R.Mark[9] - Foe->Trunk[0]->Com.X); // Toward this one.
					R.Mark[2] = FMath::Max<float>(R.Mark[2], Foe->Trunk[0]->Com.X - R.Mark[9]);
					R.Mark[3] = FMath::Max(R.Mark[3], Foe->Balance.IsStanding() ? 0.f : 1.f);
					R.Mark[4] = FMath::Max(R.Mark[4], 1.f - Foe->Balance.Footing);
				}
				if (Me.Beak.IsCaught()) { R.Mark[5] += 1.f / 120.f; if (X.What == Escape) { Thrash(*Foe, T); } }
				R.Mark[6] = Me.Beak.Catches;
				R.Mark[7] = FMath::Max(R.Mark[7], Me.Beak.MissedAt > 0.f ? 1.f : 0.f);
				if (X.What == Stomp)
				{
					Foe->Balance.KnockDown();
					Foe->Balance.DownTimer = 1.f;
				}
				const float Want = X.What == Kick ? 20.f : X.What == Stomp ? -70.f : X.What == Thrust ? 55.f : 30.f;
				if (Foe && R.Mark[8] == 0.f)
				{
					if (WalkTo(Me, Want) || T > 2.8f) { R.Mark[8] = T; }
					return;
				}
				const float In = Foe ? T - R.Mark[8] : T - 1.f;
				const bool bFirst = In < 2.4f;
				if (X.What == Kick || X.What == Stomp)
				{
					const float Beat = FMath::Fmod(In, 1.3f);
					if (Foe && Beat > 0.7f) { WalkTo(Me, Want); }
					if (Beat < 0.42f) { Me.Commands[X.What == Kick ? A::TailUp : A::TailDown] = 1.f; }
					return;
				}
				const bool bHolds = X.What == Hook || X.What == Down || X.What == Hold || X.What == Escape || X.What == Hurt;
				const float Beat = FMath::Fmod(In, 2.2f);
				if (Beat < 0.45f || (Me.Beak.IsCaught() && bHolds)) { Me.Commands[A::Grab] = 1.f; }
				if (Beat < 0.5f)
				{
					if (X.What == Down) { Me.Commands[A::TorsoDown] = 1.f; }
					if (X.What == Thrust) { Me.Commands[A::TorsoUp] = 1.f; }
					if (X.What == Sweep) { Me.Commands[A::StepOut] = 1.f; }
				}
				if (Me.Beak.IsCaught() && (X.What == Hold || X.What == Escape)) { Me.Commands[A::WalkLeft] = 1.f; }
				if (Foe && Beat > 1.5f) { WalkTo(Me, Want); }
			},
			[this, X](const FFightRecord& R)
			{
				float Force = 0.f, Damage = 0.f, Slash = 0.f, Leg = 0.f;
				FString Broke;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Attacker != 0 || E.Victim != 1 || !E.IsBlow()) { continue; }
					Damage += E.Damage;
					if (E.Type == EFightEvent::Slash) { Slash += E.Damage; }
					if (E.Type == EFightEvent::Blunt) { Force = FMath::Max(Force, E.Force); if (E.AttackerPart >= 0 && Mine().Parts[E.AttackerPart].Group == EAnimalGroup::Leg) { Leg = FMath::Max(Leg, E.Force); } }
					if (E.Fracture != EFracture::None) { Broke += TEXT(" ") + E.Zone.ToString(); }
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: point at up to %.0f cm/s; hardest %.1f, leg %.1f, %.0f damage (%.0f from the point), broke%s; caught %.0f times for %.2f s; other one %.0f nearer, %.0f away, footing lost %.2f, %s; falls %d; joints %.1f cm (%s)"), X.Name, R.Mark[0], Force, Leg, Damage, Slash, Broke.IsEmpty() ? TEXT(" nothing") : *Broke, R.Mark[6], R.Mark[5], R.Mark[1], R.Mark[2], R.Mark[4], R.Mark[3] > 0.f ? TEXT("down") : TEXT("up"), R.Falls, R.WorstGap, *R.GapWhere);
				Check(R.WorstGap < 12.f && !R.bBroken, FString::Printf(TEXT("joints hold together (%.1f cm)"), R.WorstGap));
				Kept.Add(X.Name, X.What == Hurt || X.What == Hook ? Damage : R.Mark[5] / FMath::Max(1.f, R.Mark[6]));
				switch (X.What)
				{
				case Hook: Check(Damage > 8.f && R.Mark[0] > 350.f, FString::Printf(TEXT("the hook lands: %.0f damage, point at %.0f cm/s"), Damage, R.Mark[0])); Check(R.Mark[6] > 0.f, TEXT("and gets behind something")); break;
				case Down: Check(Damage > 10.f && (R.Mark[4] > 0.4f || R.Mark[3] > 0.f), FString::Printf(TEXT("down on them: %.0f damage, footing lost %.2f"), Damage, R.Mark[4])); break;
				case Thrust: Check(Damage > 8.f && Slash > 3.f, FString::Printf(TEXT("the thrust goes in: %.0f damage, %.0f of it from the point"), Damage, Slash)); break;
				case Sweep: Check(Force > 3.5f, FString::Printf(TEXT("the sweep lands with force %.1f"), Force)); break;
				case Hold: Check(R.Mark[5] > 0.35f && (R.Mark[1] > 20.f || R.Mark[3] > 0.f || R.Mark[4] > 0.45f), FString::Printf(TEXT("hooked for %.2f s it drags the other one %.0f cm closer, footing lost %.2f, %s"), R.Mark[5], R.Mark[1], R.Mark[4], R.Mark[3] > 0.f ? TEXT("down") : TEXT("up"))); break;
				case Escape: Check(R.Mark[5] / FMath::Max(1.f, R.Mark[6]) < Kept.FindRef(TEXT("beak_pull")) * 0.85f, FString::Printf(TEXT("thrashing gets it off after %.2f s instead of %.2f"), R.Mark[5] / FMath::Max(1.f, R.Mark[6]), Kept.FindRef(TEXT("beak_pull")))); break;
				case Miss: Check(R.Mark[7] > 0.f && R.Falls == 0, TEXT("a blow at nothing reads as a miss, and it keeps its feet")); break;
				case Hurt: Check(Damage < Kept.FindRef(TEXT("beak_hook")) * 0.6f, FString::Printf(TEXT("with a broken neck it does %.0f damage instead of %.0f"), Damage, Kept.FindRef(TEXT("beak_hook")))); break;
				case Kick: Check(Leg > 5.f && R.Mark[2] > 30.f, FString::Printf(TEXT("the kick lands with force %.1f and drives them %.0f cm"), Leg, R.Mark[2])); break;
				case Stomp: Check(Leg > 5.f, FString::Printf(TEXT("a foot comes down on somebody lying there with force %.1f"), Leg)); break;
				default: break;
				}
			},
			{ 1.9f, 2.3f, 2.5f, 2.8f, 3.1f } });
		B.bAlone = X.What == Miss;
	}
	// Two legs and nothing to lean on: getting up, whole, on one good leg, and on none.
	for (int32 Lame = 0; Lame < 3; ++Lame)
	{
		FBout& B = Bouts.Add_GetRef({ FString::Printf(TEXT("beak_rise_%d"), Lame), 9.f,
			[Lame](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				if (R.Steps == 1)
				{
					for (int32 i = 0; i < Lame; ++i) { Sim.BreakBone(0, i ? TEXT("shin_r") : TEXT("shin_l"), 0, EFracture::Broken); PartOf(Me, i ? TEXT("shin_r") : TEXT("shin_l")).Injury.Zones[0].Trauma = 40.f; }
				}
				if (T > 1.f && R.Mark[0] == 0.f)
				{
					R.Mark[0] = 1.f;
					Me.Balance.KnockDown();
					for (FAnimalBody* P : Me.Trunk) { P->AddImpulse(Me.Rightward() * P->Part->Mass * 260.f); }
				}
				if (T > 1.5f && !Me.Balance.IsStanding()) { Me.Commands[FMath::Fmod(T, 0.3f) < 0.15f ? EAnimalAction::HipLUp : EAnimalAction::KneeRUp] = 1.f; }
				if (T > 1.5f && Me.Balance.IsStanding() && R.Mark[1] == 0.f) { R.Mark[1] = T - 1.f; }
				if (T > 1.5f) { R.Mark[2] += Me.Balance.IsStanding() ? 1.f / 120.f : 0.f; }
				if (R.Steps % 60 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					UE_LOG(LogAnimal, Display, TEXT("INFO %.1f s: posture %d, tilt %.2f, support %.2f, hips %.0f, feet %d, legs %.2f, footing %.2f"), T, static_cast<int32>(Me.Balance.Posture), Me.Balance.TiltError(), Me.Balance.Support(), Me.Trunk[0]->Com.Z, Me.FeetPlanted(), Me.Health.LegSupport(), Me.Balance.Footing);
				}
			},
			[this, Lame](const FFightRecord& R)
			{
				UE_LOG(LogAnimal, Display, TEXT("INFO rise with %d bad legs: up after %.1f s, on its feet %.1f of 7.5 s; joints %.1f cm (%s)"), Lame, R.Mark[1], R.Mark[2], R.WorstGap, *R.GapWhere);
				Check(R.Mark[1] > 0.f && R.Mark[1] < 3.f + Lame * 1.5f, FString::Printf(TEXT("gets up with %d bad legs after %.1f s"), Lame, R.Mark[1]));
			},
			{ 2.f, 3.f, 4.f, 6.f } });
		B.bAlone = true;
	}
	Bouts.Add({ TEXT("beak_build"), 0.5f, [](FFightSim&, float, FFightRecord&) {},
		[this](const FFightRecord&)
		{
			UFightSession& Session = *UFightSession::Get(this);
			auto Tall = [](const UAnimalSpecies& S)
			{
				float Z = 0.f;
				for (const FAnimalPart& P : S.Parts) { for (const FAnimalShape& C : P.Shapes) { for (const FVector& E : { C.From, C.To }) { Z = FMath::Max<float>(Z, UAnimalSpecies::RestTransform(P).TransformPosition(E).Z + C.Radius); } } }
				return Z;
			};
			float Next = 0.f;
			FName Who;
			for (const FName Id : UFightSession::Order()) { if (Id != Mine().Id && Tall(*Session.Species(Id)) > Next) { Next = Tall(*Session.Species(Id)); Who = Id; } }
			Check(Tall(Mine()) > Next + 10.f, FString::Printf(TEXT("stands %.0f cm tall; the next tallest, the %s, %.0f"), Tall(Mine()), *Who.ToString(), Next));
			const float G = Session.Species(TEXT("gorilla"))->TotalMass();
			Check(FMath::Abs(Mine().TotalMass() - G) < 0.05f, FString::Printf(TEXT("weighs %.2f kg; the gorilla %.2f"), Mine().TotalMass(), G));
		} });
}

/** Learning to fly. */
void AFightTestRunner::AddFlight()
{
	if (Mine().Wings <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	enum EWhat { Rhythm, Held, Nothing, Turn, Dive, Land, OneWing, NoWings, Tired, Carry, Heavy, Weak, Drop, Shake, Slam, Buffet, Rake, Knock };
	struct FTrial { const TCHAR* Name; EWhat What; float Length; bool bAlone; };
	for (const FTrial& X : { FTrial{ TEXT("fly_rhythm"), Rhythm, 6.f, true }, FTrial{ TEXT("fly_held"), Held, 6.f, true }, FTrial{ TEXT("fly_nothing"), Nothing, 8.f, true }, FTrial{ TEXT("fly_turn"), Turn, 9.f, true }, FTrial{ TEXT("fly_dive"), Dive, 8.f, true }, FTrial{ TEXT("fly_land"), Land, 9.f, true },
		FTrial{ TEXT("fly_one_wing"), OneWing, 6.f, true }, FTrial{ TEXT("fly_no_wings"), NoWings, 5.f, true }, FTrial{ TEXT("fly_tired"), Tired, 30.f, true },
		FTrial{ TEXT("fly_carry"), Carry, 9.f, false }, FTrial{ TEXT("fly_weak"), Weak, 9.f, false }, FTrial{ TEXT("fly_drop"), Drop, 11.f, false }, FTrial{ TEXT("fly_shake"), Shake, 9.f, false }, FTrial{ TEXT("fly_slam"), Slam, 10.f, false },
		FTrial{ TEXT("fly_buffet"), Buffet, 5.f, false }, FTrial{ TEXT("fly_rake"), Rake, 5.f, false }, FTrial{ TEXT("fly_knock"), Knock, 6.f, true } })
	{
		FBout& B = Bouts.Add_GetRef({ X.Name, X.Length,
			[X](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FFlightController& F = Me.Flight;
				FAnimalSim* Foe = Sim.Animals.Num() > 1 ? Sim.Animals[1].Get() : nullptr;
				const float High = F.Height();
				if (R.Steps == 1)
				{
					auto Break = [&](int32 Who, const TCHAR* Bone, float Trauma) { Sim.BreakBone(Who, Bone, 0, EFracture::Broken); PartOf(*Sim.Animals[Who], Bone).Injury.Zones[0].Trauma = Trauma; };
					if (X.What == OneWing || X.What == NoWings) { Break(0, TEXT("upper_arm_l"), 50.f); }
					if (X.What == NoWings) { Break(0, TEXT("upper_arm_r"), 50.f); }
					if (Foe && (X.What == Weak || X.What == Drop || X.What == Shake || X.What == Slam))
					{
						for (const TCHAR* Bone : { TEXT("thigh_l"), TEXT("shin_r") }) { Break(1, Bone, 45.f); }
						Foe->Health.Blood *= 0.55f;
					}
				}
				if (R.Steps % 30 == 0 && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					UE_LOG(LogAnimal, Display, TEXT("INFO %.2f s: %s high %.0f, v %.0f %.0f %.0f, nose %.0f, wings %.0f/%.0f deg spread %.1f, load %.0f/%.0f kg, breath %.2f, beats %d, holding %d carrying %d clear %.2f grip %.2f, heading %.0f; other one %.0f high, feet %d"), T, F.IsTumbling() ? TEXT("TUMBLING") : F.IsAloft() ? TEXT("aloft") : TEXT("ground"), High, Me.Trunk[0]->V.X, Me.Trunk[0]->V.Y, Me.Trunk[0]->V.Z,
						FMath::RadiansToDegrees(-FMath::Asin(Me.Trunk[0]->Forward().Z)), FMath::RadiansToDegrees(F.Wings[0].Flap), FMath::RadiansToDegrees(F.Wings[1].Flap), F.Wings[1].Spread, F.Wings[0].Load / 980.f, F.Wings[1].Load / 980.f, F.Breath, F.Beats, F.IsHolding(), F.IsCarrying(), F.Clear, F.Grip, FMath::RadiansToDegrees(Me.Heading), Foe ? Foe->Trunk[0]->Com.Z : 0.0, Foe ? Foe->FeetPlanted() : 0);
				}
				if (Foe && (X.What == Buffet || X.What == Rake) && R.Steps % 6 == 0 && T > 2.2f && T < 4.f && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					FString Out;
					for (int32 i = X.What == Buffet ? 2 : 0; i < (X.What == Buffet ? 4 : 2); ++i)
					{
						const FVector Tip = Me.Limbs[i].Lower->Child->Tip();
						double Near = 1e9; FName Who;
						for (const FAnimalBody& B : Foe->Bodies) { const double D = B.DistanceTo(Tip); if (D < Near) { Near = D; Who = B.Part->Bone; } }
						const FVector Rel = Tip - Me.Trunk[0]->Com;
						Out += FString::Printf(TEXT("  tip %.0f %.0f %.0f, %.0f from %s"), Rel | Me.Forward(), Rel | Me.Rightward(), Tip.Z, Near, *Who.ToString());
					}
					UE_LOG(LogAnimal, Display, TEXT("INFO at %.2f gap %.0f buffet %d striking %d %s; footing %.2f"), T, FAISenses::Gap(Me, *Foe), F.IsBuffeting(), Me.Legs.IsDriving(*Me.Limbs[0].Lower->Child), *Out, Me.Balance.Footing);
				}
				if (T < 1.f) { R.Mark[9] = Me.Trunk[0]->Com.X; return; }
				R.Mark[0] = FMath::Max(R.Mark[0], High);
				R.Mark[1] = High;
				R.Mark[2] += F.IsAloft() ? 1.f / 120.f : 0.f;
				R.Mark[3] = F.Beats;
				R.Mark[4] = FMath::Max(R.Mark[4], F.Clear);
				R.Mark[5] = FMath::Max<float>(R.Mark[5], Me.Trunk[0]->V.Size());
				if (T < 2.8f) { R.Mark[12] = High; }
				if (Foe) { R.Mark[13] = FMath::Max(R.Mark[13], 1.f - Foe->Balance.Footing); }
				if (Foe) { R.Mark[6] = FMath::Max<float>(R.Mark[6], Foe->Trunk[0]->Com.Z); R.Mark[7] += F.IsHolding() ? 1.f / 120.f : 0.f; }
				auto Tap = [&](float Every) { if (FMath::Fmod(T, Every) < Every * 0.45f) { Me.Commands[A::Leap] = 1.f; } };
				// As a player who has learnt it: press when the wings are up.
				auto Good = [&] { if (!F.IsAloft() ? FMath::Fmod(T, 0.5f) < 0.1f : (F.Wings[0].Flap + F.Wings[1].Flap) * 0.5f > 0.80f || Me.Clock < F.LastBeat + 0.05f || (Me.Clock > F.LastBeat + 0.9f && FMath::Fmod(T, 0.2f) < 0.1f)) { Me.Commands[A::Leap] = 1.f; } };
				switch (X.What)
				{
				case Rhythm: case OneWing: case NoWings: Good(); break;
				case Tired: Good(); if (T < 6.f) { R.Mark[8] = FMath::Max(R.Mark[8], High); } else if (T > 20.f) { R.Mark[11] = High; } break;
				case Held: Me.Commands[A::Leap] = 1.f; break;
				case Nothing: if (T < 3.f) { Good(); } else { R.Mark[8] = FMath::Max(R.Mark[8], F.IsAloft() ? T : 0.f); } break;
				case Turn:
				{
					Good();
					const float Leg = FMath::Fmod(T, 4.f);
					Me.Commands[T < 2.5f ? A::WalkRight : Leg < 2.f ? A::StepIn : A::WalkLeft] = 1.f;
					if (T > 2.5f && T < 7.f) { const float Yaw = FMath::Atan2(Me.Trunk[0]->V.Y, Me.Trunk[0]->V.X); R.Mark[10] = FMath::Max(R.Mark[10], FMath::Abs(FMath::UnwindRadians(Yaw))); }
					break;
				}
				case Dive:
					if (T < 4.f) { Good(); }
					else if (T < 6.f && High > 270.f && R.Mark[8] == 0.f) { Me.Commands[A::TorsoDown] = 1.f; Me.Commands[A::WalkRight] = 1.f; R.Mark[10] = FMath::Max<float>(R.Mark[10], -Me.Trunk[0]->V.Z); }
					else { R.Mark[8] = 1.f; if (Me.Trunk[0]->V.Z < -60.0) { Me.Commands[A::TorsoUp] = 1.f; } Good(); }
					break;
				case Land:
					if (T < 3.f) { Good(); }
					else if (F.IsAloft() && Me.Trunk[0]->V.Z < -260.0) { Good(); }
					break;
				case Knock:
					if (T < 3.f) { Good(); }
					if (T > 3.f && R.Mark[8] == 0.f) { R.Mark[8] = 1.f; F.Struck(PartOf(Me, TEXT("chest")), 12.f); }
					break;
				case Buffet: if (WalkTo(Me, -20.f) && FMath::Fmod(T, 1.f) < 0.2f) { Me.Commands[A::TailUp] = 1.f; } break;
				case Rake: if (WalkTo(Me, -8.f) && FMath::Fmod(T, 0.8f) < 0.25f) { Me.Commands[A::TailDown] = 1.f; } break;
				default: // Up, over, down on them with the feet out, and away with what it has got.
				{
					const float Near = (Foe->Trunk[0]->Com - Me.Trunk[0]->Com).Size2D();
					if (!F.IsHolding() && (F.LostAt < 0.f || (X.What != Drop && X.What != Shake && Me.Clock > F.LostAt + 0.6f)))
					{
						if (High < 170.f && R.Mark[8] == 0.f) { Good(); if (Near > 260.f) { Me.Commands[A::WalkRight] = 1.f; } }
						else
						{
							// Over their shoulders, a little above them, then let it sink onto its feet.
							R.Mark[8] = 1.f;
							const FVector To = Foe->Trunk.Last()->Com + Foe->Trunk[0]->V * 0.15f - Me.Trunk[0]->Com - Me.Trunk[0]->V * 0.25f;
							const float Along = To | Me.ScreenRight, Across = To | (FVector::UpVector ^ Me.ScreenRight);
							if (FMath::Abs(Along) > 15.f) { Me.Commands[Along > 0.f ? A::WalkRight : A::WalkLeft] = FMath::Min(1.f, FMath::Abs(Along) / 90.f); }
							if (FMath::Abs(Across) > 15.f) { Me.Commands[Across > 0.f ? A::StepOut : A::StepIn] = FMath::Min(1.f, FMath::Abs(Across) / 90.f); }
							if (High < Foe->Trunk.Last()->Com.Z + (To.Size2D() > 90.0 ? 45.0 : -25.0)) { Good(); }
							if (To.Size2D() < 170.0) { Me.Commands[A::Grab] = 1.f; }
						}
						break;
					}
					if (F.IsHolding())
					{
						const bool bLet = X.What == Drop && (F.IsCarrying() && (High > 470.f || T > 8.2f));
						if (!bLet) { Me.Commands[A::Grab] = 1.f; }
						if (X.What == Slam && High > 170.f) { R.Mark[10] = 1.f; }
						if (X.What == Slam && R.Mark[10] > 0.f) { Me.Commands[A::TorsoDown] = 1.f; } else { Good(); }
						if (X.What == Shake) { Thrash(*Foe, T); }
					}
					else { Good(); }
				}
				}
			},
			[this, X](const FFightRecord& R)
			{
				float Damage = 0.f, Ground = 0.f, Force = 0.f;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Victim != 1 || !E.IsBlow()) { continue; }
					Damage += E.Damage;
					Force = FMath::Max(Force, E.Attacker == 0 ? E.Force : 0.f);
					if (E.Type == EFightEvent::Ground) { Ground += E.Damage; }
				}
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: up to %.0f cm, aloft %.1f s, ends %.0f up, %.0f beats, fastest %.0f; held for %.2f s, off the ground %.2f s, other one lifted to %.0f; %.0f damage, %.0f from the ground, hardest %.1f; marks %.1f %.1f %.1f; first down %.1f; joints %.1f cm (%s)"), X.Name, R.Mark[0], R.Mark[2], R.Mark[1], R.Mark[3], R.Mark[5], R.Mark[7], R.Mark[4], R.Mark[6], Damage, Ground, Force, R.Mark[8], R.Mark[10], R.Mark[11], R.FirstDown, R.WorstGap, *R.GapWhere);
				Check(R.WorstGap < 12.f && !R.bBroken, FString::Printf(TEXT("joints hold together (%.1f cm, %s)"), R.WorstGap, *R.GapWhere));
				Kept.Add(X.Name, X.What == Rhythm ? R.Mark[12] : R.Mark[0]);
				const UAnimalSpecies& Other = *UFightSession::Get(this)->Species(UFightSession::Get(this)->Picks[1]);
				switch (X.What)
				{
				case Rhythm: Check(R.Mark[0] > 260.f, FString::Printf(TEXT("beaten well its wings take it %.0f cm up in five seconds"), R.Mark[0])); break;
				case Held: Check(R.Mark[0] > 60.f && R.Mark[12] < Kept.FindRef(TEXT("fly_rhythm")) * 0.9f, FString::Printf(TEXT("just holding the key flies, but worse: %.0f cm up at first instead of %.0f"), R.Mark[12], Kept.FindRef(TEXT("fly_rhythm")))); break;
				case Nothing: Check(R.Mark[1] < 40.f && R.Mark[8] < 7.f, FString::Printf(TEXT("without beats it comes down: on the ground %.1f s after the last"), R.Mark[8] - 3.f)); break;
				case Turn: Check(R.Mark[10] > 1.2f, FString::Printf(TEXT("banks round by %.0f degrees"), FMath::RadiansToDegrees(R.Mark[10]))); break;
				case Dive: Check(R.Mark[10] > 480.f, FString::Printf(TEXT("dives at %.0f cm/s"), R.Mark[10])); Check(R.FirstDown < 0.f && R.Mark[1] > 50.f, FString::Printf(TEXT("and pulls out: %.0f cm up at the end"), R.Mark[1])); break;
				case Land: Check(R.FirstDown < 0.f && R.Mark[1] < 40.f, TEXT("comes down on its feet")); break;
				case OneWing: Check(R.Mark[0] < 230.f, FString::Printf(TEXT("with a broken wing it gets %.0f cm up instead of %.0f"), R.Mark[0], Kept.FindRef(TEXT("fly_rhythm")))); break;
				case NoWings: Check(R.Mark[0] < 70.f, FString::Printf(TEXT("with two it does not fly: %.0f cm"), R.Mark[0])); break;
				case Tired: Check(R.Mark[11] < R.Mark[8] * 0.6f || R.FirstDown >= 0.f, FString::Printf(TEXT("nobody flies for ever: %.0f cm up at first, %.0f after half a minute"), R.Mark[8], R.Mark[11])); break;
				case Carry: Check(Other.TotalMass() < 55.f || R.Mark[4] < 0.9f, FString::Printf(TEXT("a healthy %s of %.0f kg: held %.2f s, off the ground %.2f s"), *Other.Id.ToString(), Other.TotalMass(), R.Mark[7], R.Mark[4])); break;
				case Weak: Check(Other.TotalMass() < 48.f ? R.Mark[4] > 0.5f : R.Mark[7] > 0.2f, FString::Printf(TEXT("a weakened %s: held %.2f s, off the ground %.2f s, up to %.0f cm"), *Other.Id.ToString(), R.Mark[7], R.Mark[4], R.Mark[6])); break;
				case Shake: Check(R.Mark[7] > 0.f && R.Mark[7] < 3.2f, FString::Printf(TEXT("thrashing gets out of the talons in %.2f s; left alone they hold for twenty"), R.Mark[7])); break;
				case Drop: case Slam: Check(true, FString::Printf(TEXT("%s: lifted to %.0f cm, the ground does %.0f damage"), X.What == Drop ? TEXT("dropped") : TEXT("slammed"), R.Mark[6], Ground)); break;
				case Buffet: Check(Force > 1.f || Damage > 0.f || R.Mark[13] > 0.1f, FString::Printf(TEXT("the wings land with force %.1f, and their wind takes %.0f%% of the other one's footing"), Force, R.Mark[13] * 100.f)); break;
				case Rake: Check(Damage > 4.f, FString::Printf(TEXT("the talons rake for %.0f damage"), Damage)); break;
				case Knock: Check(R.FirstDown >= 0.f && R.Mark[1] < 40.f, TEXT("one hard blow brings it down")); break;
				default: break;
				}
			},
			{ 1.6f, 2.2f, 2.8f, 3.6f, 4.6f, 5.6f } });
		B.bAlone = X.bAlone;
	}
	// Caught out of the air by something that rolls: beating on as if nothing had happened, and with its own feet in the other one.
	if (UFightSession::Get(this)->Species(UFightSession::Get(this)->Picks[1])->RollPower <= 0.f)
	{
		return;
	}
	for (const bool bSeizing : { false, true })
	{
		FBout& B = Bouts.Add_GetRef({ bSeizing ? TEXT("fly_rolled_seizing") : TEXT("fly_rolled"), 12.f,
			[bSeizing](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				FAnimalSim& Croc = *Sim.Animals[1];
				FFlightController& F = Me.Flight;
				if (F.IsAloft() ? (F.Wings[0].Flap + F.Wings[1].Flap) * 0.5f > 0.80f || Me.Clock < F.LastBeat + 0.05f : FMath::Fmod(T, 0.5f) < 0.1f)
				{
					// Up to be caught, and from then on it beats for its life.
					if (T > 1.f && (Croc.Bite.Gripped || R.Mark[0] > 0.f || Me.Trunk[0]->Com.Z < Croc.Bite.MouthPoint().Z + (T < 2.2f ? 110.0 : 28.0))) { Me.Commands[A::Leap] = 1.f; }
				}
				if (Croc.Bite.Gripped)
				{
					if (R.Mark[1] == 0.f) { R.Mark[1] = T; R.Notes[0] = Croc.Bite.Gripped->Part->Bone.ToString(); R.Mark[2] = F.IsAloft() ? 1.f : 0.f; }
					if (T > R.Mark[1] + 0.25f) { Croc.Commands[A::TorsoDown] = Croc.Commands[A::TailDown] = 1.f; }
				}
				else if (R.Mark[1] == 0.f)
				{
					if (!(Croc.Bite.TargetInMouth(-3.f) && Croc.Bite.IsArmed())) { Croc.Commands[A::JawOpen] = 1.f; }
					const FVector To = Croc.Bite.MouthPoint() - Me.Trunk[0]->Com - Me.Trunk[0]->V * 0.25;
					const float Along = To | Me.ScreenRight, Across = To | (FVector::UpVector ^ Me.ScreenRight);
					if (T > 1.4f)
					{
						if (FMath::Abs(Along) > 10.f) { Me.Commands[Along > 0.f ? A::WalkRight : A::WalkLeft] = FMath::Min(1.f, FMath::Abs(Along) / 80.f); }
						if (FMath::Abs(Across) > 10.f) { Me.Commands[Across > 0.f ? A::StepOut : A::StepIn] = FMath::Min(1.f, FMath::Abs(Across) / 80.f); }
					}
				}
				if (bSeizing && T > 1.4f) { Me.Commands[A::Grab] = 1.f; }
				if (Croc.Bite.bRolling)
				{
					if (R.Mark[0] == 0.f) { R.Mark[0] = T; R.Mark[3] = Me.Trunk[0]->Com.Z; }
					if (R.Mark[13] == 0.f) { R.Mark[13] = T; }
					const float In = T - R.Mark[13];
					R.Mark[4] += 1.f / 120.f;
					if (In > 0.3f) { R.Mark[5] += F.IsAloft() ? 1.f / 120.f : 0.f; }
					R.Mark[6] = FMath::Max<float>(R.Mark[6], Croc.Bite.HoldGap());
					const FVector Axis = (Croc.Head->Frame.GetLocation() - Croc.Trunk[0]->Frame.GetLocation()).GetSafeNormal();
					R.Mark[7] += (Croc.Trunk[0]->W | Axis) / 120.f;
					R.Mark[8] += (Croc.Bite.Gripped->W | Axis) / 120.f;
					R.Mark[9] = FMath::Max<float>(R.Mark[9], Croc.Trunk[0]->Com.Z);
					R.Mark[10] += Croc.IsAnyGrounded() ? 1.f / 120.f : 0.f;
					R.Mark[11] = FMath::Max<float>(R.Mark[11], Me.Trunk[0]->Com.Z);
					R.Mark[12] += F.IsHolding() ? 1.f / 120.f : 0.f;
				}
				else { R.Mark[13] = 0.f; }
				if (R.Steps % 12 == 0 && R.Mark[1] > 0.f && FParse::Param(FCommandLine::Get(), TEXT("Trace")))
				{
					const FAnimalBody* G = Croc.Bite.Gripped;
					UE_LOG(LogAnimal, Display, TEXT("INFO %.2f s: eagle %s, posture %d, chest %.0f up, spin %.0f, up %.1f, holds %d; croc rolling %d, %.0f up, spin %.0f, fuel %.2f, grip %.2f on %s, %.0f from the teeth; struggle %.2f"), T, F.IsTumbling() ? TEXT("TUMBLING") : F.IsAloft() ? TEXT("aloft") : TEXT("ground"), static_cast<int32>(Me.Balance.Posture), Me.Trunk.Last()->Com.Z, Me.Trunk.Last()->W.Size(), Me.Trunk.Last()->Up().Z, F.IsHolding(), Croc.Bite.bRolling, Croc.Trunk[0]->Com.Z, Croc.Trunk[0]->W.Size(), Croc.Bite.RollFuel, Croc.Bite.Grip, G ? *G->Part->Bone.ToString() : TEXT("nothing"), Croc.Bite.HoldGap(), Me.Struggle);
				}
			},
			[this](const FFightRecord& R)
			{
				TMap<EFightEvent, int32> All;
				int32 Falls = 0, Crowd = 0;
				for (int32 i = 0; i < R.Events.Num(); ++i)
				{
					const FFightEvent& E = R.Events[i];
					All.FindOrAdd(E.Type)++;
					if (E.Type != EFightEvent::Fell || E.Attacker != 0) { continue; }
					++Falls;
					int32 Near = 0;
					for (const FFightEvent& O : R.Events) { Near += O.Type == E.Type && O.Attacker == 0 && O.Time >= E.Time && O.Time < E.Time + 0.5f; }
					Crowd = FMath::Max(Crowd, Near);
				}
				FString List;
				for (const TPair<EFightEvent, int32>& P : All) { List += FString::Printf(TEXT(" %d:%d"), static_cast<int32>(P.Key), P.Value); }
				UE_LOG(LogAnimal, Display, TEXT("INFO caught by the %s at %.1f s (%s), %.0f cm up; rolled %.1f s, still flying for %.2f s of it, %d falls, %d in half a second; %.0f cm from the teeth; roller %.1f turns, the held part %.1f; roller up to %.0f, on the ground %.1f s; eagle up to %.0f, holding %.1f s; joints %.1f (%s); events%s"), *R.Notes[0], R.Mark[1], R.Mark[2] > 0.f ? TEXT("flying") : TEXT("not flying"), R.Mark[3], R.Mark[4], R.Mark[5], Falls, Crowd, R.Mark[6], R.Mark[7] / UE_TWO_PI, R.Mark[8] / UE_TWO_PI, R.Mark[9], R.Mark[10], R.Mark[11], R.Mark[12], R.WorstGap, *R.GapWhere, *List);
				Check(R.Mark[0] > 0.f && R.Mark[2] > 0.f, FString::Printf(TEXT("caught out of the air and rolled for %.1f s"), R.Mark[4]));
				Check(Crowd <= 2, FString::Printf(TEXT("it goes down once, not over and over: %d falls, at most %d within half a second"), Falls, Crowd));
				Check(R.Mark[5] < 0.1f, FString::Printf(TEXT("nobody flies on in the middle of a death roll: %.2f s"), R.Mark[5]));
				const float Wide = UFightSession::Get(this)->Species(UFightSession::Get(this)->Picks[1])->MouthRadius;
				Check(R.Mark[6] < Wide * 1.1f, FString::Printf(TEXT("what is in the teeth stays in the mouth: at most %.0f cm from the hold, and the mouth reaches %.0f"), R.Mark[6], Wide));
				Check(R.WorstGap < 12.f && !R.bBroken, FString::Printf(TEXT("joints hold together (%.1f cm, %s)"), R.WorstGap, *R.GapWhere));
			},
			{ 2.5f, 3.f, 3.5f } });
		B.bToTheEnd = true;
	}
}

/** Walking on the arrows against running foot by foot. */
void AFightTestRunner::AddRunning()
{
	if (Mine().Footwork <= 0.f)
	{
		return;
	}
	using A = EAnimalAction;
	using G = FFootworkController::EGait;
	enum EHow { Arrows, Trot, Gallop, Sloppy, AllAtOnce, NoReach };
	struct FRun { const TCHAR* Name; EHow How; float Steer; };
	for (const FRun& U : { FRun{ TEXT("run_arrows"), Arrows, 0.f }, FRun{ TEXT("run_trot"), Trot, 0.f }, FRun{ TEXT("run_gallop"), Gallop, 0.f }, FRun{ TEXT("run_sloppy"), Sloppy, 0.f }, FRun{ TEXT("run_all_at_once"), AllAtOnce, 0.f }, FRun{ TEXT("run_no_reach"), NoReach, 0.f },
		FRun{ TEXT("run_turn_left"), Gallop, -1.f }, FRun{ TEXT("run_turn_right"), Gallop, 1.f } })
	{
		FBout& B = Bouts.Add_GetRef({ U.Name, 4.2f,
			[U](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				if (T < 1.f) { R.Mark[6] = FAnimalSim::YawOf(*Me.Trunk[0]); return; }
				const float P = (T - 1.f) / 0.42f;
				const bool bBrake = T > 3.5f;
				if (bBrake)
				{
					// Every foot out in front and dug in.
					if (U.How != Arrows) { for (const A K : { A::HipLUp, A::HipLDown, A::HipRUp, A::HipRDown, A::ShoulderLUp, A::ShoulderLDown, A::ShoulderRUp, A::ShoulderRDown }) { Me.Commands[K] = 1.f; } }
				}
				else if (U.How == Arrows) { Me.Commands[A::WalkRight] = 1.f; }
				else if (U.How == Trot) { FFootworkController::Stride(Me, G::Trot, P); }
				else if (U.How == Gallop) { FFootworkController::Stride(Me, G::Gallop, P, 1.f, U.Steer > 0.f); }
				else if (U.How == Sloppy) { FFootworkController::Stride(Me, G::Trot, P * 1.5f, 0.f); }
				else
				{
					const bool bPlace = FMath::Frac(P) < 0.45f;
					for (const A K : { A::HipLUp, A::HipRUp, A::ShoulderLUp, A::ShoulderRUp })
					{
						if (bPlace && U.How == AllAtOnce) { Me.Commands[K] = 1.f; }
						if (!bPlace) { Me.Commands[static_cast<A>(static_cast<int32>(K) + 1)] = 1.f; }
					}
				}
				if (!bBrake && U.Steer != 0.f && T > 2.f) { Me.Commands[U.Steer > 0.f ? A::StepOut : A::StepIn] = 1.f; }
				const float Speed = Me.Trunk[0]->V.Size2D();
				if (!bBrake)
				{
					R.Mark[0] = FMath::Max(R.Mark[0], Speed);
					if (T > 2.4f) { R.Mark[1] += Speed / 120.f; R.Mark[2] += 1.f / 120.f; }
					if (Speed > 250.f && R.Mark[3] == 0.f) { R.Mark[3] = T - 1.f; }
					R.Mark[4] = FMath::UnwindRadians(FAnimalSim::YawOf(*Me.Trunk[0]) - R.Mark[6]);
					R.Mark[7] = FMath::Max(R.Mark[7], FMath::Abs(Me.Run.TurnRate));
				}
				else
				{
					R.Mark[5] = Speed;
				}
				if (R.Steps % 60 == 0) { R.Notes[0] = FString::Printf(TEXT("strokes %.0f%% well placed, %.0f%% of the push used"), Me.Run.Placement * 100.f, Me.Run.Efficiency * 100.f); }
			},
			[this, U](const FFightRecord& R)
			{
				const float Mean = R.Mark[1] / FMath::Max(R.Mark[2], 0.01f);
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: %.0f cm/s on average, %.0f at best, over 250 after %.2f s; turned %.0f degrees, up to %.1f rad/s; %.0f left after 0.7 s of braking; %s"), U.Name, Mean, R.Mark[0], R.Mark[3], FMath::RadiansToDegrees(R.Mark[4]), R.Mark[7], R.Mark[5], *R.Notes[0]);
				Kept.Add(U.Name, Mean);
				const float Walk = Kept.FindRef(TEXT("run_arrows"));
				if (U.How == Arrows) { Check(Mean > 200.f, TEXT("anybody can walk it with the arrows")); return; }
				Check(R.Falls == 0 || U.How >= Sloppy, FString::Printf(TEXT("stays on its feet (fell %d times)"), R.Falls));
				if (U.How == Trot || (U.How == Gallop && U.Steer == 0.f)) { Check(Mean > Walk * 1.45f, FString::Printf(TEXT("good footwork is worth it: %.0f%% of walking pace"), Mean / FMath::Max(Walk, 1.f) * 100.f)); }
				if (U.How >= Sloppy) { Check(Mean < Walk * 1.05f, FString::Printf(TEXT("bad footwork is not: %.0f%% of walking pace"), Mean / FMath::Max(Walk, 1.f) * 100.f)); }
				if (U.Steer != 0.f)
				{
					Check(FMath::Sign(R.Mark[4]) == U.Steer && FMath::Abs(R.Mark[4]) > 1.2f, FString::Printf(TEXT("comes round %.0f degrees to the %s in 1.5 s"), FMath::Abs(FMath::RadiansToDegrees(R.Mark[4])), U.Steer > 0.f ? TEXT("right") : TEXT("left")));
					Check(Mean > Walk * 1.1f, FString::Printf(TEXT("and keeps %.0f cm/s through it"), Mean));
				}
				if (U.How == Gallop) { Check(R.Mark[5] < Mean * 0.35f, FString::Printf(TEXT("digging in stops it: %.0f cm/s left"), R.Mark[5])); }
			},
			{ 2.0f, 2.1f, 2.2f, 2.3f, 3.2f } });
		B.bAlone = true;
	}
	// Prey that only stands there: how fast bites add up when nothing goes wrong.
	{
		FBout& B = Bouts.Add_GetRef({ TEXT("hunt_easy"), 90.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (R.Steps == 1) { Sim.SetDriver(0, 2, 5); }
				const FAnimalSim& Foe = *Sim.Animals[1];
				R.Mark[0] = T;
				if (R.Steps % 600 == 0)
				{
					float Bleeding = 0.f;
					for (const FAnimalBody& Part : Foe.Bodies) { Bleeding += Part.Injury.Bleeding; }
					R.Notes[0] += FString::Printf(TEXT("%.0f s: blood %.0f%%, losing %.1f; "), T, Foe.Health.BloodRatio() * 100.f, Bleeding);
				}
				if (R.Steps % 60 == 0) { R.Notes[1] = Sim.Drivers[0]->Report(); }
			},
			[this](const FFightRecord& R)
			{
				int32 Bites = 0;
				float First = 0.f, Damage = 0.f;
				TMap<FString, int32> Where;
				bool bDead = false;
				for (const FFightEvent& E : R.Events)
				{
					if (E.Type == EFightEvent::Bite && E.Attacker == 0) { ++Bites; Damage += E.Damage; if (Bites == 1) { First = E.Damage; } ++Where.FindOrAdd(E.Zone.ToString()); }
					bDead |= E.Type == EFightEvent::Defeated && E.Victim == 1;
				}
				FString Places;
				for (const TPair<FString, int32>& W : Where) { Places += FString::Printf(TEXT(" %s x%d"), *W.Key, W.Value); }
				UE_LOG(LogAnimal, Display, TEXT("INFO hunt: %s"), *R.Notes[0]);
				UE_LOG(LogAnimal, Display, TEXT("INFO hunt: %s"), *R.Notes[1]);
				Check(bDead && Bites >= 5, FString::Printf(TEXT("bleeds it out in %.0f s with %d bites (first %.0f damage, %.0f on average):%s"), R.Mark[0], Bites, First, Damage / FMath::Max(Bites, 1), *Places));
				Check(R.Mark[0] > 14.f, TEXT("which takes a while: no single bite decides it"));
			} });
		B.bToTheEnd = true;
	}
	// Each foot by itself, and the two ways of using one that are not forward.
	struct FFoot { const TCHAR* Name; TArray<A> Place, Drive; bool bSide; };
	for (const FFoot& U : { FFoot{ TEXT("foot_hind_left"), { A::HipLUp }, { A::HipLDown }, false }, FFoot{ TEXT("foot_hind_right"), { A::HipRUp }, { A::HipRDown }, false }, FFoot{ TEXT("foot_front_left"), { A::ShoulderLUp }, { A::ShoulderLDown }, false }, FFoot{ TEXT("foot_front_right"), { A::ShoulderRUp }, { A::ShoulderRDown }, false },
		FFoot{ TEXT("foot_dodge_left"), { A::KneeLUp, A::ElbowLUp }, { A::KneeLDown, A::ElbowLDown }, true }, FFoot{ TEXT("foot_dodge_right"), { A::KneeRUp, A::ElbowRUp }, { A::KneeRDown, A::ElbowRDown }, true },
		FFoot{ TEXT("foot_pivot_left"), { A::ShoulderRUp, A::HipRUp, A::ShoulderLUp, A::ShoulderLDown }, { A::ShoulderRDown, A::HipRDown, A::ShoulderLUp, A::ShoulderLDown, A::HipLUp, A::HipLDown }, false } })
	{
		FBout& B = Bouts.Add_GetRef({ U.Name, 2.6f,
			[U](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				if (T < 1.f)
				{
					R.Mark[0] = Me.Trunk[0]->Com.X; R.Mark[1] = Me.Trunk[0]->Com.Y; R.Mark[2] = FAnimalSim::YawOf(*Me.Trunk[0]);
					return;
				}
				const float In = FMath::Fmod(T - 1.f, 0.45f);
				for (const A K : In < 0.2f ? U.Place : U.Drive) { Me.Commands[K] = 1.f; }
				const FVector D = Me.Trunk[0]->Com - FVector(R.Mark[0], R.Mark[1], 0);
				R.Mark[3] = D.X;
				R.Mark[4] = D.Y;
				R.Mark[5] = FMath::UnwindRadians(FAnimalSim::YawOf(*Me.Trunk[0]) - R.Mark[2]);
				R.Mark[6] = FMath::Max<float>(R.Mark[6], FMath::Abs(Me.Trunk[0]->V.Y));
				if (U.bSide && T > 1.45f && T < 1.9f && R.Steps % 6 == 0)
				{
					const int32 i = FString(U.Name).EndsWith(TEXT("left")) ? 0 : 1;
					for (const int32 k : { i, i + 2 })
					{
						const FRunningFoot& F = Me.Run.Feet[k];
						R.Notes[0] += FString::Printf(TEXT("%d:%s q%.2f l%.2f p%.0f r%.2f  "), k, F.bLifted ? TEXT("up") : F.bDown ? TEXT("dn") : TEXT("--"), F.Quality, F.Left, F.Push / 1000.f, Me.Limbs[k].Upper->Roll);
					}
				}
			},
			[this, U](const FFightRecord& R)
			{
				UE_LOG(LogAnimal, Display, TEXT("INFO %s: %.0f cm ahead, %.0f to the right, turned %.0f degrees, sideways at up to %.0f cm/s %s"), U.Name, R.Mark[3], R.Mark[4], FMath::RadiansToDegrees(R.Mark[5]), R.Mark[6], *R.Notes[0]);
				const bool bLeft = FString(U.Name).EndsWith(TEXT("left"));
				if (U.bSide) { Check(R.Mark[4] * (bLeft ? -1.f : 1.f) > 60.f, FString::Printf(TEXT("goes %.0f cm to its %s in 1.6 s"), FMath::Abs(R.Mark[4]), bLeft ? TEXT("left") : TEXT("right"))); return; }
				if (FString(U.Name).Contains(TEXT("pivot"))) { Check(R.Mark[5] < -0.7f, FString::Printf(TEXT("spins %.0f degrees on its planted feet"), FMath::RadiansToDegrees(R.Mark[5]))); return; }
				Check(R.Mark[3] > 12.f, TEXT("one foot alone moves it"));
				Check(R.Mark[5] * (bLeft ? 1.f : -1.f) > 0.02f, TEXT("and turns it away from that foot"));
			},
			{ 1.3f, 1.4f } });
		B.bAlone = true;
	}
}

void AFightTestRunner::AddClipping()
{
	auto Judge = [this](const FFightRecord& R)
	{
		if (!Probe)
		{
			return;
		}
		if (Bouts[Current].Name == TEXT("clip_pose"))
		{
			UE_LOG(LogAnimal, Display, TEXT("INFO skin outside the simple shapes, before the fitted ones: %s"), *Probe->FitReport());
		}
		const FClipProbe::FScore G = Probe->Ground, S = Probe->Self, F = Probe->Foe;
		UE_LOG(LogAnimal, Display, TEXT("INFO %s %s: ground %.0f cm (%.0f%%), itself %.0f cm (%.0f%%), other %.0f cm (%.0f%%)"), *Mine().Id.ToString(), *Bouts[Current].Name, G.Depth, G.Share * 100.f, S.Depth, S.Share * 100.f, F.Depth, F.Share * 100.f);
		for (const FString& Line : Probe->Report(14, 4.f))
		{
			UE_LOG(LogAnimal, Display, TEXT("INFO   %s"), *Line);
		}
	};
	struct FPose { TArray<EAnimalAction> Keys; float Look; };
	using A = EAnimalAction;
	static const TArray<FPose> Poses = {
		{ { A::NeckDown, A::HeadDown }, 0.f }, { { A::NeckDown, A::HeadDown }, 0.5f }, { { A::NeckDown, A::HeadDown }, -0.5f },
		{ { A::NeckUp, A::HeadUp }, 0.f }, { { A::NeckUp, A::HeadUp }, 0.5f }, { { A::NeckUp, A::HeadDown }, -0.5f }, { { A::NeckDown, A::HeadUp }, 0.f }, { {}, 0.5f }, { {}, -0.5f },
		{ { A::TorsoDown, A::NeckDown, A::HeadDown }, 0.f }, { { A::TorsoDown, A::NeckUp }, 0.4f }, { { A::TorsoUp, A::NeckDown, A::HeadDown }, 0.f }, { { A::TorsoUp, A::NeckUp, A::HeadUp }, -0.5f },
		{ { A::ShoulderLUp, A::ElbowLUp }, 0.f }, { { A::ShoulderRUp, A::ElbowRUp }, 0.3f }, { { A::ShoulderLUp, A::ShoulderRUp, A::ElbowLUp, A::ElbowRUp, A::TorsoUp }, 0.f }, { { A::ShoulderLDown, A::ElbowLUp }, -0.5f },
		{ { A::HipLUp, A::KneeLUp }, 0.f }, { { A::HipRDown, A::KneeRUp }, 0.f }, { { A::TailUp }, 0.f }, { { A::TailDown, A::JawOpen, A::NeckDown }, 0.f } };
	constexpr float Each = 1.1f;
	{
		FBout& B = Bouts.Add_GetRef({ TEXT("clip_pose"), 1.f + Poses.Num() * Each,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				const int32 i = FMath::FloorToInt((T - 1.f) / Each);
				if (Poses.IsValidIndex(i) && T >= 1.f)
				{
					for (const EAnimalAction K : Poses[i].Keys) { Me.Commands[K] = 1.f; }
					Me.ForcedLook = Poses[i].Look;
				}
			}, Judge });
		B.bAlone = B.bClip = true;
		for (int32 i = 0; i < Poses.Num(); ++i) { B.Shots.Add(1.f + (i + 0.85f) * Each); }
	}
	{
		FBout& B = Bouts.Add_GetRef({ TEXT("clip_fall"), 21.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				FAnimalSim& Me = *Sim.Animals[0];
				const int32 i = FMath::FloorToInt((T - 0.8f) / 2.5f);
				if (T >= 0.8f && i >= R.Mark[0])
				{
					R.Mark[0] = i + 1;
					const float Way = i * 2.4f;
					Me.Balance.KnockDown();
					Me.Balance.Footing = 0.f;
					for (FAnimalBody* Part : Me.Trunk)
					{
						Part->AddImpulseAt(FVector(FMath::Cos(Way), FMath::Sin(Way), 0.5) * Part->Part->Mass * 420.f, Part->Com + FVector(0, 0, 25));
					}
				}
				// Struggling up, a different pair of joints every third of a second.
				const int32 Beat = FMath::FloorToInt(T * 3.f);
				if (T > 1.4f)
				{
					Me.Commands.Value[(Beat * 7) % 20] = 1.f;
					Me.Commands.Value[(Beat * 11 + 5) % 20] = 1.f;
					Me.ForcedLook = 0.5f * FMath::Sin(T * 2.f);
				}
			}, Judge });
		B.bAlone = B.bClip = true;
		for (int32 i = 0; i < 8; ++i) { B.Shots.Add(1.5f + i * 2.5f); }
	}
	{
		FBout& B = Bouts.Add_GetRef({ TEXT("clip_fight"), 30.f,
			[](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (R.Steps == 1)
				{
					Sim.SetDriver(0, 2, 5);
					Sim.SetDriver(1, 2, 9);
				}
			}, Judge });
		B.bToTheEnd = B.bClip = true;
	}
}

void AFightTestRunner::AddLooks()
{
	Bouts.Add({ TEXT("look_clean"), 2.f, [](FFightSim&, float, FFightRecord&) {},
		[this](const FFightRecord&)
		{
			const UAnimalLook& L = *Mode->Director->Fighters[0]->Look;
			Check(L.Paint.Covered(EPaint::Blood) == 0.f && L.Paint.Covered(EPaint::Torn) == 0.f && Mode->Effects->NumSplats() == 0 && Mode->Effects->NumFull + Mode->Effects->NumGlances == 0, TEXT("two bears that have not touched are clean, and nothing lights up"));
			Check(L.HasFur() && L.HasBones(), TEXT("the bear has its fur and a skeleton inside"));
		},
		{ 1.f } });
	const FBout* Claw = Bouts.FindByPredicate([](const FBout& B) { return B.Name == TEXT("fight_claw"); });
	FBout Wounds = *Claw;
	Wounds.Name = TEXT("look_wounds");
	Wounds.Length = 16.f;
	Wounds.Shots = { 4.f, 8.f, 12.f, 15.9f };
	Wounds.Judge = [this](const FFightRecord& R)
	{
		const UAnimalLook& L = *Mode->Director->Fighters[1]->Look;
		int32 Slashes = 0, Marked = 0;
		for (const FFightEvent& E : R.Events)
		{
			if (E.Type == EFightEvent::Slash && E.Victim == 1)
			{
				++Slashes;
				Marked += L.Paint.Read(L.Paint.ToMesh(E.VictimPart, E.Local)) > 0.2f;
			}
		}
		Check(Slashes > 3 && Marked >= Slashes * 0.8f, FString::Printf(TEXT("%d of %d claw wounds are still bloody where they landed"), Marked, Slashes));
		Check(Mode->Effects->NumSplats() > 20, FString::Printf(TEXT("and blood has reached the ground: %d marks"), Mode->Effects->NumSplats()));
	};
	Bouts.Add(Wounds);

	// A blow that breaks a bone shows it breaking; the same blow that does not, does not.
	struct FCase { const TCHAR* Name; EFightEvent Type; const TCHAR* Bone; EFracture Break; float Force; EXrayKind Want; };
	static const FCase Cases[] = {
		{ TEXT("a scratch"), EFightEvent::Slash, TEXT("chest"), EFracture::None, 6.f, EXrayKind::None },
		{ TEXT("a shove"), EFightEvent::Blunt, TEXT("chest"), EFracture::None, 3.f, EXrayKind::None },
		{ TEXT("a bite that breaks nothing"), EFightEvent::Bite, TEXT("neck"), EFracture::None, 8.f, EXrayKind::None },
		{ TEXT("a hard knock to the skull"), EFightEvent::Blunt, TEXT("head"), EFracture::None, 5.f, EXrayKind::Glance },
		{ TEXT("a broken foreleg"), EFightEvent::Blunt, TEXT("forearm_r"), EFracture::Broken, 7.f, EXrayKind::Full },
		{ TEXT("a miss"), EFightEvent::Whiffed, TEXT("forearm_r"), EFracture::None, 9.f, EXrayKind::None },
	};
	Bouts.Add({ TEXT("look_verdicts"), 0.5f, [](FFightSim&, float, FFightRecord&) {},
		[this](const FFightRecord&)
		{
			const UAnimalSpecies& S = *Mode->Director->Fighters[0]->Species;
			for (const FCase& C : Cases)
			{
				FFightEvent E;
				E.Type = C.Type;
				E.Fracture = C.Break;
				E.Force = C.Force;
				Check(AFightEffects::Verdict(E, S.Parts[S.FindPart(C.Bone)].Group) == C.Want, FString::Printf(TEXT("%s gets %s"), C.Name, C.Want == EXrayKind::None ? TEXT("no X-ray") : C.Want == EXrayKind::Glance ? TEXT("a glance") : TEXT("a full look inside")));
			}
		} });
	// The other bear's bones are made of glass, so that a real swing breaks one.
	for (const TCHAR* Name : { TEXT("xray_arm"), TEXT("xray_head") })
	{
		const bool bHead = FString(Name).EndsWith(TEXT("head"));
		FBout X = *Bouts.FindByPredicate([](const FBout& B) { return B.Name == TEXT("fight_claw"); });
		X.Name = Name;
		X.Length = bHead ? 12.f : 7.f;
		X.bCinematic = true;
		X.Shots.Reset();
		X.Script = [bHead, Swing = X.Script](FFightSim& Sim, float T, FFightRecord& R)
		{
			if (R.Steps == 1)
			{
				for (FAnimalBody& B : Sim.Animals[1]->Bodies)
				{
					const bool bThis = bHead ? !B.IsLimb() && B.Part->Group != EAnimalGroup::Torso : B.IsLimb();
					for (FZoneInjury& Z : B.Injury.Zones)
					{
						Z.Bone = bThis ? (bHead ? 0.03f : 0.12f) : 50.f;
					}
				}
			}
			Swing(Sim, T, R);
		};
		X.Judge = [this](const FFightRecord& R)
		{
			int32 Broken = 0;
			for (const FFightEvent& E : R.Events) { Broken += E.Fracture != EFracture::None; }
			Check(Broken > 0 && Mode->Effects->NumFull > 0 && Mode->Effects->NumFull <= Broken, FString::Printf(TEXT("%d bones broke in real contact; %d were shown in full, %d in passing"), Broken, Mode->Effects->NumFull, Mode->Effects->NumGlances));
			for (TActorIterator<AFightCamera> It(GetWorld()); It; ++It) { Check(It->Swallowed == 0, FString::Printf(TEXT("the lens never ends up inside a body (%d frames)"), It->Swallowed)); }
		};
		Bouts.Add(X);
	}
	for (const TCHAR* Name : { TEXT("sound_quiet"), TEXT("sound_fight") })
	{
		const bool bFight = FString(Name).EndsWith(TEXT("fight"));
		FBout& S = Bouts.Add_GetRef({ Name, bFight ? 30.f : 4.f,
			[bFight](FFightSim& Sim, float T, FFightRecord& R)
			{
				if (R.Steps == 1 && bFight)
				{
					Sim.SetDriver(0, 2, 3);
					Sim.SetDriver(1, 1, 4);
				}
			},
			[this](const FFightRecord& R)
			{
				for (const FFightEvent& E : R.Events)
				{
					UE_LOG(LogAnimal, Display, TEXT("SOUND %.3f %d %.2f %d"), E.Time, static_cast<int32>(E.Type), E.Weight(), static_cast<int32>(E.Fracture));
				}
			} });
		S.bSound = true;
	}
	FBout& Menus = Bouts.AddDefaulted_GetRef();
	Menus.Name = TEXT("menus");
	Menus.bMenus = true;
	Menus.Shots = { 1.f };
	FString Asked;
	if (FParse::Value(FCommandLine::Get(), TEXT("AnimalTest="), Asked) && Asked == TEXT("film"))
	{
		FBout& Film = Bouts.AddDefaulted_GetRef();
		Film.Name = TEXT("film");
		Film.Length = 40.f;
		FParse::Value(FCommandLine::Get(), TEXT("FilmLength="), Film.Length);
		Film.bMatch = Film.bFilm = Film.bCinematic = true;
	}
	FBout& Match = Bouts.AddDefaulted_GetRef();
	Match.Name = TEXT("match");
	Match.bMatch = true;
	Match.Shots = { 1.f };
}

/** A minute of two bears mashing keys: the test that finds explosions. */
void AFightTestRunner::AddLong()
{
	FBout& Keys = Bouts.Add_GetRef({ TEXT("keys"), 8.5f,
		[](FFightSim&, float, FFightRecord&) {},
		[this](const FFightRecord&)
		{
			Check(KeysHeard == NumAnimalActions * 3, FString::Printf(TEXT("%d of %d keys reach the right joint of the right bear (one player, then two sharing)"), KeysHeard, NumAnimalActions * 3));
		} });
	Keys.bKeys = true;
	Bouts.Add({ TEXT("long_mash"), 60.f,
		[Random = FRandomStream(7), Until = TArray<float>()](FFightSim& Sim, float T, FFightRecord& R) mutable
		{
			Until.SetNumZeroed(NumAnimalActions * 2);
			for (int32 i = 0; i < Until.Num(); ++i)
			{
				const EAnimalAction Action = static_cast<EAnimalAction>(i % NumAnimalActions);
				const bool bCloser = Action == EAnimalAction::WalkRight && i < NumAnimalActions || Action == EAnimalAction::WalkLeft && i >= NumAnimalActions;
				if (T > Until[i] && Random.FRand() < (bCloser ? 0.01f : 0.0025f))
				{
					Until[i] = T + Random.FRandRange(0.1f, 0.8f);
				}
				if (T < Until[i])
				{
					Press(Sim, i / NumAnimalActions, Action);
				}
			}
			for (const TUniquePtr<FAnimalSim>& A : Sim.Animals)
			{
				R.Mark[0] = FMath::Max<float>(R.Mark[0], A->TorsoCenter().Size2D());
				R.Mark[1] = FMath::Min<float>(R.Mark[1], A->TorsoCenter().Z);
			}
			R.Mark[2] += Sim.Animals[0]->Balance.IsStanding() ? 1.f / 120.f : 0.f;
		},
		[this](const FFightRecord& R)
		{
			int32 Blows = 0;
			for (const FFightEvent& E : R.Events)
			{
				Blows += E.IsBlow();
			}
			Check(R.Mark[0] < 1100.f && R.Mark[1] > -20.f, FString::Printf(TEXT("both stay in the arena (furthest %.0f cm out, lowest %.0f)"), R.Mark[0], R.Mark[1]));
			Check(R.WorstGap < 12.f, FString::Printf(TEXT("no joint is pulled apart (%.1f cm, %s)"), R.WorstGap, *R.GapWhere));
			UE_LOG(LogAnimal, Display, TEXT("INFO long_mash: %d blows, first bear standing %.0f of 60 s"), Blows, R.Mark[2]);
		} });
}
