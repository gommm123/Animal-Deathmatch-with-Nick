extends Node
## Session state shared between screens, and the claw-wipe between them.

const MENU := "res://scenes/main_menu.tscn"
const SELECT := "res://scenes/character_select.tscn"
const MATCH := "res://scenes/match.tscn"

enum Mode { CPU, VERSUS }

## Arena id -> script. One for now; add a line per new arena.
const ARENAS := {&"jungle": preload("res://scripts/arena/jungle.gd")}

var mode := Mode.CPU
var picks: Array[StringName] = [&"bear", &"gorilla"]
var arena: StringName = &"jungle"
var busy := false

var _wipe: ColorRect
var _layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_wipe = ColorRect.new()
	_wipe.color = UiKit.INK
	_wipe.size = Vector2(2200, 1000)
	_wipe.position = Vector2(-2400, -50)
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_wipe)


func goto(scene: String) -> void:
	if busy:
		return
	busy = true
	Sfx.play(&"whoosh", 1.0, 0.8)
	var t := create_tween().set_ignore_time_scale(true)
	_wipe.position.x = -2400
	t.tween_property(_wipe, "position:x", -300.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)
	await get_tree().scene_changed
	await get_tree().process_frame
	t = create_tween().set_ignore_time_scale(true)
	t.tween_property(_wipe, "position:x", 2000.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	busy = false
