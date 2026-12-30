extends Node
## Title screen. The brawl in the background is the real game playing itself.

var _stage: FightStage
var _holder := Node.new()
var _ui := CanvasLayer.new()
var _title: Control
var _box: VBoxContainer
var _t := 0.0
var _over := 0.0


func _ready() -> void:
	add_child(_holder)
	add_child(_ui)
	_start_brawl()
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.draw.connect(_draw_title)
	_ui.add_child(_title)
	_box = VBoxContainer.new()
	_box.position = Vector2(96, 480)
	_box.custom_minimum_size = Vector2(380, 0)
	_box.add_theme_constant_override(&"separation", 18)
	_ui.add_child(_box)
	_box.add_child(UiKit.button("PLAY", func() -> void: Game.goto(Game.SELECT), 56))
	_box.add_child(UiKit.button("SETTINGS", _open_settings, 40, Color("2f8f6a")))
	_box.add_child(UiKit.button("EXIT", func() -> void: get_tree().quit(), 40, Color("3f7fa8")))
	(_box.get_child(0) as Button).grab_focus()
	Sfx.ambience(true)
	Sfx.level = 0.35


func _exit_tree() -> void:
	Sfx.level = 1.0


func _start_brawl() -> void:
	if _stage:
		_stage.queue_free()
	_stage = FightStage.new()
	_holder.add_child(_stage)
	var ids: Array[StringName] = AnimalRegistry.ORDER.duplicate()
	ids.shuffle()
	ids.resize(2)
	_stage.setup(Game.ARENAS[Game.arena], ids, [&"cpu", &"cpu"])
	_stage.camera.shift_x = 0.36
	_stage.camera.min_distance = 6.2
	_stage.camera.snap()
	_stage.set_control(true)
	_over = 0.0


func _process(delta: float) -> void:
	_t += delta
	_title.queue_redraw()
	for a in _stage.fighters:
		if a.health.dead:
			_over += delta
			_stage.combat.active = false
	if _over > 3.0:
		_start_brawl()


func _draw_title() -> void:
	# Ink wash so the lettering owns the left side.
	var edge := Color(UiKit.DEEP, 0.93)
	var clear := Color(UiKit.DEEP, 0.0)
	_title.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(640, 0), Vector2(520, 900), Vector2(0, 900)]), PackedColorArray([edge, edge, edge, edge]))
	_title.draw_polygon(PackedVector2Array([Vector2(640, 0), Vector2(860, 0), Vector2(740, 900), Vector2(520, 900)]), PackedColorArray([edge, clear, clear, edge]))
	_letters("ANIMAL", Vector2(84, 218), 168, UiKit.PAPER, 0.0)
	_letters("DEATHMATCH", Vector2(84, 382), 176, UiKit.BLOOD, 1.0)
	# Claw rake through the word.
	for i in 3:
		var a := Vector2(556 + i * 46, 206)
		var b := Vector2(462 + i * 46, 424)
		_title.draw_colored_polygon(AnimalArt.spike(a, b, 17.0, 12.0), UiKit.INK)
	var f := UiKit.body_font()
	_title.draw_string(f, Vector2(96, 432), "EVERY JOINT IS YOURS. GOOD LUCK.", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UiKit.GOLD)


func _letters(text: String, at: Vector2, size: int, color: Color, seed_offset: float) -> void:
	var f := UiKit.title_font()
	var x := at.x
	for pass_i in 2:
		x = at.x
		for i in text.length():
			var ch := text[i]
			var wob := sin(_t * 1.9 + i * 1.3 + seed_offset) * 0.035
			_title.draw_set_transform(Vector2(x, at.y + sin(_t * 2.3 + i + seed_offset) * 4.0), wob)
			if pass_i == 0:
				_title.draw_string_outline(f, Vector2(5, 8), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 34, UiKit.INK)
			else:
				_title.draw_string(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
			x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 3.0
	_title.draw_set_transform(Vector2.ZERO)


func _open_settings() -> void:
	_box.visible = false
	var s := SettingsPanel.new()
	s.closed.connect(func() -> void:
		_box.visible = true
		(_box.get_child(1) as Button).grab_focus())
	_ui.add_child(s)
