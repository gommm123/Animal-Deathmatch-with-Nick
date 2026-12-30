#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "Sim/FightTypes.h"
#include "FightHud.generated.h"

class AFightDirector;
class UAnimalSpecies;
struct FAnimalPart;

/**
 * As little as possible over the fight: each animal's silhouette in its corner,
 * with its injuries marked region by region. No health bars or numbers, by design.
 */
UCLASS()
class ANIMALDEATHMATCH_API AFightHud : public AHUD
{
	GENERATED_BODY()

public:
	AFightHud();
	virtual void DrawHUD() override;

private:
	void Silhouette(const UAnimalSpecies& Species, const FAnimalView& Animal, FVector2D At, bool bFlip, float Scale);
	void Capsule(FVector2D A, FVector2D B, float Radius, const FLinearColor& Color);
	void Triangle(FVector2D A, FVector2D B, FVector2D C, const FLinearColor& Color);
	/** The key map: one card per limb, lit while keys are held. Only what this animal can use. */
	void Guide(const AFightDirector& Director, float Scale);
	/** Key pairs floating on the joints they move: the fastest way to learn the body. */
	void Labels(const AFightDirector& Director, float Scale);
	void KeyCap(const FString& Key, FVector2D At, FVector2D Size, const FLinearColor& Tone, bool bHeld, float Scale);
	void Small(const FString& Text, FVector2D At, float Size, const FLinearColor& Color, float Scale);
	/** Practice: what this animal can do, down the left side. */
	void Moves(const AFightDirector& Director, float Scale);
	void Prompt(const AFightDirector& Director, float Scale);
	/** Big lettering with a heavy ink edge, centred on a point. Size in pixels at 900 lines. */
	void Ink(const FString& Text, FVector2D At, float Size, const FLinearColor& Color, float Scale, bool bHeavy = true);
	void Banner(const class AFightMatch& Match, const AFightDirector* Director, float Scale);
	void Result(const AFightMatch& Match, const UAnimalSpecies& Left, const UAnimalSpecies& Right, float Scale);
	/** Claw marks under a silhouette: one torn open for every round won. */
	void Tally(const AFightMatch& Match, int32 Fighter, FVector2D At, float Scale);

	UPROPERTY() TObjectPtr<class UFont> Letters;
	/** 0..1 per part: how freshly it was hit. */
	TArray<float> Flash[2];
	UPROPERTY(Transient) TObjectPtr<AFightDirector> Heard;
	/** Kept for the result screen, when the animals themselves may be gone. */
	UPROPERTY(Transient) TObjectPtr<UAnimalSpecies> Seen[2];
	bool bPlainFlash = false;
	void Debug(const AFightDirector& Director, float Scale);
};
