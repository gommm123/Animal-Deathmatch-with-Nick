class_name JointLabels
extends Control
## Key pairs floating on the joints they move. Shown for the first moments of
## a match, then on demand with Tab. The fastest way to learn the body.

const AUTO_TIME := 9.0

var _stage: FightStage
var _controllers: Array[StringName] = []
var _time := 0.0
var _pinned := false
var _alpha := 1.0


func setup(stage: FightStage, controllers: Array[StringName]) -> void:
	_stage = stage
	_controllers = controllers
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_showing() -> bool:
	return _pinned or _time < AUTO_TIME


func toggle() -> void:
	_pinned = not is_showing()
	_time = AUTO_TIME


func _process(delta: float) -> void:
	_time += delta
	_alpha = move_toward(_alpha, 1.0 if is_showing() else 0.0, delta * 4.0)
	modulate.a = _alpha
	if _alpha > 0.0:
		queue_redraw()


func _draw() -> void:
	for i in 2:
		if _controllers[i] == &"cpu":
			continue
		var a := _stage.fighters[i]
		if not a.health.is_conscious():
			continue
		var pairs := {}
		for action: StringName in JointActions.JOINTS:
			var bind: Array = JointActions.JOINTS[action]
			pairs.get_or_add(bind[0], []).append(action)
		for id: StringName in pairs:
			var p := a.part(id)
			var at := _stage.camera.unproject_position(p.global_position)
			# Push labels out along the limb so pairs do not stack up.
			var push := Vector2(-26 if p.spec.side == &"r" else 26, 0) * a.facing
			match id:
				&"neck":
					push = Vector2(-20 * a.facing, -58)
				&"head":
					push = Vector2(34 * a.facing, -74)
				&"jaw":
					push = Vector2(74 * a.facing, 42)
			var actions: Array = pairs[id]
			var tint := ControlGuide.action_color(actions[0])
			draw_line(at, at + push, UiKit.INK, 5.0)
			draw_line(at, at + push, tint, 2.5)
			draw_circle(at, 7.0, UiKit.INK)
			draw_circle(at, 5.0, tint)
			for k in actions.size():
				var key := Controls.label(_controllers[i], actions[k])
				var w := 27.0 if key.length() < 3 else 52.0
				var y := -25.0 if k == 0 else 1.0
				if actions.size() == 1:
					y = -12.0
				UiKit.keycap(self, Rect2(at + push + Vector2(-w * 0.5, y), Vector2(w, 22)), key, tint, Controls.is_pressed(_controllers[i], actions[k]))
