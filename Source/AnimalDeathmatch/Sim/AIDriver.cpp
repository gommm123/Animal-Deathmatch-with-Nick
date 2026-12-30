#include "Sim/AIDriver.h"
#include "Sim/AnimalSim.h"

namespace
{
	constexpr int32 Key(EAnimalAction A) { return static_cast<int32>(A); }

	/** How far the head and trunk reach along a level direction. */
	double Front(const FAnimalSim& A, const FVector& Way)
	{
		double Best = -1e9;
		for (const FAnimalBody& B : A.Bodies)
		{
			if (B.IsLimb() || B.Part->Group == EAnimalGroup::Tail || B.Part->Group == EAnimalGroup::Jaw)
			{
				continue;
			}
			for (const FAnimalShape& S : B.Part->Shapes)
			{
				Best = FMath::Max3(Best, (B.ToWorld(S.From) | Way) + S.Radius, (B.ToWorld(S.To) | Way) + S.Radius);
			}
		}
		return Best;
	}

	/** Somebody very long and heavy, or somebody hanging on: they end up in places where the others never do. */
	bool IsOddPair(const FAnimalSim& A)
	{
		auto Odd = [](const FAnimalSim& X) { return X.Species->Charge > 0.f || X.Species->ClawHook > 0.f || X.Species->Hock > 0.f; };
		return Odd(A) || (A.Opponent && Odd(*A.Opponent));
	}

	void Press(FAnimalSim& A, std::initializer_list<EAnimalAction> Keys)
	{
		for (const EAnimalAction K : Keys)
		{
			A.Commands[K] = 1.f;
		}
	}

	/** A one-armed blow: lift, then bring it down, walking in behind it. */
	FAIMove ArmBlow(FName Name, bool bRight, float Lift, float Near, float Far, bool bCurl = false)
	{
		const int32 Up = Key(bRight ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderLUp);
		const int32 Down = Key(bRight ? EAnimalAction::ShoulderRDown : EAnimalAction::ShoulderLDown);
		const int32 Extend = Key(bRight ? EAnimalAction::ElbowRDown : EAnimalAction::ElbowLDown);
		FAIMove M;
		M.Name = Name;
		M.Wind = { { FAIKey::In, 0.f, -1.f }, { Up, 0.f, -1.f } };
		if (bCurl)
		{
			M.Wind.Add({ Key(bRight ? EAnimalAction::ElbowRUp : EAnimalAction::ElbowLUp), 0.f, Lift * 0.8f });
		}
		M.Ready = Lift;
		M.Wait = 0.6f;
		M.Strike = { { FAIKey::In, 0.f, 0.42f }, { Down, 0.03f, 0.42f }, { Extend, 0.f, 0.34f } };
		M.Length = 0.42f;
		M.Near = Near;
		M.Far = Far;
		return M;
	}

	/** Open wounds, keep them open, let time do the rest. */
	class FBearTactics : public FAITactics
	{
	public:
		FBearTactics()
		{
			Spacing = 35.f;
			FAIMove Right = ArmBlow(TEXT("claw_r"), true, 0.3f, -75.f, 10.f);
			Right.Hurt = 16.f;
			Right.Footing = 0.4f;
			FAIMove Left = ArmBlow(TEXT("claw_l"), false, 0.3f, -75.f, 10.f);
			Left.Hurt = 10.f;
			Left.Footing = 0.3f;

			FAIMove Maul;
			Maul.Name = TEXT("maul");
			Maul.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::TorsoUp), 0.f, -1.f }, { Key(EAnimalAction::ShoulderRUp), 0.f, -1.f }, { Key(EAnimalAction::ShoulderLUp), 0.08f, -1.f } };
			Maul.Ready = 0.56f;
			Maul.Wait = 0.6f;
			Maul.Strike = { { FAIKey::In, 0.f, 0.5f }, { Key(EAnimalAction::ShoulderRDown), 0.f, 0.4f }, { Key(EAnimalAction::ElbowRDown), 0.f, 0.35f },
				{ Key(EAnimalAction::ShoulderLDown), 0.14f, 0.5f }, { Key(EAnimalAction::ElbowLDown), 0.14f, 0.46f }, { Key(EAnimalAction::TorsoDown), 0.1f, 0.5f } };
			Maul.Length = 0.5f;
			Maul.Near = -50.f;
			Maul.Far = 70.f;
			Maul.Hurt = 32.f;
			Maul.Footing = 0.9f;

			FAIMove Bite;
			Bite.Name = TEXT("bite");
			Bite.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::NeckUp), 0.f, 0.2f } };
			Bite.Ready = 0.24f;
			Bite.Wait = 0.7f;
			Bite.Strike = { { FAIKey::In, 0.f, 0.5f }, { Key(EAnimalAction::NeckDown), 0.f, 0.3f }, { Key(EAnimalAction::TorsoDown), 0.f, 0.3f } };
			Bite.Length = 0.5f;
			Bite.Near = -80.f;
			Bite.Far = 14.f;
			Bite.bJaw = true;
			Bite.Hurt = 8.f;
			Bite.Footing = 0.6f;

			FAIMove Charge;
			Charge.Name = TEXT("charge");
			Charge.Wind = { { Key(EAnimalAction::Leap), 0.f, -1.f } };
			Charge.Ready = 0.5f;
			Charge.Wait = 0.3f;
			Charge.Strike = { { Key(EAnimalAction::ShoulderRUp), 0.f, 0.25f }, { Key(EAnimalAction::ShoulderRDown), 0.3f, 0.6f }, { Key(EAnimalAction::ElbowRDown), 0.3f, 0.6f } };
			Charge.Length = 0.7f;
			Charge.Near = -20.f;
			Charge.Far = 210.f;
			Charge.Hurt = 22.f;
			Charge.Footing = 1.f;
			FAIMove Hug;
			Hug.Name = TEXT("hug");
			Hug.Wind = { { FAIKey::In, 0.f, -1.f } };
			Hug.Ready = 0.1f;
			Hug.Wait = 0.6f;
			Hug.Strike = { { FAIKey::In, 0.f, 0.7f } };
			Hug.Length = 0.7f;
			Hug.Near = -85.f;
			Hug.Far = 12.f;
			Hug.bGrab = true;
			Hug.Hurt = 22.f;
			Hug.Footing = 0.3f;
			Moves = { Right, Left, Maul, Bite, Charge, Hug };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			if (M.Name == TEXT("claw_r")) { return 1.25f * ArmHealth(Me, true); }
			if (M.Name == TEXT("claw_l")) { return 1.25f * ArmHealth(Me, false); }
			if (M.Name == TEXT("maul")) { return (S.Now.bDown ? 1.7f : 0.7f) * FMath::Max(ArmHealth(Me, false), ArmHealth(Me, true)); }
			if (M.Name == TEXT("bite")) { return S.Now.Gap < 5.f ? 1.1f : 0.6f; }
			if (M.Name == TEXT("hug"))
			{
				// Close, both arms sound, steady on its feet; not again at once, and never at something that is up in the air.
				if (S.Now.bDown || S.Now.bHigh || Me.Paws.IsSpent() || Me.Balance.Footing < 0.5f || Me.Clock < Me.Paws.LostAt + 2.2f) { return 0.f; }
				return (S.Now.bOpen ? 2.3f : S.Now.Threat > 0.5f ? 0.9f : 1.9f) * FMath::Min(ArmHealth(Me, false), ArmHealth(Me, true));
			}
			return S.Now.Gap > 30.f ? 1.3f : 0.8f;
		}

		/** Already leaking badly: stay just out of reach and make them come. */
		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			auto Bleeding = [](const FAnimalSim& A)
			{
				float Sum = 0.f;
				for (const FAnimalBody& B : A.Bodies)
				{
					Sum += B.Injury.Bleeding;
				}
				return Sum;
			};
			return Bleeding(*Me.Opponent) > 1.6f && Me.Opponent->Health.BloodRatio() < 0.45f && !S.Now.bDown && Bleeding(Me) < 1.f;
		}

		/** Teeth in, then rake with both paws; the good ones alternate. */
		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			if (!Me.Bite.Gripped && Me.Paws.IsHolding())
			{
				Me.Commands[EAnimalAction::Grab] = 1.f;
				return Time < (Skill == 2 ? 3.4f : Skill == 1 ? 2.4f : 1.3f) && (Me.Paws.IsHugging() || Time < 0.6f);
			}
			const bool bRight = FMath::Fmod(Time, 0.56f) < 0.26f;
			if (bRight)
			{
				Press(Me, { EAnimalAction::ShoulderRUp, EAnimalAction::ElbowRUp });
			}
			else
			{
				Press(Me, { EAnimalAction::ShoulderRDown, EAnimalAction::ElbowRDown });
			}
			if (Skill < 2)
			{
				return Time < 1.f;
			}
			if (bRight)
			{
				Press(Me, { EAnimalAction::ShoulderLDown, EAnimalAction::ElbowLDown });
			}
			else
			{
				Press(Me, { EAnimalAction::ShoulderLUp, EAnimalAction::ElbowLUp });
			}
			Me.Commands[(Me.TowardOpponent() | Me.ScreenRight) > 0.0 ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = 1.f;
			return Time < 1.5f && Me.Balance.Footing > 0.2f && !(S.Now.Threat > 0.8f && Time > 0.5f);
		}
	};

	/** One huge blow at a time. Break an arm, then break the other one. */
	class FGorillaTactics : public FAITactics
	{
	public:
		FGorillaTactics()
		{
			Spacing = 70.f;
			FAIMove Overhand;
			Overhand.Name = TEXT("overhand");
			Overhand.Wind = { { FAIKey::In, 0.0f, -1.0f }, { Key(EAnimalAction::TorsoUp), 0.0f, -1.0f }, { Key(EAnimalAction::ShoulderRUp), 0.0f, -1.0f }, { Key(EAnimalAction::ShoulderLUp), 0.06f, -1.0f } };
			Overhand.Ready = 0.62f;
			Overhand.Wait = 0.8f;
			Overhand.Strike = { { FAIKey::In, 0.0f, 0.5f }, { Key(EAnimalAction::ShoulderRDown), 0.0f, 0.45f }, { Key(EAnimalAction::ElbowRDown), 0.0f, 0.4f }, { Key(EAnimalAction::ShoulderLDown), 0.07f, 0.5f }, { Key(EAnimalAction::ElbowLDown), 0.05f, 0.45f }, { Key(EAnimalAction::TorsoDown), 0.0f, 0.42f } };
			Overhand.Length = 0.5f;
			Overhand.Near = -60.0f;
			Overhand.Far = 25.0f;
			Overhand.Hurt = 22.0f;
			Overhand.Footing = 0.9f;

			FAIMove HammerR = ArmBlow(TEXT("hammer_r"), true, 0.4f, -50.0f, 38.0f, true);
			HammerR.Wait = 0.8f;
			HammerR.Wind.Append({ { Key(EAnimalAction::TorsoUp), 0.0f, 0.4f } });
			HammerR.Strike.Append({ { Key(EAnimalAction::TorsoDown), 0.05f, 0.4f } });
			HammerR.Hurt = 30.0f;
			HammerR.Footing = 1.0f;

			FAIMove HammerL = ArmBlow(TEXT("hammer_l"), false, 0.4f, -50.0f, 38.0f, true);
			HammerL.Wait = 0.8f;
			HammerL.Wind.Append({ { Key(EAnimalAction::TorsoUp), 0.0f, 0.4f } });
			HammerL.Strike.Append({ { Key(EAnimalAction::TorsoDown), 0.05f, 0.4f } });
			HammerL.Hurt = 24.0f;
			HammerL.Footing = 0.9f;

			FAIMove Bite;
			Bite.Name = TEXT("bite");
			Bite.Wind = { { FAIKey::In, 0.0f, -1.0f }, { Key(EAnimalAction::NeckUp), 0.0f, 0.2f } };
			Bite.Ready = 0.24f;
			Bite.Wait = 0.6f;
			Bite.Strike = { { FAIKey::In, 0.0f, 0.5f }, { Key(EAnimalAction::NeckDown), 0.0f, 0.3f }, { Key(EAnimalAction::TorsoDown), 0.0f, 0.3f } };
			Bite.Length = 0.45f;
			Bite.Near = -80.0f;
			Bite.Far = 8.0f;
			Bite.bJaw = true;
			Bite.Hurt = 5.0f;
			Bite.Footing = 0.5f;

			FAIMove Drop;
			Drop.Name = TEXT("drop");
			Drop.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f }, { Key(EAnimalAction::ShoulderRUp), 0.2f, -1.0f }, { Key(EAnimalAction::ShoulderLUp), 0.2f, -1.0f } };
			Drop.Ready = 0.5f;
			Drop.Wait = 0.3f;
			Drop.Strike = { { Key(EAnimalAction::ShoulderRUp), 0.0f, 0.22f }, { Key(EAnimalAction::ShoulderLUp), 0.0f, 0.22f }, { Key(EAnimalAction::ShoulderRDown), 0.24f, 0.65f }, { Key(EAnimalAction::ShoulderLDown), 0.24f, 0.65f }, { Key(EAnimalAction::TorsoDown), 0.24f, 0.6f } };
			Drop.Length = 0.7f;
			Drop.Near = -50.0f;
			Drop.Far = 25.0f;
			Drop.Hurt = 6.0f;
			Drop.Footing = 0.4f;

			FAIMove Wrestle;
			Wrestle.Name = TEXT("wrestle");
			Wrestle.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::ShoulderRUp), 0.f, 0.16f }, { Key(EAnimalAction::ShoulderLUp), 0.f, 0.16f } };
			Wrestle.Ready = 0.3f;
			Wrestle.Wait = 0.7f;
			Wrestle.Strike = { { FAIKey::In, 0.f, 0.6f }, { Key(EAnimalAction::ShoulderRDown), 0.f, 0.3f }, { Key(EAnimalAction::ShoulderLDown), 0.f, 0.3f } };
			Wrestle.Length = 0.6f;
			Wrestle.Near = -80.f;
			Wrestle.Far = 15.f;
			Wrestle.bGrab = true;
			Wrestle.Hurt = 8.f;
			Wrestle.Footing = 0.6f;

			Moves = { Wrestle, Overhand, HammerR, HammerL, Bite, Drop };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const float Arms = FMath::Max(ArmHealth(Me, false), ArmHealth(Me, true));
			if (M.Name == TEXT("overhand")) { return (S.Now.bDown || S.Now.bOpen ? 2.2f : 1.15f) * Arms * (Me.Opponent->Health.Concussion > 0.4f ? 1.25f : 1.f); }
			if (M.Name == TEXT("hammer_r")) { return 1.35f * ArmHealth(Me, true); }
			if (M.Name == TEXT("hammer_l")) { return 1.35f * ArmHealth(Me, false); }
			if (M.Name == TEXT("bite")) { return Arms > 0.3f ? 0.9f : 1.8f; }
			if (M.Name == TEXT("wrestle")) { return S.Now.bDown ? 1.5f : S.Now.Gap < 5.f && Me.Balance.Footing > 0.5f ? 1.0f : 0.3f; }
			return S.Now.bDown ? 0.9f : 0.45f;
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			const bool bUp = FMath::Fmod(Time, 0.7f) < 0.36f;
			if (!Me.Bite.Gripped)
			{
				// Hands full: one keeps the hold, the other hammers. Standing prey is driven back.
				Me.Commands[EAnimalAction::Grab] = 1.f;
				Press(Me, { bUp ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderRDown, EAnimalAction::TorsoDown });
				Me.Commands[(Me.TowardOpponent() | Me.ScreenRight) > 0.0 ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = 1.f;
				return Time < (Skill == 2 ? 2.2f : 1.3f) && Me.Balance.Footing > 0.2f;
			}
			// Hold the head still and hammer it.
			if (bUp)
			{
				Press(Me, { EAnimalAction::ShoulderRUp, EAnimalAction::ShoulderLUp });
			}
			else
			{
				Press(Me, { EAnimalAction::ShoulderRDown, EAnimalAction::ElbowRDown, EAnimalAction::ShoulderLDown, EAnimalAction::ElbowLDown });
			}
			return Time < (Skill == 2 ? 1.4f : 0.7f);
		}
	};

	/** In fast, hang on, bite, out again before the answer arrives. */
	class FTigerTactics : public FAITactics
	{
	public:
		FTigerTactics()
		{
			Spacing = 175.f;
			FAIMove Pounce;
			Pounce.Name = TEXT("pounce");
			Pounce.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f } };
			Pounce.Ready = 0.36f;
			Pounce.Wait = 0.5f;
			Pounce.Strike = { { Key(EAnimalAction::ShoulderRUp), 0.0f, 0.3f }, { Key(EAnimalAction::ShoulderLUp), 0.0f, 0.3f } };
			Pounce.Length = 0.75f;
			Pounce.Near = 0.0f;
			Pounce.Far = 215.0f;
			Pounce.bJaw = true;
			Pounce.bGrab = true;
			Pounce.Hurt = 11.0f;
			Pounce.Footing = 0.95f;

			FAIMove LeapingMaul;
			LeapingMaul.Name = TEXT("leaping_maul");
			LeapingMaul.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f }, { Key(EAnimalAction::TorsoUp), 0.25f, -1.0f } };
			LeapingMaul.Ready = 0.38f;
			LeapingMaul.Wait = 0.4f;
			LeapingMaul.Strike = { { Key(EAnimalAction::TorsoUp), 0.0f, 0.1f }, { Key(EAnimalAction::ShoulderRUp), 0.0f, 0.28f }, { Key(EAnimalAction::ShoulderLUp), 0.0f, 0.34f }, { Key(EAnimalAction::ShoulderRDown), 0.3f, 0.7f }, { Key(EAnimalAction::ElbowRDown), 0.3f, 0.6f }, { Key(EAnimalAction::ShoulderLDown), 0.38f, 0.75f }, { Key(EAnimalAction::ElbowLDown), 0.38f, 0.7f } };
			LeapingMaul.Length = 0.8f;
			LeapingMaul.Near = -40.0f;
			LeapingMaul.Far = 50.0f;
			LeapingMaul.Hurt = 10.0f;
			LeapingMaul.Footing = 0.95f;

			FAIMove RakeR = ArmBlow(TEXT("rake_r"), true, 0.26f, -70.0f, 4.0f, false);
			RakeR.Wait = 0.6f;
			RakeR.Hurt = 6.0f;
			RakeR.Footing = 0.15f;

			FAIMove RakeL = ArmBlow(TEXT("rake_l"), false, 0.26f, -70.0f, 4.0f, false);
			RakeL.Wait = 0.6f;
			RakeL.Hurt = 5.0f;
			RakeL.Footing = 0.12f;

			FAIMove Fury;
			Fury.Name = TEXT("fury");
			Fury.Wind = { { FAIKey::In, 0.0f, -1.0f }, { Key(EAnimalAction::ShoulderRUp), 0.0f, -1.0f } };
			Fury.Ready = 0.18f;
			Fury.Wait = 0.4f;
			Fury.Strike = { { FAIKey::In, 0.0f, 0.5f }, { Key(EAnimalAction::ShoulderRDown), 0.0f, 0.22f }, { Key(EAnimalAction::ElbowRDown), 0.0f, 0.2f }, { Key(EAnimalAction::ShoulderLUp), 0.0f, 0.2f }, { Key(EAnimalAction::ShoulderLDown), 0.22f, 0.44f }, { Key(EAnimalAction::ElbowLDown), 0.22f, 0.42f }, { Key(EAnimalAction::ShoulderRUp), 0.24f, 0.44f }, { Key(EAnimalAction::ShoulderRDown), 0.46f, 0.68f }, { Key(EAnimalAction::ElbowRDown), 0.46f, 0.66f }, { Key(EAnimalAction::ShoulderLUp), 0.46f, 0.66f }, { Key(EAnimalAction::ShoulderLDown), 0.68f, 0.9f }, { Key(EAnimalAction::ElbowLDown), 0.68f, 0.9f } };
			Fury.Length = 0.92f;
			Fury.Near = -60.0f;
			Fury.Far = 32.0f;
			Fury.Hurt = 30.0f;
			Fury.Footing = 0.5f;

			FAIMove DownwardRake = ArmBlow(TEXT("downward_rake"), true, 0.36f, -50.0f, 42.0f, true);
			DownwardRake.Wait = 0.6f;
			DownwardRake.Wind.Append({ { Key(EAnimalAction::TorsoUp), 0.0f, -1.0f } });
			DownwardRake.Strike.Append({ { Key(EAnimalAction::TorsoDown), 0.05f, 0.4f } });
			DownwardRake.Hurt = 7.0f;
			DownwardRake.Footing = 0.2f;

			FAIMove ThroatClamp;
			ThroatClamp.Name = TEXT("throat_clamp");
			ThroatClamp.Wind = { { FAIKey::In, 0.0f, -1.0f }, { Key(EAnimalAction::NeckUp), 0.0f, -1.0f }, { Key(EAnimalAction::HeadDown), 0.1f, -1.0f } };
			ThroatClamp.Ready = 0.16f;
			ThroatClamp.Wait = 0.7f;
			ThroatClamp.Strike = { { FAIKey::In, 0.0f, 0.5f }, { Key(EAnimalAction::NeckDown), 0.0f, 0.25f } };
			ThroatClamp.Length = 0.4f;
			ThroatClamp.Near = -80.0f;
			ThroatClamp.Far = 12.0f;
			ThroatClamp.bJaw = true;
			ThroatClamp.bGrab = true;
			ThroatClamp.Hurt = 9.0f;
			ThroatClamp.Footing = 0.6f;

			FAIMove KickOff;
			KickOff.Name = TEXT("kick_off");
			KickOff.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f }, { FAIKey::Out, 0.1f, -1.0f } };
			KickOff.Ready = 0.22f;
			KickOff.Wait = 0.1f;
			KickOff.Strike = { { FAIKey::Out, 0.0f, 0.3f } };
			KickOff.Length = 0.45f;
			KickOff.Near = -140.0f;
			KickOff.Far = 40.0f;
			KickOff.Hurt = 2.0f;
			KickOff.Footing = 0.4f;

			Moves = { Pounce, LeapingMaul, RakeR, RakeL, Fury, DownwardRake, ThroatClamp, KickOff };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const bool bFree = S.Now.bOpen || S.Now.bDown;
			if (M.Name == TEXT("pounce")) { return S.Now.bOpen ? 2.f : S.Now.bArmUp ? 0.7f : 1.45f; }
			if (M.Name == TEXT("leaping_maul")) { return S.Now.bDown ? 1.5f : 0.8f; }
			if (M.Name == TEXT("rake_r")) { return ArmHealth(Me, true); }
			if (M.Name == TEXT("rake_l")) { return ArmHealth(Me, false); }
			if (M.Name == TEXT("fury")) { return (bFree ? 1.7f : 1.f) * ArmHealth(Me, true); }
			if (M.Name == TEXT("downward_rake")) { return (S.Now.bDown ? 1.4f : 0.7f) * ArmHealth(Me, true); }
			if (M.Name == TEXT("throat_clamp")) { return S.Now.Gap < 5.f ? 1.35f : 0.6f; }
			return S.Now.Threat > 0.5f && S.Now.Gap < 25.f ? 2.4f : 0.f; // Kick off and away.
		}

		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			return Me.Health.Consciousness < 45.f && !S.Now.bDown;
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			if (!Me.Bite.Gripped)
			{
				// Pinned but not biting yet: open up and go for the neck.
				Me.Commands[EAnimalAction::Grab] = 1.f;
				if (!Me.Bite.TargetInMouth() || !Me.Bite.IsArmed())
				{
					Press(Me, { EAnimalAction::JawOpen, EAnimalAction::NeckDown });
				}
				return Time < 2.2f;
			}
			if (Skill < 2)
			{
				Me.Commands[EAnimalAction::Grab] = 1.f;
				return Time < 2.2f;
			}
			// One paw pins, the other digs. Standing prey gets both.
			if (FMath::Fmod(Time, 0.44f) < 0.2f)
			{
				Press(Me, { EAnimalAction::ShoulderRUp, EAnimalAction::ElbowRUp, EAnimalAction::ShoulderLDown, EAnimalAction::ElbowLDown });
			}
			else
			{
				Press(Me, { EAnimalAction::ShoulderRDown, EAnimalAction::ElbowRDown, EAnimalAction::ShoulderLUp, EAnimalAction::ElbowLUp });
			}
			Me.Commands[(Me.TowardOpponent() | Me.ScreenRight) > 0.0 ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = 1.f;
			return Time < 3.f && Me.Balance.Footing > 0.18f;
		}
	};

	/** Get the teeth in. Everything else is a way of getting the teeth in. */
	class FCrocodileTactics : public FAITactics
	{
	public:
		FCrocodileTactics()
		{
			Spacing = 90.f;
			FAIMove Snap;
			Snap.Name = TEXT("snap");
			Snap.Wind = { { FAIKey::In, 0.0f, -1.0f }, { Key(EAnimalAction::NeckUp), 0.0f, 0.14f } };
			Snap.Ready = 0.2f;
			Snap.Wait = 0.9f;
			Snap.Strike = { { FAIKey::In, 0.0f, 0.5f }, { Key(EAnimalAction::NeckDown), 0.0f, 0.18f } };
			Snap.Length = 0.4f;
			Snap.Near = -70.0f;
			Snap.Far = 0.0f;
			Snap.bJaw = true;
			Snap.Hurt = 10.0f;
			Snap.Footing = 0.35f;

			FAIMove SnapLunge;
			SnapLunge.Name = TEXT("snap_lunge");
			SnapLunge.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f } };
			SnapLunge.Ready = 0.26f;
			SnapLunge.Wait = 0.5f;
			SnapLunge.Length = 0.55f;
			SnapLunge.Near = -40.0f;
			SnapLunge.Far = 140.0f;
			SnapLunge.bJaw = true;
			SnapLunge.Hurt = 15.0f;
			SnapLunge.Footing = 0.85f;

			FAIMove Ambush;
			Ambush.Name = TEXT("ambush");
			Ambush.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f }, { Key(EAnimalAction::TorsoDown), 0.0f, -1.0f } };
			Ambush.Ready = 0.42f;
			Ambush.Wait = 0.7f;
			Ambush.Length = 0.7f;
			Ambush.Near = 20.0f;
			Ambush.Far = 160.0f;
			Ambush.bJaw = true;
			Ambush.Hurt = 15.0f;
			Ambush.Footing = 1.0f;

			FAIMove BodySlam;
			BodySlam.Name = TEXT("body_slam");
			BodySlam.Wind = { { Key(EAnimalAction::Leap), 0.0f, -1.0f }, { Key(EAnimalAction::TorsoUp), 0.0f, -1.0f } };
			BodySlam.Ready = 0.42f;
			BodySlam.Wait = 0.4f;
			BodySlam.Strike = { { Key(EAnimalAction::TorsoUp), 0.0f, 0.16f }, { Key(EAnimalAction::TorsoDown), 0.22f, 0.6f } };
			BodySlam.Length = 0.7f;
			BodySlam.Near = -40.0f;
			BodySlam.Far = 140.0f;
			BodySlam.Hurt = 3.0f;
			BodySlam.Footing = 1.0f;

			FAIMove TailWhip;
			TailWhip.Name = TEXT("tail_whip");
			TailWhip.Wind = { { Key(EAnimalAction::Turn), 0.0f, 0.06f } };
			TailWhip.Ready = 0.08f;
			TailWhip.Wait = 0.1f;
			TailWhip.Strike = { { FAIKey::In, 0.0f, 0.7f }, { Key(EAnimalAction::TailUp), 0.1f, 0.6f }, { Key(EAnimalAction::TailDown), 0.6f, 0.9f }, { Key(EAnimalAction::Turn), 0.95f, 1.02f } };
			TailWhip.Length = 1.1f;
			TailWhip.Near = -60.0f;
			TailWhip.Far = 140.0f;
			TailWhip.Hurt = 18.0f;
			TailWhip.Footing = 1.0f;

			Moves = { Snap, SnapLunge, Ambush, BodySlam, TailWhip };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const float Teeth = Me.Jaw->Child->Injury.Strength();
			if (M.Name == TEXT("snap")) { return 1.7f * Teeth; }
			if (M.Name == TEXT("snap_lunge")) { return (S.Now.bOpen ? 2.f : 1.5f) * Teeth; }
			if (M.Name == TEXT("ambush")) { return (S.Now.Closing > 60.f || S.Now.bOpen ? 1.8f : 1.1f) * Teeth; }
			if (M.Name == TEXT("body_slam")) { return S.Now.bDown ? 1.3f : 0.55f; }
			return S.Now.Threat > 0.4f ? 1.3f : 0.5f; // Tail whip.
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			const FBiteSystem& Mouth = Me.Bite;
			bool bReady = Mouth.RollFuel > (Mouth.bRolling ? 0.35f : 0.6f);
			if (Skill == 0 && Time < 1.2f)
			{
				bReady = false;
			}
			if ((Time > 0.12f && bReady) || (Mouth.bRolling && Mouth.RollFuel > 0.04f))
			{
				Press(Me, { EAnimalAction::TorsoDown, EAnimalAction::TailDown });
				return true;
			}
			// Drag them somewhere they do not want to be.
			Me.Commands[Me.Facing() > 0.f ? EAnimalAction::WalkLeft : EAnimalAction::WalkRight] = 1.f;
			if (Me.Opponent->Struggle > 0.6f)
			{
				Press(Me, { FMath::Fmod(Time, 0.4f) < 0.2f ? EAnimalAction::TorsoDown : EAnimalAction::TorsoUp });
			}
			return true;
		}
	};

	/** Hands, feet, hands. Wear it down from the edge of its reach, and when it is open or
	    unsteady, put both feet through it. */
	class FKangarooTactics : public FAITactics
	{
	public:
		FKangarooTactics()
		{
			Spacing = 62.f;
			const int32 L = Key(EAnimalAction::ShoulderLUp), R = Key(EAnimalAction::ShoulderRUp);
			auto Punches = [](const TCHAR* Name, std::initializer_list<FAIKey> Strike, float Length, float Far, float Hurt, float Footing)
			{
				FAIMove M;
				M.Name = Name;
				M.Wind = { { FAIKey::In, 0.f, -1.f } };
				M.Ready = 0.04f;
				M.Wait = 0.7f;
				M.Strike = Strike;
				M.Length = Length;
				M.Near = -75.f;
				M.Far = Far;
				M.Hurt = Hurt;
				M.Footing = Footing;
				return M;
			};
			const FAIMove Jab = Punches(TEXT("jab"), { { L, 0.f, 0.13f } }, 0.24f, 0.f, 4.f, 0.12f);
			const FAIMove Cross = Punches(TEXT("cross"), { { R, 0.f, 0.14f }, { FAIKey::In, 0.f, 0.12f } }, 0.27f, 2.f, 5.f, 0.15f);
			const FAIMove OneTwo = Punches(TEXT("one_two"), { { L, 0.f, 0.12f }, { FAIKey::In, 0.f, 0.3f }, { R, 0.17f, 0.31f } }, 0.42f, 0.f, 10.f, 0.3f);
			const FAIMove Flurry = Punches(TEXT("flurry"), { { FAIKey::In, 0.f, 0.8f }, { L, 0.f, 0.12f }, { R, 0.17f, 0.30f }, { L, 0.35f, 0.47f }, { R, 0.52f, 0.65f }, { L, 0.70f, 0.82f } }, 0.92f, -8.f, 20.f, 0.55f);
			const FAIMove Uppercut = Punches(TEXT("uppercut"), { { FAIKey::In, 0.f, 0.3f }, { R, 0.f, 0.2f }, { Key(EAnimalAction::ElbowRUp), 0.f, 0.2f } }, 0.34f, -22.f, 6.f, 0.25f);
			FAIMove Kick;
			Kick.Name = TEXT("kick");
			Kick.Wind = { { Key(EAnimalAction::Grab), 0.f, -1.f } };
			Kick.Ready = 0.40f;
			Kick.Wait = 0.35f;
			Kick.Length = 0.62f;
			Kick.Near = -70.f;
			Kick.Far = 75.f;
			Kick.Hurt = 12.f; // It is worth more, but never by itself: see Value.
			Kick.Footing = 0.45f;
			Moves = { Jab, Cross, OneTwo, Flurry, Uppercut, Kick };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const float Left = ArmHealth(Me, false), Right = ArmHealth(Me, true);
			const bool bOpen = S.Now.bOpen || S.Now.bDown;
			if (M.Name == TEXT("jab")) { return 1.0f * Left; }
			if (M.Name == TEXT("cross")) { return 1.1f * Right; }
			if (M.Name == TEXT("one_two")) { return (bOpen ? 1.7f : 1.35f) * FMath::Min(Left, Right); }
			if (M.Name == TEXT("flurry")) { return (bOpen ? 2.1f : S.Now.Threat > 0.3f ? 0.5f : 1.0f) * FMath::Min(Left, Right); }
			if (M.Name == TEXT("uppercut")) { return (S.Now.Gap < -25.f ? 1.4f : 0.5f) * Right; }
			// Everything goes into a kick, so there has to be something to kick: a miss is a disaster.
			if (Me.Clock < Me.Boxer.LastKick + (bOpen ? 2.2f : 5.f))
			{
				return 0.f; // Work with the hands until they are tired of watching the feet.
			}
			const float Legs = Me.Health.LegSupport();
			const float Shaky = Me.Opponent->Balance.Footing < 0.55f ? 0.8f : 0.f;
			const float NoHands = FMath::Max(Left, Right) < 0.45f ? 0.9f : 0.f;
			return ((bOpen ? 2.2f : S.Now.Closing > 140.f ? 1.3f : 0.6f) + Shaky + NoHands) * Legs;
		}

		virtual bool Crowded(const FAISenses& S, const FAnimalSim& Me) const override
		{
			return S.Now.Gap < -52.f && !S.Now.bOpen && !S.Now.bDown && Me.Clock > Me.Boxer.LastKick + 1.4f;
		}

		/** Out from under it: round the outside of a swinging arm, back from teeth. */
		virtual TArray<EAnimalAction> Evade(const FAnimalSim& Me, const FAISenses& S, FRandomStream& Dice) const override
		{
			const FAnimalSim& Foe = *Me.Opponent;
			const bool bRight = Foe.Limb(EAnimalGroup::Arm, EAnimalSide::Right).Upper->Angle < -0.6f, bLeft = Foe.Limb(EAnimalGroup::Arm, EAnimalSide::Left).Upper->Angle < -0.6f;
			if (Foe.Leap.bLeaping || Foe.Bite.JawOpenRatio() > 0.4f || bRight == bLeft)
			{
				return Dice.FRand() < 0.6f ? TArray<EAnimalAction>{ EAnimalAction::TorsoUp } : TArray<EAnimalAction>{ Dice.FRand() < 0.5f ? EAnimalAction::StepIn : EAnimalAction::StepOut };
			}
			// Its right arm sweeps from its right: slip to its left, which is our own right.
			const FVector Way = Foe.Rightward() * (bRight ? -1.f : 1.f);
			const float Side = (Way | Me.Rightward()) * Me.Facing();
			return { Side > 0.f ? EAnimalAction::StepOut : EAnimalAction::StepIn };
		}

		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			return Me.Health.Consciousness < 50.f && !S.Now.bDown;
		}
	};

	/** Get the hooks in, then never let it stand comfortably again: haul, throw, bite. */
	class FLionTactics : public FAITactics
	{
		mutable float Longest = 0.f, Hauling = 0.f, Climbing = 0.f, LostSeen = -100.f, Blood = 1.f, Awake = 100.f;
		mutable int32 Holds = 0, Throws = 0, Bites = 0, Broken = 0;
		mutable bool bStood = false, bTeeth = false;

	public:
		virtual FString Note() const override
		{
			return FString::Printf(TEXT("; hooked on %d times, longest %.1f s; hauled %.1f s, climbed %.1f s, threw %d, bit %d while hooked; grip broken %d; blood %.0f%% awake %.0f"), Holds, Longest, Hauling, Climbing, Throws, Bites, Broken, Blood * 100.f, Awake);
		}

		FLionTactics()
		{
			Spacing = 85.f;
			FAIMove Hook;
			Hook.Name = TEXT("hook");
			Hook.Wind = { { FAIKey::In, 0.f, -1.f } };
			Hook.Ready = 0.05f;
			Hook.Wait = 0.8f;
			Hook.Strike = { { FAIKey::In, 0.f, 0.55f } };
			Hook.Length = 0.72f;
			Hook.Near = -80.f;
			Hook.Far = 34.f;
			Hook.bGrab = true;
			Hook.Hurt = 13.f;
			Hook.Footing = 0.7f;

			FAIMove Lunge;
			Lunge.Name = TEXT("hook_lunge");
			Lunge.Wind = { { Key(EAnimalAction::Leap), 0.f, -1.f } };
			Lunge.Ready = 0.34f;
			Lunge.Wait = 0.4f;
			Lunge.Length = 0.8f;
			Lunge.Near = 40.f;
			Lunge.Far = 175.f;
			Lunge.bGrab = true;
			Lunge.Hurt = 14.f;
			Lunge.Footing = 0.8f;

			FAIMove PawR = ArmBlow(TEXT("paw_r"), true, 0.3f, -75.f, 12.f);
			PawR.Hurt = 13.f;
			PawR.Footing = 0.4f;
			FAIMove PawL = ArmBlow(TEXT("paw_l"), false, 0.3f, -75.f, 12.f);
			PawL.Hurt = 10.f;
			PawL.Footing = 0.35f;

			FAIMove Maul;
			Maul.Name = TEXT("maul");
			Maul.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::TorsoUp), 0.f, -1.f }, { Key(EAnimalAction::ShoulderRUp), 0.f, -1.f }, { Key(EAnimalAction::ShoulderLUp), 0.08f, -1.f } };
			Maul.Ready = 0.55f;
			Maul.Wait = 0.6f;
			Maul.Strike = { { FAIKey::In, 0.f, 0.5f }, { Key(EAnimalAction::ShoulderRDown), 0.f, 0.4f }, { Key(EAnimalAction::ElbowRDown), 0.f, 0.35f },
				{ Key(EAnimalAction::ShoulderLDown), 0.12f, 0.5f }, { Key(EAnimalAction::ElbowLDown), 0.12f, 0.46f }, { Key(EAnimalAction::TorsoDown), 0.1f, 0.5f } };
			Maul.Length = 0.5f;
			Maul.Near = -55.f;
			Maul.Far = 45.f;
			Maul.Hurt = 20.f;
			Maul.Footing = 0.8f;

			FAIMove Bite;
			Bite.Name = TEXT("bite");
			Bite.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::NeckUp), 0.f, 0.2f } };
			Bite.Ready = 0.22f;
			Bite.Wait = 0.7f;
			Bite.Strike = { { FAIKey::In, 0.f, 0.5f }, { Key(EAnimalAction::NeckDown), 0.f, 0.3f } };
			Bite.Length = 0.45f;
			Bite.Near = -80.f;
			Bite.Far = 12.f;
			Bite.bJaw = true;
			Bite.Hurt = 10.f;
			Bite.Footing = 0.5f;
			Moves = { Hook, Lunge, PawR, PawL, Maul, Bite };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const FGrabSystem& P = Me.Paws;
			const bool bFresh = Me.Clock > P.LostAt + 1.1f && Me.Clock > P.MissedAt + 1.3f;
			Blood = Me.Health.BloodRatio(); Awake = Me.Health.Consciousness;
			const float Arms = FMath::Max(ArmHealth(Me, false), ArmHealth(Me, true));
			// One that is still swinging, or thrashing, only tears itself off again.
			const float Calm = S.Now.bArmUp ? 0.6f : 1.f;
			if (M.Name == TEXT("hook")) { return (bFresh ? (S.Now.bOpen || S.Now.bDown ? 2.2f : 1.75f) * Calm : 0.25f) * Arms; }
			if (M.Name == TEXT("hook_lunge")) { return (bFresh ? (S.Now.bOpen ? 1.8f : 1.05f) * Calm : 0.2f) * Arms; }
			if (M.Name == TEXT("paw_r")) { return (bFresh ? 0.8f : 1.6f) * ArmHealth(Me, true); } // Just lost its hold: hit them while they are still off balance.
			if (M.Name == TEXT("paw_l")) { return (bFresh ? 0.75f : 1.5f) * ArmHealth(Me, false); }
			if (M.Name == TEXT("maul")) { return (S.Now.bDown ? 1.5f : 0.55f) * Arms; }
			return S.Now.bDown ? 1.6f : S.Now.Gap < 0.f ? 1.0f + 0.8f * (1.f - Arms) : 0.5f;
		}

		virtual bool WantsDistance(const FAISenses& S, const FAnimalSim& Me) const override
		{
			return Me.Clock < Me.Paws.LostAt + 0.8f && Me.Balance.Footing < 0.45f && !S.Now.bDown;
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			const FAnimalSim& Foe = *Me.Opponent;
			const bool bToward = (Me.TowardOpponent() | Me.ScreenRight) > 0.0;
			const EAnimalAction In = bToward ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft, Out = bToward ? EAnimalAction::WalkLeft : EAnimalAction::WalkRight;
			Me.Commands[EAnimalAction::Grab] = 1.f;
			const float Dt = 1.f / 120.f;
			if (Time < 1.5f * Dt) { ++Holds; bStood = !S.Now.bDown; bTeeth = false; }
			Longest = FMath::Max(Longest, Time);
			Throws += bStood && !Foe.Balance.IsStanding() && Me.Paws.IsHolding();
			bStood = Foe.Balance.IsStanding();
			Bites += Me.Bite.Gripped && !bTeeth && Me.Paws.IsHolding();
			bTeeth = Me.Bite.Gripped != nullptr;
			if (Me.Paws.LostAt > LostSeen) { LostSeen = Me.Paws.LostAt; ++Broken; }
			Hauling += Me.Paws.IsHauling() ? Dt : 0.f;
			if (Me.Bite.Gripped)
			{
				// Teeth in as well: hang on, drag, and worry at it.
				Press(Me, { FMath::Fmod(Time, 0.34f) < 0.17f ? EAnimalAction::HeadUp : EAnimalAction::HeadDown });
				if (S.Now.bDown) { Press(Me, { EAnimalAction::TorsoDown }); }
				else { Me.Commands[Out] = 1.f; }
				return Time < (Skill == 2 ? 5.5f : 3.f);
			}
			// Whatever comes near the mouth gets bitten; the easy level forgets to.
			const bool bNear = Me.Bite.TargetInMouth(S.Now.bDown ? 40.f : 16.f) != nullptr;
			if (Skill > 0 && (bNear || Me.Bite.IsArmed()) && Time > (Skill == 2 ? 0.25f : 0.7f))
			{
				if (!(Me.Bite.IsArmed() && Me.Bite.TargetInMouth(-3.f))) { Me.Commands[EAnimalAction::JawOpen] = 1.f; }
			}
			if (S.Now.bDown)
			{
				Press(Me, { EAnimalAction::TorsoDown, EAnimalAction::NeckDown });
				Me.Commands[In] = 0.6f;
				return Time < 6.f;
			}
			// Pull until it is stumbling after its own legs, then go up and over it.
			const bool bGoing = Foe.Balance.Footing < 0.5f;
			const float Beat = FMath::Fmod(Time, 2.1f);
			if (Skill > 0 && (bGoing || Beat > 1.25f))
			{
				Press(Me, { EAnimalAction::TorsoUp });
				Me.Commands[In] = 1.f;
				Climbing += Dt;
			}
			else
			{
				Me.Commands[Out] = 1.f;
			}
			// Coming loose anyway: better let go now, with a paw free to hit with.
			if (Skill == 2 && Me.Paws.Grip < 0.16f && Time > 0.6f) { return false; }
			return Time < (Skill == 2 ? 7.f : 4.f);
		}
	};

	/** Forward. Close enough to bite, or far enough to run at them; nothing in between is comfortable. */
	class FHippoTactics : public FAITactics
	{
		/** When it last had somebody in its mouth. */
		mutable float LetGo = -100.f;
		mutable float Seen = -100.f, Blood = 1.f, Awake = 100.f, Longest = 0.f;
		mutable float Hurt[4] = {};
		mutable int32 Charges = 0, Misses = 0, Grips = 0;

	public:
		FHippoTactics()
		{
			Spacing = 45.f;
			FAIMove Bite;
			Bite.Name = TEXT("bite");
			Bite.Wind = { { FAIKey::In, 0.f, -1.f } };
			Bite.Ready = 0.30f;
			Bite.Wait = 1.0f;
			Bite.Strike = { { FAIKey::In, 0.f, 0.8f } };
			Bite.Length = 0.8f; // It takes that long to get a mouth this size round something. Any less and it shuts just in front of them.
			Bite.Near = -90.f;
			Bite.Far = 14.f;
			Bite.bJaw = true;
			Bite.Hurt = 18.f;
			Bite.Footing = 0.5f;

			FAIMove Charge;
			Charge.Name = TEXT("charge");
			Charge.Wind = { { Key(EAnimalAction::Leap), 0.f, -1.f } };
			Charge.Ready = 0.5f;
			Charge.Wait = 0.45f;
			Charge.Strike = { { FAIKey::In, 0.f, 1.f } };
			Charge.Length = 1.05f;
			Charge.Near = 90.f;
			Charge.Far = 430.f;
			Charge.Hurt = 17.f;
			Charge.Footing = 1.f;

			FAIMove Jaws = Charge; // The same, mouth first.
			Jaws.Name = TEXT("charge_bite");
			Jaws.bJaw = true;
			Jaws.Near = 60.f;
			Jaws.Far = 330.f;
			Jaws.Hurt = 22.f;

			FAIMove Slam = Charge;
			Slam.Name = TEXT("body_slam");
			Slam.Strike = { { Key(EAnimalAction::TorsoUp), 0.22f, 0.7f } };
			Slam.Near = 60.f;
			Slam.Far = 200.f;
			Slam.Hurt = 13.f;

			FAIMove Sweep;
			Sweep.Name = TEXT("head_sweep");
			Sweep.Wind = { { Key(EAnimalAction::Grab), 0.f, -1.f }, { FAIKey::In, 0.f, -1.f } };
			Sweep.Ready = 0.22f;
			Sweep.Wait = 0.34f;
			Sweep.Strike = { { FAIKey::In, 0.f, 0.3f } };
			Sweep.Length = 0.46f;
			Sweep.Near = -90.f;
			Sweep.Far = 22.f;
			Sweep.Hurt = 11.f;
			Sweep.Footing = 0.7f;

			FAIMove Stomp;
			Stomp.Name = TEXT("stomp");
			Stomp.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::TorsoUp), 0.f, -1.f } };
			Stomp.Ready = 0.42f;
			Stomp.Wait = 0.5f;
			Stomp.Strike = { { Key(EAnimalAction::TorsoDown), 0.f, 0.4f }, { FAIKey::In, 0.f, 0.4f } };
			Stomp.Length = 0.5f;
			Stomp.Near = -300.f;
			Stomp.Far = -5.f;
			Stomp.Hurt = 13.f;
			Stomp.Footing = 0.4f;
			Moves = { Bite, Charge, Jaws, Slam, Sweep, Stomp };
		}

		virtual FString Note() const override
		{
			return FString::Printf(TEXT("; %d charges, %d into nothing; %d grips, longest %.1f s; blood %.0f%% awake %.0f; hurt: head %.0f neck %.0f chest %.0f belly %.0f"), Charges, Misses, Grips, Longest, Blood * 100.f, Awake, Hurt[0], Hurt[1], Hurt[2], Hurt[3]);
		}

		/** How far off its nose they are standing, radians. */
		static float Off(const FAnimalSim& Me)
		{
			const FVector To = Me.TowardOpponent();
			return FMath::Abs(FMath::UnwindRadians(FMath::Atan2(To.Y, To.X) - FAnimalSim::YawOf(*Me.Trunk.Last())));
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			const float Teeth = Me.Jaw->Child->Injury.Strength();
			const float Aside = Off(Me);
			Blood = Me.Health.BloodRatio(); Awake = Me.Health.Consciousness;
			Hurt[0] = Me.Head->Injury.Total(); Hurt[1] = Me.Neck->Child->Injury.Total(); Hurt[2] = Me.Trunk.Last()->Injury.Total(); Hurt[3] = Me.Trunk[0]->Injury.Total();
			if (Me.Bulk.LastCharge > Seen) { Seen = Me.Bulk.LastCharge; ++Charges; Misses += Me.Bulk.MissedAt > Me.Bulk.LastCharge; }
			// Having let go of them it needs a breath before the jaws are any good again.
			const float Breath = Me.Clock < LetGo + (S.Now.bDown ? 2.0f : 3.5f) ? 0.35f : 1.f;
			if (M.Name == TEXT("bite")) { return (S.Now.bOpen || S.Now.bDown ? 2.2f : 1.6f) * Teeth * Breath * (Aside > 0.6f ? 0.3f : 1.f); }
			if (M.Name == TEXT("head_sweep")) { return Aside > 0.45f ? 2.2f : 0.45f + 0.9f * (1.f - Teeth) + (Me.Opponent->Balance.Footing < 0.4f ? 0.4f : 0.f); } // For whoever is beside it, or nearly over already.
			if (M.Name == TEXT("stomp")) { return S.Now.bDown ? 1.2f : 0.12f; }
			// A charge goes where the nose points and nowhere else.
			if (Aside > 0.32f) { return 0.f; }
			const float Dodging = FMath::Abs(float(Me.Opponent->Trunk[0]->V | Me.Rightward()));
			float V = S.Now.bOpen ? 2.3f : S.Now.Gap > 180.f ? 1.5f : 0.95f;
			if (Me.Clock < Me.Bulk.LastCharge + 4.5f) { return 0.f; } // It takes a while to get two tons ready again.
			if (Me.Clock < Me.Bulk.MissedAt + 8.f) { V *= 0.3f; } // They saw the last one coming.
			if (Dodging > 170.f) { V *= 0.45f; }
			if (M.Name == TEXT("charge_bite")) { V *= 1.1f * Teeth; }
			if (M.Name == TEXT("body_slam")) { V *= S.Now.bDown ? 1.25f : S.Now.bOpen ? 1.1f : 0.8f; }
			return V;
		}

		/** Somebody at its flank, where there are no teeth: the head comes round first, the rest follows. */
		virtual TArray<EAnimalAction> Evade(const FAnimalSim& Me, const FAISenses& S, FRandomStream& Dice) const override
		{
			return Off(Me) > 0.6f ? TArray<EAnimalAction>{ EAnimalAction::Grab } : TArray<EAnimalAction>{};
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			Grips += Time < 0.012f; Longest = FMath::Max(Longest, Time);
			LetGo = Me.Clock;
			const FBulkController& B = Me.Bulk;
			// Shake while there is breath for it; lean on them and crush while there is not.
			const bool bShake = B.ShakeFuel > (B.IsShaking() ? 0.04f : Skill == 2 ? 0.45f : 0.8f) && Time > (Skill == 0 ? 1.2f : 0.1f);
			if (bShake) { Me.Commands[EAnimalAction::Grab] = 1.f; }
			else
			{
				Press(Me, { EAnimalAction::TorsoDown });
				Me.Commands[(Me.TowardOpponent() | Me.ScreenRight) > 0.0 ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft] = 1.f;
			}
			return true;
		}
	};

	/** Never where it was. Circles at a run, goes in for one deep bite where there are no teeth
	    and no claws, and is gone. The bleeding does the rest. */
	class FDirewolfTactics : public FAITactics
	{
	public:
		FDirewolfTactics()
		{
			// What the easiest level gets by with: walking up and biting.
			Spacing = 120.f;
			FAIMove Bite;
			Bite.Name = TEXT("bite");
			Bite.Wind = { { FAIKey::In, 0.f, -1.f }, { Key(EAnimalAction::NeckUp), 0.f, 0.14f } };
			Bite.Ready = 0.2f;
			Bite.Wait = 0.8f;
			Bite.Strike = { { FAIKey::In, 0.f, 0.45f }, { Key(EAnimalAction::NeckDown), 0.f, 0.2f } };
			Bite.Length = 0.42f;
			Bite.Near = -80.f;
			Bite.Far = 6.f;
			Bite.bJaw = true;
			Bite.Hurt = 11.f;
			Bite.Footing = 0.3f;
			FAIMove Lunge;
			Lunge.Name = TEXT("lunge");
			Lunge.Wind = { { Key(EAnimalAction::Leap), 0.f, -1.f } };
			Lunge.Ready = 0.24f;
			Lunge.Wait = 0.4f;
			Lunge.Length = 0.6f;
			Lunge.Near = 10.f;
			Lunge.Far = 170.f;
			Lunge.bJaw = true;
			Lunge.Hurt = 12.f;
			Lunge.Footing = 0.5f;
			Moves = { Bite, Lunge };
		}

		virtual float Value(const FAIMove& M, const FAISenses& S, const FAnimalSim& Me) const override
		{
			return (M.Name == TEXT("bite") ? 1.4f : S.Now.bOpen ? 1.6f : 1.f) * Me.Jaw->Child->Injury.Strength();
		}

		virtual bool Hold(FAnimalSim& Me, const FAISenses& S, float Time, int32 Skill) const override
		{
			Worry(Me, Time);
			return Time < 0.9f;
		}

		virtual bool Run(FAnimalSim& Me, const FAISenses& S, float Dt, int32 Skill, float Guard, FRandomStream& Dice) override
		{
			// Lame, it cannot run; then it fights like the easy one does.
			if (Skill == 0 || Me.Health.LegSupport() < 0.45f)
			{
				return false;
			}
			const FAnimalSim& Foe = *Me.Opponent;
			ModeTime += Dt;
			SwapIn -= Dt;
			const FVector Here = Me.Trunk[0]->Com, There = Foe.TorsoCenter();
			FVector To = There - Here;
			To.Z = 0;
			const float Far = To.Size();
			const FVector In = To.GetSafeNormal(), Round = (FVector::UpVector ^ In) * Turn;
			const float Pluck = Skill == 2 ? 1.35f : 0.6f; // How fast it runs, how soon it goes in again.
			Spent[static_cast<int32>(Mode)] += Dt;
			SpeedSum += Me.Run.Speed * Dt;
			if (Me.Bite.Gripped && Mode != EMode::Hold)
			{
				++Bites;
				Enter(EMode::Hold);
				Patience = Dice.FRandRange(0.30f, 0.55f) + (S.Now.bDown ? 0.9f : 0.f);
			}
			// Something is coming: be elsewhere.
			// Not once it has gone in, though: turning away there only shows a flank. Speed is the defence.
			if ((Mode == EMode::Circle || (Mode == EMode::Strike && Skill < 2)) && S.Now.Threat > 0.55f && S.Now.Gap < 95.f && !S.Now.bOpen && Dice.FRand() < Guard * Dt * 14.f)
			{
				Enter(EMode::Away);
				Patience = 0.45f;
				Turn = Dice.FRand() < 0.5f ? 1.f : -1.f;
			}
			FVector Way = In;
			switch (Mode)
			{
			case EMode::Hold:
				Worry(Me, ModeTime);
				if (!Me.Bite.Gripped)
				{
					Enter(EMode::Away);
					Patience = Dice.FRandRange(0.5f, 0.9f);
				}
				else if (ModeTime > Patience || (S.Now.Threat > 0.7f && ModeTime > 0.15f))
				{
					// Tear loose on the way out, rather than letting go first.
					Me.Commands[EAnimalAction::JawOpen] = ModeTime > Patience + 0.35f ? 1.f : 0.f;
					Gallop(Me, (-In + Round * 0.8f).GetSafeNormal(), Dt, Pluck);
				}
				return true;
			case EMode::Away:
				Way = (-In * 0.7f + Round).GetSafeNormal(); // On past it, not back the way it came.
				if (ModeTime > Patience || Far > 420.f) { Enter(EMode::Circle); Patience = Dice.FRandRange(0.5f, 1.5f) / Pluck; }
				break;
			case EMode::Circle:
			{
				// Round it at a run, just out of reach, tightening and loosening.
				const float Want = 330.f + 50.f * FMath::Sin(Me.Clock * 1.3f);
				Way = (Round + In * FMath::Clamp((Far - Want) / 110.f, -1.f, 1.f)).GetSafeNormal();
				if (SwapIn <= 0.f)
				{
					SwapIn = Dice.FRandRange(1.2f, 3.5f);
					if (Dice.FRand() < 0.55f) { Turn = -Turn; }
				}
				// It is looking the other way, or its arms are busy with the last thing it swung at.
				const bool bBlind = (Foe.Forward() | -In) < 0.45f;
				if (S.Now.bHigh) { break; }
				if ((ModeTime > Patience && S.Now.Threat < 0.5f) || ((S.Now.bOpen || bBlind) && ModeTime > 0.25f / Pluck))
				{
					++Goes;
					Enter(EMode::Strike);
					Goal = Choose(Foe, Here, Dice);
				}
				break;
			}
			case EMode::Strike:
			{
				const FAnimalBody& B = Foe.Bodies[Goal];
				const FVector At = B.Com + B.V * 0.10f;
				const FVector Mouth = Me.Bite.MouthPoint();
				Way = (At - Here).GetSafeNormal2D();
				const float Reach = FVector::Dist(Mouth, At);
				// Not down its throat: in along a curve, so the teeth arrive from the side at full pace.
				Way = (Way + Round * 0.8f * FMath::Clamp((Reach - 190.f) / 200.f, 0.f, 1.f)).GetSafeNormal();
				if (Reach < 250.f && !bShut)
				{
					Me.Commands[EAnimalAction::JawOpen] = 1.f;
					// Up or down to where the meat is.
					if (At.Z < Mouth.Z - 12.f) { Me.Commands[EAnimalAction::NeckDown] = 1.f; }
					else if (At.Z > Mouth.Z + 14.f) { Me.Commands[EAnimalAction::NeckUp] = 1.f; }
					if (Me.Bite.IsArmed() && Me.Bite.TargetInMouth(-4.f))
					{
						bShut = true;
						Me.Commands[EAnimalAction::JawOpen] = 0.f;
					}
				}
				Nearest = FMath::Min(Nearest, Reach);
				const bool bPast = Reach > Nearest + 90.f && Nearest < 230.f;
				if (ModeTime > 2.6f || bPast || (bShut && ModeTime > ShutAt + 0.3f && !Me.Bite.Gripped))
				{
					++Ends[bPast ? 1 : bShut ? 2 : 0];
					NearSum += Nearest;
					Enter(EMode::Away);
					Patience = 0.5f;
				}
				if (!bShut) { ShutAt = ModeTime; }
				break;
			}
			}
			// The clearing has an edge.
			const FVector Out(Here.X, Here.Y, 0);
			if (Out.Size() > 700.f && (Way | Out) > 0.f)
			{
				Way = (Way - Out.GetSafeNormal() * FMath::GetMappedRangeValueClamped(FVector2f(700.f, 900.f), FVector2f(0.5f, 2.f), float(Out.Size()))).GetSafeNormal();
				if (Mode != EMode::Strike && SwapIn > 0.4f) { SwapIn = 0.4f; }
			}
			Gallop(Me, Way, Dt, Pluck);
			return true;
		}

		virtual FString Note() const override
		{
			const float All = Spent[0] + Spent[1] + Spent[2] + Spent[3] + 0.01f;
			return FString::Printf(TEXT("; circling %.0f s, going in %.0f s, on it %.0f s, getting away %.0f s; went in %d times, bit %d (too late %d, ran past %d, shut on nothing %d; %.0f cm short); %.0f cm/s on average"), Spent[0], Spent[1], Spent[2], Spent[3], Goes, Bites, Ends[0], Ends[1], Ends[2], NearSum / FMath::Max(Ends[0] + Ends[1] + Ends[2], 1), SpeedSum / All);
		}

	private:
		float Spent[4] = {};
		float SpeedSum = 0.f;
		int32 Goes = 0, Bites = 0;
		enum class EMode : uint8 { Circle, Strike, Hold, Away };
		EMode Mode = EMode::Circle;
		float ModeTime = 0.f;
		float Patience = 0.8f;
		float SwapIn = 2.f;
		float Turn = 1.f;
		float Phase = 0.f;
		float ShutAt = 0.f;
		float Nearest = 1e4f, NearSum = 0.f;
		int32 Ends[3] = {};
		int32 Goal = 0;
		bool bShut = false;

		void Enter(EMode M)
		{
			Mode = M;
			ModeTime = 0.f;
			bShut = false;
			ShutAt = 0.f;
			Nearest = 1e4f;
		}

		/** Shakes what it has hold of, as dogs do. */
		static void Worry(FAnimalSim& Me, float Time)
		{
			Press(Me, { FMath::Fmod(Time, 0.26f) < 0.13f ? EAnimalAction::HeadUp : EAnimalAction::HeadDown });
			if (FMath::Fmod(Time, 0.52f) < 0.26f) { Press(Me, { EAnimalAction::NeckDown }); }
			// Dug in and pulling back.
			Press(Me, { EAnimalAction::ShoulderLUp, EAnimalAction::ShoulderLDown, EAnimalAction::ShoulderRUp, EAnimalAction::ShoulderRDown });
		}

		/** Somewhere soft, hurt already if possible, and away from its mouth and hands. */
		static int32 Choose(const FAnimalSim& Foe, const FVector& Here, FRandomStream& Dice)
		{
			int32 Best = 0;
			float Most = -1e9f;
			for (const FAnimalBody& B : Foe.Bodies)
			{
				const EAnimalGroup G = B.Part->Group;
				if (G == EAnimalGroup::Jaw || G == EAnimalGroup::Head || G == EAnimalGroup::Tail)
				{
					continue;
				}
				const bool bDown = !Foe.Balance.IsStanding();
				float Worth = G == EAnimalGroup::Leg ? 1.2f : G == EAnimalGroup::Neck ? (bDown ? 2.2f : 0.7f) : G == EAnimalGroup::Torso ? 0.9f : 0.6f;
				Worth += B.Injury.Total() * 0.012f; // Back into the same wound.
				Worth -= FVector::Dist2D(B.Com, Here) / 300.f;
				Worth += Dice.FRandRange(0.f, 0.5f);
				if (Worth > Most) { Most = Worth; Best = B.Index; }
			}
			return Best;
		}

		/** Runs that way on its own four feet, through the same keys as anybody. */
		void Gallop(FAnimalSim& Me, const FVector& Way, float Dt, float Pluck)
		{
			Phase = FMath::Frac(Phase + Dt / FMath::Lerp(0.55f, 0.42f, Pluck));
			const float Off = FMath::UnwindRadians(FMath::Atan2(Way.Y, Way.X) - FAnimalSim::YawOf(*Me.Trunk[0]));
			// Look where it is going, not where it is: the body keeps turning after the key is up.
			const float Err = Off - Me.Run.TurnRate * 0.10f;
			if (FMath::Abs(Err) > 0.10f)
			{
				Press(Me, { Err > 0.f ? EAnimalAction::StepOut : EAnimalAction::StepIn });
			}
			FFootworkController::Stride(Me, FFootworkController::EGait::Gallop, Phase, FMath::Lerp(0.75f, 1.f, Pluck), Err > 0.f);
			if (FMath::Abs(Off) > (Mode == EMode::Strike ? 0.55f : 1.2f))
			{
				// Too far round for a curve: plant the feet on the inside and swing about them.
				const bool bRight = Off > 0.f;
				Press(Me, { bRight ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderLUp, bRight ? EAnimalAction::ShoulderRDown : EAnimalAction::ShoulderLDown,
					bRight ? EAnimalAction::HipRUp : EAnimalAction::HipLUp, bRight ? EAnimalAction::HipRDown : EAnimalAction::HipLDown });
			}
		}
	};
}

// ---------------------------------------------------------------- senses

float FAISenses::Gap(const FAnimalSim& A, const FAnimalSim& B)
{
	const FVector Way = A.TowardOpponent();
	return -Front(B, -Way) - Front(A, Way);
}

FAISenses::FLook FAISenses::Look(const FAnimalSim& Me, const FAnimalSim& Foe) const
{
	FLook L;
	L.At = Me.Clock;
	L.Gap = Gap(Me, Foe);
	L.Closing = -(Foe.Trunk.Last()->V | Me.TowardOpponent());
	bool bArm = false;
	float Swing = 0.f;
	for (const FLimb& Limb : Foe.Limbs)
	{
		if (Limb.Group == EAnimalGroup::Arm && Limb.Upper->Angle < -0.75f)
		{
			bArm = true;
			Swing = FMath::Max(Swing, FMath::Clamp(Limb.Upper->Velocity() / 6.f, 0.f, 1.f));
		}
	}
	if (Foe.Boxer.Kick == FBoxerController::EKick::Loading || Foe.Boxer.IsKicking())
	{
		L.Threat = L.Gap < 170.f ? 0.9f : 0.2f; // Rocking back on its tail: nothing good comes of that.
	}
	if (Foe.Bulk.IsLoading() && L.Gap < 420.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.6f);
	}
	if (Foe.Bulk.IsCharging() && L.Gap < 330.f && L.Closing > 90.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.95f);
		L.bRam = true;
	}
	if ((Foe.Bulk.IsWinding() || Foe.Bulk.IsSweeping()) && L.Gap < 90.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.7f);
	}
	if (bArm && L.Gap < 110.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.45f + Swing * 0.5f);
	}
	if (Foe.Bite.JawOpenRatio() > 0.4f && L.Gap < 70.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.6f);
	}
	if (Foe.Leap.bLeaping && L.Closing > 200.f && L.Gap < 320.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.9f);
	}
	else if (Foe.Leap.IsLoading() && L.Gap < 320.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.4f);
	}
	if (Foe.Paws.IsOpeningArms() && L.Gap < 90.f) { L.Threat = FMath::Max(L.Threat, 0.7f); }
	if ((Foe.Beak.IsDrawn() || Foe.Beak.IsStriking()) && L.Gap < 120.f) { L.Threat = FMath::Max(L.Threat, Foe.Beak.IsStriking() ? 0.85f : 0.6f); }
	if ((Foe.Legs.IsLoading() || Foe.Flight.IsBuffeting()) && L.Gap < 70.f) { L.Threat = FMath::Max(L.Threat, 0.7f); }
	if (Foe.Flight.IsAloft())
	{
		// Wings up are not a raised paw. What counts is how high the feet are, and whether they are coming.
		bArm = false;
		double Head = 0.0;
		for (const FAnimalBody* B : { Me.Head, Me.Trunk.Last(), Me.Trunk[0] }) { Head = FMath::Max(Head, B->Com.Z); }
		const FVector V = Foe.Trunk[0]->V - Me.Trunk[0]->V;
		const FVector To = Me.TorsoCenter() - Foe.Trunk[0]->Com;
		const float Coming = float(V | To.GetSafeNormal());
		L.bHigh = Foe.Flight.Height() > Head + 55.0 && !(Coming > 230.f && To.Size() < 520.0); // On its way down it is as good as here.
		L.Threat = Coming > 330.f && To.Size() < 420.0 ? 0.9f : L.bHigh ? 0.f : FMath::Min(L.Threat, 0.4f);
		L.bRam = Coming > 330.f && To.Size() < 300.0;
	}
	L.Kind = L.bRam || Foe.Leap.bLeaping || Foe.Leap.IsLoading() || Foe.Bulk.IsLoading() ? FLook::EKind::Rush : bArm ? FLook::EKind::Arm : Foe.Bite.JawOpenRatio() > 0.4f ? FLook::EKind::Jaw : FLook::EKind::Other;
	if (Foe.IsTurned() && Foe.Species->RollPower > 0.f && L.Gap < 160.f)
	{
		L.Threat = FMath::Max(L.Threat, 0.65f); // A crocodile that turns its back is about to use its tail.
		L.Kind = FLook::EKind::Other;
	}
	L.bArmUp = bArm;
	L.bDown = !Foe.Balance.IsStanding() || Foe.Flight.IsTumbling();
	L.bOpen = !L.bHigh && (L.bDown || Foe.Beak.IsSpent() || Foe.Leap.Stagger > 0.f || Foe.Balance.Footing < 0.45f || Me.Clock < MissedUntil || Foe.Boxer.IsSpent() || Foe.Bulk.IsSpent() || Foe.Paws.IsSpent()
		|| Foe.Health.Reeling() > 0.6f || (Foe.IsTurned() && Foe.Species->RollPower <= 0.f));
	return L;
}

void FAISenses::Observe(const FAnimalSim& Me, const FAnimalSim& Foe, float Delay)
{
	Queue.Add(Look(Me, Foe));
	int32 Old = 0;
	while (Old + 1 < Queue.Num() && Queue[Old + 1].At <= Me.Clock - Delay)
	{
		++Old;
	}
	if (Old > 0)
	{
		Queue.RemoveAt(0, Old, EAllowShrinking::No);
	}
	Now = Queue[0];
}

// ---------------------------------------------------------------- tactics

TUniquePtr<FAITactics> FAITactics::For(FName Species)
{
	if (Species == TEXT("gorilla")) { return MakeUnique<FGorillaTactics>(); }
	if (Species == TEXT("tiger")) { return MakeUnique<FTigerTactics>(); }
	if (Species == TEXT("kangaroo")) { return MakeUnique<FKangarooTactics>(); }
	if (Species == TEXT("direwolf")) { return MakeUnique<FDirewolfTactics>(); }
	if (Species == TEXT("lion")) { return MakeUnique<FLionTactics>(); }
	if (Species == TEXT("hippo")) { return MakeUnique<FHippoTactics>(); }
	if (Species == TEXT("crocodile")) { return MakeUnique<FCrocodileTactics>(); }
	if (TUniquePtr<FAITactics> Bird = ForBird(Species)) { return Bird; }
	return MakeUnique<FBearTactics>();
}

/** How well a whole arm still works, paw to shoulder. */
float FAITactics::ArmHealth(const FAnimalSim& A, bool bRight)
{
	const FLimb& L = A.Limb(EAnimalGroup::Arm, bRight ? EAnimalSide::Right : EAnimalSide::Left);
	return L.Upper->Hold * FMath::Lerp(0.3f, 1.f, L.Lower->Hold) * FMath::Lerp(0.3f, 1.f, L.Lower->Child->Injury.Joint().Force());
}

/** Nobody throws a punch with a broken arm while the other one works. */
float FAITactics::Fitness(const FAIMove& M, const FAnimalSim& Me) const
{
	bool bUses[NumAnimalActions] = {};
	for (const TArray<FAIKey>* Keys : { &M.Wind, &M.Strike })
	{
		for (const FAIKey& K : *Keys)
		{
			if (K.Action >= 0)
			{
				bUses[K.Action] = true;
			}
		}
	}
	float F = 1.f;
	float Arms = 0.f;
	int32 Used = 0;
	for (const bool bRight : { false, true })
	{
		if (bUses[Key(bRight ? EAnimalAction::ShoulderRDown : EAnimalAction::ShoulderLDown)] || bUses[Key(bRight ? EAnimalAction::ShoulderRUp : EAnimalAction::ShoulderLUp)])
		{
			Arms += ArmHealth(Me, bRight);
			++Used;
		}
	}
	if (Used)
	{
		F *= FMath::Lerp(0.15f, 1.f, Arms / Used);
	}
	if (M.bGrab)
	{
		F *= FMath::Lerp(0.4f, 1.f, FMath::Max(Me.Paws.StrengthOf(0), Me.Paws.StrengthOf(1)));
	}
	if (M.bJaw)
	{
		F *= FMath::Lerp(0.1f, 1.f, Me.Jaw->Hold * FMath::Lerp(0.3f, 1.f, Me.Neck->Hold));
	}
	if (bUses[Key(EAnimalAction::Leap)])
	{
		F *= FMath::Lerp(0.15f, 1.f, Me.Health.LegSupport());
	}
	return F;
}

/** The hurt it does, plus a lot extra if it is the one that knocks them down. */
float FAITactics::Insight(const FAIMove& M, const FAISenses& S, const FAnimalSim& Foe) const
{
	float Worth = M.Hurt / 7.f;
	if (S.Now.bDown)
	{
		Worth *= 1.5f; // Cannot answer back.
	}
	else if (Foe.Balance.Footing - M.Footing <= 0.08f)
	{
		Worth += 1.9f;
	}
	else
	{
		Worth += M.Footing * 0.7f;
	}
	return Worth / (0.45f + (M.Ready + M.Length) * 0.7f);
}

// ---------------------------------------------------------------- the driver

void FAIDriver::Setup(FAnimalSim* InAnimal, int32 InSkill, int32 Seed)
{
	Animal = InAnimal;
	Tactics = FAITactics::For(Animal->Species->Id);
	Learned.Init(1.f, Tactics->Moves.Num());
	Tally.SetNum(Tactics->Moves.Num());
	Random.Initialize(Seed);
	SetSkill(InSkill);
}

void FAIDriver::Remember(TSharedPtr<TArray<float>, ESPMode::ThreadSafe> Kept)
{
	Memory = Kept;
	if (Memory && Memory->Num() == Learned.Num())
	{
		Learned = *Memory;
	}
}

void FAIDriver::SetSkill(int32 InSkill)
{
	// Godot's numbers, but for apex's rest (0.05) and stalk (0.12): with those it lost a
	// third of its fights to the easier levels here. Cub is slower and lazier than Godot's and
	// brute a little sharper: with Godot's numbers they were equals. See Tools/ladder.sh.
	//                          react think  rest  noise  jaw thrash guard learn lead  slop  abort care insight poise stalk side
	static const FTraits Levels[3] = {
		/* cub   */ { 0.50f, 0.36f, 2.0f,  1.0f,  0.34f, 2.0f, 0.08f, 0.0f,  0.0f,  55.f, 0.0f,  0.f, 0.0f,  0.0f,  1.0f,  0.0f },
		/* brute */ { 0.26f, 0.18f, 0.55f, 0.4f,  0.14f, 4.5f, 0.60f, 0.15f, 0.0f,  15.f, 0.0f,  0.f, 0.40f, 0.0f,  0.8f,  0.35f },
		/* apex  */ { 0.16f, 0.05f, 0.30f, 0.12f, 0.08f, 7.0f, 0.92f, 0.25f, 0.12f, 4.f,  0.08f, 1.f, 1.0f,  0.38f, 0.80f, 0.75f },
	};
	Skill = FMath::Clamp(InSkill, 0, 2);
	Brain = Levels[Skill];
}

FString FAIDriver::Report() const
{
	FString Out = FString::Printf(TEXT("skill %d; dodging %.0f s, footwork %.0f, moves %.0f, holding %.0f, down %.0f"), Skill, Spent[0], Spent[1], Spent[2], Spent[3], Spent[4]);
	for (int32 i = 0; i < Tally.Num(); ++i)
	{
		const FTally& T = Tally[i];
		const float N = FMath::Max(T.Tries, 1);
		Out += FString::Printf(TEXT("; %s x%d gives %.1f takes %.1f in %.2f s"), *Tactics->Moves[i].Name.ToString(), T.Tries, T.Scored / N, T.Suffered / N, T.Time / N);
	}
	return Out + Tactics->Note();
}

void FAIDriver::Tweak(const FString& Pairs)
{
	static const TCHAR* Names[] = { TEXT("Reaction"), TEXT("Think"), TEXT("Rest"), TEXT("Noise"), TEXT("JawDelay"), TEXT("Thrash"), TEXT("Guard"), TEXT("Learn"),
		TEXT("Lead"), TEXT("Slop"), TEXT("Abort"), TEXT("Caution"), TEXT("Insight"), TEXT("Poise"), TEXT("Stalk"), TEXT("Sidestep") };
	TArray<FString> List;
	Pairs.ParseIntoArray(List, TEXT("+"));
	for (const FString& Pair : List)
	{
		FString Name, Value;
		Pair.Split(TEXT(":"), &Name, &Value);
		for (int32 i = 0; i < UE_ARRAY_COUNT(Names); ++i)
		{
			if (Name == Names[i])
			{
				(&Brain.Reaction)[i] = FCString::Atof(*Value);
			}
		}
	}
}

void FAIDriver::Watch(const TArray<FFightEvent>& Events)
{
	for (const FFightEvent& E : Events)
	{
		if (E.IsBlow() && E.Attacker == Animal->Player && E.Victim != Animal->Player)
		{
			Scored += E.Damage + (E.Fracture != EFracture::None ? 9.f : 0.f);
		}
		else if (E.IsBlow() && E.Victim == Animal->Player && E.Attacker != INDEX_NONE)
		{
			Suffered += E.Damage;
			const FAnimalSim& Foe = *Animal->Opponent;
			const int32 Kind = static_cast<int32>(Foe.Leap.bLeaping || Foe.Bulk.IsCharging() ? FAISenses::FLook::EKind::Rush : E.Type == EFightEvent::Bite ? FAISenses::FLook::EKind::Jaw : Foe.Beak.IsBusy() || Foe.Legs.IsBusy() || Foe.Boxer.IsKicking() ? FAISenses::FLook::EKind::Other : FAISenses::FLook::EKind::Arm);
			if (E.Damage > 2.f && E.Type <= EFightEvent::Bite)
			{
				for (float& H : Habit) { H *= 0.88f; }
				Habit[Kind] += 1.f;
			}
		}
		else if ((E.Type == EFightEvent::Whiffed || E.Type == EFightEvent::BiteMissed) && E.Attacker != Animal->Player)
		{
			Senses.MissedUntil = Animal->Clock + 0.55f; // It just swung at nothing.
		}
	}
}

void FAIDriver::Press(EAnimalAction A, float Amount)
{
	Animal->Commands[A] = Amount;
}

/** Toward the opponent when positive, away when negative. */
void FAIDriver::Walk(float Amount)
{
	if (FMath::Abs(Amount) < 0.05f)
	{
		return;
	}
	const bool bRight = ((Animal->TowardOpponent() | Animal->ScreenRight) > 0.0) == (Amount > 0.f);
	Press(bRight ? EAnimalAction::WalkRight : EAnimalAction::WalkLeft, FMath::Abs(Amount));
}

void FAIDriver::Drive(float Dt)
{
	const bool bEnabled = Animal->Commands.bEnabled;
	Animal->Commands.Clear();
	FAnimalSim* Foe = Animal->Opponent;
	if (!Foe || !bEnabled || !Animal->bControlEnabled || !Animal->Health.IsConscious())
	{
		Move = INDEX_NONE;
		return;
	}
	Senses.Observe(*Animal, *Foe, Brain.Reaction * (1.f + 1.5f * Animal->Health.Reeling())); // A rattled brain sees late.
	if (Senses.Now.bRam || Senses.Now.Threat > 0.55f)
	{
		if (!bAlarmed)
		{
			bAlarmed = true;
			AlarmDice = Random.FRand();
		}
	}
	else if (Senses.Now.Threat < 0.4f)
	{
		bAlarmed = false;
	}
	if (!Animal->Balance.IsStanding() && !Animal->Bite.bRolling && !Animal->Bite.Gripped)
	{
		Move = INDEX_NONE;
		Spent[4] += Dt;
		Mash(Dt, 3.f + Skill * 2.f, Skill + 1); // Working the joints shortens the fall.
		return;
	}
	if (Foe->Bite.Gripped || Foe->Paws.IsHolding() || Foe->Beak.IsCaught() || Foe->Flight.IsHolding())
	{
		Mash(Dt, Brain.Thrash, 1 + FMath::Min(Skill, 1));
		if (!Animal->Bite.Gripped && !Animal->Paws.IsHolding() && Move == INDEX_NONE && Rest <= 0.f)
		{
			Consider(true);
		}
	}
	if (Tactics->Run(*Animal, Senses, Dt, Skill, Brain.Guard, Random))
	{
		Spent[Animal->Bite.Gripped ? 3 : 1] += Dt;
		return;
	}
	if (Animal->Bite.Gripped || Animal->Paws.IsHolding() || Animal->Beak.IsCaught())
	{
		if (!bHooked)
		{
			bHooked = true;
			HoldTime = 0.f;
			FinishMove();
		}
		HoldTime += Dt;
		Spent[3] += Dt;
		if (!Tactics->Hold(*Animal, Senses, HoldTime, Skill))
		{
			Press(EAnimalAction::Grab, 0.f);
			Press(EAnimalAction::JawOpen);
		}
		return;
	}
	bHooked = false;
	if (Move != INDEX_NONE)
	{
		Spent[2] += Dt;
		RunMove(Dt);
		return;
	}
	Rest -= Dt;
	GuardRest -= Dt;
	if (Dodge > 0.f && Dodge <= Dt)
	{
		GuardRest = 0.4f;
		bAlarmed = false; // Still there? Then that is a new question.
	}
	Dodge -= Dt;
	ThinkIn -= Dt;
	if (ThinkIn <= 0.f)
	{
		ThinkIn = Brain.Think;
		Consider(false);
	}
	if (Move == INDEX_NONE)
	{
		Spent[Dodge > 0.f ? 0 : 1] += Dt;
		MoveFeet();
	}
}

void FAIDriver::Begin(int32 Which)
{
	Move = Which;
	MoveTime = MoveAge = 0.f;
	bStriking = false;
	JawTime = 0.f;
	Dodge = 0.f; // Or the rest of it would be danced afterwards.
	bJawShut = false;
	Scored = Suffered = 0.f;
}

/** Running average of what each move earned minus what it cost. */
void FAIDriver::FinishMove()
{
	if (Move == INDEX_NONE)
	{
		return;
	}
	FTally& T = Tally[Move];
	++T.Tries;
	T.Scored += Scored;
	T.Suffered += Suffered;
	T.Time += MoveAge;
	const float Gain = FMath::Clamp((Scored - Suffered * 0.5f) / 9.f, -0.6f, 1.4f);
	Learned[Move] = FMath::Clamp(FMath::Lerp(Learned[Move], 0.75f + Gain, Brain.Learn), 0.45f, 1.8f);
	if (Memory)
	{
		*Memory = Learned;
	}
	LastMove = Move;
	bLastWorked = Scored > 2.f;
	Move = INDEX_NONE;
}

void FAIDriver::RunMove(float Dt)
{
	const FAIMove& M = Tactics->Moves[Move];
	// Lead the target: judge by where it will be when the blow arrives.
	const float G = Senses.Now.Gap - Senses.Now.Closing * Brain.Lead;
	bool bGo = G > M.Near - Brain.Slop && G < M.Far + Brain.Slop;
	if (Animal->Opponent->Flight.IsAloft() && Animal->Opponent->Flight.Height() > Animal->Trunk.Last()->Com.Z + 85.0) { bGo = false; } // Arm up, and wait for it.
	if (!bStriking)
	{
		if (G > M.Far - 6.f)
		{
			Walk(1.f);
		}
		else if (G < M.Near)
		{
			Walk(-1.f);
		}
		// Abandon a wind-up that is about to get it hurt.
		if (Senses.Now.Threat > 0.85f && MoveTime < M.Ready * 0.5f && Random.FRand() < Brain.Abort)
		{
			FinishMove();
			Dodge = 0.3f;
			return;
		}
	}
	else if (!M.bJaw || G > 20.f)
	{
		Walk(G > M.Near + 10.f ? 0.8f : 0.f);
	}
	if (!bGo && G < M.Near && Rest < -0.8f && IsOddPair(*Animal))
	{
		bGo = true; // On top of each other, and that will not change: something down there can be hit.
	}
	StepMove(Dt, bGo);
	if (Move == INDEX_NONE)
	{
		Rest = Brain.Rest * Random.FRandRange(0.5f, 1.5f);
		if (Random.FRand() < 0.3f)
		{
			bCircleIn = !bCircleIn;
		}
	}
}

void FAIDriver::StepMove(float Dt, bool bGo)
{
	const FAIMove& M = Tactics->Moves[Move];
	MoveTime += Dt;
	MoveAge += Dt;
	if (!bStriking && MoveTime >= M.Ready)
	{
		if (bGo)
		{
			bStriking = true;
			MoveTime = 0.f;
		}
		else if (MoveTime > M.Ready + M.Wait)
		{
			FinishMove();
			return;
		}
	}
	for (const FAIKey& K : bStriking ? M.Strike : M.Wind)
	{
		if (MoveTime >= K.From && (K.To < 0.f || MoveTime < K.To))
		{
			if (K.Action < 0)
			{
				// Backing off to have room for the blow, it does not walk in as well: both keys at once are neither.
				if (bStriking || K.Action != FAIKey::In || Senses.Now.Gap - Senses.Now.Closing * Brain.Lead >= M.Near) { Walk(K.Action == FAIKey::In ? 1.f : -1.f); }
			}
			else
			{
				Press(static_cast<EAnimalAction>(K.Action));
			}
		}
	}
	if (M.bGrab && bStriking)
	{
		Press(EAnimalAction::Grab);
	}
	if (M.bJaw && !bJawShut)
	{
		Press(EAnimalAction::JawOpen);
		if (Animal->Bite.IsArmed() && Animal->Bite.TargetInMouth(-3.f))
		{
			JawTime += Dt;
			if (JawTime >= Brain.JawDelay)
			{
				bJawShut = true;
				Press(EAnimalAction::JawOpen, 0.f);
				if (!bStriking)
				{
					bStriking = true;
					MoveTime = 0.f;
				}
			}
		}
	}
	if (bStriking && MoveTime >= M.Length)
	{
		FinishMove();
	}
}

void FAIDriver::Consider(bool bCornered)
{
	const FAISenses::FLook& C = Senses.Now;
	if (!bCornered && Dodge > 0.f && !C.bOpen)
	{
		return; // Once begun, a dodge is danced to the end: left and right by turns is standing still.
	}
	if (!bCornered && GuardRest <= 0.f && Skill > 0 && Tactics->Crowded(Senses, *Animal) && Random.FRand() < (Skill == 2 ? 1.f : 0.7f))
	{
		// Straight back out of the clinch, or round the side of it if there is no room.
		const bool bWall = FVector2D(Animal->TorsoCenter()).Size() > 750.0;
		EvadeKeys = { bWall ? static_cast<EAnimalAction>(SafeSide()) : EAnimalAction::TorsoUp,
			(Animal->TowardOpponent() | Animal->ScreenRight) > 0.0 ? EAnimalAction::WalkLeft : EAnimalAction::WalkRight };
		Dodge = 0.42f;
		Rest = 0.f;
		return;
	}
	// Out of the way of a charge; at something coming from above, as often as not, a paw instead.
	if (!bCornered && C.bRam && Guards(Animal->Opponent->Flight.IsAloft() ? 0.45f : 1.f))
	{
		EvadeKeys.Reset();
		DodgeSide = SafeSide(); // Off the line, and let it go by.
		Dodge = 0.5f;
		Rest = 0.f;
		return;
	}
	if (!bCornered && C.Threat > 0.55f && !C.bOpen && !Animal->Opponent->Flight.IsAloft() && Guards())
	{
		const int32 Kick = Tactics->Moves.IndexOfByPredicate([](const FAIMove& M) { return M.Name == TEXT("kick_off"); });
		if (Kick != INDEX_NONE && Tactics->Value(Tactics->Moves[Kick], Senses, *Animal) > 1.f && Random.FRand() < 0.6f)
		{
			Begin(Kick);
			return;
		}
		EvadeKeys = Tactics->Evade(*Animal, Senses, Random);
		if (EvadeKeys.Num() && C.Gap < 120.f)
		{
			Dodge = 0.36f;
			Rest = 0.f; // And answer it at once.
			return;
		}
		EvadeKeys.Reset();
		// Step out of the arc; the counter comes from seeing the miss.
		if (C.Gap < 90.f && Random.FRand() < 0.55f)
		{
			Dodge = 0.3f;
			DodgeSide = Random.FRand() < Brain.Sidestep ? SafeSide() : INDEX_NONE;
			return;
		}
	}
	// Wobbling: get the feet back before trading again.
	// A bad leg never gets all of it back, and loses it by walking: that one stands still, and does not wait for what will not come.
	const float Legs = Animal->Health.LegSupport();
	if (!bCornered && Animal->Balance.Footing < Brain.Poise * FMath::Lerp(0.3f, 1.f, Legs) && !C.bDown && !C.bOpen && C.Gap < 120.f)
	{
		Dodge = 0.22f;
		DodgeSide = Legs < 0.75f ? Still : INDEX_NONE;
		return;
	}
	const bool bEager = C.bOpen && Skill > 0;
	if (Rest > 0.f && !bEager && !bCornered)
	{
		return;
	}
	if (!bCornered && Skill > 0 && Tactics->WantsDistance(Senses, *Animal) && !C.bOpen && C.Gap < 160.f)
	{
		Dodge = 0.35f;
		DodgeSide = INDEX_NONE;
		return;
	}
	int32 Best = INDEX_NONE;
	// Two wrecks can stand facing each other with nothing left worth doing. After a while anything will do.
	float BestScore = Rest > -4.f || !IsOddPair(*Animal) ? 0.25f : 0.01f;
	for (int32 i = 0; i < Tactics->Moves.Num(); ++i)
	{
		const float S = Score(i);
		if (S > BestScore)
		{
			BestScore = S;
			Best = i;
		}
	}
	if (Best != INDEX_NONE)
	{
		Begin(Best);
	}
}

float FAIDriver::Score(int32 Which)
{
	const FAIMove& M = Tactics->Moves[Which];
	const FAISenses::FLook& C = Senses.Now;
	if (C.bHigh && !Animal->Beak.Has() && M.Name != TEXT("leaping_maul") && M.Name != TEXT("pounce")) { return 0.f; } // Nothing up there it can reach.
	// Ground that can be covered while winding up counts as in range.
	const float Stride = Animal->Tuning.WalkSpeed * Animal->Species->WalkSpeedScale * 0.7f;
	const float Travel = Stride * (M.Ready + M.Wait * 0.5f * Brain.Stalk);
	const float G = C.Gap - C.Closing * Brain.Lead * 1.6f;
	float Fit = 1.f;
	if (G > M.Far)
	{
		Fit = FMath::Clamp(1.f - (G - M.Far) / FMath::Max(Travel, 1.f), 0.f, 1.f);
	}
	else if (G < M.Near)
	{
		Fit = FMath::Clamp(1.f - (M.Near - G) / 60.f, 0.f, 1.f);
		if (Rest < -0.8f && IsOddPair(*Animal))
		{
			Fit = FMath::Max(Fit, 0.35f); // Alongside or on top of each other: noses say nothing, but there is plenty to bite.
		}
	}
	if (Fit <= 0.f)
	{
		return 0.f;
	}
	float V = Tactics->Value(M, Senses, *Animal) * Fit * Tactics->Fitness(M, *Animal);
	if (Skill == 0)
	{
		// Knows the moves and hardly when to use them; but it does not stamp on somebody who is standing, or swing a broken arm.
		const float Worth = Tactics->Value(M, Senses, *Animal);
		V = Worth <= 0.15f ? 0.f : Fit * FMath::Lerp(1.f, FMath::Clamp(Worth, 0.3f, 1.3f), 0.5f) * Tactics->Fitness(M, *Animal);
	}
	V *= FMath::Lerp(1.f, Tactics->Insight(M, Senses, *Animal->Opponent), Brain.Insight) * Learned[Which];
	if (Skill > 0 && Which == LastMove)
	{
		V *= bLastWorked ? 0.9f : 0.75f; // The same thing again is what they are waiting for.
	}
	// Slow moves are only for openings.
	if (Animal->Opponent->Flight.IsAloft())
	{
		// It has to be met on the way in, by something that goes up.
		for (const FAIKey& K : M.Wind) { if (K.Action == Key(EAnimalAction::TorsoUp) || K.Action == Key(EAnimalAction::ShoulderRUp) || K.Action == Key(EAnimalAction::ShoulderLUp) || K.Action == Key(EAnimalAction::NeckUp)) { V *= 1.25f; } }
	}
	else if (Brain.Caution > 0.f && C.Threat > 0.4f && !C.bOpen)
	{
		V *= FMath::Clamp(1.25f - M.Ready, 0.45f, 1.1f);
	}
	return V * Random.FRandRange(1.f - Brain.Noise * 0.6f, 1.f + Brain.Noise);
}

/** Whether it has made up its mind to get out of the way of this one. What has hurt it before it is quicker to see coming. */
bool FAIDriver::Guards(float Share) const
{
	const float Wise = Skill > 0 ? FMath::Min(0.25f, 0.07f * FMath::Max(0.f, Habit[static_cast<int32>(Senses.Now.Kind)] - 1.f)) : 0.f;
	return GuardRest <= 0.f && bAlarmed && AlarmDice < (Brain.Guard + Wise) * Share;
}

/** Which way to step aside: where there is room, or else the side of them it is already on. */
int32 FAIDriver::SafeSide()
{
	const FVector OutWay = Animal->Rightward() * Animal->Facing(); // Where StepOut goes.
	const FVector Here(Animal->TorsoCenter().X, Animal->TorsoCenter().Y, 0);
	double Lean = 0.0;
	if (Here.Size() > 600.0)
	{
		Lean = -(Here | OutWay);
	}
	else
	{
		const FVector Off = Here - FVector(Animal->Opponent->TorsoCenter().X, Animal->Opponent->TorsoCenter().Y, 0);
		const FVector Way = Animal->Opponent->Forward();
		Lean = (Off - Way * (Off | Way)) | OutWay;
	}
	if (FMath::Abs(Lean) < 12.0)
	{
		Lean = Random.FRand() < 0.5f ? -1.0 : 1.0;
	}
	return Key(Lean > 0.0 ? EAnimalAction::StepOut : EAnimalAction::StepIn);
}

/** Back from them; along the edge of the arena when there is no more back. */
void FAIDriver::Retreat(float Amount)
{
	const FVector Here(Animal->TorsoCenter().X, Animal->TorsoCenter().Y, 0);
	if (Here.Size() > 800.0 && (Here | Animal->TowardOpponent()) < 0.0)
	{
		Press(static_cast<EAnimalAction>(SafeSide()), Amount);
		return;
	}
	Walk(-Amount);
}

void FAIDriver::MoveFeet()
{
	const FAISenses::FLook& C = Senses.Now;
	if (Dodge > 0.f && EvadeKeys.Num())
	{
		for (const EAnimalAction K : EvadeKeys) { Press(K); }
		return;
	}
	EvadeKeys.Reset();
	if (Dodge > 0.f)
	{
		// Round the side if it is quick enough to think of it, else straight back.
		if (DodgeSide == Still)
		{
			return;
		}
		if (DodgeSide != INDEX_NONE)
		{
			Press(static_cast<EAnimalAction>(DodgeSide));
			Walk(-0.4f);
		}
		else
		{
			Retreat(1.f);
		}
		return;
	}
	DodgeSide = INDEX_NONE;
	if (Skill > 0 && Rest > 0.1f && C.Gap < 240.f)
	{
		Press(bCircleIn ? EAnimalAction::StepIn : EAnimalAction::StepOut, 0.7f);
	}
	const float Want = Rest > 0.1f && !C.bOpen ? Tactics->Spacing : 0.f;
	if (C.bHigh && C.Gap < 170.f) { return; } // It is overhead. Wait for it.
	if (C.Gap > Want + 22.f)
	{
		Walk(1.f);
	}
	else if (C.Gap < Want - 40.f && Skill > 0)
	{
		Retreat(0.8f);
	}
}

/** Fresh presses on random joints: how anything gets up, or shakes teeth off. */
void FAIDriver::Mash(float Dt, float PerSecond, int32 Count)
{
	ThrashIn -= Dt;
	if (ThrashIn <= 0.f)
	{
		ThrashIn = 1.f / PerSecond;
		ThrashKeys.Reset();
		for (int32 i = 0; i < Count; ++i)
		{
			ThrashKeys.Add(Random.RandHelper(Key(EAnimalAction::JawOpen))); // Every joint but the jaw.
		}
	}
	// Leave a gap before the next press, or it is just one long press.
	if (ThrashIn > 0.35f / PerSecond)
	{
		for (const int32 K : ThrashKeys)
		{
			Press(static_cast<EAnimalAction>(K));
		}
	}
}
