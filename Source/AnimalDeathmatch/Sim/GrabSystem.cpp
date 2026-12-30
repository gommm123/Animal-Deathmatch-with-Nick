#include "Sim/GrabSystem.h"
#include "Sim/AnimalSim.h"
#include "Sim/CombatSystem.h"

const FLimb& FGrabSystem::Arm(int32 Paw) const
{
	return Animal->Limbs[2 + Paw];
}

bool FGrabSystem::IsPinning() const
{
	return IsHolding() && Animal->Opponent && !Animal->Opponent->Balance.IsStanding() && Animal->TorsoCenter().Z > Animal->Opponent->TorsoCenter().Z + 8.0;
}

float FGrabSystem::StrengthOf(int32 Paw) const
{
	const FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	return Lower.Injury.Joint().Force() * FMath::Lerp(0.3f, 1.f, Lower.Injury.Main().Force()) * FMath::Lerp(0.4f, 1.f, Lower.Parent->Injury.Strength());
}

void FGrabSystem::Step(float Dt)
{
	Cooldown = FMath::Max(0.f, Cooldown - Dt);
	if (Animal->Species->PawGrip <= 0.f || !Animal->Opponent)
	{
		return;
	}
	if (HasHooks())
	{
		StepHooks(Dt);
		return;
	}
	if (CanHug())
	{
		StepHug(Dt);
	}
	if (Animal->Command(EAnimalAction::Grab) < 0.5f || Animal->Opponent->Health.bDead || (CanHug() && HugTime < 0.f && !IsHolding()))
	{
		ReleaseAll();
		Grip = FMath::Min(1.f, Grip + Dt * 0.8f);
		return;
	}
	float Best = 0.f;
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		if (!Holds[Paw].Part && Cooldown <= 0.f && (!CanHug() || HugTime > 0.45f || (HugTime > 0.16f && FVector::Dist(Arm(Paw).Lower->Child->Tip(), HugAt(Paw)) < 34.0) || IsHolding())) // Open, go round them, then close; at the last moment on whatever is there.
		{
			Try(Paw);
		}
		if (Holds[Paw].Part)
		{
			Best = FMath::Max(Best, StrengthOf(Paw));
		}
	}
	if (!IsHolding())
	{
		return;
	}
	Grip -= Dt * (0.09f + Animal->Opponent->Struggle * 0.62f) / (Animal->Species->PawGrip * FMath::Lerp(0.2f, 1.f, Best));
	if (Grip <= 0.f)
	{
		Cooldown = 1.f;
		Grip = 0.5f;
		LostAt = Animal->Clock;
		if (CanHug()) // Broken out of: its arms are thrown wide, and that is the moment to answer.
		{
			HugRest = 1.6f;
			Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.55f);
		}
		ReleaseAll();
		return;
	}
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		if (Holds[Paw].Part)
		{
			Pull(Paw);
		}
	}
}

void FGrabSystem::Try(int32 Paw)
{
	if (StrengthOf(Paw) < 0.14f)
	{
		return; // The fingers do not answer.
	}
	const FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	const FVector At = Lower.Tip();
	const float Reach = Lower.Part->Shapes[1].Radius + 18.f;
	for (FAnimalBody& B : Animal->Opponent->Bodies)
	{
		if (CanHug() && B.Part->Group != EAnimalGroup::Torso && B.Part->Group != EAnimalGroup::Neck && B.Part->Group != EAnimalGroup::Arm)
		{
			continue; // A head or a hind leg is nothing to put two arms round.
		}
		if (B.Part->Group != EAnimalGroup::Jaw && B.DistanceTo(At) < Reach)
		{
			Holds[Paw] = { &B, B.ToLocal(At) };
			Animal->Emit(EFightEvent::Grabbed, At);
			Animal->Events->Last().Victim = B.Animal->Player;
			Animal->Events->Last().VictimPart = B.Index;
			return;
		}
	}
}

void FGrabSystem::Pull(int32 Paw)
{
	FHold& H = Holds[Paw];
	FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	const FVector From = Lower.Tip();
	const FVector To = H.Part->ToWorld(H.Spot);
	if (FVector::Dist(From, To) > 80.0)
	{
		H = FHold();
		return;
	}
	FAnimalBody::Tie(Lower, From, *H.Part, To, 500.f, 24.f, 42000.f * Animal->Species->PawGrip * StrengthOf(Paw));
}

void FGrabSystem::ReleaseAll()
{
	Holds[0] = Holds[1] = FHold();
	Haul = Strain = Squeeze = 0.f;
}

// ---------------------------------------------------------------- the hug

namespace
{
	constexpr float HugReach = 0.62f;  // As long as the arms are out before they have closed on nothing.
	constexpr float HugOpen = 0.75f;   // And how long that leaves it standing there.
}

bool FGrabSystem::CanHug() const
{
	return Animal->Species->Hug > 0.f;
}

void FGrabSystem::StepHug(float Dt)
{
	const bool bKey = Animal->Command(EAnimalAction::Grab) > 0.5f;
	const bool bAble = Animal->Health.IsConscious() && !Animal->Opponent->Health.bDead && Animal->bControlEnabled;
	HugRest = FMath::Max(0.f, HugRest - Dt);
	bHugAsked = bKey && (bHugAsked || !bWasHug);
	bWasHug = bKey;
	if (!bAble || !bKey)
	{
		HugTime = -1.f;
		Squeeze = 0.f;
		return;
	}
	if (IsHolding())
	{
		HugTime = -1.f;
		bHugAsked = false;
		if (!IsHugging())
		{
			Squeeze = FMath::Max(0.f, Squeeze - Dt * 2.f);
			return;
		}
		// Both arms round it: chest against chest, and tighter with every breath the other one lets out.
		FAnimalSim& Foe = *Animal->Opponent;
		FAnimalBody& Mine = *Animal->Trunk.Last();
		FAnimalBody* Theirs = Foe.Trunk.Last();
		for (FAnimalBody* B : Foe.Trunk) { if (FVector::Dist(B->Com, Mine.Com) < FVector::Dist(Theirs->Com, Mine.Com)) { Theirs = B; } }
		const float Arms = FMath::Min(StrengthOf(0), StrengthOf(1)) * Animal->Health.Muscle();
		Squeeze = FMath::FInterpConstantTo(Squeeze, Arms, Dt, 1.7f);
		const FVector Way = (Mine.Com - Theirs->Com).GetSafeNormal();
		const FVector F = Way * 34000.f * Animal->Species->Hug * Squeeze;
		Theirs->AddForce(F);
		Mine.AddForce(-F);
		NextCrush -= Dt;
		if (Squeeze > 0.45f && NextCrush <= 0.f)
		{
			NextCrush = 0.55f;
			++Crushes;
			Animal->Combat->Squeeze(*Animal, *Arm(Crushes % 2).Lower->Child, *Theirs, Theirs->Com + Way * 12.f, 9.f * Animal->Species->Hug * Squeeze);
		}
		return;
	}
	Squeeze = 0.f;
	if (HugTime < 0.f)
	{
		if (bHugAsked && HugRest <= 0.f && Animal->Balance.IsStanding() && !Animal->Bite.Gripped && !Animal->Leap.bLeaping)
		{
			bHugAsked = false;
			HugTime = 0.f;
			NextCrush = 0.35f;
		}
		return;
	}
	HugTime += Dt;
	if (Animal->FeetPlanted() > 0 && FVector::Dist2D(Animal->Opponent->TorsoCenter(), Animal->TorsoCenter()) < 330.0)
	{
		for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Animal->Forward() * B->Part->Mass * 1500.f * Animal->Health.LegSupport()); }
	}
	if (HugTime > HugReach || !Animal->Balance.IsStanding())
	{
		HugTime = -1.f;
		HugRest = HugOpen;
		MissedAt = Animal->Clock;
		Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.55f);
		Animal->Emit(EFightEvent::Whiffed, Arm(1).Lower->Child->Tip());
		Animal->Events->Last().Speed = 900.f;
	}
}

FVector FGrabSystem::HugAt(int32 Paw) const
{
	const FAnimalBody& Chest = *Animal->Opponent->Trunk.Last();
	float Thick = 25.f;
	for (int32 i = 0; i < Chest.Part->NumSolid(); ++i) { Thick = FMath::Max(Thick, Chest.Part->Solid(i).Radius); }
	return Chest.Com + Animal->Forward() * (Thick * 0.75f) + Animal->Rightward() * (Paw == 1 ? 1.f : -1.f) * (Thick * 0.8f) + FVector(0, 0, Thick * 0.85f);
}

void FGrabSystem::PoseHug()
{
	if (HugTime < 0.f && !IsHolding())
	{
		return;
	}
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		FJointMotor& Shoulder = *Animal->Limbs[2 + Paw].Upper;
		FJointMotor& Elbow = *Animal->Limbs[2 + Paw].Lower;
		const float Side = Paw == 1 ? 1.f : -1.f;
		const FVector At = Holds[Paw].Part ? Holds[Paw].Part->ToWorld(Holds[Paw].Spot) - Animal->Forward() * 20.f * Squeeze : HugAt(Paw) + FVector(0, 0, HugTime < 0.24f ? 30.f : 0.f);
		PutClaws(Paw, At);
		// Wide open first, then round them.
		const FVector To = At - Shoulder.Child->Frame.GetLocation();
		const float Straight = FMath::Clamp(FMath::Atan2(float(To | Animal->Rightward()), FMath::Max<float>(To | Animal->Forward(), 45.f)), -0.5f, 0.5f);
		Shoulder.SideTarget = Holds[Paw].Part ? Straight - Side * 0.25f * Squeeze : HugTime < 0.2f ? Side * 0.55f : Straight;
		Shoulder.bDriven = Elbow.bDriven = true;
		Shoulder.Effort = Elbow.Effort = 1.f;
		Shoulder.Snap = Elbow.Snap = 3.f;
		Shoulder.Surge = Elbow.Surge = 1.3f;
	}
}

// ---------------------------------------------------------------- hooks

namespace
{
	constexpr float LiftTime = 0.17f;   // Paws up and out, claws coming out of their sheaths.
	constexpr float RakeTime = 0.50f;   // Then down and in: this is when a hook goes in.
	constexpr float ReachRest = 0.55f;  // A reach that closed on air leaves it standing there.
	constexpr float HookForce = 74000.f;
	constexpr float TearGap = 34.f;     // Claw to wound, cm: beyond this the skin has given way.
}

bool FGrabSystem::HasHooks() const
{
	return Animal->Species->ClawHook > 0.f;
}

/** Whatever is worth having hold of and close enough to have: neck and shoulders if they can be
    reached, or else what stands in front of them. A place on the skin that faces the lion. */
FVector FGrabSystem::Mark() const
{
	const FVector Here = (Arm(0).Upper->Child->Frame.GetLocation() + Arm(1).Upper->Child->Frame.GetLocation()) * 0.5;
	FVector Best = Animal->Opponent->Trunk.Last()->Com;
	float Most = -1e9f;
	for (const FAnimalBody& B : Animal->Opponent->Bodies)
	{
		const EAnimalGroup G = B.Part->Group;
		if (G == EAnimalGroup::Jaw || G == EAnimalGroup::Tail || (B.IsLimb() && B.bHasEnd))
		{
			continue;
		}
		for (int32 i = 0; i < B.Part->NumSolid(); ++i)
		{
			const FAnimalShape& S = B.Part->Solid(i);
			const FVector Core = FMath::ClosestPointOnSegment(Here, B.ToWorld(S.From), B.ToWorld(S.To));
			const FVector Skin = Core + (Here - Core).GetSafeNormal() * S.Radius;
			const float Far = FVector::Dist(Skin, Here);
			const float Worth = (G == EAnimalGroup::Neck ? 0.5f : B.Part->Bone == Animal->Opponent->Trunk.Last()->Part->Bone ? 0.55f : B.IsLimb() ? 0.35f : G == EAnimalGroup::Head ? 0.15f : 0.4f)
				- FMath::Max(0.f, Far - 118.f) / 45.f - Far / 500.f;
			if (Worth > Most)
			{
				Most = Worth;
				Best = Skin;
			}
		}
	}
	return Best + FVector(0, 0, 8);
}

float FGrabSystem::Rise() const
{
	if (CanHug() && Animal->Opponent && Animal->Balance.IsStanding() && (HugTime >= 0.f || IsHolding()))
	{
		// Up to their shoulders and no higher: over a tiger's back it has to bend.
		return Animal->Opponent->Balance.IsStanding() ? FMath::GetMappedRangeValueClamped(FVector2f(75.f, 135.f), FVector2f(-0.36f, -0.62f), float(Animal->Opponent->Trunk.Last()->Com.Z)) : -0.15f;
	}
	if (!HasHooks() || !Animal->Opponent || !Animal->Balance.IsStanding())
	{
		return 0.f;
	}
	const bool bReaching = ReachTime[0] >= 0.f || ReachTime[1] >= 0.f;
	if (!bReaching && !(IsHolding() && Animal->Opponent->Balance.IsStanding()))
	{
		return 0.f;
	}
	// Up against somebody tall its own head is in the way, and its paws have further to go: it rears for them.
	double Top = 0.0;
	for (const FAnimalBody* B : Animal->Opponent->Trunk) { Top = FMath::Max(Top, B->Com.Z); }
	return -0.34f - 0.24f * FMath::GetMappedRangeValueClamped(FVector2f(125.f, 175.f), FVector2f(0.f, 1.f), float(Top));
}

FVector FGrabSystem::ClawAt(int32 Paw) const
{
	const FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	const TArray<FAnimalShape>& S = Lower.Part->Shapes;
	return S.Num() > 2 ? Lower.ToWorld((S[2].From + S[2].To) * 0.5) : Lower.Tip();
}

void FGrabSystem::StepHooks(float Dt)
{
	const bool bAble = Animal->Health.IsConscious() && !Animal->Opponent->Health.bDead && Animal->bControlEnabled;
	const bool bWant = bAble && Animal->Command(EAnimalAction::Grab) > 0.5f;
	Strain = 0.f;
	float Best = 0.f;
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		Rest[Paw] = FMath::Max(0.f, Rest[Paw] - Dt);
		// Out when they are wanted, or when the paw is on its way to somebody; otherwise put away.
		const FJointMotor& Shoulder = *Arm(Paw).Upper;
		const bool bOut = bWant || Holds[Paw].Part || (bAble && Shoulder.bDriven);
		Claws[Paw] = FMath::FInterpConstantTo(Claws[Paw], bOut ? 1.f : 0.f, Dt, bOut ? 8.f : 2.5f);
		if (!bWant)
		{
			// Thinking better of it halfway is no cheaper than closing on air.
			if (ReachTime[Paw] >= 0.f) { Rest[Paw] = ReachRest; }
			ReachTime[Paw] = -1.f;
			bReached = false;
			if (Holds[Paw].Part) // Let go on purpose: straight out the way they went in, which still takes a moment.
			{
				Rest[Paw] = FMath::GetMappedRangeValueClamped(FVector2f(0.4f, 2.f), FVector2f(ReachRest, 0.35f), Holds[Paw].Time);
				Holds[Paw] = FHold();
			}
			continue;
		}
		if (Holds[Paw].Part)
		{
			KeepHook(Paw, Dt);
			Best = FMath::Max(Best, Holds[Paw].Part ? Holds[Paw].Depth : 0.f);
			continue;
		}
		if (StrengthOf(Paw) < 0.14f)
		{
			ReachTime[Paw] = -1.f; // The toes do not answer.
			continue;
		}
		if (ReachTime[Paw] < 0.f)
		{
			// The second paw follows the first.
			if (Rest[Paw] <= 0.f && (Animal->Balance.IsStanding() || Animal->Leap.bLeaping || !Animal->Opponent->Balance.IsStanding()) && (Paw == 1 || ReachTime[1] > 0.07f || Holds[1].Part || Rest[1] > 0.f || StrengthOf(1) < 0.14f))
			{
				if (!bReached) { bReached = true; bStruck = false; }
				ReachTime[Paw] = 0.f;
			}
			else { TryHook(Paw); }
			continue;
		}
		ReachTime[Paw] += Dt;
		TryHook(Paw);
		if (!Holds[Paw].Part && ReachTime[Paw] > RakeTime)
		{
			ReachTime[Paw] = -1.f;
			Rest[Paw] = ReachRest;
		}
	}
	// Only when both paws are done with it, and neither has met anything, was it a miss.
	if (bReached && ReachTime[0] < 0.f && ReachTime[1] < 0.f)
	{
		bReached = false;
		if (!bStruck && !IsHolding())
		{
			MissedAt = Animal->Clock;
			Animal->Emit(EFightEvent::Whiffed, Arm(1).Lower->Child->Tip());
			Animal->Events->Last().Speed = 900.f;
			Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, 0.72f);
		}
	}
	Grip = IsHolding() ? Best : 1.f;
	const float Away = (Animal->Command(EAnimalAction::WalkLeft) - Animal->Command(EAnimalAction::WalkRight)) * Animal->Facing();
	Haul = FMath::FInterpConstantTo(Haul, IsHolding() ? FMath::Max(0.f, Away) : 0.f, Dt, 6.f);
	if (IsHolding())
	{
		Wrestle(Dt);
	}
	else
	{
		bFoeStood = Animal->Opponent->Balance.IsStanding();
	}
}

/** A hook goes in where the paw has struck flesh, claws out, on its way down or across. */
void FGrabSystem::TryHook(int32 Paw)
{
	FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	if (Claws[Paw] < 0.55f || Rest[Paw] > 0.f)
	{
		return;
	}
	for (const FBodyContact& C : Lower.Contacts)
	{
		if (C.Other && C.Other->Animal != Animal) { ++Tried[0]; }
		if (!C.Other || C.Other->Animal == Animal || C.Other->Part->Group == EAnimalGroup::Jaw || C.Other->Part->Group == EAnimalGroup::Tail || (C.Tag != EAnimalShapeTag::Claw && C.Tag != EAnimalShapeTag::Paw))
		{
			continue;
		}
		const FVector Slide = Lower.PreVelocityAt(C.Position) - C.Other->PreVelocityAt(C.Position);
		bStruck |= Slide.Size() > Animal->Tuning.MinImpactSpeed;
		const FVector Out = Lower.Tip() - Arm(Paw).Upper->Child->Frame.GetLocation();
		const bool bDrawing = (Slide | Out.GetSafeNormal()) < 340.0; // Not still on its way out: that only pushes.
		// The claws themselves have to be at the skin, whichever bit of the paw got there first.
		FVector Skin = C.Position;
		double Air = 1e9;
		for (int32 i = 0; i < C.Other->Part->NumSolid(); ++i)
		{
			const FAnimalShape& S = C.Other->Part->Solid(i);
			const FVector Core = FMath::ClosestPointOnSegment(ClawAt(Paw), C.Other->ToWorld(S.From), C.Other->ToWorld(S.To));
			const double Gap = FVector::Dist(Core, ClawAt(Paw)) - S.Radius;
			if (Gap < Air) { Air = Gap; Skin = Core + (ClawAt(Paw) - Core).GetSafeNormal() * FMath::Max(0.0, S.Radius - 3.0); }
		}
		const bool bAtTheClaws = Air < 20.0; // With the pad against it they only have to curl that far.
		Tried[1] += Slide.Size() < 45.0;
		Tried[2] += !bDrawing;
		Tried[3] += !bAtTheClaws;
		if (Slide.Size() < 45.0 || !bDrawing || !bAtTheClaws)
		{
			continue;
		}
		// Thick hide over solid bone gives a claw less to get into than loose skin over muscle.
		const float Hide = FMath::GetMappedRangeValueClamped(FVector2f(0.9f, 2.8f), FVector2f(1.f, 0.66f), C.Other->Part->Toughness);
		const float Swing = FMath::GetMappedRangeValueClamped(FVector2f(45.f, 650.f), FVector2f(0.5f, 1.f), float(Slide.Size()));
		const float Depth = Hide * Swing * FMath::Lerp(0.35f, 1.f, StrengthOf(Paw));
		if (Depth < 0.2f)
		{
			continue;
		}
		FHold& H = Holds[Paw];
		H.Part = C.Other;
		H.Spot = C.Other->ToLocal(Skin);
		H.Depth = Depth;
		H.Time = 0.f;
		bStruck = true;
		ReachTime[Paw] = -1.f;
		// The paw stops where the claw went in, and what it went into feels that.
		const float Mu = 1.f / (1.f / Lower.EffectiveMass() + 1.f / C.Other->EffectiveMass());
		const FVector Catch = (Lower.VelocityAt(C.Position) - C.Other->VelocityAt(C.Position)) * Mu * 0.8;
		Lower.AddImpulseAt(-Catch * (Lower.Part->Mass / Lower.EffectiveMass()), C.Position);
		C.Other->AddImpulseAt(Catch * 0.6, C.Position);
		Animal->Emit(EFightEvent::Grabbed, C.Position);
		Animal->Events->Last().Victim = C.Other->Animal->Player;
		Animal->Events->Last().VictimPart = C.Other->Index;
		Animal->Events->Last().Force = Depth;
		Animal->Combat->Puncture(*Animal, Lower, *C.Other, C.Position, 5.f * Depth);
		return;
	}
}

void FGrabSystem::KeepHook(int32 Paw, float Dt)
{
	FHold& H = Holds[Paw];
	FAnimalBody& Lower = *Arm(Paw).Lower->Child;
	const FVector Shoulder = Arm(Paw).Upper->Child->Frame.GetLocation();
	const FVector From = ClawAt(Paw);
	const FVector To = H.Part->ToWorld(H.Spot);
	const float Gap = FVector::Dist(From, To);
	const float Able = StrengthOf(Paw) * Animal->Health.Muscle();
	H.Time += Dt;
	if (Gap > TearGap + (H.Time < 0.2f ? 16.f : 0.f) || Able < 0.08f)
	{
		Worn[7] += 1.f;
		LoseHook(Paw, Gap > TearGap);
		return;
	}
	const float Holding = JointsGive(Paw);
	if (Holding <= 0.f)
	{
		LoseHook(Paw, true);
		return;
	}
	const float Limit = HookForce * Animal->Species->ClawHook * Able * FMath::Lerp(0.35f, 1.f, H.Depth) * Holding;
	const float Pull = FAnimalBody::Tie(Lower, From, *H.Part, To, 640.f, 30.f, Limit);
	Strain = FMath::Max(Strain, FMath::Min(Pull, 1.5f));
	// Which way is it going? Straight off sets the hook; round or over peels it out.
	const FVector Line = (To - Shoulder).GetSafeNormal();
	const FVector Going = H.Part->VelocityAt(To) - Animal->Trunk.Last()->V;
	const float Off = Going | Line;
	const float Across = (Going - Line * Off).Size();
	const float Stretch = Overreach(Paw, To);
	const float Parts[7] = { 0.05f, 0.52f * H.Part->Animal->Struggle, 0.55f * FMath::Clamp(Across / 420.f - 0.35f, 0.f, 1.5f), 1.1f * FMath::Clamp(Pull - 0.85f, 0.f, 1.5f), 0.05f * FMath::Max(0.f, Stretch),
		Arm(Paw).Lower->Numb > 0.02f ? 2.5f : 0.f, !Animal->Balance.IsStanding() && !Animal->Leap.bLeaping ? 0.45f : 0.f }; // No feet under it, no purchase.
	// Towed along faster than it can run, it only hangs there with its feet skidding: that pulls hooks out.
	const float Towed = H.Time > 0.35f && !Animal->Leap.bLeaping ? FMath::Clamp((float(Animal->Trunk[0]->V | Line) - 270.f) / 130.f, 0.f, 1.5f) : 0.f;
	float Loss = 1.0f * Towed + 0.8f * FMath::Max(0.f, 0.5f - StrengthOf(Paw)); // And a broken paw cannot keep its claws bent, even in somebody who stands still.
	for (int32 i = 0; i < 7; ++i)
	{
		Loss += Parts[i];
		Worn[i] += Parts[i] * Dt;
	}
	H.Depth -= Loss * Dt / FMath::Max(0.3f, Animal->Species->ClawHook * FMath::Lerp(0.45f, 1.f, Able));
	if (Off > 40.f && Pull < 0.8f) { H.Depth = FMath::Min(1.f, H.Depth + 0.22f * Dt); }
	if (H.Depth <= 0.f)
	{
		LoseHook(Paw, Pull > 0.7f || Stretch > 0.f);
		return;
	}
	// Four hooks being dragged about in there open the wound they are in.
	H.Part->Animal->Struck(*H.Part, To).ZoneAt(To).Cuts += FMath::Min(Pull, 1.f) * 2.6f * Dt;
	H.Part->Injury.Bleeding += FMath::Min(Pull, 1.f) * 0.05f * Dt * Animal->Species->ClawPower;
}

void FGrabSystem::LoseHook(int32 Paw, bool bTorn)
{
	const FHold H = Holds[Paw];
	Holds[Paw] = FHold();
	Rest[Paw] = 0.75f;
	ReachTime[Paw] = -1.f;
	LostAt = Animal->Clock;
	const FVector At = H.Part->ToWorld(H.Spot);
	Animal->Emit(EFightEvent::LostGrip, At);
	Animal->Events->Last().Victim = H.Part->Animal->Player;
	Animal->Events->Last().VictimPart = H.Part->Index;
	if (bTorn)
	{
		Animal->Combat->Puncture(*Animal, *Arm(Paw).Lower->Child, *H.Part, At, 9.f);
	}
}

void FGrabSystem::Jolt(const FAnimalBody& Struck, float Force)
{
	if (!HasHooks())
	{
		for (int32 Paw = 0; Paw < 2; ++Paw)
		{
			if (Holds[Paw].Part && (&Struck == Arm(Paw).Lower->Child || &Struck == Arm(Paw).Upper->Child)) { Grip -= Force * 0.03f / Animal->Species->PawGrip; }
		}
		return;
	}
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		const bool bThisArm = &Struck == Arm(Paw).Lower->Child || &Struck == Arm(Paw).Upper->Child;
		Holds[Paw].Depth -= Force * (bThisArm ? 0.075f : 0.018f) / Animal->Species->ClawHook;
	}
}

/** With hooks in, everything the lion does with its weight happens to both of them. */
void FGrabSystem::Wrestle(float Dt)
{
	FAnimalSim& Foe = *Animal->Opponent;
	const FVector Way = Animal->TowardOpponent();
	const float Heavy = FMath::Clamp(Animal->Species->TotalMass() / Foe.Species->TotalMass(), 0.3f, 1.4f);
	const bool bFeet = Animal->FeetPlanted() > 0;
	const float Lean = FMath::Clamp(-Animal->Balance.Pitch / 0.8f, 0.f, 1.f);
	float Fwd = (Animal->Command(EAnimalAction::WalkRight) - Animal->Command(EAnimalAction::WalkLeft)) * Animal->Facing();
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		FHold& H = Holds[Paw];
		if (!H.Part)
		{
			continue;
		}
		const FVector At = H.Part->ToWorld(H.Spot);
		// Leverage: the same pull high on the body topples it, down at the feet it only trips.
		const float Lever = FMath::GetMappedRangeValueClamped(FVector2f(35.f, 130.f), FVector2f(0.35f, 1.15f), float(At.Z));
		const float Had = H.Depth * FMath::Lerp(0.4f, 1.f, StrengthOf(Paw)) * JointsGive(Paw);
		if (bFeet && Animal->Balance.IsStanding())
		{
			// Steps in after its own paws rather than hang from them.
			const float Short = FMath::Clamp((Overreach(Paw, At) + 30.f) / 30.f, 0.f, 1.f);
			// Out at the end of its arm it goes in properly, unless they are being taken away from it.
			const float Leaving = FMath::Max(0.f, float((H.Part->VelocityAt(At) - Animal->Trunk.Last()->V) | Way));
			const float Hang = FMath::Clamp(Overreach(Paw, At) / 20.f, 0.f, 1.f) * FMath::Clamp(1.f - Leaving / 150.f, 0.f, 1.f) * (1.f - Haul);
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Way * B->Part->Mass * (700.f * Short + 1500.f * Hang)); }
		}
		if (Haul > 0.05f && bFeet)
		{
			// Back legs and back muscles, through the claw, into them; and the same again into the lion.
			const FVector F = -Way * 45000.f * Haul * Had * Animal->Health.Muscle() * FMath::Lerp(0.3f, 1.f, Animal->Health.LegSupport());
			H.Part->AddForceAt(F, At);
			Animal->Trunk[0]->AddForce(-F * 0.35f);
			Foe.Balance.Shake(Dt * 13.f * Haul * Had * Lever * Heavy * FMath::Clamp(Strain, 0.3f, 1.f));
		}
		if (Lean > 0.2f && Fwd > 0.2f && Foe.Balance.IsStanding())
		{
			// Up on it with both arms and falling forward: half a lion hangs from those hooks.
			const float Coming = FMath::Clamp(0.45f + float(Animal->Trunk.Last()->V | Way) / 260.f, 0.2f, 1.3f);
			const float Weight = Animal->Species->TotalMass() * 980.f * 0.30f * Lean * Had;
			H.Part->AddForceAt((FVector::DownVector + Way * 0.75) * Weight * Coming, At);
			Animal->Trunk.Last()->AddForce(FVector::UpVector * Weight * Coming * 0.8f);
			Foe.Balance.Shake(Dt * 16.f * Lean * Had * Lever * Heavy * Coming);
		}
	}
	const bool bStands = Foe.Balance.IsStanding();
	if (bFoeStood && !bStands && (Haul > 0.2f || Lean > 0.15f || Strain > 0.4f))
	{
		Animal->Emit(EFightEvent::Takedown, Foe.TorsoCenter());
		Animal->Events->Last().Victim = Foe.Player;
		Foe.Balance.DownTimer += 0.25f;
	}
	bFoeStood = bStands;
}

float FGrabSystem::JointsGive(int32 Paw) const
{
	const FHold& H = Holds[Paw];
	const FJointMotor* Theirs = H.Part ? H.Part->Animal->MotorOf(*H.Part) : nullptr;
	const float Gap = FMath::Max3(Arm(Paw).Upper->Separation(), Arm(Paw).Lower->Separation(), Theirs ? Theirs->Separation() : 0.f);
	return FMath::GetMappedRangeValueClamped(FVector2f(1.5f, 7.f), FVector2f(1.f, 0.f), Gap);
}

float FGrabSystem::Overreach(int32 Paw, const FVector& At) const
{
	const FLimb& L = Arm(Paw);
	const FVector Shoulder = L.Upper->Child->Frame.GetLocation();
	return FVector::Dist(At, Shoulder) - (FVector::Dist(Shoulder, L.Lower->Child->Frame.GetLocation()) + FVector::Dist(L.Lower->Child->Frame.GetLocation(), ClawAt(Paw)) + 14.f);
}

void FGrabSystem::PutClaws(int32 Paw, const FVector& At)
{
	FJointMotor& Shoulder = *Animal->Limbs[2 + Paw].Upper;
	FJointMotor& Elbow = *Animal->Limbs[2 + Paw].Lower;
	const FTransform Up = UAnimalSpecies::RestTransform(*Shoulder.Child->Part), Low = UAnimalSpecies::RestTransform(*Elbow.Child->Part);
	const FVector A = Up.InverseTransformPosition(Low.GetLocation()); // Shoulder to elbow.
	const FVector B = Elbow.Child->ToLocal(ClawAt(Paw));              // Elbow to claws.
	const float L1 = A.Size(), L2 = B.Size();
	const FVector BinUp = Up.InverseTransformVectorNoScale(Low.TransformVectorNoScale(B));
	auto Bend = [](const FVector& V) { return FMath::Atan2(float(V.X), float(-V.Z)); }; // Forward of straight down.
	const float AtRest = Bend(BinUp) - Bend(A);
	const float D = FMath::Clamp(float(FVector::Dist(At, Shoulder.Child->Frame.GetLocation())), FMath::Abs(L1 - L2) + 4.f, L1 + L2 - 1.f);
	const float Fold = UE_PI - FMath::Acos(FMath::Clamp((L1 * L1 + L2 * L2 - D * D) / (2.f * L1 * L2), -1.f, 1.f));
	Elbow.Target = FMath::Clamp(AtRest - Fold, Elbow.Lo, Elbow.Hi);
	const float Really = AtRest - Elbow.Target;
	Shoulder.Target = FMath::Clamp(Animal->ShoulderAngleTo(Shoulder, At) + FMath::Atan2(L2 * FMath::Sin(Really), L1 + L2 * FMath::Cos(Really)), Shoulder.Lo, Shoulder.Hi);
}

void FGrabSystem::PoseJoints(float Dt)
{
	if (CanHug() && Animal->Opponent)
	{
		PoseHug();
		return;
	}
	if (!HasHooks() || !Animal->Opponent)
	{
		return;
	}
	const FVector At = Mark();
	for (int32 Paw = 0; Paw < 2; ++Paw)
	{
		FJointMotor& Shoulder = *Animal->Limbs[2 + Paw].Upper;
		FJointMotor& Elbow = *Animal->Limbs[2 + Paw].Lower;
		if (Holds[Paw].Part)
		{
			// The arm stays bent round what it has; hauling folds it.
			const float Own[2] = { Shoulder.Target, Elbow.Target };
			PutClaws(Paw, Holds[Paw].Part->ToWorld(Holds[Paw].Spot) - Animal->Forward() * (4.f + 26.f * Haul) - FVector(0, 0, 3.f + 10.f * Haul));
			if (Shoulder.bDriven) { Shoulder.Target = Own[0]; }
			if (Elbow.bDriven) { Elbow.Target = Own[1]; }
			Shoulder.Effort = Elbow.Effort = 1.f;
			const FVector To = Holds[Paw].Part->ToWorld(Holds[Paw].Spot) - Shoulder.Child->Frame.GetLocation();
			Shoulder.SideTarget = FMath::Clamp(FMath::Atan2(float(To | Animal->Rightward()), FMath::Max<float>(To | Animal->Forward(), 55.f)), -0.5f, 0.5f);
			continue;
		}
		if (ReachTime[Paw] < 0.f || Shoulder.bDriven)
		{
			continue; // The player's own arm keys go first.
		}
		// Up and over, then down through the mark and home again.
		const bool bUp = ReachTime[Paw] < LiftTime;
		const float In = FMath::Clamp((ReachTime[Paw] - LiftTime) / (RakeTime - LiftTime), 0.f, 1.f);
		PutClaws(Paw, bUp ? At + FVector(0, 0, 36) : At + FVector(0, 0, 10.f - 58.f * In) + Animal->Forward() * (16.f - 44.f * In * In));
		const FVector Over = At - Shoulder.Child->Frame.GetLocation();
		Shoulder.SideTarget = FMath::Clamp(FMath::Atan2(float(Over | Animal->Rightward()), FMath::Max<float>(Over | Animal->Forward(), 55.f)), -0.5f, 0.5f);
		Shoulder.bDriven = Elbow.bDriven = true;
		Shoulder.Effort = Elbow.Effort = 1.f;
		Shoulder.Snap = Elbow.Snap = 3.f;
		Shoulder.Surge = Elbow.Surge = 1.3f;
		if (Animal->Balance.IsStanding() && Animal->FeetPlanted() > 0 && FVector::Dist2D(At, Animal->TorsoCenter()) < 330.0)
		{
			for (FAnimalBody* B : Animal->Trunk) // The hind legs put the shoulders behind it.
			{
				B->AddForce(Animal->Forward() * B->Part->Mass * 1500.f * Animal->Health.LegSupport());
			}
		}
	}
}
