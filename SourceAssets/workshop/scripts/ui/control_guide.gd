class_name ControlGuide
extends Control
## The key map, always on screen: one card per limb, lit while keys are held.

const CAP := Vector2(36, 26)
const GAP := 9.0

## [title, colour, [[caption, up action, down action], ...]]
const CARDS := [
	["LEFT ARM", "e8773c", [["SHLDR", &"shoulder_l_up", &"shoulder_l_down"], ["ELBOW", &"elbow_l_up", &"elbow_l_down"]]],
	["RIGHT ARM", "e8402c", [["SHLDR", &"shoulder_r_up", &"shoulder_r_down"], ["ELBOW", &"elbow_r_up", &"elbow_r_down"]]],
	["NECK", "c06be0", [["", &"neck_up", &"neck_down"]]],
	["HEAD", "c06be0", [["", &"head_up", &"head_down"]]],
	["JAW", "ff5d8f", [["HOLD / BITE", &"jaw_open", &""]]],
	["LEFT LEG", "3f9fd8", [["HIP", &"hip_l_up", &"hip_l_down"], ["KNEE", &"knee_l_up", &"knee_l_down"]]],
	["RIGHT LEG", "2f6fd0", [["HIP", &"hip_r_up", &"hip_r_down"], ["KNEE", &"knee_r_up", &"knee_r_down"]]],
	["TORSO", "4fae58", [["", &"torso_up", &"torso_down"]]],
	["SHUFFLE", "4fae58", [["", &"walk_left", &"walk_right"]]],
	["STEP", "4fae58", [["AROUND", &"step_in", &"step_out"]]],
	["LEAP", "ff9f2e", [["HOLD, GO", &"leap", &""]]],
	["TURN", "ff9f2e", [["AROUND", &"turn", &""]]],
	["TAIL", "2fb3a0", [["", &"tail_up", &"tail_down"]]],
	["GRAB", "ff5d8f", [["HOLD ON", &"grab", &""]]],
]

var _profiles: Array[StringName] = []
var _specs: Array[AnimalSpec] = []


## Colour a joint is known by everywhere in the interface.
static func action_color(action: StringName) -> Color:
	for card: Array in CARDS:
		for col: Array in card[2]:
			if action == col[1] or action == col[2]:
				return Color(card[1] as String)
	return UiKit.PAPER


func setup(controllers: Array[StringName], specs: Array[AnimalSpec]) -> void:
	for i in controllers.size():
		if controllers[i] != &"cpu":
			_profiles.append(controllers[i])
			_specs.append(specs[i])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


## Only what this animal can use.
static func cards_for(spec: AnimalSpec) -> Array:
	return CARDS.filter(func(card: Array) -> bool: return spec.uses(card[2][0][1]))


func _card_width(card: Array) -> float:
	var cols: Array = card[2]
	var w := cols.size() * (CAP.x + 4.0) - 4.0
	if card[0] in ["JAW", "SHUFFLE"]:
		w = 78.0
	elif card[0] in ["LEAP", "TURN", "GRAB"]:
		w = 50.0
	return maxf(w, 40.0) + 12.0


func _draw() -> void:
	if _profiles.is_empty():
		return
	var solo := _profiles.size() == 1
	var tallest := 0.0
	for i in _profiles.size():
		var cards := cards_for(_specs[i])
		var total := -GAP
		for card: Array in cards:
			total += _card_width(card) + GAP
		var s := minf(1.0 if solo else 0.9, (1500.0 if solo else 780.0) / total)
		tallest = maxf(tallest, s)
		_strip(_profiles[i], Vector2(800 if solo else 400 + i * 800, 892), s, total, cards)
	var hint := "TAB  keys on body      F1  hide guide      ESC  pause"
	var f := UiKit.body_font()
	var y := 900 - 8 - 108 * tallest - 8
	draw_set_transform(Vector2.ZERO)
	var w := f.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string_outline(f, Vector2(800 - w * 0.5, y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, UiKit.INK)
	draw_string(f, Vector2(800 - w * 0.5, y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.PAPER, 0.85))


func _strip(profile: StringName, bottom_center: Vector2, s: float, total: float, cards: Array) -> void:
	draw_set_transform(bottom_center - Vector2(total * 0.5, 104) * s, 0.0, Vector2(s, s))
	var x := 0.0
	var f := UiKit.body_font()
	for card: Array in cards:
		var w := _card_width(card)
		var tint := Color(card[1] as String)
		draw_rect(Rect2(x - 2, -2, w + 4, 108), UiKit.INK)
		draw_rect(Rect2(x, 0, w, 104), Color(UiKit.DEEP, 0.72))
		draw_rect(Rect2(x, 0, w, 19), tint.darkened(0.15))
		var tw := f.get_string_size(card[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(f, Vector2(x + (w - tw) * 0.5, 14.5), card[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		if card[0] == "JAW":
			_cap(profile, Rect2(x + 6, 34, w - 12, 30), &"jaw_open", tint)
			_caption("HOLD: OPEN", x + w * 0.5, 80)
			_caption("LET GO: BITE", x + w * 0.5, 94)
		elif card[0] in ["LEAP", "TURN", "GRAB"]:
			_cap(profile, Rect2(x + 6, 34, w - 12, 30), card[2][0][1], tint)
			_caption(card[2][0][0], x + w * 0.5, 82)
		elif card[0] == "SHUFFLE":
			_cap(profile, Rect2(x + 6, 34, 37, 30), &"walk_left", tint)
			_cap(profile, Rect2(x + 47, 34, 37, 30), &"walk_right", tint)
			_caption("CLUMSY WALK", x + w * 0.5, 82)
		else:
			var cols: Array = card[2]
			var cx := x + (w - (cols.size() * (CAP.x + 4.0) - 4.0)) * 0.5
			for col: Array in cols:
				_cap(profile, Rect2(Vector2(cx, 25), CAP), col[1], tint)
				_caption(col[0] if col[0] != "" else "▲ ▼", cx + CAP.x * 0.5, 66)
				_cap(profile, Rect2(Vector2(cx, 72), CAP), col[2], tint)
				cx += CAP.x + 4.0
		x += w + GAP


func _cap(profile: StringName, r: Rect2, action: StringName, tint: Color) -> void:
	UiKit.keycap(self, r, Controls.label(profile, action), tint, Controls.is_pressed(profile, action))


func _caption(text: String, cx: float, y: float) -> void:
	var f := UiKit.body_font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(cx - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.PAPER)
