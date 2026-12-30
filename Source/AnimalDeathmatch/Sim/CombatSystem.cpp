#include "Sim/CombatSystem.h"
#include "Sim/AnimalDamage.h"
#include "Sim/AnimalSim.h"

namespace
{
	void Add(float& Value, float Amount) { Value = FMath::Min(100.f, Value + Amount); }

	enum ECooldown : uint32 { PairBlow, Rake, GroundBlow };

	/** Fat and hide a hand thick spread a blow. An edge goes straight through, and there is a lot in there to open:
	    against teeth and claws a hippopotamus is no tougher than anybody else, and bleeds more. */
	float Opens(const FAnimalBody& Victim)
	{
		return Victim.Animal->Species->SolidJaw > 0.f ? 1.95f : 1.f;
	}
}

void FCombatSystem::Setup(TArrayView<FAnimalSim* const> InAnimals, TArray<FFightEvent>* InEvents, const FAnimalTuning& InTuning, int32 Seed)
{
	Animals = TArray<FAnimalSim*>(InAnimals);
	Events = InEvents;
	Tuning = InTuning;
	Random.Initialize(Seed);
}

/** True, and starts the wait, if this has not happened in the last few moments. */
bool FCombatSystem::Ready(uint32 Kind, const FAnimalBody* A, const FAnimalBody* B, float Seconds)
{
	auto Id = [](const FAnimalBody* P) -> uint64 { return P ? P->Animal->Player * 256 + P->Index + 1 : 0; };
	const uint64 Key = (uint64(Kind) << 40) | (Id(A) << 20) | Id(B);
	if (Cooldowns.Contains(Key))
	{
		return false;
	}
	Cooldowns.Add(Key, Seconds);
	return true;
}

FCombatSystem::FBlow FCombatSystem::Begin(EFightEvent Type, FAnimalSim* Attacker, FAnimalBody* AttackerPart, FAnimalBody& Victim, const FVector& Position, const FVector& Direction) const
{
	FBlow B;
	B.Attacker = Attacker;
	B.AttackerPart = AttackerPart;
	B.Victim = &Victim;
	B.Zone = &Victim.ZoneAt(Position);
	B.Event.Type = Type;
	B.Event.Attacker = Attacker ? Attacker->Player : INDEX_NONE;
	B.Event.AttackerPart = AttackerPart ? AttackerPart->Index : INDEX_NONE;
	B.Event.Victim = Victim.Animal->Player;
	B.Event.VictimPart = Victim.Index;
	B.Event.Zone = B.Zone->Id;
	B.Event.Position = Position;
	B.Event.Direction = Direction;
	B.Event.Local = Victim.ToLocal(Position);
	B.Event.LocalDirection = Victim.Frame.InverseTransformVectorNoScale(Direction);
	B.Event.bJointZone = B.Zone != &Victim.Injury.Main();
	B.Event.Time = Victim.Animal->Clock;
	return B;
}

void FCombatSystem::Finish(const FBlow& B)
{
	Events->Add(B.Event);
}

void FCombatSystem::Step(float Dt)
{
	for (auto It = Cooldowns.CreateIterator(); It; ++It)
	{
		It->Value -= Dt;
		if (It->Value <= 0.f)
		{
			It.RemoveCurrent();
		}
	}
	if (!bActive || Animals.IsEmpty())
	{
		return;
	}
	// Both animals report a shared contact; the first one's word is enough.
	for (FAnimalBody& Body : Animals[0]->Bodies)
	{
		for (const FBodyContact& C : Body.Contacts)
		{
			if (C.Other)
			{
				ResolveContact(Body, C);
			}
		}
	}
	for (FAnimalSim* A : Animals)
	{
		TrackSwings(*A, Dt);
		CheckPounce(*A);
		for (FAnimalBody& Body : A->Bodies)
		{
			for (const FBodyContact& C : Body.Contacts)
			{
				if (!C.Other)
				{
					ResolveGround(Body, C);
				}
			}
		}
	}
}

void FCombatSystem::ResolveContact(FAnimalBody& A, const FBodyContact& C)
{
	FAnimalBody& B = *C.Other;
	const FVector N = -C.Normal; // Runs from A into B.
	const FVector Va = (C.Via ? *C.Via : A).PreVelocityAt(C.Position);
	const FVector Vb = (C.OtherVia ? *C.OtherVia : B).PreVelocityAt(C.Position);
	const float PushA = FMath::Max(0.0, Va | N);
	const float PushB = FMath::Max(0.0, -(Vb | N));
	const float Closing = (Va - Vb) | N;
	TrySlash(A, B, C.Tag, C.Position, Va - Vb);
	TrySlash(B, A, C.OtherTag, C.Position, Vb - Va);
	if (Closing < Tuning.MinImpactSpeed || PushA + PushB <= 0.f)
	{
		return;
	}
	// A kick is the soles arriving, not a shin brushing past on the way there.
	// It can still be hit itself, legs and all.
	auto Brushes = [Closing](const FAnimalBody& K) { return K.Animal->Boxer.IsKicking() && K.Part->Group == EAnimalGroup::Leg && (!K.bHasEnd || Closing < 520.f); };
	const float Raw = AnimalDamage::ImpactForce(A.EffectiveMass() + Braced(B, A), B.EffectiveMass() + Braced(A, B), Closing);
	// Whoever was moving into the hit is the one throwing it.
	const float ShareA = PushA / (PushA + PushB);
	const bool bA = ShareA > 0.25f && !Brushes(A), bB = ShareA < 0.75f && !Brushes(B);
	if (Raw < Tuning.MinImpactForce || (!bA && !bB) || !Ready(PairBlow, &A, &B, Tuning.HitCooldown))
	{
		return;
	}
	if (bA)
	{
		DeliverBlunt(A, B, C.Position, N, Closing, Raw * ShareA, Va);
	}
	if (bB)
	{
		DeliverBlunt(B, A, C.Position, -N, Closing, Raw * (1.f - ShareA), Vb);
	}
}

void FCombatSystem::DeliverBlunt(FAnimalBody& Att, FAnimalBody& Touched, const FVector& Position, const FVector& Direction, float Speed, float Raw, const FVector& Velocity)
{
	const UAnimalSpecies& S = *Att.Animal->Species;
	FAnimalBody& Vic = Touched.Animal->Struck(Touched, Position);
	if (!Att.Animal->Health.IsConscious() || Vic.Animal->Health.bDead)
	{
		return;
	}
	FBlow B = Begin(EFightEvent::Blunt, Att.Animal, &Att, Vic, Position, Direction);
	FFightEvent& E = B.Event;
	E.Speed = Speed;
	E.Force = Raw * Att.Part->Weapon * S.BluntPower * Behind(Att, Position);
	if (Att.Part->Group == EAnimalGroup::Arm && Velocity.Z < -320.0 && -Velocity.Z > Velocity.Size2D() * 0.6)
	{
		E.bOverhand = true;
		E.Force *= S.OverhandBonus;
	}
	FBoxerController& Boxer = Att.Animal->Boxer;
	const bool bLeg = Att.Animal->Legs.IsDriving(Att);
	const bool bKick = (Boxer.IsKicking() && Att.Part->Group == EAnimalGroup::Leg) || (bLeg && Att.Animal->Legs.GetKind() == FLegStrike::EKind::Kick);
	if (bLeg)
	{
		E.Force *= S.LegKick * (Att.Animal->Legs.HasLanded() ? 0.4f : 1.f);
	}
	else if (bKick)
	{
		// Both legs, the back and the tail are behind it, not just a shin.
		E.Force *= S.KickPower * (Boxer.bLanded ? 0.45f : 1.f);
	}
	// One charge, one swing of the head: snout, jaw and brow arriving together are still one blow.
	E.Force *= Att.Animal->Bulk.ShareLeft(Att, E.Force);
	if (E.Force < Tuning.MinImpactForce)
	{
		return;
	}
	if (E.Force > 4.5f) // A graze on the way in does not use a kick up, and does not save a miss either.
	{
		if (bLeg) { Att.Animal->Legs.Land(); }
		else if (bKick) { Boxer.bLanded = true; }
	}
	E.Damage = AnimalDamage::BluntDamage(E.Force, *Vic.Part, Vic.Injury, Tuning);
	if (Vic.Animal->Species->SolidJaw > 0.f && Vic.Part->Group == EAnimalGroup::Torso)
	{
		E.Damage *= 0.5f; // A barrel of fat behind two fingers of hide swallows a punch. Teeth and claws go through it like through anybody's.
	}
	if (bKick)
	{
		Vic.Animal->Balance.Shake(E.Force * 0.75f);
		for (FAnimalBody* T : Vic.Animal->Trunk)
		{
			T->AddImpulse((Direction + FVector(0, 0, 0.18)) * FMath::Min(E.Force, 16.f) * 270.f * Tuning.Knockback / Vic.Animal->Trunk.Num());
		}
	}
	StrainBone(B, E.Force * S.FracturePower * Random.FRandRange(0.88f, 1.12f));
	if (Att.Part->Group == EAnimalGroup::Tail) // A tail takes the legs out from under you.
	{
		Vic.Animal->Balance.Shake(E.Force * 2.6f + 1.5f);
	}
	MarkSwingHit(Att);
	Wound(B);
	const FVector Shove = Direction * E.Force * 260.f * Tuning.Knockback;
	Touched.AddImpulseAt(Shove, Position);
	Vic.Animal->Trunk.Last()->AddImpulse(Shove * 0.8f);
	Jar(Att, Position, E.Force);
	Vic.Animal->Paws.Jolt(Vic, E.Force);
	Vic.Animal->Bite.Jolt(Vic, E.Force);
	if (Att.Animal->Bulk.IsCharging() && (!Att.IsLimb() || Att.Animal->Bulk.IsSlamming()))
	{
		// It does not stop at the skin: the rest of it is still arriving.
		const float Heavy = FMath::Clamp(Att.Animal->Species->TotalMass() / Vic.Animal->Species->TotalMass(), 0.5f, 1.5f);
		Vic.Animal->Balance.Shake(E.Force * 0.35f * Heavy);
		const FVector Carry = (FVector(Direction.X, Direction.Y, 0).GetSafeNormal() + FVector(0, 0, 0.16)) * FMath::Min(E.Force, 18.f) * 330.f * Tuning.Knockback;
		for (FAnimalBody* T : Vic.Animal->Trunk) { T->AddImpulse(Carry / Vic.Animal->Trunk.Num()); }
		for (FAnimalBody* T : Att.Animal->Trunk) { T->AddImpulse(-Carry * 0.8f / Att.Animal->Trunk.Num()); }
	}
	else if ((Att.Animal->Bulk.IsSweeping() || Att.Animal->Beak.IsSweeping()) && (Att.Part->Group == EAnimalGroup::Head || Att.Part->Group == EAnimalGroup::Jaw))
	{
		Vic.Animal->Balance.Shake(E.Force * 0.6f);
		Vic.Animal->Trunk.Last()->AddImpulse(FVector(Velocity.X, Velocity.Y, 0).GetSafeNormal() * FMath::Min(E.Force, 16.f) * 300.f * Tuning.Knockback);
	}
	Att.Animal->Bulk.Struck(Att, E.Force);
	Att.Animal->Beak.Struck(Att, Touched, Position, E.Force);
	Vic.Animal->Flight.Struck(Vic, E.Force);
	Finish(B);
}

/** A head that is slapped gives way. One that a whole hippopotamus runs into has nowhere to go:
    its body is in the way, or the ground is. That much more of the blow stays in it. */
float FCombatSystem::Braced(const FAnimalBody& Att, const FAnimalBody& Vic) const
{
	const FBulkController& Bulk = Att.Animal->Bulk;
	const bool bHead = Att.Part->Group == EAnimalGroup::Head || Att.Part->Group == EAnimalGroup::Jaw;
	float Share = 0.f;
	if (Bulk.IsCharging() && !Att.IsLimb()) { Share = 0.58f; }
	else if (Bulk.IsSweeping() && bHead) { Share = 0.20f; }
	else if ((Bulk.IsStomping() || Bulk.IsSlamming()) && Att.Part->Group == EAnimalGroup::Arm) { Share = Vic.Com.Z < 75.0 ? 0.45f : 0.2f; } // Between the foot and the ground there is nowhere to go at all.
	return Share * Vic.Animal->Species->TotalMass();
}

/** How much of a blow gets behind it, given what is wrong with the limb that
    throws it. A fist on a broken wrist folds instead of landing. */
float FCombatSystem::Behind(FAnimalBody& Att, const FVector& At) const
{
	float K = Att.ZoneAt(At).Force();
	if (Att.IsLimb())
	{
		K = FMath::Min(K, Att.Injury.Main().Force());
		if (Att.Parent && Att.Parent->IsLimb())
		{
			K *= FMath::Lerp(0.45f, 1.f, Att.Parent->Injury.Strength());
		}
	}
	return FMath::Lerp(0.16f, 1.f, K);
}

/** Hitting something with a ruined paw hurts the paw. */
void FCombatSystem::Jar(FAnimalBody& Att, const FVector& At, float Force)
{
	FZoneInjury& Z = Att.ZoneAt(At);
	if (!Att.IsLimb() || Z.Stage() < EInjuryStage::Moderate)
	{
		return;
	}
	Add(Z.Trauma, Force * 0.8f * Z.Severity() * 0.01f);
	Att.Animal->Flinch(Att, 0.10f + Force * 0.02f);
}

/** Breaks the bone, or brings it closer to breaking. */
void FCombatSystem::StrainBone(FBlow& B, float Force)
{
	FZoneInjury& Z = *B.Zone;
	B.Event.Fracture = AnimalDamage::FractureFrom(Force, *B.Victim->Part, B.Victim->Injury, Tuning, Z);
	if (B.Event.Fracture != EFracture::None)
	{
		return;
	}
	Z.Stress += AnimalDamage::BoneStress(Force, *B.Victim->Part, Tuning, Z);
	if (Z.Stress >= 100.f)
	{
		Z.Stress = 45.f;
		if (Z.Fracture != EFracture::Shattered)
		{
			B.Event.Fracture = Z.Fracture == EFracture::None ? EFracture::Broken : EFracture::Shattered;
		}
	}
}

void FCombatSystem::TrySlash(FAnimalBody& Att, FAnimalBody& Touched, EAnimalShapeTag Tag, const FVector& Position, const FVector& Relative)
{
	if (Tag != EAnimalShapeTag::Claw && Tag != EAnimalShapeTag::Paw)
	{
		return;
	}
	FAnimalBody& Vic = Touched.Animal->Struck(Touched, Position);
	const float Power = Att.Animal->Species->ClawPower;
	const float Speed = Relative.Size();
	if (Power <= 0.f || !Att.Animal->Health.IsConscious() || Vic.Animal->Health.bDead || Speed < Tuning.MinImpactSpeed * 1.25f)
	{
		return;
	}
	// The rake has to come from the paw, not from the victim running past it.
	if (Att.PreVelocityAt(Position).Size() < Tuning.MinImpactSpeed * 0.9f || !Ready(Rake, &Att, &Vic, Tuning.HitCooldown * 1.45f))
	{
		return;
	}
	FBlow B = Begin(EFightEvent::Slash, Att.Animal, &Att, Vic, Position, Relative.GetSafeNormal());
	FFightEvent& E = B.Event;
	E.Speed = Speed;
	E.Force = AnimalDamage::ImpactForce(Att.EffectiveMass(), Vic.EffectiveMass(), Speed) * Behind(Att, Position) * (Tag == EAnimalShapeTag::Paw ? 0.7f : 1.f);
	E.Damage = AnimalDamage::SlashDepth(E.Force, Power, *Vic.Part, Vic.Injury, Tuning) * Opens(Vic);
	if (-Relative.Z > Speed * 0.6f) // Raking downward puts the whole shoulder into it.
	{
		E.Damage *= 1.35f;
	}
	MarkSwingHit(Att);
	Add(B.Zone->Cuts, E.Damage);
	if (B.Zone->Cuts > 45.f) // Claws in an open wound start taking meat.
	{
		Add(B.Zone->Flesh, E.Damage * 0.35f);
	}
	Vic.Injury.Bleeding += AnimalDamage::BleedFromCut(E.Damage, *Vic.Part);
	Vic.Injury.AddWound(EWoundKind::Scratch, Vic.ToLocal(Position), Vic.Frame.InverseTransformVectorNoScale(E.Direction), FMath::Clamp(0.75f + E.Damage / 26.f, 0.8f, 1.7f));
	Vic.Animal->Balance.Shake(E.Force * 0.3f);
	Vic.Animal->Flinch(Vic, 0.05f + E.Damage * 0.004f);
	Vic.Animal->Health.CheckFatal(Vic);
	Finish(B);
}

/** A fast paw that touches nobody has to read as a miss. */
void FCombatSystem::TrackSwings(FAnimalSim& Animal, float Dt)
{
	for (int32 i = 0; i < 2; ++i)
	{
		FSwing& S = Swings[Animal.Player][i];
		S.Rest = FMath::Max(0.f, S.Rest - Dt);
		if (!Animal.Health.IsConscious() || !Animal.bControlEnabled || Animal.Run.CanRun() || (Animal.Paws.CanHug() && (Animal.Paws.IsOpeningArms() || Animal.Paws.IsHugging() || Animal.Paws.IsSpent()))) // Arms that close are no swing. A wolf's front feet run. They never swing at anybody.
		{
			S = FSwing();
			continue;
		}
		const FLimb& L = Animal.Limbs[2 + i];
		const FAnimalBody& Paw = *L.Lower->Child;
		const FVector V = Paw.VelocityAt(Paw.Tip()) - Animal.Trunk.Last()->V;
		const float Speed = V.Size();
		if (!S.bOn)
		{
			if (Speed > 850.f)
			{
				S.bOn = true;
				S.bHit = S.bMeant = false;
				S.Time = 0.f;
				S.Peak = V;
			}
			continue;
		}
		S.Time += Dt;
		// Only the strike counts; winding up is not a miss.
		S.bMeant |= L.Upper->bDriven && L.Upper->Target > L.Upper->Angle + 0.15f;
		if (V.SizeSquared() > S.Peak.SizeSquared())
		{
			S.Peak = V;
		}
		if (Speed < 400.f || S.Time > 0.7f)
		{
			if (!S.bHit && S.bMeant && S.Rest <= 0.f)
			{
				Animal.Emit(EFightEvent::Whiffed, Paw.Tip());
				Events->Last().Speed = S.Peak.Size();
			}
			S.bOn = false;
		}
	}
}

void FCombatSystem::MarkSwingHit(const FAnimalBody& Part)
{
	for (int32 i = 0; i < 2; ++i)
	{
		const FLimb& L = Part.Animal->Limbs[2 + i];
		Swings[Part.Animal->Player][i].Rest = 0.45f;
		if (&Part == L.Lower->Child || &Part == L.Upper->Child)
		{
			Swings[Part.Animal->Player][i].bHit = true;
		}
	}
}

/** The first touch of a leap: momentum of the whole animal, felt in the feet. */
void FCombatSystem::CheckPounce(FAnimalSim& Animal)
{
	if (!Animal.Leap.bLeaping || Animal.Leap.bConnected || !Animal.Health.IsConscious())
	{
		return;
	}
	for (FAnimalBody& Body : Animal.Bodies)
	{
		for (const FBodyContact& C : Body.Contacts)
		{
			if (C.Other)
			{
				LandPounce(Animal, *C.Other, C.Position, Body.PreVelocityAt(C.Position) - C.Other->PreVelocityAt(C.Position));
				return;
			}
		}
	}
}

void FCombatSystem::LandPounce(FAnimalSim& Animal, FAnimalBody& On, const FVector& At, const FVector& Relative)
{
	Animal.Leap.bConnected = true;
	const float Speed = Relative.Size();
	if (Speed < Tuning.MinImpactSpeed)
	{
		return;
	}
	FAnimalSim& Foe = *On.Animal;
	const float Theirs = Foe.Species->TotalMass();
	const float Force = AnimalDamage::ImpactForce(Animal.Species->TotalMass(), Theirs, Speed);
	Foe.Balance.Shake(Force * 0.62f * 57.f / Theirs);
	const FVector Shove = Relative.GetSafeNormal() * Force * 420.f * Tuning.Knockback;
	Foe.Trunk.Last()->AddImpulse(Shove * 0.6f);
	Foe.Trunk[0]->AddImpulse(Shove * 0.3f);
	FBlow B = Begin(EFightEvent::Pounced, &Animal, nullptr, On, At, Relative.GetSafeNormal());
	B.Event.Force = Force;
	B.Event.Speed = Speed;
	Finish(B);
}

void FCombatSystem::ResolveGround(FAnimalBody& Touched, const FBodyContact& C)
{
	FAnimalBody& Body = Touched.Animal->Struck(Touched, C.Position);
	FAnimalSim& Animal = *Body.Animal;
	if (Animal.Health.bDead)
	{
		return;
	}
	float Closing = -(Body.PreVelocityAt(C.Position) | C.Normal);
	const bool bLimb = Body.IsLimb();
	if (bLimb)
	{
		// Paws are made to meet the ground, and to be swung at it. What breaks
		// them is the whole animal coming down on top: count the trunk's fall.
		if (Animal.Leap.bLeaping)
		{
			return;
		}
		float Falling = 0.f;
		for (const FAnimalBody* T : Animal.Trunk)
		{
			Falling = FMath::Max<float>(Falling, -(T->PreV | C.Normal));
		}
		Closing = FMath::Min(Closing, Falling);
	}
	const bool bDropped = Animal.Clock < Animal.DroppedUntil;
	if (Closing < Tuning.MinImpactSpeed * (bDropped ? 1.f : bLimb ? 1.35f : 1.5f) || !Ready(GroundBlow, &Body, nullptr, 0.5f))
	{
		return;
	}
	FBlow B = Begin(EFightEvent::Ground, nullptr, nullptr, Body, C.Position, -C.Normal);
	FFightEvent& E = B.Event;
	E.Speed = Closing;
	E.Force = Body.EffectiveMass() * Closing / 1000.f * Tuning.GroundDamage * (bLimb ? 2.2f : 1.f);
	if (bDropped) // All of it comes down on this one place.
	{
		E.Force = Animal.Species->TotalMass() * (Animal.bDropPaid ? 0.18f : 0.55f) * Closing / 1000.f * Tuning.GroundDamage;
		Animal.bDropPaid = true;
		Animal.DroppedUntil = FMath::Min(Animal.DroppedUntil, Animal.Clock + 0.5f);
	}
	if (E.Force < Tuning.MinImpactForce)
	{
		return;
	}
	E.Damage = AnimalDamage::BluntDamage(E.Force, *Body.Part, Body.Injury, Tuning) * (bDropped ? 2.f : 0.5f);
	if (bLimb) // The whole weight of the animal comes down on that bone.
	{
		StrainBone(B, E.Force * 1.6f);
	}
	Wound(B, 0.45f);
	Finish(B);
}

/** Trauma, fractures, brain and balance: shared by everything that hits. */
void FCombatSystem::Wound(FBlow& B, float Brain)
{
	FAnimalBody& Vic = *B.Victim;
	FAnimalSim& Animal = *Vic.Animal;
	FFightEvent& E = B.Event;
	Add(B.Zone->Trauma, E.Damage);
	const FVector Local = Vic.ToLocal(E.Position);
	const FVector Into = Vic.Frame.InverseTransformVectorNoScale(E.Direction);
	if (E.Damage > 3.f)
	{
		Vic.Injury.AddWound(EWoundKind::Bruise, Local, Into, FMath::Clamp(0.6f + E.Damage / 30.f, 0.6f, 1.6f));
	}
	if (E.Fracture != EFracture::None)
	{
		B.Zone->Fracture = E.Fracture;
		Add(B.Zone->Trauma, (E.Fracture == EFracture::Broken ? 14.f : 26.f) * (Vic.IsLimb() ? 1.f : 0.7f));
		Vic.Injury.AddWound(EWoundKind::Fracture, Local, Into, 1.f);
		if (E.Fracture == EFracture::Shattered)
		{
			Vic.Injury.Bleeding += 0.5f;
		}
	}
	const float Share = AnimalDamage::BrainShare(*Vic.Part);
	if (Share > 0.f)
	{
		Animal.Health.RattleBrain(E.Force * Share * Brain);
	}
	if (E.Type != EFightEvent::Ground)
	{
		// Jaws that close from above and below hold somebody up as much as they push him over.
		const bool bClamped = E.Type == EFightEvent::Bite && B.Attacker && B.Attacker->Species->SolidJaw > 0.f;
		// And its shoulder brushing past is only a shoulder: what throws people over is a charge, a swing or a stamp.
		const FBulkController* Bulk = B.Attacker && B.Attacker->Bulk.CanCharge() ? &B.Attacker->Bulk : nullptr;
		const bool bIdle = Bulk && !Bulk->IsCharging() && !Bulk->IsSweeping() && !Bulk->IsStomping();
		Animal.Balance.Shake(E.Force * (bClamped ? 0.3f : bIdle ? 0.5f : 1.f));
	}
	Animal.Flinch(Vic, 0.04f + E.Damage * 0.006f + (E.Fracture != EFracture::None ? 0.35f : 0.f));
	Animal.Health.CheckFatal(Vic);
}

void FCombatSystem::Bite(FAnimalSim& Biter, FAnimalBody& Touched, const FVector& Point, float Force)
{
	FAnimalBody& Victim = Touched.Animal->Struck(Touched, Point);
	if (!bActive)
	{
		return;
	}
	if (Biter.Leap.bLeaping && !Biter.Leap.bConnected) // Teeth first is still a pounce.
	{
		LandPounce(Biter, Victim, Point, Biter.Head->PreVelocityAt(Point) - Victim.PreVelocityAt(Point));
	}
	FBlow B = Begin(EFightEvent::Bite, &Biter, Biter.Head, Victim, Point, Biter.Forward());
	FFightEvent& E = B.Event;
	E.Force = Force * Tuning.BiteDamage;
	E.Speed = Force * 100.f;
	E.Damage = E.Force * 2.4f / Victim.Part->Toughness * AnimalDamage::Vulnerability(Victim.Injury, Tuning) * Opens(Victim);
	// A mouth that wide crushes and bruises over a whole flank; it does not cut out a mouthful or snap one bone.
	const float Keen = Biter.Species->SolidJaw > 0.f ? 0.55f : 1.f;
	if (Keen < 1.f && Victim.Part->bVital)
	{
		E.Damage = FMath::Min(E.Damage, 24.f); // As with blunt blows: a neck that is hurt already still takes more than one of these.
	}
	StrainBone(B, E.Force * 0.85f * Keen);
	// Teeth take muscle; it does not come back.
	Add(B.Zone->Flesh, E.Damage * 0.55f * Keen);
	Add(B.Zone->Cuts, E.Damage * 0.28f * Keen);
	// Teeth in an open wound open it further: every bite on the same place bleeds worse.
	const float Reopened = 1.f + (B.Zone->Flesh + B.Zone->Cuts) * 0.012f;
	Victim.Injury.Bleeding += AnimalDamage::BleedFromCut(E.Damage * 0.9f, *Victim.Part) * Biter.Species->BleedPower * (Biter.Species->BleedPower > 1.f ? Reopened : 1.f);
	if (Biter.Species->BleedPower > 1.f)
	{
		Victim.Injury.Deep = FMath::Min(Victim.Injury.Deep + AnimalDamage::BleedFromCut(E.Damage, *Victim.Part) * 0.55f * Reopened, 1.6f);
	}
	Victim.Injury.AddWound(EWoundKind::Bite, Victim.ToLocal(Point), Victim.Frame.InverseTransformVectorNoScale(-Biter.Forward()), 1.f);
	E.Damage *= 0.55f;
	Victim.Animal->Paws.Jolt(Victim, E.Force);
	Victim.Animal->Bite.Jolt(Victim, E.Force);
	Wound(B, 0.35f);
	Finish(B);
}

void FCombatSystem::Grind(FAnimalSim& Biter, FAnimalBody& Victim, const FVector& Point, float Force, bool bTwist)
{
	if (!bActive || Victim.Animal->Health.bDead)
	{
		return;
	}
	FBlow B = Begin(bTwist ? EFightEvent::Wrench : EFightEvent::Crush, &Biter, Biter.Head, Victim, Point, bTwist ? FVector::UpVector : Biter.Forward());
	FFightEvent& E = B.Event;
	E.Force = Force * Tuning.BiteDamage;
	E.Speed = Force * 100.f;
	E.Damage = E.Force * (bTwist ? 2.3f : 1.25f) / Victim.Part->Toughness * AnimalDamage::Vulnerability(Victim.Injury, Tuning) * Opens(Victim);
	StrainBone(B, E.Force * (bTwist ? 1.35f : 0.7f));
	Add(B.Zone->Flesh, E.Damage * (bTwist ? 0.70f : 0.62f));
	Add(B.Zone->Cuts, E.Damage * 0.1f);
	Victim.Injury.Bleeding += AnimalDamage::BleedFromCut(E.Damage * 0.55f, *Victim.Part) * Biter.Species->BleedPower;
	E.Damage *= 0.6f;
	Wound(B, 0.3f);
	Finish(B);
}

void FCombatSystem::Puncture(FAnimalSim& By, FAnimalBody& Paw, FAnimalBody& Touched, const FVector& Point, float Depth)
{
	if (!bActive || Touched.Animal->Health.bDead)
	{
		return;
	}
	FAnimalBody& Victim = Touched.Animal->Struck(Touched, Point);
	FBlow B = Begin(EFightEvent::Slash, &By, &Paw, Victim, Point, (Paw.VelocityAt(Point) - Victim.VelocityAt(Point)).GetSafeNormal(UE_SMALL_NUMBER, -By.Forward()));
	B.Event.Force = 1.5f + Depth * 0.25f;
	B.Event.Damage = Depth * FMath::Max(By.Species->ClawPower, By.Species->Beak) / FMath::Max(0.6f, Victim.Part->Toughness * 0.7f) * Opens(Victim);
	Add(B.Zone->Cuts, B.Event.Damage);
	Add(B.Zone->Flesh, B.Event.Damage * 0.35f);
	Victim.Injury.Bleeding += AnimalDamage::BleedFromCut(B.Event.Damage, *Victim.Part);
	Victim.Injury.AddWound(EWoundKind::Scratch, Victim.ToLocal(Point), Victim.Frame.InverseTransformVectorNoScale(B.Event.Direction), FMath::Clamp(0.7f + Depth / 18.f, 0.8f, 1.5f));
	Victim.Animal->Flinch(Victim, 0.04f);
	Victim.Animal->Health.CheckFatal(Victim);
	MarkSwingHit(Paw);
	Finish(B);
}

void FCombatSystem::Squeeze(FAnimalSim& By, FAnimalBody& Paw, FAnimalBody& Victim, const FVector& Point, float Force)
{
	if (!bActive || Victim.Animal->Health.bDead)
	{
		return;
	}
	FBlow B = Begin(EFightEvent::Blunt, &By, &Paw, Victim, Point, -By.Forward());
	FFightEvent& E = B.Event;
	E.Force = Force;
	E.Speed = Force * 60.f;
	E.Damage = AnimalDamage::BluntDamage(E.Force, *Victim.Part, Victim.Injury, Tuning);
	if (Victim.Animal->Species->SolidJaw > 0.f) { E.Damage *= 0.5f; } // As with fists: it has to get through the barrel first.
	StrainBone(B, E.Force * By.Species->FracturePower * Random.FRandRange(0.88f, 1.12f));
	const float Before = Victim.Animal->Balance.Footing;
	Wound(B);
	Victim.Animal->Balance.Footing = FMath::Max(Victim.Animal->Balance.Footing, Before - 0.12f); // It is held up as much as it is held.
	Finish(B);
}

void FCombatSystem::TearFree(FAnimalSim& Biter, FAnimalBody& Victim, const FVector& Point)
{
	if (!bActive)
	{
		return;
	}
	FBlow B = Begin(EFightEvent::Slash, &Biter, Biter.Head, Victim, Point, -Biter.Forward());
	B.Event.Force = 3.f;
	B.Event.Damage = 5.f;
	Add(B.Zone->Cuts, 2.5f);
	Add(B.Zone->Flesh, 6.f);
	Victim.Injury.Bleeding += AnimalDamage::BleedFromCut(6.5f, *Victim.Part) * Biter.Species->BleedPower;
	Victim.Animal->Health.CheckFatal(Victim);
	Finish(B);
}
