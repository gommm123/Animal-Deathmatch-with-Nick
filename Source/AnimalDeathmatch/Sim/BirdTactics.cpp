#include "Sim/AIDriver.h"
#include "Sim/AnimalSim.h"

// How the two birds think. Like everybody else's, all of it ends in player keys.
namespace
{
	constexpr int32 Key(EAnimalAction A) { return static_cast<int32>(A); }

	void Press(FAnimalSim& A, std::initializer_list<EAnimalAction> Keys)
	{
		for (const EAnimalAction K : Keys) { A.Commands[K] = 1.f; }
	}

	/** Draw it back on one key, let go: how everything these two do on the ground works. */
	FAIMove Blow(const TCHAR* Name, EAnimalAction Draw, float Ready, float Length, float Near, float Far, float Hurt, float Footing, bool bWalkIn = true)
	{
		FAIMove M;
		M.Name = Name;
		M.Wind = { { Key(Draw), 0.f, -1.f } };
		if (bWalkIn) { M.Wind.Add({ FAIKey::In, 0.f, -1.f }); }
		M.Ready = Ready;
		M.Wait = 0.5f;
		if (bWalkIn) { M.Strike = { { FAIKey::In, 0.f, 0.25f } }; }
		M.Length = Length;
		M.Near = Near;
		M.Far = Far;
		M.Hurt = Hurt;
		M.Footing = Footing;
		return M;
	}

	/** Keep them at the end of the beak. Hook, haul, kick; run at whoever stands too far off, tread on whoever is down. */
	class FTitanisTactics : public FAITactics
	{
		mutable float Pulled = 0.f, Seen = -100.f;
		mutable int32 Rushes = 0, Misses = 0;

	public:
		FTitanisTactics()
		{
			Spacing = 78.f;
			using A = EAnimalAction;
			FAIMove Hook = Blow(TEXT("hook"), A::Grab, 0.24f, 0.44f, -85.f, 44.f, 16.f, 0.45f);
			FAIMove Down = Blow(TEXT("down_hook"), A::Grab, 0.32f, 0.50f, -95.f, 26.f, 20.f, 0.6f);
			Down.Wind.Add({ Key(A::TorsoDown), 0.f, -1.f });
			FAIMove Thrust = Blow(TEXT("thrust"), A::Grab, 0.22f, 0.42f, -35.f, 85.f, 21.f, 0.5f);
			Thrust.Wind.Add({ Key(A::TorsoUp), 0.f, -1.f });
			FAIMove Sweep = Blow(TEXT("sweep"), A::Grab, 0.22f, 0.42f, -60.f, 36.f, 10.f, 0.5f, false);
			Sweep.Wind.Add({ Key(A::StepOut), 0.f, -1.f });
			FAIMove Kick = Blow(TEXT("kick"), A::TailUp, 0.26f, 0.46f, -80.f, 22.f, 10.f, 0.5f);
			FAIMove Stomp = Blow(TEXT("stomp"), A::TailDown, 0.28f, 0.44f, -260.f, -30.f, 15.f, 0.4f);
			FAIMove Rush = Blow(TEXT("rush"), A::Leap, 0.42f, 0.95f, 120.f, 430.f, 15.f, 0.9f, false);
			Rush.Strike = { { FAIKey::In, 0.f, 0.9f } };
			FAIMove Clamp;
			Clamp.Name = TEXT("clamp");
			Clamp.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(A::NeckUp), 0.f, 0.14f } };
			Clamp.Ready = 0.2f;
			Clamp.Wait = 0.7f;
			Clamp.Strike = { { FAIKey::In, 0.f, 0.4f }, { Key(A::NeckDown), 0.f, 0.25f } };
			Clamp.Length = 0.45f;
			Clamp.Near = -80.f;
			Clamp.Far = 12.f;
			Clamp.bJaw = true;
			Clamp.Hurt = 12.f;
			Clamp.Footing = 0.4f;
			Moves = { Hook, Down, Thrust, Sweep, Kick, Stomp, Rush, Clamp };
		}

		virtual FString Note() const override { return FString::Printf(TEXT("; %d rushes, %d into nothing; pulled for %.1f s"), Rushes, Misses, Pulled); }

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const FAnimalSim& Foe = *Me.Opponent;
			const float Neck = Me.Neck->Power * FMath::Lerp(0.4f, 1.f, Me.Skull->Power), Legs = Me.Health.LegSupport();
			const bool bOpen = S.Now.bOpen || S.Now.bDown;
			if (Me.Bulk.LastCharge > Seen) { Seen = Me.Bulk.LastCharge; ++Rushes; Misses += Me.Bulk.MissedAt > Seen; }
			const float Fresh = Me.Clock > Me.Beak.MissedAt + 0.9f ? 1.f : 0.65f;
			const float Height = float(Foe.Trunk.Last()->Com.Z);
			if (S.Now.bHigh) { return M.Name == TEXT("thrust") ? 1.8f * Neck : M.Name == TEXT("hook") ? 1.2f * Neck : 0.f; } // Only a beak on a neck like that gets up there.
			if (M.Name == TEXT("hook")) { return (bOpen ? 1.7f : 1.35f) * Neck * Fresh; }
			if (M.Name == TEXT("down_hook")) { return (S.Now.bDown ? 2.1f : Height < 100.f ? 1.3f : 0.7f) * Neck * Fresh; }
			if (M.Name == TEXT("thrust")) { return (S.Now.Closing > 90.f ? 1.8f : 1.25f) * (S.Now.bDown ? 0.4f : 1.f) * Neck * Fresh; } // Onto the point with them.
			if (M.Name == TEXT("sweep")) { return S.Now.bDown ? 0.2f : (S.Now.Threat > 0.4f ? 1.3f : 0.7f) * Neck * Fresh; }
			if (M.Name == TEXT("kick")) { return S.Now.bDown ? 0.7f : (S.Now.Gap < -35.f ? 1.25f : 0.75f) * Legs + (1.f - Neck) * 0.8f; } // What it has against whoever gets inside.
			if (M.Name == TEXT("stomp")) { return S.Now.bDown ? 2.0f * Legs : 0.f; }
			if (M.Name == TEXT("clamp")) { return (bOpen ? 1.5f : 0.8f) * Me.Jaw->Child->Injury.Strength() * Neck; }
			// Rush: when there is room, and not again at once.
			if (Me.Clock < Me.Bulk.LastCharge + 5.f || Me.Clock < Me.Bulk.MissedAt + 9.f || (Misses > 3 && Misses * 2 > Rushes && !S.Now.bOpen)) { return 0.f; } // They know that one by now.
			return (S.Now.bOpen && !S.Now.bDown ? 1.9f : 1.0f) * Legs;
		}

		/** Inside the beak it is only legs and ribs: make room. */
		virtual bool Crowded(const FAISenses& S, const FAnimalSim& Me) const override
		{
			return S.Now.Gap < -48.f && !S.Now.bOpen && !S.Now.bDown && Me.Clock < Me.Legs.MissedAt + 1.5f;
		}

		/** Somebody going for the legs: get them out of there. */
		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			// For a moment, not for good: standing off for ever wins nothing.
			return FMath::Fmod(Me.Clock, 6.f) < 1.8f && !S.Now.bDown && (Me.Health.LegSupport() < 0.55f || Me.Health.Consciousness < 40.f) && S.Now.Gap < 40.f && Me.Neck->Power > 0.4f;
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			const bool bToward = (Me.TowardOpponent() | Me.ScreenRight) > 0.0;
			const EAnimalAction In = bToward ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft, Out = bToward ? EAnimalAction::WalkLeft : EAnimalAction::WalkRight;
			if (Me.Beak.IsCaught())
			{
				Pulled += 1.f / 120.f;
				Me.Commands[EAnimalAction::Grab] = 1.f;
				if (!S.Now.bDown) { Me.Commands[Out] = 1.f; }
				// Once they come over, open up and do it again from above.
				return Time < (S.Now.bDown ? 0.35f : Skill == 2 ? 1.5f : 0.9f) && Me.Balance.Footing > 0.2f;
			}
			// Beak shut on them: worry at it, and put a foot in while they are held.
			Press(Me, { FMath::Fmod(Time, 0.30f) < 0.15f ? EAnimalAction::HeadUp : EAnimalAction::HeadDown });
			if (S.Now.bDown) { Press(Me, { EAnimalAction::TorsoDown }); }
			else if (Skill > 0 && FMath::Fmod(Time, 0.9f) < 0.3f) { Press(Me, { EAnimalAction::TailUp }); Me.Commands[In] = 0.5f; }
			else { Me.Commands[Out] = 1.f; }
			return Time < (Skill == 2 ? 2.0f : 1.2f) && Me.Balance.Footing > 0.2f;
		}
	};

	/** Made of glass, and knows it. Up where nobody reaches, down on their backs with both feet,
	    off with whatever can be lifted and off without whatever cannot; and the ground, to get its breath. */
	class FEagleTactics : public FAITactics
	{
	public:
		FEagleTactics()
		{
			Spacing = 150.f;
			using A = EAnimalAction;
			FAIMove Rake = Blow(TEXT("rake"), A::TailDown, 0.24f, 0.44f, -70.f, 34.f, 12.f, 0.4f);
			FAIMove Buffet = Blow(TEXT("buffet"), A::TailUp, 0.05f, 0.46f, -90.f, -2.f, 8.f, 0.6f);
			FAIMove Peck;
			Peck.Name = TEXT("beak");
			Peck.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(A::NeckUp), 0.f, 0.16f } };
			Peck.Ready = 0.18f;
			Peck.Wait = 0.5f;
			Peck.Strike = { { FAIKey::In, 0.f, 0.3f }, { Key(A::NeckDown), 0.f, 0.25f }, { Key(A::HeadDown), 0.f, 0.2f } };
			Peck.Length = 0.38f;
			Peck.Near = -80.f;
			Peck.Far = 10.f;
			Peck.bJaw = true;
			Peck.Hurt = 8.f;
			Peck.Footing = 0.2f;
			Moves = { Rake, Buffet, Peck };
		}

		virtual FString Note() const override
		{
			return FString::Printf(TEXT("; mode %d for %.1f s, goal %.0f; on the ground %.0f s, climbing %.0f, stooping %.0f, holding %.0f, getting away %.0f, coming down %.0f; %d stoops, %d caught, %d too heavy, %d lifted, highest carry %.0f cm; hurt on the ground %.0f climbing %.0f stooping %.0f holding %.0f away %.0f landing %.0f"),
				static_cast<int32>(Mode), ModeTime, Goal, Spent[0], Spent[1], Spent[2], Spent[3], Spent[4], Spent[5], Stoops, Caught, TooHeavy, Lifted, Highest, Hurt[0], Hurt[1], Hurt[2], Hurt[3], Hurt[4], Hurt[5]);
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			if (S.Now.bHigh) { return 0.f; }
			if (M.Name == TEXT("rake")) { return (S.Now.bOpen || S.Now.bDown ? 1.9f : 1.1f) * Me.Health.LegSupport(); }
			if (M.Name == TEXT("buffet")) { return (S.Now.Threat > 0.4f || S.Now.Closing > 80.f ? 1.6f : 0.7f) * Me.Flight.WingPower(); }
			return S.Now.bDown ? 1.6f : 0.8f;
		}

		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			// Only as long as the wings can take it away from here. Caught, or with one of them gone, it has feet.
			return !S.Now.bDown && !S.Now.bOpen && S.Now.Gap > 45.f && FMath::Min(Me.Flight.Wings[0].Good, Me.Flight.Wings[1].Good) > 0.32f;
		}
		virtual bool Crowded(const FAISenses& S, const FAnimalSim& Me) const override { return S.Now.Gap < -40.f && !S.Now.bOpen; }

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			Press(Me, { FMath::Fmod(Time, 0.26f) < 0.13f ? EAnimalAction::HeadUp : EAnimalAction::HeadDown });
			return Time < 0.6f;
		}

		virtual bool Run(FAnimalSim& Me, const FAISenses& S, float Dt, int32 Skill, float Guard, FRandomStream& Dice) override
		{
			const FAnimalSim& Foe = *Me.Opponent;
			FFlightController& F = Me.Flight;
			ModeTime += Dt;
			Spent[static_cast<int32>(Mode)] += Dt;
			float Sum = 0.f;
			for (const FAnimalBody& B : Me.Bodies) { Sum += B.Injury.Total(); }
			Hurt[static_cast<int32>(Mode)] += FMath::Max(0.f, Sum - Was);
			Was = Sum;
			if (!F.IsAloft())
			{
				if (F.IsHolding()) { return OnTop(Me, S, Skill, Dice); }
				if (Mode != EMode::Ground) { Enter(EMode::Ground); Patience = (Skill == 2 ? 1.1f : Skill == 1 ? 1.6f : 3.5f) * Dice.FRandRange(0.7f, 1.5f); }
				// With one wing gone it is a small animal with good feet, and fights like one.
				const float Wings = FMath::Min(F.Wings[0].Good, F.Wings[1].Good);
				const float Want = 0.70f;
				// Teeth coming: up, breath or no breath.
				const bool bFlee = Skill > 0 && ModeTime > 0.25f && !S.Now.bDown && ((S.Now.Gap < 90.f && S.Now.Threat > 0.4f && F.Breath > 0.35f) || (S.Now.Gap < 210.f && F.Breath > 0.62f));
				if (F.IsTumbling() || Wings < 0.32f || Me.Bite.Gripped) { return false; }
				if (!((ModeTime > Patience && F.Breath > Want) || bFlee))
				{
					// Getting its breath: anywhere but next to them. Caught at it, it uses its feet.
					if (Skill == 0 || S.Now.bOpen || S.Now.Gap < 45.f || !Me.Balance.IsStanding()) { return false; }
					if (S.Now.Gap < 330.f) { Steer(Me, Edge(Me, -Me.TowardOpponent()), 1.f); }
					return true;
				}
				const FVector Off = Edge(Me, -Me.TowardOpponent());
				Steer(Me, Off, S.Now.Gap < 160.f ? 1.f : 0.3f);
				Me.Commands[EAnimalAction::Leap] = FMath::Fmod(ModeTime, 0.4f) < 0.2f ? 1.f : 0.f;
				return true;
			}
			if (Mode == EMode::Ground)
			{
				Enter(EMode::Climb);
				Goal = Skill == 2 ? Dice.FRandRange(300.f, 380.f) : Dice.FRandRange(240.f, 360.f);
				Turn = Dice.FRand() < 0.5f ? 1.f : -1.f;
				Passes = 0;
			}
			const FVector Here = Me.Trunk[0]->Com;
			const FVector There = Mark(Foe);
			FVector To = There - Here;
			const float Up = F.Height();
			const FVector Level(To.X, To.Y, 0);
			const float Far = Level.Size();
			const FVector In = Level.GetSafeNormal(UE_SMALL_NUMBER, Me.Forward()), Round = (FVector::UpVector ^ In) * Turn;
			if (F.IsHolding() && Mode != EMode::Hold)
			{
				++Caught;
				Enter(EMode::Hold);
				bLift = Judge(Me, Foe, Skill);
				TooHeavy += !bLift;
				Patience = Dice.FRandRange(0.5f, 1.1f) * (S.Now.bDown ? 2.f : 1.f);
				bCounted = false;
			}
			switch (Mode)
			{
			case EMode::Climb:
			{
				// Round them, out of reach, gaining height.
				const float Want = 330.f;
				// Height first: straight on and away from them, nothing clever with the claws still in reach.
				const bool bLow = Up < 165.f;
				const FVector Way = Edge(Me, bLow ? (Me.Forward() * (Far < 330.f ? 0.5f : 1.f) - In * (Far < 330.f ? 1.f : 0.2f)).GetSafeNormal2D() : (Round + In * FMath::Clamp((Far - Want) / 130.f, -1.f, 1.f)).GetSafeNormal());
				Steer(Me, Way, bLow && Far > 330.f ? 0.5f : 0.9f);
				Beat(Me, Skill, Up < Goal ? 0.f : 0.35f);
				if (Me.Trunk[0]->V.Z < -170.0) { Me.Commands[EAnimalAction::TorsoUp] = 1.f; }
				if (F.Breath < (Skill == 2 ? 0.34f : 0.25f) || Passes > 3) { Enter(EMode::Land); break; }
				const bool bLooking = (Foe.Forward() | -In) > 0.3f && !S.Now.bOpen;
				const float Wait = (Skill == 2 ? 1.0f : Skill == 1 ? 1.4f : 2.2f) * (bLooking ? 1.5f : 0.5f);
				// One that is up here too: only from above it.
				if (Foe.Flight.IsAloft()) { Goal = FMath::Max(Goal, FMath::Min(520.f, Foe.Flight.Height() + 100.f)); }
				const bool bOver = Skill < 2 || !Foe.Flight.IsAloft() || Up > Foe.Flight.Height() + 70.f || ModeTime > 6.f; // Two who both wait for that would circle for ever.
				if (bOver && (Up > Goal * 0.85f || ModeTime > 6.f) && Far > 170.f && Far < 460.f && ModeTime > Wait)
				{
					Enter(EMode::Stoop);
					++Stoops;
					++Passes;
					Nearest = 1e4f;
				}
				break;
			}
			case EMode::Stoop:
			{
				const FVector Lead = Foe.Trunk[0]->V * (Skill == 2 ? 0.16f : Skill == 1 ? 0.12f : 0.f);
				To += Lead + FVector(0, 0, 78); // The feet arrive under it.
				const float Reach = FVector(To.X, To.Y, 0).Size(), Drop = float(-To.Z);
				Steer(Me, To.GetSafeNormal2D(), 1.f);
				// Nose at them while there is height for it, feet out in time, and flat at the end.
				if (Drop > 60.f && Drop > Reach * 0.42f) { Press(Me, { EAnimalAction::TorsoDown }); }
				else if (Drop < 25.f && Reach < 170.f) { Me.Commands[EAnimalAction::TorsoUp] = 0.6f; }
				else if (Drop < -20.f) { Beat(Me, Skill, 0.f); }
				else if (Drop < Reach * 0.25f && Reach > 120.f) { Beat(Me, Skill, 0.f); }
				if (Reach < (Skill == 0 ? 170.f : 290.f)) { Press(Me, { EAnimalAction::Grab }); }
				Nearest = FMath::Min(Nearest, float(To.Size()));
				// Met by something on the way in, or gone past: up and out.
				const bool bBad = Skill == 2 && !Foe.Flight.IsAloft() && S.Now.Threat > 0.8f && !S.Now.bOpen && Reach < 190.f && Reach > 90.f && Dice.FRand() < Dt * 5.f;
				if (bBad || ModeTime > 2.4f || (To.Size() > Nearest + 70.0 && Nearest < 230.f)) { Enter(EMode::Away); Patience = 0.8f; }
				break;
			}
			case EMode::Hold:
			{
				if (!F.IsHolding()) { Enter(EMode::Away); Patience = 0.7f; break; }
				Press(Me, { EAnimalAction::Grab });
				if (!bLift)
				{
					// It stays where it is, so: tear, and go before the answer comes.
					Press(Me, { EAnimalAction::TorsoDown });
					if (Up < 120.f) { Beat(Me, Skill, 0.3f); }
					if (ModeTime > Patience || (Skill > 0 && S.Now.Threat > 0.7f && ModeTime > 0.35f)) { Me.Commands[EAnimalAction::Grab] = 0.f; Enter(EMode::Away); Patience = 0.8f; }
					break;
				}
				if (F.IsCarrying() && !bCounted) { bCounted = true; ++Lifted; }
				if (F.IsCarrying()) { Highest = FMath::Max(Highest, Up); }
				if (bSlam)
				{
					Press(Me, { EAnimalAction::TorsoDown });
					if (Up < 150.f || ModeTime > 7.f) { Me.Commands[EAnimalAction::Grab] = 0.f; Enter(EMode::Away); Patience = 0.6f; }
					break;
				}
				Beat(Me, Skill, 0.f);
				Steer(Me, Edge(Me, Me.Forward()), 0.5f);
				const bool bHigh = Up > 470.f && F.IsCarrying();
				if (bHigh || (F.IsCarrying() && (F.Grip < 0.3f || F.Breath < 0.25f)))
				{
					// From up here: let go, or go down with them.
					if (Skill > 0 && F.Grip > 0.45f && Dice.FRand() < 0.5f) { bSlam = true; }
					else { Me.Commands[EAnimalAction::Grab] = 0.f; Enter(EMode::Away); Patience = 0.6f; }
				}
				else if (ModeTime > 2.6f && !F.IsCarrying()) { bLift = false; ++TooHeavy; ModeTime = 0.f; Patience = 0.5f; Weighed = float(FFlightController::Heft(Foe)); } // Heavier than it looked.
				break;
			}
			case EMode::Away:
				Steer(Me, Edge(Me, (-In * (Far < 160.f ? 0.4f : 1.f) + Me.Forward() + Round * 0.5f).GetSafeNormal2D()), 1.f);
				Beat(Me, Skill, 0.f);
				if (Me.Trunk[0]->V.Z < -120.0) { Me.Commands[EAnimalAction::TorsoUp] = 1.f; }
				if (ModeTime > Patience) { Enter(F.Breath < (Skill == 2 ? 0.36f : 0.45f) || Passes > (Skill == 2 ? 5 : 3) ? EMode::Land : EMode::Climb); Goal = Dice.FRandRange(230.f, 360.f); }
				break;
			case EMode::Land:
			{
				// Down on the far side of the clearing, and not onto its face.
				const FVector Way = Edge(Me, (-In + Round * 0.6f).GetSafeNormal());
				if (Far < 420.f && Up < 170.f && F.Breath > 0.12f && !(Foe.Flight.IsAloft() && !Foe.Flight.IsDiving())) { Steer(Me, Way, 1.f); Beat(Me, Skill, 0.3f); break; }
				if (Up > 110.f) { Steer(Me, Way, 1.f); }
				else { Me.Commands[EAnimalAction::TorsoUp] = 0.7f; }
				if (Me.Trunk[0]->V.Z < -260.0) { Beat(Me, Skill, 0.f); }
				break;
			}
			default: break;
			}
			return true;
		}

	private:
		enum class EMode : uint8 { Ground, Climb, Stoop, Hold, Away, Land };
		EMode Mode = EMode::Ground;
		float Spent[6] = {}, Hurt[6] = {};
		float Was = 0.f;
		float ModeTime = 0.f, Patience = 0.1f, Goal = 300.f, Turn = 1.f, Nearest = 1e4f, Weighed = 0.f, Highest = 0.f;
		int32 Passes = 0, Stoops = 0, Caught = 0, TooHeavy = 0, Lifted = 0;
		bool bLift = false, bSlam = false, bCounted = false;

		void Enter(EMode M) { Mode = M; ModeTime = 0.f; bSlam = false; }

		/** The back of the neck, or the shoulders, whichever is higher and not all teeth. */
		static FVector Mark(const FAnimalSim& Foe) { return FMath::Lerp(Foe.Trunk.Last()->Com, Foe.Trunk[0]->Com, 0.35); }

		/** Can that be got off the ground? The easy one always thinks so. */
		bool Judge(const FAnimalSim& Me, const FAnimalSim& Foe, int32 Skill) const
		{
			if (Skill == 0) { return true; }
			// Feet dug in count for less when it arrives at a run.
			const float Mass = Foe.Species->TotalMass(), Weight = Me.Species->TotalMass() + Mass + (FFlightController::Heft(Foe) - Mass) * 0.2f;
			if (Weighed > 0.f && FFlightController::Heft(Foe) > Weighed * 0.9f) { return false; } // Tried that.
			return Me.Flight.Capacity() * (Skill == 2 ? 0.82f : 0.95f) > Weight;
		}

		/** Holding them down on foot. */
		bool OnTop(FAnimalSim& Me, const FAISenses& S, int32 Skill, FRandomStream& Dice)
		{
			if (Mode != EMode::Hold) { Enter(EMode::Hold); ++Caught; bLift = Judge(Me, *Me.Opponent, Skill); Patience = Dice.FRandRange(0.5f, 1.2f); }
			const bool bGo = ModeTime > Patience || (Skill > 0 && S.Now.Threat > 0.7f);
			if (bLift || bGo) { Me.Commands[EAnimalAction::Leap] = FMath::Fmod(ModeTime, 0.4f) < 0.2f ? 1.f : 0.f; }
			if (!bGo || bLift) { Press(Me, { EAnimalAction::Grab }); }
			if (!bLift) { Press(Me, { EAnimalAction::TorsoDown }); }
			return true;
		}

		/** The arrows, and N and M for in and out of the screen. */
		static void Steer(FAnimalSim& Me, const FVector& Way, float Amount)
		{
			const FVector Across = FVector::UpVector ^ Me.ScreenRight;
			const float X = float(Way | Me.ScreenRight) * Amount, Y = float(Way | Across) * Amount;
			Me.Commands[X > 0.f ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = FMath::Abs(X);
			Me.Commands[Y > 0.f ? EAnimalAction::StepOut : EAnimalAction::StepIn] = FMath::Abs(Y);
		}

		/** A press per stroke; the better it is, the nearer the top of it. */
		static void Beat(FAnimalSim& Me, int32 Skill, float Lazy)
		{
			const FFlightController& F = Me.Flight;
			if (Me.Clock < F.LastBeat + 0.05f) { Me.Commands[EAnimalAction::Leap] = 1.f; return; }
			if (Lazy > 0.f && Me.Clock < F.LastBeat + 0.4f + Lazy && Me.Trunk[0]->V.Z > -120.0) { return; }
			const float Now = (F.Wings[0].Flap + F.Wings[1].Flap) * 0.5f;
			const float Top = Skill == 2 ? 0.78f : Skill == 1 ? 0.60f : 0.40f;
			// From a glide the wings are level and will not come up by themselves.
			if (Now > Top || (Me.Clock > F.LastBeat + 0.75f && FMath::Fmod(Me.Clock, 0.2f) < 0.1f)) { Me.Commands[EAnimalAction::Leap] = 1.f; }
		}

		/** The clearing has an edge. */
		static FVector Edge(const FAnimalSim& Me, const FVector& Way)
		{
			const FVector Out(Me.Trunk[0]->Com.X, Me.Trunk[0]->Com.Y, 0);
			if (Out.Size() < 560.0 || (Way | Out) < 0.0) { return Way; }
			return (Way - Out.GetSafeNormal() * FMath::GetMappedRangeValueClamped(FVector2f(560.f, 800.f), FVector2f(0.5f, 2.f), float(Out.Size()))).GetSafeNormal(UE_SMALL_NUMBER, -Out.GetSafeNormal());
		}
	};
}

TUniquePtr<FAITactics> FAITactics::ForBird(FName Species)
{
	if (Species == TEXT("titanis")) { return MakeUnique<FTitanisTactics>(); }
	if (Species == TEXT("eagle")) { return MakeUnique<FEagleTactics>(); }
	return nullptr;
}
