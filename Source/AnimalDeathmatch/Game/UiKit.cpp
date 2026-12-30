#include "Game/UiKit.h"
#include "Brushes/SlateColorBrush.h"
#include "Brushes/SlateNoResource.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Engine/Font.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "Rendering/DrawElements.h"
#include "Styling/CoreStyle.h"
#include "Styling/SlateTypes.h"
#include "UObject/StrongObjectPtr.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScaleBox.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
	/** Shows its focus by lighting up; the engine's dotted frame is not wanted. */
	class SKitButton : public SButton
	{
	public:
		virtual const FSlateBrush* GetFocusBrush() const override { return nullptr; }
	};
}

namespace UiKit
{
	FLinearColor Hex(const TCHAR* Text, float Alpha)
	{
		return FLinearColor(FColor::FromHex(Text)).CopyWithNewOpacity(Alpha);
	}

	const FLinearColor Ink = FLinearColor(0.0065f, 0.005f, 0.0045f), Paper = Hex(TEXT("f6e7c1")), Blood = Hex(TEXT("e8402c")), Gold = Hex(TEXT("ffc23d")),
		Leaf = Hex(TEXT("1e4b40")), Deep = Hex(TEXT("0c2320")), Blue = Hex(TEXT("3f7fa8")), Green = Hex(TEXT("2f8f6a"));
	TFunction<void(FName, float)> Sound;

	FSlateFontInfo Font(float Size, int32 Outline, bool bBold)
	{
		static TStrongObjectPtr<UFont> Letters(LoadObject<UFont>(nullptr, TEXT("/Engine/EngineFonts/Roboto.Roboto")));
		FSlateFontInfo F(Letters.Get(), FMath::Max(4.f, Size * 0.75f), bBold ? TEXT("Bold") : TEXT("Regular"));
		F.OutlineSettings.OutlineSize = Outline;
		F.OutlineSettings.OutlineColor = Ink;
		return F;
	}

	TSharedRef<SWidget> Button(const TAttribute<FText>& Label, TFunction<void()> OnClick, float Size, const TAttribute<FLinearColor>& Color, bool bLeft)
	{
		static const FButtonStyle Style = []
		{
			// White, so that the button's own colour can tint it; ink stays ink.
			const FSlateRoundedBoxBrush Up(FLinearColor::White, 9.f, Ink, 5.f);
			const FSlateRoundedBoxBrush Down(FLinearColor(0.6f, 0.6f, 0.6f), 9.f, Ink, 5.f);
			return FButtonStyle().SetNormal(Up).SetHovered(Up).SetPressed(Down).SetDisabled(Down).SetNormalPadding(FMargin(16, 6)).SetPressedPadding(FMargin(16, 8, 16, 4));
		}();
		TSharedRef<SButton> B = SNew(SKitButton)
			.ButtonStyle(&Style)
			.HAlign(bLeft ? HAlign_Left : HAlign_Center)
			.VAlign(VAlign_Center)
			.IsFocusable(true)
			.OnClicked_Lambda([OnClick]
			{
				if (Sound)
				{
					Sound(TEXT("select"), 0.7f);
				}
				OnClick();
				return FReply::Handled();
			})
			[
				SNew(STextBlock).Text(Label).Font(Font(Size, FMath::Max(2, FMath::RoundToInt(Size * 0.09f)))).ColorAndOpacity(Paper)
			];
		const TWeakPtr<SButton> Weak = B;
		B->SetBorderBackgroundColor(TAttribute<FSlateColor>::CreateLambda([Weak, Color, bHad = false]() mutable
		{
			const TSharedPtr<SButton> Me = Weak.Pin();
			const bool bOn = Me && (Me->HasKeyboardFocus() || Me->IsHovered());
			if (bOn && !bHad && Sound)
			{
				Sound(TEXT("tick"), 0.5f);
			}
			bHad = bOn;
			const FLinearColor C = Color.Get();
			return FSlateColor(bOn ? FMath::Lerp(C, Gold, 0.35f) * 1.15f : C);
		}));
		return B;
	}

	TSharedRef<SWidget> Bare(TFunction<void()> OnClick)
	{
		static const FButtonStyle Style = FButtonStyle().SetNormal(FSlateNoResource()).SetHovered(FSlateNoResource()).SetPressed(FSlateNoResource());
		return SNew(SKitButton).ButtonStyle(&Style).OnClicked_Lambda([OnClick] { OnClick(); return FReply::Handled(); });
	}

	TSharedRef<SWidget> Stage(TSharedRef<SWidget> Content)
	{
		return SNew(SScaleBox).Stretch(EStretch::ScaleToFit)[SNew(SBox).WidthOverride(Width).HeightOverride(Height)[Content]];
	}
}

// ---------------------------------------------------------------- the pen

const FSlateBrush* FInkPen::RoundBrush(float Edge, float Round, const FLinearColor& Color)
{
	static TMap<FString, TSharedPtr<FSlateRoundedBoxBrush>> Kept;
	const FString Key = FString::Printf(TEXT("%.0f %.0f"), Edge, Round);
	TSharedPtr<FSlateRoundedBoxBrush>& B = Kept.FindOrAdd(Key);
	if (!B)
	{
		B = MakeShared<FSlateRoundedBoxBrush>(FLinearColor::White, Round, UiKit::Ink, Edge);
	}
	return B.Get();
}

void FInkPen::Rect(FVector2f At, FVector2f Size, const FLinearColor& Color)
{
	FSlateDrawElement::MakeBox(Out, Layer, Geometry.ToPaintGeometry(Size, FSlateLayoutTransform(At)), FCoreStyle::Get().GetBrush("GenericWhiteBox"), ESlateDrawEffect::None, Color);
	++Layer;
}

void FInkPen::Panel(FVector2f At, FVector2f Size, const FLinearColor& Color, float Edge, float Round)
{
	FSlateDrawElement::MakeBox(Out, Layer, Geometry.ToPaintGeometry(Size, FSlateLayoutTransform(At)), RoundBrush(Edge, Round, Color), ESlateDrawEffect::None, Color);
	++Layer;
}

void FInkPen::Shape(TConstArrayView<FVector2f> Points, TConstArrayView<FLinearColor> Colors)
{
	const FSlateResourceHandle Handle = FSlateApplication::Get().GetRenderer()->GetResourceHandle(*FCoreStyle::Get().GetBrush("GenericWhiteBox"));
	const FSlateRenderTransform& Way = Geometry.GetAccumulatedRenderTransform();
	TArray<FSlateVertex> Corners;
	TArray<SlateIndex> Order;
	for (int32 i = 0; i < Points.Num(); ++i)
	{
		Corners.Add(FSlateVertex::Make<ESlateVertexRounding::Disabled>(Way, Points[i], FVector2f(0.5f), Colors[FMath::Min(i, Colors.Num() - 1)].ToFColor(true)));
		if (i >= 2)
		{
			Order.Append({ 0, SlateIndex(i - 1), SlateIndex(i) });
		}
	}
	FSlateDrawElement::MakeCustomVerts(Out, Layer, Handle, Corners, Order, nullptr, 0, 0);
	++Layer;
}

void FInkPen::Shape(TConstArrayView<FVector2f> Points, const FLinearColor& Color)
{
	Shape(Points, MakeArrayView(&Color, 1));
}

void FInkPen::Spike(FVector2f From, FVector2f To, float Wide, float Bend, const FLinearColor& Color)
{
	const FVector2f Along = To - From;
	const FVector2f Side = FVector2f(-Along.Y, Along.X).GetSafeNormal();
	auto At = [&](float T, float S)
	{
		return From + Along * T + Side * (Bend * 4.f * T * (1.f - T) + S * Wide * 0.5f * (1.f - T));
	};
	constexpr int32 Steps = 8;
	for (int32 i = 0; i < Steps; ++i)
	{
		const float A = float(i) / Steps, B = float(i + 1) / Steps;
		const FVector2f Quad[4] = { At(A, -1.f), At(A, 1.f), At(B, 1.f), At(B, -1.f) };
		Shape(Quad, Color);
	}
}

float FInkPen::Measure(const FString& Words, float Size)
{
	return FSlateApplication::Get().GetRenderer()->GetFontMeasureService()->Measure(Words, UiKit::Font(Size)).X;
}

void FInkPen::Text(const FString& Words, FVector2f At, float Size, const FLinearColor& Color, int32 Outline, float Align, float Turn)
{
	FSlateFontInfo F = UiKit::Font(Size, Outline);
	F.OutlineSettings.OutlineColor = UiKit::Ink.CopyWithNewOpacity(Color.A);
	const FVector2D Room = FSlateApplication::Get().GetRenderer()->GetFontMeasureService()->Measure(Words, UiKit::Font(Size));
	const FVector2f Box(Room);
	const FVector2f Corner = At - FVector2f(Box.X * Align, Box.Y * 0.5f);
	const FPaintGeometry Where = Turn == 0.f ? Geometry.ToPaintGeometry(Box, FSlateLayoutTransform(Corner))
		: Geometry.ToPaintGeometry(Box, FSlateLayoutTransform(Corner), FSlateRenderTransform(FQuat2f(Turn)), FVector2f(0.5f));
	FSlateDrawElement::MakeText(Out, Layer, Where, Words, F, ESlateDrawEffect::None, Color);
	++Layer;
}

void FInkPen::Picture(FVector2f At, FVector2f Size, const FSlateBrush* Brush, const FLinearColor& Tint)
{
	FSlateDrawElement::MakeBox(Out, Layer, Geometry.ToPaintGeometry(Size, FSlateLayoutTransform(At)), Brush, ESlateDrawEffect::None, Tint);
	++Layer;
}

void SInk::Construct(const FArguments& Args)
{
	Draw = Args._OnDraw;
	SetCanTick(false);
	ForceVolatile(true);
	SetVisibility(EVisibility::HitTestInvisible);
}

int32 SInk::OnPaint(const FPaintArgs& Args, const FGeometry& Geometry, const FSlateRect& Clip, FSlateWindowElementList& Out, int32 Layer, const FWidgetStyle& Style, bool bEnabled) const
{
	FInkPen Pen(Geometry, Out, Layer);
	Draw(Pen);
	return Layer;
}
