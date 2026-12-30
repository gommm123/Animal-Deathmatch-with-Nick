class_name SettingsPanel
extends Control
## Options and key rebinding, used from the main menu and the pause menu.

signal closed

var profile: StringName = &"solo"

var _waiting: StringName = &""
var _wait_button: Button
var _grid: GridContainer
var _hint: Label
var _tabs: Array[Button] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(UiKit.DEEP, 0.94)
	back.size = Vector2(1600, 900)
	add_child(back)
	var title := UiKit.label("SETTINGS", 72, UiKit.GOLD, true, 20)
	title.position = Vector2(70, 26)
	add_child(title)

	var left := VBoxContainer.new()
	left.position = Vector2(70, 128)
	left.custom_minimum_size = Vector2(500, 0)
	left.add_theme_constant_override(&"separation", 7)
	add_child(left)
	_slider(left, "VOLUME", "master_volume")
	_slider(left, "JUNGLE AMBIENCE", "ambience_volume")
	_slider(left, "SCREEN SHAKE", "screen_shake")
	_toggle(left, "HIT-STOP", "hit_stop")
	_toggle(left, "X-RAY IMPACTS", "xray")
	_toggle(left, "BLOOD (OFF = CONFETTI)", "gore")
	_toggle(left, "FULLSCREEN", "fullscreen")
	_toggle(left, "LIGHTNING FLASHES", "flashes")
	_choice(left, "GRAPHICS", "quality", Settings.QUALITIES)
	_choice(left, "WEATHER", "weather", Settings.WEATHERS)
	_choice(left, "CPU", "difficulty", Settings.DIFFICULTIES)
	var done := UiKit.button("DONE", _close, 36)
	left.add_child(done)

	var tabs := HBoxContainer.new()
	tabs.position = Vector2(640, 62)
	tabs.add_theme_constant_override(&"separation", 14)
	add_child(tabs)
	for p in Controls.PROFILES:
		var b := UiKit.button(Controls.PROFILE_NAMES[p], func() -> void: _show_profile(p), 24, Color("3f7fa8"))
		_tabs.append(b)
		tabs.add_child(b)
	_hint = UiKit.label("", 19)
	_hint.position = Vector2(640, 136)
	add_child(_hint)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.position = Vector2(640, 172)
	_grid.add_theme_constant_override(&"h_separation", 12)
	_grid.add_theme_constant_override(&"v_separation", 1)
	add_child(_grid)
	var reset := UiKit.button("RESET THESE KEYS", func() -> void:
		Controls.reset_profile(profile)
		_show_profile(profile), 24)
	reset.position = Vector2(1270, 836)
	add_child(reset)
	_show_profile(profile)
	done.grab_focus()


func _slider(box: Control, text: String, key: String) -> void:
	box.add_child(UiKit.label(text, 22))
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.value = Settings.get(key)
	s.custom_minimum_size = Vector2(480, 26)
	var track := UiKit.panel(UiKit.INK, 0, 6, 5)
	var fill := UiKit.panel(UiKit.BLOOD, 3, 6, 5)
	s.add_theme_stylebox_override(&"slider", track)
	s.add_theme_stylebox_override(&"grabber_area", fill)
	s.add_theme_stylebox_override(&"grabber_area_highlight", UiKit.panel(UiKit.GOLD, 3, 6, 5))
	s.value_changed.connect(func(v: float) -> void:
		Settings.update(key, v)
		Sfx.play(&"tick", 0.7))
	box.add_child(s)


func _choice(box: Control, text: String, key: String, names: Array[String]) -> void:
	var b := UiKit.button("", func() -> void: pass, 24, Color("3f7fa8"))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var paint := func() -> void: b.text = "%s:  %s" % [text, names[Settings.get(key)]]
	paint.call()
	b.pressed.connect(func() -> void:
		Settings.update(key, (int(Settings.get(key)) + 1) % names.size())
		paint.call())
	box.add_child(b)


func _toggle(box: Control, text: String, key: String) -> void:
	var b := UiKit.button("", func() -> void: pass, 24, Color("2f8f6a"))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var paint := func() -> void: b.text = "%s:  %s" % [text, "ON" if Settings.get(key) else "OFF"]
	paint.call()
	b.pressed.connect(func() -> void:
		Settings.update(key, not Settings.get(key))
		paint.call())
	box.add_child(b)


func _show_profile(p: StringName) -> void:
	profile = p
	_waiting = &""
	for i in _tabs.size():
		UiKit.style_button(_tabs[i], UiKit.GOLD.darkened(0.2) if Controls.PROFILES[i] == p else Color("3f7fa8"))
	_hint.text = "Click a key, then press the new one. Duplicates swap places."
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var actions := JointActions.all()
	var half := ceili(actions.size() / 2.0)
	for r in half:
		for c in 2:
			var i := r + c * half
			if i >= actions.size():
				continue
			var a := actions[i]
			var l := UiKit.label(JointActions.LABELS[a], 19, ControlGuide.action_color(a).lightened(0.35))
			l.custom_minimum_size = Vector2(318 if c == 0 else 330, 0)
			_grid.add_child(l)
			var b := UiKit.button(Controls.label(p, a), func() -> void: pass, 21, ControlGuide.action_color(a))
			b.custom_minimum_size = Vector2(104, 0)
			for n: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
				var box := b.get_theme_stylebox(n) as StyleBoxFlat
				box.content_margin_top = 2
				box.content_margin_bottom = 2
				box.set_border_width_all(4)
				box.shadow_size = 0
			b.pressed.connect(_listen.bind(a, b))
			_grid.add_child(b)


func _listen(action: StringName, b: Button) -> void:
	if _waiting != &"":
		_wait_button.text = Controls.label(profile, _waiting)
	_waiting = action
	_wait_button = b
	b.text = "..."
	_hint.text = "Press a key for \"%s\"  (Esc cancels)" % JointActions.LABELS[action]


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if _waiting != &"":
		get_viewport().set_input_as_handled()
		if k.keycode != KEY_ESCAPE and not Controls.rebind(profile, _waiting, Controls.event_key(k)):
			_hint.text = "The game needs that key. Pick another."
			return
		var focus_action := _waiting
		_show_profile(profile)
		_focus_action(focus_action)
		Sfx.play(&"select", 0.7)
	elif k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func _focus_action(action: StringName) -> void:
	for c in _grid.get_children():
		if c is Button and (c as Button).text == Controls.label(profile, action):
			(c as Button).grab_focus()
			return


func _close() -> void:
	closed.emit()
	queue_free()
