#pragma once

#include "CoreMinimal.h"
#include "Fonts/SlateFontInfo.h"
#include "Widgets/SLeafWidget.h"
#include "Widgets/SWidget.h"

struct FButtonStyle;

/** House style for every screen: heavy lettering, ink edges, blood red on jungle green.
    Positions are in a 1600 by 900 picture, whatever the window is. */
namespace UiKit
{
	extern const FLinearColor Ink, Paper, Blood, Gold, Leaf, Deep, Blue, Green;
	constexpr float Width = 1600.f;
	constexpr float Height = 900.f;

	FLinearColor Hex(const TCHAR* Text, float Alpha = 1.f);
	/** Size is the height of the letters in the 900-line picture. */
	FSlateFontInfo Font(float Size, int32 Outline = 0, bool bBold = true);

	/** A button that shows when it has the keyboard, and ticks when it gets it. */
	TSharedRef<SWidget> Button(const TAttribute<FText>& Label, TFunction<void()> OnClick, float Size = 32.f, const TAttribute<FLinearColor>& Color = Hex(TEXT("c8392a")), bool bLeft = false);
	/** A button that is only a place to press; something else draws it. */
	TSharedRef<SWidget> Bare(TFunction<void()> OnClick);
	/** Fits a 1600 by 900 picture into the window, keeping its shape. */
	TSharedRef<SWidget> Stage(TSharedRef<SWidget> Content);
	/** Set by the game; called with the name of a sound and a volume. */
	extern TFunction<void(FName, float)> Sound;
}

/** Draws with a brush and a pen: the few shapes the screens are made of. */
class FInkPen
{
public:
	FInkPen(const FGeometry& InGeometry, FSlateWindowElementList& InOut, int32& InLayer) : Geometry(InGeometry), Out(InOut), Layer(InLayer) {}

	void Rect(FVector2f At, FVector2f Size, const FLinearColor& Color);
	/** Rounded, with an ink edge. */
	void Panel(FVector2f At, FVector2f Size, const FLinearColor& Color, float Edge = 5.f, float Round = 10.f);
	void Shape(TConstArrayView<FVector2f> Points, TConstArrayView<FLinearColor> Colors);
	void Shape(TConstArrayView<FVector2f> Points, const FLinearColor& Color);
	/** A claw: wide at one end, a point at the other, bent sideways. */
	void Spike(FVector2f From, FVector2f To, float Wide, float Bend, const FLinearColor& Color);
	/** Align 0 starts at the point, 0.5 is centred on it. The point is the middle of the line. */
	void Text(const FString& Words, FVector2f At, float Size, const FLinearColor& Color, int32 Outline = 0, float Align = 0.5f, float Turn = 0.f);
	static float Measure(const FString& Words, float Size);
	void Picture(FVector2f At, FVector2f Size, const FSlateBrush* Brush, const FLinearColor& Tint = FLinearColor::White);

private:
	const FGeometry& Geometry;
	FSlateWindowElementList& Out;
	int32& Layer;
	/** Rounded brushes have to outlive the frame that draws them. */
	static const FSlateBrush* RoundBrush(float Edge, float Round, const FLinearColor& Color);
};

/** A widget that is nothing but a drawing, redone every frame. */
class SInk : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SInk) {}
		SLATE_ARGUMENT(TFunction<void(FInkPen&)>, OnDraw)
	SLATE_END_ARGS()

	void Construct(const FArguments& Args);
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geometry, const FSlateRect& Clip, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool bEnabled) const override;
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(UiKit::Width, UiKit::Height); }

private:
	TFunction<void(FInkPen&)> Draw;
};
