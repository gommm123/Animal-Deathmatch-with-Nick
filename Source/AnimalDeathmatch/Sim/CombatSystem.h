#pragma once

#include "CoreMinimal.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"
#include "Sim/FightTypes.h"

class FAnimalSim;
struct FAnimalBody;
struct FBodyContact;

/**
 * Watches real contacts between the animals, and with the ground, and turns them
 * into injuries. It never starts an attack; bodies colliding does that.
 */
class ANIMALDEATHMATCH_API FCombatSystem
{
public:
	FAnimalTuning Tuning;
	bool bActive = true;

	void Setup(TArrayView<FAnimalSim* const> InAnimals, TArray<FFightEvent>* InEvents, const FAnimalTuning& InTuning, int32 Seed);
	void Step(float Dt);

	/** Called by the jaws themselves. */
	void Bite(FAnimalSim& Biter, FAnimalBody& Victim, const FVector& Point, float Force);
	/** Damage from a bite that is already on: slow crushing, or a whole-body twist. */
	void Grind(FAnimalSim& Biter, FAnimalBody& Victim, const FVector& Point, float Force, bool bTwist);
	/** Claws going in to hold, or coming out sideways: small deep holes, or a long tear. */
	void Puncture(FAnimalSim& By, FAnimalBody& Paw, FAnimalBody& Victim, const FVector& Point, float Depth);
	/** Pulling free of a clamped jaw tears the wound wider. */
	/** Ribs between two arms: no blow, but they bend, and in the end they go. */
	void Squeeze(FAnimalSim& By, FAnimalBody& Paw, FAnimalBody& Victim, const FVector& Point, float Force);
	void TearFree(FAnimalSim& Biter, FAnimalBody& Victim, const FVector& Point);

private:
	struct FBlow
	{
		FFightEvent Event;
		FAnimalSim* Attacker = nullptr;
		FAnimalBody* AttackerPart = nullptr;
		FAnimalBody* Victim = nullptr;
		FZoneInjury* Zone = nullptr;
	};

	TArray<FAnimalSim*> Animals;
	TArray<FFightEvent>* Events = nullptr;
	TMap<uint64, float> Cooldowns;
	FRandomStream Random;

	/** A fast paw on its way; if nothing stops it, it reads as a miss. */
	struct FSwing { bool bOn = false; bool bHit = false; bool bMeant = false; float Time = 0.f; float Rest = 0.f; FVector Peak = FVector::ZeroVector; };
	FSwing Swings[2][2];
	void TrackSwings(FAnimalSim& Animal, float Dt);
	void MarkSwingHit(const FAnimalBody& Part);

	bool Ready(uint32 Kind, const FAnimalBody* A, const FAnimalBody* B, float Seconds);
	FBlow Begin(EFightEvent Type, FAnimalSim* Attacker, FAnimalBody* AttackerPart, FAnimalBody& Victim, const FVector& Position, const FVector& Direction) const;
	void Finish(const FBlow& B);

	void ResolveContact(FAnimalBody& A, const FBodyContact& C);
	void DeliverBlunt(FAnimalBody& Att, FAnimalBody& Vic, const FVector& Position, const FVector& Direction, float Speed, float Raw, const FVector& Velocity);
	void TrySlash(FAnimalBody& Att, FAnimalBody& Vic, EAnimalShapeTag Tag, const FVector& Position, const FVector& Relative);
	void ResolveGround(FAnimalBody& Body, const FBodyContact& C);
	void CheckPounce(FAnimalSim& Animal);
	void LandPounce(FAnimalSim& Animal, FAnimalBody& On, const FVector& At, const FVector& Relative);
	float Braced(const FAnimalBody& Att, const FAnimalBody& Vic) const;
	float Behind(FAnimalBody& Att, const FVector& At) const;
	void Jar(FAnimalBody& Att, const FVector& At, float Force);
	void StrainBone(FBlow& B, float Force);
	void Wound(FBlow& B, float Brain = 1.f);
};
