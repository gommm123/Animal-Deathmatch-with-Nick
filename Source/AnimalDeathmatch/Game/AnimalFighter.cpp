#include "Game/AnimalFighter.h"
#include "AnimalDeathmatch.h"
#include "Components/SkeletalMeshComponent.h"
#include "Data/AnimalSpecies.h"
#include "Game/AnimalLook.h"
#include "Physics/Experimental/PhysInterface_Chaos.h"
#include "PhysicsEngine/BodyInstance.h"
#include "PhysicsEngine/ConstraintInstance.h"
#include "PhysicsProxy/JointConstraintProxy.h"
#include "PhysicsProxy/SingleParticlePhysicsProxy.h"
#include "Sim/FightSim.h"

namespace
{
	/** DefaultEngine.ini names these AnimalA and AnimalB. */
	constexpr ECollisionChannel Channels[2] = { ECC_GameTraceChannel1, ECC_GameTraceChannel2 };
}

AAnimalFighter::AAnimalFighter()
{
	PrimaryActorTick.bCanEverTick = false;
	Mesh = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Mesh"));
	SetRootComponent(Mesh);
	Look = CreateDefaultSubobject<UAnimalLook>(TEXT("Look"));
	Mesh->VisibilityBasedAnimTickOption = EVisibilityBasedAnimTickOption::AlwaysTickPoseAndRefreshBones;
	Mesh->bEnableUpdateRateOptimizations = false;
	Mesh->SetGenerateOverlapEvents(false);
	Mesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
}

void AAnimalFighter::Place(UAnimalSpecies* InSpecies, int32 InPlayer, const FVector& Ground, float YawDegrees)
{
	Species = InSpecies;
	Player = InPlayer;
	const ECollisionChannel Foe = Channels[1 - Player];
	Mesh->SetSkeletalMeshAsset(Species->Mesh);
	Mesh->SetPhysicsAsset(Species->Physics, true);
	Mesh->SetCollisionObjectType(Channels[Player]);
	Mesh->SetCollisionResponseToAllChannels(ECR_Ignore);
	for (const ECollisionChannel C : { ECC_WorldStatic, ECC_WorldDynamic, ECC_PhysicsBody, Foe, Channels[Player] })
	{
		Mesh->SetCollisionResponseToChannel(C, ECR_Block);
	}
	Mesh->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
	SetActorLocationAndRotation(Ground + FVector(0, 0, 1), FRotator(0, YawDegrees - Species->MeshYaw, 0), false, nullptr, ETeleportType::TeleportPhysics);
	Mesh->SetSimulatePhysics(true);
	Look->Setup(*this);
	for (const FAnimalPart& P : Species->Parts)
	{
		if (P.Group == EAnimalGroup::Jaw && Species->SolidJaw <= 0.f)
		{
			// The jaw passes through flesh so it can close around it; the bite handles contact.
			if (FBodyInstance* Body = Mesh->GetBodyInstance(P.Bone))
			{
				Body->SetResponseToChannel(Foe, ECR_Ignore);
			}
		}
	}
}

bool AAnimalFighter::Handover(FAnimalSetup& Out)
{
	Out.Species = Species;
	Out.Heading = FMath::DegreesToRadians(GetActorRotation().Yaw + Species->MeshYaw);
	for (const FAnimalPart& P : Species->Parts)
	{
		if (!HandOver(P, Species->FindPart(P.Parent) == INDEX_NONE, Out.Bodies, Out.PartInBody, Out.Joints))
		{
			return false;
		}
	}
	for (const FAnimalPart& P : Species->Ends)
	{
		if (!HandOver(P, false, Out.EndBodies, Out.EndInBody, Out.EndJoints))
		{
			return false;
		}
	}
	return true;
}

bool AAnimalFighter::HandOver(const FAnimalPart& P, bool bRoot, TArray<Chaos::FSingleParticlePhysicsProxy*>& Bodies, TArray<FTransform>& Frames, TArray<Chaos::FJointConstraintPhysicsProxy*>& Joints)
{
	FBodyInstance* Body = Mesh->GetBodyInstance(P.Bone);
	if (!Body || !Body->IsValidBodyInstance())
	{
		UE_LOG(LogAnimal, Error, TEXT("%s has no physics body for %s"), *GetName(), *P.Bone.ToString());
		return false;
	}
	FPhysicsCommand::ExecuteWrite(Body->ActorHandle, [&P](const FPhysicsActorHandle& Actor)
	{
		FPhysicsInterface::SetMass_AssumesLocked(Actor, P.Mass);
		FPhysicsInterface::SetMassSpaceInertiaTensor_AssumesLocked(Actor, FVector(P.Inertia));
		FPhysicsInterface::SetComLocalPose_AssumesLocked(Actor, FTransform(P.PartInBone.TransformPosition(P.CenterOfMass)));
	});
	Body->SetPhysicsDisabled(false);
	Bodies.Add(Body->ActorHandle);
	Frames.Add(P.PartInBone);
	if (bRoot)
	{
		Joints.Add(nullptr);
		return true;
	}
	FConstraintInstance* Joint = Mesh->FindConstraintInstance(P.Bone);
	Chaos::FConstraintBase* Raw = Joint ? Joint->GetPhysicsConstraintRef().Constraint : nullptr;
	if (!Raw)
	{
		UE_LOG(LogAnimal, Error, TEXT("%s has no joint for %s"), *GetName(), *P.Bone.ToString());
		return false;
	}
	Joints.Add(Raw->GetProxy<Chaos::FJointConstraintPhysicsProxy>());
	return true;
}
