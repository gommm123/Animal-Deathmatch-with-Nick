#include "Sim/LegStrike.h"
#include "Sim/AnimalSim.h"

namespace
{
	constexpr float LoadTime = 0.34f;
	constexpr float LeastDraw = 0.13f;
	constexpr float GoTime[3] = { 0.24f, 0.24f, 0.30f };
	constexpr float BackTime[3] = { 0.34f, 0.26f, 0.16f };
}

bool FLegStrike::CanStrike() const { return Animal->Species->LegKick > 0.f; }

bool FLegStrike::IsDriving(const FAnimalBody& B) const
{
	return Stage == EStage::Going && B.Part->Group == EAnimalGroup::Leg && (Kind == EKind::Rake || &B == Animal->Limbs[Leg].Lower->Child || &B == Animal->Limbs[Leg].Upper->Child);
}

void FLegStrike::Step(float Dt)
{
	if (!CanStrike())
	{
		return;
	}
	const bool bWings = Animal->Species->Wings > 0.f;
	const bool bKey[2] = { !bWings && Animal->Command(EAnimalAction::TailUp) > 0.5f, Animal->Command(EAnimalAction::TailDown) > 0.5f };
	const bool bUp = Animal->Balance.IsStanding() && Animal->Health.IsConscious() && !Animal->Flight.IsAloft();
	Time += Dt;
	if (!bUp)
	{
		Stage = EStage::None;
	}
	for (int32 k = 0; k < 2; ++k) { bAsked[k] = bKey[k] && (bAsked[k] || !bWas[k]); }
	switch (Stage)
	{
	case EStage::None:
		for (int32 k = 0; k < 2 && bUp; ++k)
		{
			if (!bAsked[k] || Animal->Balance.Footing < 0.25f || Animal->Leap.bLeaping || Animal->Bulk.IsCharging() || Animal->Bulk.IsSpent())
			{
				continue;
			}
			Kind = bWings ? EKind::Rake : k == 0 ? EKind::Kick : EKind::Stomp;
			// The better leg does the work, unless they are as good as each other: then the one further back.
			const float Good[2] = { Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Left), Animal->Health.Bearing(EAnimalGroup::Leg, EAnimalSide::Right) };
			const FVector Ahead = Animal->Forward();
			const bool bRightBehind = (Animal->Limbs[1].Lower->Child->Tip() | Ahead) < (Animal->Limbs[0].Lower->Child->Tip() | Ahead);
			// Whichever it is, the other one has to hold everything in the meantime.
			Leg = FMath::Abs(Good[0] - Good[1]) > 0.35f ? (Good[0] > Good[1] ? 1 : 0) : bRightBehind ? 1 : 0;
			Stage = EStage::Drawn;
			Time = Load = 0.f;
			bLanded = bAsked[k] = false;
			break;
		}
		break;
	case EStage::Drawn:
		Load = FMath::Min(1.f, Load + Dt / LoadTime);
		if (Time > LeastDraw && !bKey[Kind == EKind::Kick ? 0 : 1])
		{
			Stage = EStage::Going;
			Time = 0.f;
			if (Kind == EKind::Rake) // Off the ground with both feet, at them.
			{
				const float Legs = FMath::Lerp(0.25f, 1.f, Animal->Health.LegSupport()) * FMath::Lerp(0.6f, 1.f, Load);
				for (FAnimalBody& B : Animal->Bodies) { B.AddImpulse((Animal->Forward() * 460.f + FVector::UpVector * 170.f) * B.Part->Mass * Legs); }
			}
			Animal->Emit(EFightEvent::Kicked);
		}
		else if (Time > 1.1f) // Nobody stands on one leg for ever.
		{
			Stage = EStage::Back;
			Time = 0.f;
		}
		break;
	case EStage::Going:
	{
		const float Legs = FMath::Lerp(0.3f, 1.f, Animal->Limbs[Leg].Upper->Hold);
		if (Kind == EKind::Kick && Animal->Limbs[1 - Leg].Lower->Child->bGrounded)
		{
			// Off the standing leg, hips first.
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(Animal->Forward() * B->Part->Mass * 2300.f * FMath::Lerp(0.6f, 1.f, Load) * Legs); }
		}
		if (Kind == EKind::Stomp)
		{
			// The whole animal comes down on that one foot.
			for (FAnimalBody* B : Animal->Trunk) { B->AddForce(FVector::DownVector * B->Part->Mass * 900.f); }
			Animal->Limbs[Leg].Lower->Child->AddForce(FVector::DownVector * Animal->Limbs[Leg].Lower->Child->Part->Mass * 3800.f * Legs);
		}
		if (Time > GoTime[static_cast<int32>(Kind)])
		{
			Stage = EStage::Back;
			Time = 0.f;
			if (!bLanded && Kind != EKind::Stomp)
			{
				MissedAt = Animal->Clock;
				Animal->Balance.Footing = FMath::Min(Animal->Balance.Footing, Kind == EKind::Kick ? 0.45f : 0.7f);
				Animal->Emit(EFightEvent::Whiffed, Animal->Limbs[Leg].Lower->Child->Tip());
				Animal->Events->Last().Speed = 1100.f;
			}
		}
		break;
	}
	case EStage::Back:
		if (Time > BackTime[static_cast<int32>(Kind)] * (bLanded ? 1.f : 1.5f))
		{
			Stage = EStage::None;
		}
		break;
	}
	bWas[0] = bKey[0];
	bWas[1] = bKey[1];
}

void FLegStrike::PoseJoints()
{
	if (Stage != EStage::Drawn && Stage != EStage::Going)
	{
		return;
	}
	for (int32 i = 0; i < 2; ++i)
	{
		if (i == Leg || (Kind == EKind::Rake && Stage == EStage::Going)) { Pose(i); }
	}
}

void FLegStrike::Pose(int32 Which)
{
	FJointMotor& Hip = *Animal->Limbs[Which].Upper;
	FJointMotor& Knee = *Animal->Limbs[Which].Lower;
	Hip.Effort = Knee.Effort = 1.f;
	Hip.bDriven = Knee.bDriven = true;
	if (Stage == EStage::Drawn)
	{
		const float K = FMath::SmoothStep(0.f, 0.6f, Load);
		Hip.Target = Hip.Lo * (Kind == EKind::Stomp ? 0.62f : 0.50f) * K;
		Knee.Target = Knee.Hi * (Kind == EKind::Stomp ? 0.55f : 0.90f) * K;
		return;
	}
	const float Hard = Animal->Species->LegKick * FMath::Lerp(0.65f, 1.f, Load);
	Hip.Surge = Knee.Surge = 1.f + 1.3f * Hard;
	Hip.Snap = Knee.Snap = 5.f;
	if (Kind == EKind::Stomp)
	{
		Hip.Target = Hip.Lo * 0.10f;
		Knee.Target = 0.f;
		Knee.Child->Backing = Animal->Species->TotalMass() * 0.17f * Hard;
		return;
	}
	// At the height of whatever is standing, or lying, there.
	float Rise = 0.75f;
	if (Animal->Opponent)
	{
		const FAnimalBody* At = Animal->Opponent->Trunk.Last();
		if (Kind == EKind::Rake && FVector::Dist2D(Animal->Opponent->Head->Com, Hip.Child->Com) < FVector::Dist2D(At->Com, Hip.Child->Com) - 20.0) { At = Animal->Opponent->Head; } // Whatever comes first.
		const float There = At->Com.Z - Hip.Child->Frame.GetLocation().Z;
		Rise = FMath::GetMappedRangeValueClamped(FVector2f(-150.f, 20.f), FVector2f(0.38f, 0.98f), There);
	}
	Hip.Target = Hip.Lo * Rise;
	Knee.Target = Knee.Lo * 0.7f;
	Knee.Child->Backing = Animal->Species->TotalMass() * (Kind == EKind::Rake ? 0.16f : 0.27f) * Hard;
}
