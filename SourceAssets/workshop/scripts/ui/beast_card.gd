class_name BeastCard
extends Button
## A fighter poster: big scowling face, name, numbers.

var spec: AnimalSpec
## Badges of the sides that currently hold this animal: [[text, colour]].
var badges: Array = []

var portrait: Portrait3D

var _t := 0.0
var _hot := 0.0


func setup(p_spec: AnimalSpec) -> void:
	spec = p_spec
	custom_minimum_size = Vector2(366, 560)
	portrait = Portrait3D.create(spec, Vector2i(700, 660))
	add_child(portrait)
	size = custom_minimum_size
	for n: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed", &"disabled"]:
		add_theme_stylebox_override(n, StyleBoxEmpty.new())
	mouse_entered.connect(grab_focus)
	focus_entered.connect(func() -> void: Sfx.play(&"tick", 0.6))


func _process(delta: float) -> void:
	_t += delta * (1.0 + _hot * 2.0)
	_hot = move_toward(_hot, 1.0 if has_focus() else 0.0, delta * 6.0)
	queue_redraw()


func _draw() -> void:
	var lift := Vector2(0, -8.0 * _hot)
	var r := Rect2(lift, size)
	draw_style_box(UiKit.panel(spec.accent.darkened(0.62), 7, 14), r)
	# Sunburst behind the head.
	var c := lift + Vector2(183, 172)
	for i in 14:
		var a := TAU * i / 14.0 + _t * 0.12
		var d0 := Vector2.from_angle(a)
		var d1 := Vector2.from_angle(a + 0.21)
		draw_colored_polygon(PackedVector2Array([c, _clip(c, d0, r.grow(-9)), _clip(c, d1, r.grow(-9))]), Color(spec.accent, 0.16 + 0.12 * _hot))
	draw_rect(Rect2(lift + Vector2(8, 322), Vector2(350, 230)), Color(UiKit.INK, 0.72))
	portrait.skin.idle_roar = _hot * 0.8
	draw_texture_rect(portrait.get_texture(), Rect2(lift + Vector2(8, 8), Vector2(350, 330)), false)
	UiKit.ink_text(self, lift + Vector2(183, 372), spec.display_name, 64, spec.accent, 20)
	UiKit.ink_text(self, lift + Vector2(183, 402), spec.title, 22, UiKit.PAPER, 8)
	var i := 0
	var f := UiKit.body_font()
	for key: String in spec.stats:
		var at := lift + Vector2(26, 420 + i * 25)
		draw_string(f, at + Vector2(0, 13), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiKit.PAPER)
		draw_rect(Rect2(at + Vector2(96, 0), Vector2(218, 15)), UiKit.INK)
		for k in 8:
			var on := float(k) < roundf(float(spec.stats[key]) * 8.0)
			draw_rect(Rect2(at + Vector2(98 + k * 27.0, 2), Vector2(25, 11)), spec.accent if on else Color(1, 1, 1, 0.12))
		i += 1
	if _hot > 0.0:
		var border := UiKit.panel(Color(0, 0, 0, 0), 7, 14)
		border.draw_center = false
		border.shadow_size = 0
		border.border_color = Color(UiKit.PAPER, _hot)
		draw_style_box(border, r)
	for b in badges.size():
		var x := 14.0 if badges[b][2] == 0 else size.x - 114.0
		draw_style_box(UiKit.panel(badges[b][1], 4, 8, 4), Rect2(lift + Vector2(x, 16), Vector2(100, 42)))
		UiKit.ink_text(self, lift + Vector2(x + 50, 47), badges[b][0], 27, Color.WHITE, 9)


func _clip(from: Vector2, dir: Vector2, r: Rect2) -> Vector2:
	var t := INF
	if dir.x != 0.0:
		t = minf(t, ((r.end.x if dir.x > 0.0 else r.position.x) - from.x) / dir.x)
	if dir.y != 0.0:
		t = minf(t, ((r.end.y if dir.y > 0.0 else r.position.y) - from.y) / dir.y)
	return from + dir * t
