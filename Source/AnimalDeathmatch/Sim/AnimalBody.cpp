#include "Sim/AnimalBody.h"
#include "Sim/AnimalSim.h"
#include "PhysicsProxy/SingleParticlePhysicsProxy.h"

void FAnimalBody::Setup(FAnimalSim* InAnimal, const FAnimalPart* InPart, int32 InIndex)
{
	Animal = InAnimal;
	Part = InPart;
	Index = InIndex;
	Friction = Part->Friction;
	Injury.Setup(*Part);
	bHasEnd = IsLimb() && Part->Shapes.Num() > 1;
	RestDown = UAnimalSpecies::RestTransform(*Part).GetRotation().UnrotateVector(FVector::DownVector);
	if (bHasEnd)
	{
		const FAnimalShape& Shaft = Part->Shapes[0];
		const FAnimalShape& Foot = Part->Shapes[1];
		Ankle = FMath::Lerp(Shaft.To, (Foot.From + Foot.To) * 0.5, 0.35);
		SoleDown = RestDown;
		const FVector Along = (Shaft.To - Shaft.From).GetSafeNormal();
		if ((Along | RestDown) < 0.2)
		{
			RestDown = Along; // Held up in a guard: past the wrist is further out, not further down.
		}
	}
}

bool FAnimalBody::Read()
{
	Chaos::FRigidBodyHandle_Internal* H = Proxy ? Proxy->GetPhysicsThreadAPI() : nullptr;
	if (!H)
	{
		return false;
	}
	// A hard cap: nothing with muscles moves faster than this.
	V = H->V();
	W = H->W();
	if (V.SizeSquared() > FMath::Square(MaxSpeed))
	{
		V = V.GetClampedToMaxSize(MaxSpeed);
		H->SetV(V);
	}
	// A dangling paw is only a passenger: stopping it short would tear it off.
	if (W.SizeSquared() > FMath::Square(MaxSpin) && this == &Animal->Bodies[Index])
	{
		W = W.GetClampedToMaxSize(MaxSpin);
		H->SetW(W);
	}
	Frame = PartInBody * FTransform(FQuat(H->R()), FVector(H->X()));
	Com = Frame.TransformPositionNoScale(Part->CenterOfMass);
	return true;
}

void FAnimalBody::AddForce(const FVector& F)
{
	if (Chaos::FRigidBodyHandle_Internal* H = Proxy->GetPhysicsThreadAPI())
	{
		H->AddForce(F);
	}
}

void FAnimalBody::AddForceAt(const FVector& F, const FVector& Point)
{
	AddForce(F);
	AddTorque(FVector::CrossProduct(Point - Com, F));
}

void FAnimalBody::AddTorque(const FVector& T)
{
	if (Chaos::FRigidBodyHandle_Internal* H = Proxy->GetPhysicsThreadAPI())
	{
		H->AddTorque(T);
	}
}

void FAnimalBody::AddImpulse(const FVector& J)
{
	if (Chaos::FRigidBodyHandle_Internal* H = Proxy->GetPhysicsThreadAPI())
	{
		H->SetV(H->V() + J / Part->Mass);
		V = H->V();
	}
}

void FAnimalBody::AddImpulseAt(const FVector& J, const FVector& Point)
{
	AddImpulse(J);
	if (Chaos::FRigidBodyHandle_Internal* H = Proxy->GetPhysicsThreadAPI())
	{
		H->SetW(H->W() + FVector::CrossProduct(Point - Com, J) / Part->Inertia);
		W = H->W();
	}
}

FZoneInjury& FAnimalBody::ZoneAt(const FVector& World)
{
	if (Injury.Zones.Num() < 2)
	{
		return Injury.Zones[0];
	}
	const FVector Local = ToLocal(World);
	if (LooseEnd && LooseEnd->DistanceTo(World) < 4.0)
	{
		return Injury.Zones[1];
	}
	if (bHasEnd)
	{
		// Feet that point forward are told apart from the leg by height, not length.
		return Injury.Zones[FVector::DotProduct(Local - Ankle, RestDown) > 0.0 ? 1 : 0];
	}
	const double Length = -Part->Shapes[0].To.Z;
	return Injury.Zones[-Local.Z < Length * 0.36 ? 1 : 0];
}

double FAnimalBody::DistanceTo(const FVector& World) const
{
	double Best = 1e9;
	for (const FAnimalShape& S : Part->Shapes)
	{
		Best = FMath::Min(Best, FMath::PointDistToSegment(World, ToWorld(S.From), ToWorld(S.To)) - S.Radius);
	}
	return Best;
}

float FAnimalBody::EffectiveMass() const
{
	float M = Part->Mass + Backing;
	float Share = 0.5f;
	for (const FAnimalBody* P = Parent; P && Share > 0.1f; P = P->Parent)
	{
		M += P->Part->Mass * Share;
		Share *= 0.4f;
	}
	return M;
}

FVector FAnimalBody::Tip() const
{
	return ToWorld(Part->Shapes[FMath::Min(1, Part->Shapes.Num() - 1)].To);
}

float FAnimalBody::Tie(FAnimalBody& A, const FVector& AtA, FAnimalBody& B, const FVector& AtB, float Stiffness, float Damping, float Limit)
{
	const float Mu = A.Part->Mass * B.Part->Mass / (A.Part->Mass + B.Part->Mass);
	const FVector Want = (AtB - AtA) * Mu * Stiffness + (B.VelocityAt(AtB) - A.VelocityAt(AtA)) * Mu * Damping;
	const FVector F = Want.GetClampedToMaxSize(Limit);
	A.AddForceAt(F, AtA);
	B.AddForceAt(-F, AtB);
	return Want.Size() / FMath::Max(Limit, 1.f);
}
