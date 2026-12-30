#include "Sim/FightSim.h"
#include "Chaos/ContactModification.h"
#include "Chaos/ParticleHandle.h"
#include "PhysicsProxy/SingleParticlePhysicsProxy.h"

namespace
{
	/** The solver keeps an eye on pairs that are merely close; these are touching. */
	constexpr float TouchGap = 0.75f;
	constexpr float WorldFriction = 1.5f;

	int32 IndexOf(const FAnimalBody& Body, const Chaos::FGeometryParticleHandle* Particle, const Chaos::FPerShapeData* Shape)
	{
		const Chaos::FShapesArray& Shapes = Particle->ShapesArray();
		for (int32 i = 0; i < Shapes.Num() && i < Body.Part->NumSolid(); ++i)
		{
			if (Shapes[i].Get() == Shape)
			{
				return i;
			}
		}
		return INDEX_NONE;
	}

	EAnimalShapeTag TagOf(const FAnimalBody& Body, const Chaos::FGeometryParticleHandle* Particle, const Chaos::FPerShapeData* Shape)
	{
		const int32 i = IndexOf(Body, Particle, Shape);
		return i == INDEX_NONE ? EAnimalShapeTag::Body : Body.Part->Solid(i).Tag;
	}

	bool IsEnd(const FAnimalBody* B) { return B && B != &B->Animal->Bodies[B->Index]; }

	/** The limb a paw belongs to, or the body itself. */
	FAnimalBody* Carrier(FAnimalBody* B) { return B ? &B->Animal->Bodies[B->Index] : nullptr; }

	/** There are two of every paw: the limb's own, and the one that can hang. Only
	    one of them is ever solid. */
	bool IsSpare(const FAnimalBody* B, EAnimalShapeTag Tag)
	{
		if (!B)
		{
			return false;
		}
		const bool bLoose = B->Animal->Bodies[B->Index].LooseEnd != nullptr;
		return IsEnd(B) ? !bLoose : bLoose && (Tag == EAnimalShapeTag::Paw || Tag == EAnimalShapeTag::Foot || Tag == EAnimalShapeTag::Claw || Tag == EAnimalShapeTag::Fist);
	}
}

void FFightSim::Setup(const TArray<FAnimalSetup>& Setups, const FAnimalTuning& Tuning, TSharedRef<FFightMailbox, ESPMode::ThreadSafe> InMailbox, int32 Seed)
{
	Mailbox = InMailbox;
	TArray<FAnimalSim*> All;
	for (int32 i = 0; i < Setups.Num(); ++i)
	{
		const FAnimalSetup& S = Setups[i];
		FAnimalSim& A = *Animals.Add_GetRef(MakeUnique<FAnimalSim>());
		A.Setup(S.Species, Tuning, i, S.Heading);
		A.Events = &Events;
		A.Combat = &Combat;
		for (int32 p = 0; p < A.Bodies.Num(); ++p)
		{
			A.Bodies[p].Proxy = S.Bodies[p];
			A.Bodies[p].PartInBody = S.PartInBody[p];
			if (FJointMotor* M = A.MotorOf(A.Bodies[p]))
			{
				M->Proxy = S.Joints[p];
			}
		}
		for (int32 e = 0; e < A.Ends.Num(); ++e)
		{
			A.Ends[e].Body.Proxy = S.EndBodies[e];
			A.Ends[e].Body.PartInBody = S.EndInBody[e];
			A.Ends[e].Proxy = S.EndJoints[e];
		}
		All.Add(&A);
		MeasureRest(i);
	}
	if (All.Num() == 2)
	{
		All[0]->Opponent = All[1];
		All[1]->Opponent = All[0];
	}
	Combat.Setup(All, &Events, Tuning, Seed);
}

void FFightSim::MeasureRest(int32 Animal)
{
	const UAnimalSpecies& S = *Animals[Animal]->Species;
	auto Up = [&S](int32 i) { return S.FindPart(S.Parts[i].Parent); };
	auto IsTrunk = [&S](int32 i) { return S.Parts[i].Group == EAnimalGroup::Torso; };
	auto IsLimb = [&S](int32 i) { return S.Parts[i].Group == EAnimalGroup::Arm || S.Parts[i].Group == EAnimalGroup::Leg; };
	float LimbSoft = 5.f, HeadSoft = 4.f; // Much deeper, and a limb comes out on the wrong side.
	FParse::Value(FCommandLine::Get(), TEXT("-LimbSoft="), LimbSoft);
	FParse::Value(FCommandLine::Get(), TEXT("-HeadSoft="), HeadSoft);
	float NodGive = 0.2f;
	FParse::Value(FCommandLine::Get(), TEXT("-NodGive="), NodGive);
	// How far flesh gives before something solid says stop. Below zero: these two never meet,
	// they only fold together, like a neck and the shoulders it grows out of.
	auto Give = [&](int32 a, int32 i, int32 b, int32 j) -> float
	{
		const EAnimalGroup A = S.Parts[a].Group, B = S.Parts[b].Group;
		if (A == EAnimalGroup::Neck || B == EAnimalGroup::Neck)
		{
			const int32 o = A == EAnimalGroup::Neck ? b : a;
			if (S.ClawHook > 0.f && (A == EAnimalGroup::Neck ? i >= S.Parts[a].Shapes.Num() : j >= S.Parts[b].Shapes.Num()))
			{
				return -1.f; // The padding round this neck is mane: arms go up through it.
			}
			return IsLimb(o) && !IsTrunk(Up(o)) ? 4.f : -1.f; // Only a fist or a foot.
		}
		if (A == EAnimalGroup::Head || B == EAnimalGroup::Head)
		{
			const bool bHeadFirst = A == EAnimalGroup::Head;
			const int32 o = bHeadFirst ? b : a;
			if (IsTrunk(o) || (IsLimb(o) && IsTrunk(Up(o)))) // A chin on the chest, a cheek on the shoulder: the muzzle, not the skull.
			{
				return S.Parts[bHeadFirst ? a : b].Solid(bHeadFirst ? i : j).Tag == EAnimalShapeTag::Snout ? 6.f : -1.f;
			}
			return HeadSoft;
		}
		if (IsTrunk(a) && IsTrunk(b))
		{
			return -1.f;
		}
		// Two limbs of the same girdle, or a limb's root against the trunk: skin folds.
		if ((IsLimb(a) && IsTrunk(Up(a)) && IsTrunk(b)) || (IsLimb(b) && IsTrunk(Up(b)) && IsTrunk(a)) || (IsLimb(a) && IsLimb(b) && IsTrunk(Up(a)) && IsTrunk(Up(b))))
		{
			return -1.f;
		}
		if ((A == EAnimalGroup::Tail) != (B == EAnimalGroup::Tail))
		{
			const int32 Tail = A == EAnimalGroup::Tail ? a : b, o = A == EAnimalGroup::Tail ? b : a;
			return S.Parts[Up(Tail)].Group == EAnimalGroup::Tail && !IsTrunk(o) ? 4.f : -1.f; // Not its root, and not the rump.
		}
		return A == EAnimalGroup::Tail ? -1.f : LimbSoft;
	};
	// The same animal with its chin tucked in as far as its joints go. Capsules are fatter than
	// the chest they stand for, so how close is too close has to be read off a real nod.
	TArray<FTransform> Rest, Nod;
	for (int32 i = 0; i < S.Parts.Num(); ++i)
	{
		const FAnimalPart& P = S.Parts[i];
		Rest.Add(UAnimalSpecies::RestTransform(P));
		const int32 u = Up(i);
		FTransform T = u == INDEX_NONE ? Rest[i] : Rest[i].GetRelativeTransform(Rest[u]) * Nod[u];
		if (P.Group == EAnimalGroup::Neck || P.Group == EAnimalGroup::Head)
		{
			T.SetRotation(FQuat(FRotator(P.PitchMin, 0, 0)) * T.GetRotation());
		}
		Nod.Add(T);
	}
	for (int32 a = 0; a < S.Parts.Num(); ++a)
	{
		const FTransform& A = Rest[a];
		for (int32 b = a + 1; b < S.Parts.Num(); ++b)
		{
			const FTransform& B = Rest[b];
			auto IsFace = [&S](int32 i) { return S.Parts[i].Group == EAnimalGroup::Head || S.Parts[i].Group == EAnimalGroup::Jaw; };
			const bool bNods = IsFace(a) != IsFace(b);
			for (int32 i = 0; i < S.Parts[a].NumSolid(); ++i)
			{
				for (int32 j = 0; j < S.Parts[b].NumSolid(); ++j)
				{
					const FAnimalShape& P = S.Parts[a].Solid(i);
					const FAnimalShape& Q = S.Parts[b].Solid(j);
					FVector X, Y;
					FMath::SegmentDistToSegmentSafe(A.TransformPosition(P.From), A.TransformPosition(P.To), B.TransformPosition(Q.From), B.TransformPosition(Q.To), X, Y);
					const float Deep = P.Radius + Q.Radius - FVector::Dist(X, Y);
					const float Soft = Give(a, i, b, j);
					// Shapes that share most of their room at rest have no outside to push toward.
					if (Soft >= 0.f && Deep < 0.55f * (P.Radius + Q.Radius))
					{
						float Nodded = 0.f;
						if (bNods)
						{
							FMath::SegmentDistToSegmentSafe(Nod[a].TransformPosition(P.From), Nod[a].TransformPosition(P.To), Nod[b].TransformPosition(Q.From), Nod[b].TransformPosition(Q.To), X, Y);
							Nodded = NodGive * (P.Radius + Q.Radius - FVector::Dist(X, Y));
						}
						Allowed[Animal].Add(PairOf(a, i, b, j), FMath::Max3(Deep, Nodded, 0.f) + Soft);
					}
				}
			}
		}
	}
}

void FFightSim::BreakBone(int32 Animal, FName Bone, int32 Zone, EFracture How)
{
	if (!Animals.IsValidIndex(Animal))
	{
		return;
	}
	FAnimalSim& A = *Animals[Animal];
	const int32 Part = A.Species->FindPart(Bone);
	if (Part == INDEX_NONE)
	{
		return;
	}
	FInjuryState& Injury = A.Bodies[Part].Injury;
	FZoneInjury& Z = Injury.Zones[FMath::Min(Zone, Injury.Zones.Num() - 1)];
	Z.Fracture = How;
	Z.Trauma = FMath::Min(100.f, Z.Trauma + (How == EFracture::Shattered ? 26.f : 14.f));
}

void FFightSim::SetDriver(int32 Animal, int32 Skill, int32 Seed)
{
	if (!Animals.IsValidIndex(Animal))
	{
		return;
	}
	if (Skill < 0)
	{
		Drivers[Animal].Reset();
		return;
	}
	Drivers[Animal] = MakeUnique<FAIDriver>();
	Drivers[Animal]->Setup(Animals[Animal].Get(), Skill, Seed);
}

namespace
{
	/** Adds up what a stretch of code costs. */
	struct FStopwatch
	{
		std::atomic<uint64>& Into;
		const uint64 Began = FPlatformTime::Cycles64();
		~FStopwatch() { Into.fetch_add(FPlatformTime::Cycles64() - Began, std::memory_order_relaxed); }
	};
}

void FFightSim::OnPreSimulate_Internal()
{
	const FStopwatch Watch{ Mailbox->Cycles };
	const float Dt = GetDeltaTime_Internal();
	for (const TUniquePtr<FAnimalSim>& A : Animals)
	{
		if (!A->Read())
		{
			return;
		}
		const FVector Hips = A->Trunk[0]->Frame.GetLocation();
		if (Hips.ContainsNaN() || A->Head->Frame.GetLocation().ContainsNaN() || Hips.SizeSquared() > 5000.0 * 5000.0)
		{
			FScopeLock Guard(&Mailbox->Lock);
			Mailbox->View.bLost = true; // The last sound picture of it stays up.
			return;
		}
	}
	if (!bReady)
	{
		bReady = true;
		for (const TUniquePtr<FAnimalSim>& A : Animals)
		{
			for (FAnimalBody& B : A->Bodies)
			{
				ByParticle.Add(B.Proxy->GetHandle_LowLevel(), &B);
			}
			for (FEndJoint& E : A->Ends)
			{
				ByParticle.Add(E.Body.Proxy->GetHandle_LowLevel(), &E.Body);
			}
		}
	}
	TArray<TFunction<void(FFightSim&)>> Orders;
	{
		FScopeLock Guard(&Mailbox->Lock);
		for (int32 i = 0; i < Animals.Num(); ++i)
		{
			Animals[i]->Commands = Mailbox->Commands[i];
			for (uint64 Taps = Mailbox->Taps[i]; Taps; Taps &= Taps - 1)
			{
				Animals[i]->Commands.Value[FMath::CountTrailingZeros64(Taps)] = 1.f;
			}
			Mailbox->Taps[i] = 0;
			Animals[i]->ScreenRight = Mailbox->ScreenRight;
		}
		Orders = MoveTemp(Mailbox->Orders);
		Mailbox->Orders.Reset();
		if (Mailbox->Script)
		{
			Mailbox->Script(*this, Clock);
		}
	}
	for (const TFunction<void(FFightSim&)>& Order : Orders)
	{
		Order(*this);
	}
	for (const TUniquePtr<FAIDriver>& D : Drivers)
	{
		if (D)
		{
			D->Drive(Dt);
		}
	}
	Clock += Dt;
	++StepCount;
	Combat.Step(Dt);
	for (const TUniquePtr<FAnimalSim>& A : Animals)
	{
		A->Step(Dt);
	}

	for (const TUniquePtr<FAIDriver>& D : Drivers)
	{
		if (D)
		{
			D->Watch(Events);
		}
	}
	FScopeLock Guard(&Mailbox->Lock);
	Mailbox->View.NumAnimals = Animals.Num();
	Mailbox->View.Step = StepCount;
	Mailbox->View.Time = Clock;
	for (int32 i = 0; i < Animals.Num(); ++i)
	{
		Animals[i]->Fill(Mailbox->View.Animals[i]);
	}
	Mailbox->Events.Append(Events);
	Events.Reset();
}

void FFightSim::OnContactModification_Internal(Chaos::FCollisionContactModifier& Modifier)
{
	if (!bReady)
	{
		return;
	}
	const FStopwatch Watch{ Mailbox->Cycles };
	for (const TUniquePtr<FAnimalSim>& A : Animals)
	{
		for (FAnimalBody& B : A->Bodies)
		{
			B.Contacts.Reset();
			B.bGrounded = false;
			B.bPropped = false;
			B.Cushion = FVector::ZeroVector;
			B.Pressed = 0.f;
			if (Chaos::FRigidBodyHandle_Internal* H = B.Proxy->GetPhysicsThreadAPI())
			{
				B.PreV = H->V();
				B.PreW = H->W();
			}
		}
		for (FEndJoint& E : A->Ends)
		{
			if (Chaos::FRigidBodyHandle_Internal* H = E.Body.Proxy->GetPhysicsThreadAPI())
			{
				E.Body.PreV = H->V();
				E.Body.PreW = H->W();
			}
		}
	}
	for (Chaos::FContactPairModifier& Pair : Modifier)
	{
		const Chaos::TVec2<Chaos::FGeometryParticleHandle*> Particles = Pair.GetParticlePair();
		FAnimalBody* const* First = ByParticle.Find(Particles[0]);
		FAnimalBody* const* Second = ByParticle.Find(Particles[1]);
		if (!First && !Second)
		{
			continue;
		}
		FAnimalBody* A = First ? *First : nullptr;
		FAnimalBody* B = Second ? *Second : nullptr;
		const Chaos::TVec2<const Chaos::FPerShapeData*> Shapes = Pair.GetShapePair();
		if (A && B && A->Animal == B->Animal)
		{
			// One animal touching itself: chin on chest, fist on thigh, tail on heel. It stops
			// there, and nobody gets hurt.
			const int32 i = IndexOf(*A, Particles[0], Shapes[0]);
			const int32 j = IndexOf(*B, Particles[1], Shapes[1]);
			const float* Soft = IsEnd(A) || IsEnd(B) || i == INDEX_NONE || j == INDEX_NONE ? nullptr
				: Allowed[A->Animal->Player].Find(A->Index < B->Index ? PairOf(A->Index, i, B->Index, j) : PairOf(B->Index, j, A->Index, i));
			bool bTouch = false;
			if (Soft && A->Animal->Neck->Child->Injury.Main().Fracture != EFracture::None && (A->Part->Group == EAnimalGroup::Head || B->Part->Group == EAnimalGroup::Head || A->Part->Group == EAnimalGroup::Jaw || B->Part->Group == EAnimalGroup::Jaw))
			{
				Soft = nullptr; // A broken neck lets the head hang wherever it falls.
			}
			const bool bGently = (A->Part->Group == EAnimalGroup::Jaw || B->Part->Group == EAnimalGroup::Jaw) && (A->Animal->Paws.HasHooks() || A->Animal->Bulk.CanCharge());
			if (Soft && A->Animal->Species->Hock > 0.f)
			{
				// Wings that are only stumps lie in the plumage; they weigh nothing and give way to everything.
				if (A->Animal->Species->Beak > 0.f && (A->Part->Group == EAnimalGroup::Arm || B->Part->Group == EAnimalGroup::Arm)) { Soft = nullptr; }
				// Folded wings hang down past the feet: feathers part for a leg.
				if (A->Animal->Species->Wings > 0.f && ((A->Part->Group == EAnimalGroup::Arm && B->Part->Group == EAnimalGroup::Leg) || (A->Part->Group == EAnimalGroup::Leg && B->Part->Group == EAnimalGroup::Arm))) { Soft = nullptr; }
				// Legs like sticks: they would sooner come out of the hip than push a wing out of the way.
				for (FAnimalBody* One : { A, B })
				{
					const FJointMotor* M = One->IsLimb() ? A->Animal->MotorOf(*One) : nullptr;
					if (M && M->Separation() > 3.f) { Soft = nullptr; }
				}
			}
			if (Soft && bGently)
			{
				// Lying on its own jaw: better that it sinks into the mane than that it leaves its hinge.
				for (FAnimalBody* One : { A, B })
				{
					if (One->Part->Group == EAnimalGroup::Jaw && A->Animal->Jaw->Separation() > 4.f) { Soft = nullptr; }
				}
			}
			for (int32 c = 0; Soft && c < Pair.GetNumContacts(); ++c)
			{
				if (Pair.GetSeparation(c) < -*Soft + 0.5f)
				{
					Pair.ModifyTargetSeparation(bGently ? FMath::Min(-*Soft, Pair.GetSeparation(c) + 0.5f) : -*Soft, c); // A jaw is light: pushed out all at once, it flies off its hinge.
					bTouch = true;
					const float Press = -*Soft - Pair.GetSeparation(c) + 1.f;
					A->Pressed = FMath::Max(A->Pressed, Press);
					B->Pressed = FMath::Max(B->Pressed, Press);
					if (bLogPress)
					{
						float& Most = PressLog.FindOrAdd(FString::Printf(TEXT("%s/%d on %s/%d"), *A->Part->Bone.ToString(), i, *B->Part->Bone.ToString(), j));
						Most = FMath::Max(Most, Press);
					}
				}
				else
				{
					Pair.SetContactPointDisabled(c);
				}
			}
			if (!bTouch)
			{
				Pair.Disable();
				continue;
			}
			Pair.ModifyRestitution(0.f);
			Pair.ModifyDynamicFriction(0.15f);
			Pair.ModifyStaticFriction(0.15f);
			continue;
		}
		const EAnimalShapeTag TagA = A ? TagOf(*A, Particles[0], Shapes[0]) : EAnimalShapeTag::Body;
		const EAnimalShapeTag TagB = B ? TagOf(*B, Particles[1], Shapes[1]) : EAnimalShapeTag::Body;
		// A sound paw is part of its limb and touches things as one. A broken one
		// touches for itself, and the limb it hangs from feels it.
		if (IsSpare(A, TagA) || IsSpare(B, TagB))
		{
			Pair.Disable();
			continue;
		}
		if (!A != !B)
		{
			// A long thin tail between its owner and a wall: solid contact would throw it off its joint, so the wall is a cushion to it.
			FAnimalBody& One = A ? *A : *B;
			if (One.Part->Group == EAnimalGroup::Tail && One.Animal->Paws.HasHooks() && Pair.GetNumContacts() > 0)
			{
				const int32 c = Pair.GetDeepestContactIndex();
				const FVector Out = Pair.GetWorldNormal(c) * (A ? 1.0 : -1.0);
				if (Pair.GetWorldContactLocation(c).Z > 25.0 || Out.Z < 0.7 || One.Animal->MotorOf(One)->Separation() > 4.f) // All but the floor, and that too once it pulls.
				{
					const float Push = FMath::Clamp(-900.f * Pair.GetSeparation(c) - 25.f * float(One.PreV | Out), 0.f, 12000.f);
					if (Pair.GetSeparation(c) < 0.f && Push > One.Cushion.Size()) { One.Cushion = Out * Push; }
					Pair.Disable();
					continue;
				}
			}
		}
		const FAnimalBody* ViaA = A;
		const FAnimalBody* ViaB = B;
		A = Carrier(A);
		B = Carrier(B);
		const float Friction = FMath::Min(A ? A->Friction : WorldFriction, B ? B->Friction : WorldFriction);
		Pair.ModifyDynamicFriction(Friction);
		Pair.ModifyStaticFriction(Friction);
		if (Pair.GetNumContacts() == 0)
		{
			continue;
		}
		const int32 Deepest = Pair.GetDeepestContactIndex();
		if (Pair.GetSeparation(Deepest) > TouchGap)
		{
			continue;
		}
		const FVector Position = Pair.GetWorldContactLocation(Deepest);
		const FVector Normal = Pair.GetWorldNormal(Deepest); // Toward the first of the pair.
		auto Note = [&Position](FAnimalBody* Me, FAnimalBody* Other, const FVector& N, EAnimalShapeTag Mine, EAnimalShapeTag Theirs, const FAnimalBody* Via, const FAnimalBody* OtherVia)
		{
			if (!Me)
			{
				return;
			}
			Me->Contacts.Add({ Other, Via, OtherVia, Position, N, Mine, Theirs });
			if (Other)
			{
				Me->bPropped |= N.Z > 0.45;
			}
			else
			{
				Me->bGrounded |= N.Z > 0.4;
			}
		};
		Note(A, B, Normal, TagA, TagB, ViaA, ViaB);
		Note(B, A, -Normal, TagB, TagA, ViaB, ViaA);
	}
}
