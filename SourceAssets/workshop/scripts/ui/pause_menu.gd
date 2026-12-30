class_name PauseMenu
extends Control

var game: Match
var _box: VBoxContainer
var _settings: SettingsPanel


func setup(m: Match) -> void:
	game = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.DEEP, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_box = VBoxContainer.new()
	_box.position = Vector2(600, 190)
	_box.custom_minimum_size = Vector2(400, 0)
	_box.add_theme_constant_override(&"separation", 16)
	add_child(_box)
	var title := UiKit.label("HOLD STILL", 84, UiKit.GOLD, true, 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(title)
	_box.add_child(UiKit.button("KEEP MAULING", close))
	_box.add_child(UiKit.button("RESTART", game.rematch))
	_box.add_child(UiKit.button("SETTINGS", _open_settings))
	_box.add_child(UiKit.button("CHARACTER SELECT", game.to_select))
	_box.add_child(UiKit.button("MAIN MENU", game.to_menu))


func open() -> void:
	visible = true
	get_tree().paused = true
	(_box.get_child(1) as Button).grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false


func _open_settings() -> void:
	_box.visible = false
	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void:
		_box.visible = true
		(_box.get_child(3) as Button).grab_focus())
	add_child(_settings)


func _input(event: InputEvent) -> void:
	if visible and _box.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
