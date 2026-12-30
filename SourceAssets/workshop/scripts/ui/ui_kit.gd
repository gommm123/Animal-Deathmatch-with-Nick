class_name UiKit
extends RefCounted
## House style for every screen: fat condensed lettering, cut-paper panels with
## heavy ink edges, blood red on jungle green.

const INK := Color("14110f")
const PAPER := Color("f6e7c1")
const BLOOD := Color("e8402c")
const GOLD := Color("ffc23d")
const LEAF := Color("1e4b40")
const DEEP := Color("0c2320")

static var _title: Font
static var _body: Font


static func title_font() -> Font:
	if _title == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Impact", "Haettenschweiler", "Anton", "Arial Black", "sans-serif"])
		f.font_weight = 800
		f.multichannel_signed_distance_field = false
		_title = f
	return _title


static func body_font() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "Trebuchet MS", "Verdana", "sans-serif"])
		f.font_weight = 700
		_body = f
	return _body


static func panel(color := LEAF, border := 5, radius := 10, pad := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = INK
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 1
	s.shadow_offset = Vector2(5, 7)
	return s


static func label(text: String, size := 24, color := PAPER, title := false, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", title_font() if title else body_font())
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	if outline > 0:
		l.add_theme_constant_override(&"outline_size", outline)
		l.add_theme_color_override(&"font_outline_color", INK)
	return l


static func button(text: String, action: Callable, size := 34, color := BLOOD) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override(&"font", title_font())
	b.add_theme_font_size_override(&"font_size", size)
	style_button(b, color)
	b.pressed.connect(func() -> void:
		Sfx.play(&"select", 0.8)
		action.call())
	b.focus_entered.connect(func() -> void: Sfx.play(&"tick", 0.6))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus())
	return b


static func style_button(b: Button, color: Color) -> void:
	var normal := panel(color.darkened(0.28), 5, 8, 10)
	normal.skew = Vector2(0.1, 0)
	normal.content_margin_left = 26
	normal.content_margin_right = 26
	var hot := normal.duplicate() as StyleBoxFlat
	hot.bg_color = color
	hot.border_color = PAPER
	var down := hot.duplicate() as StyleBoxFlat
	down.bg_color = color.darkened(0.15)
	down.shadow_offset = Vector2(1, 1)
	var off := normal.duplicate() as StyleBoxFlat
	off.bg_color = Color("3b4541")
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hot)
	b.add_theme_stylebox_override(&"focus", hot)
	b.add_theme_stylebox_override(&"pressed", down)
	b.add_theme_stylebox_override(&"hover_pressed", down)
	b.add_theme_stylebox_override(&"disabled", off)
	for n: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(n, PAPER if n == &"font_color" else Color.WHITE)


## Lettering with an ink edge, drawn straight onto a canvas item.
static func ink_text(c: CanvasItem, at: Vector2, text: String, size: int, color: Color, outline := 14, center := true) -> void:
	var f := title_font()
	var pos := at
	if center:
		pos.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	c.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, INK)
	c.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## A keycap. `lit` = currently held.
static func keycap(c: CanvasItem, rect: Rect2, text: String, tint: Color, lit: bool) -> void:
	var off := Vector2(0, 2) if lit else Vector2.ZERO
	c.draw_rect(Rect2(rect.position + Vector2(0, 3), rect.size), INK)
	c.draw_rect(Rect2(rect.position + off, rect.size), INK)
	c.draw_rect(Rect2(rect.position + off, rect.size).grow(-2.0), tint if lit else PAPER)
	var f := body_font()
	var size := int(rect.size.y * 0.62)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if w > rect.size.x - 5.0:
		size = int(size * (rect.size.x - 5.0) / w)
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(f, rect.position + off + Vector2((rect.size.x - w) * 0.5, rect.size.y * 0.5 + size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE if lit else INK)
