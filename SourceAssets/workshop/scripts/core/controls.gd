extends Node
## Key bindings. Three independent profiles share one action list, so solo
## players get both hands on the letters while two players split the keyboard.
## Keys are physical positions, so the layout survives AZERTY and friends.

signal rebound

const PATH := "user://controls.cfg"
const SOLO := &"solo"
const P1 := &"p1"
const P2 := &"p2"
const PROFILES: Array[StringName] = [SOLO, P1, P2]
const PROFILE_NAMES := {SOLO: "SOLO", P1: "PLAYER 1 (SHARED)", P2: "PLAYER 2 (SHARED)"}

const DEFAULTS := {
	# Left hand = arms, right hand = legs, thumbs = teeth, arrows = body.
	SOLO: {
		&"shoulder_l_up": KEY_Q, &"shoulder_l_down": KEY_A, &"elbow_l_up": KEY_W, &"elbow_l_down": KEY_S,
		&"shoulder_r_up": KEY_E, &"shoulder_r_down": KEY_D, &"elbow_r_up": KEY_R, &"elbow_r_down": KEY_F,
		&"hip_l_up": KEY_U, &"hip_l_down": KEY_J, &"knee_l_up": KEY_I, &"knee_l_down": KEY_K,
		&"hip_r_up": KEY_O, &"hip_r_down": KEY_L, &"knee_r_up": KEY_P, &"knee_r_down": KEY_SEMICOLON,
		&"neck_up": KEY_T, &"neck_down": KEY_G, &"head_up": KEY_Y, &"head_down": KEY_H,
		&"jaw_open": KEY_SPACE,
		&"torso_up": KEY_UP, &"torso_down": KEY_DOWN, &"walk_left": KEY_LEFT, &"walk_right": KEY_RIGHT,
		&"tail_up": KEY_Z, &"tail_down": KEY_X, &"grab": KEY_C, &"leap": KEY_V, &"turn": KEY_B, &"step_in": KEY_N, &"step_out": KEY_M,
	},
	# Left half of the keyboard: a 4x4 block of limbs, trunk keys beside it.
	P1: {
		&"shoulder_l_up": KEY_1, &"shoulder_l_down": KEY_Q, &"elbow_l_up": KEY_2, &"elbow_l_down": KEY_W,
		&"shoulder_r_up": KEY_3, &"shoulder_r_down": KEY_E, &"elbow_r_up": KEY_4, &"elbow_r_down": KEY_R,
		&"hip_l_up": KEY_A, &"hip_l_down": KEY_Z, &"knee_l_up": KEY_S, &"knee_l_down": KEY_X,
		&"hip_r_up": KEY_D, &"hip_r_down": KEY_C, &"knee_r_up": KEY_F, &"knee_r_down": KEY_V,
		&"neck_up": KEY_5, &"neck_down": KEY_T, &"head_up": KEY_6, &"head_down": KEY_Y,
		&"jaw_open": KEY_SPACE,
		&"torso_up": KEY_H, &"torso_down": KEY_N, &"walk_left": KEY_G, &"walk_right": KEY_J,
		&"tail_up": KEY_7, &"tail_down": KEY_U, &"grab": KEY_M, &"leap": KEY_B, &"turn": KEY_K, &"step_in": KEY_8, &"step_out": KEY_I,
	},
	# Numpad = limbs, navigation block and arrows = trunk.
	P2: {
		&"shoulder_l_up": KEY_KP_7, &"shoulder_l_down": KEY_KP_4, &"elbow_l_up": KEY_KP_8, &"elbow_l_down": KEY_KP_5,
		&"shoulder_r_up": KEY_KP_9, &"shoulder_r_down": KEY_KP_6, &"elbow_r_up": KEY_KP_SUBTRACT, &"elbow_r_down": KEY_KP_ADD,
		&"hip_l_up": KEY_KP_1, &"hip_l_down": KEY_KP_0, &"knee_l_up": KEY_KP_2, &"knee_l_down": KEY_KP_PERIOD,
		&"hip_r_up": KEY_KP_3, &"hip_r_down": KEY_KP_ENTER, &"knee_r_up": KEY_KP_DIVIDE, &"knee_r_down": KEY_KP_MULTIPLY,
		&"neck_up": KEY_HOME, &"neck_down": KEY_END, &"head_up": KEY_PAGEUP, &"head_down": KEY_PAGEDOWN,
		&"jaw_open": KEY_DELETE,
		&"torso_up": KEY_UP, &"torso_down": KEY_DOWN, &"walk_left": KEY_LEFT, &"walk_right": KEY_RIGHT,
		&"tail_up": KEY_BACKSPACE, &"tail_down": KEY_BACKSLASH, &"grab": KEY_SLASH, &"leap": KEY_INSERT, &"turn": KEY_APOSTROPHE, &"step_in": KEY_BRACKETLEFT, &"step_out": KEY_BRACKETRIGHT,
	},
}

const SHORT := {
	KEY_SPACE: "SPACE", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→",
	KEY_SEMICOLON: ";", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_APOSTROPHE: "'",
	KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_MINUS: "-", KEY_EQUAL: "=",
	KEY_KP_0: "N0", KEY_KP_1: "N1", KEY_KP_2: "N2", KEY_KP_3: "N3", KEY_KP_4: "N4", KEY_KP_5: "N5",
	KEY_KP_6: "N6", KEY_KP_7: "N7", KEY_KP_8: "N8", KEY_KP_9: "N9", KEY_KP_ADD: "N+",
	KEY_KP_SUBTRACT: "N-", KEY_KP_MULTIPLY: "N*", KEY_KP_DIVIDE: "N/", KEY_KP_PERIOD: "N.",
	KEY_KP_ENTER: "NEnt", KEY_BACKSPACE: "Bksp", KEY_BACKSLASH: "\\", KEY_INSERT: "Ins", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn", KEY_DELETE: "Del", KEY_HOME: "Home", KEY_END: "End",
}

## Keys the game itself needs.
const RESERVED: Array[Key] = [KEY_ESCAPE, KEY_F1, KEY_F3, KEY_TAB]

var bindings := {}


func _ready() -> void:
	reset_all(false)
	if not Settings.read_only:
		_load()


func reset_all(save := true) -> void:
	bindings = DEFAULTS.duplicate(true)
	if save:
		_save()
		rebound.emit()


func reset_profile(profile: StringName) -> void:
	bindings[profile] = (DEFAULTS[profile] as Dictionary).duplicate()
	_save()
	rebound.emit()


func key_for(profile: StringName, action: StringName) -> Key:
	return bindings[profile][action]


func is_pressed(profile: StringName, action: StringName) -> bool:
	return Input.is_physical_key_pressed(bindings[profile][action])


## Binds a key. If another action in the profile already used it the two swap,
## so no action is ever left without a key. Returns false for reserved keys.
func rebind(profile: StringName, action: StringName, key: Key) -> bool:
	if key in RESERVED:
		return false
	var old: Key = bindings[profile][action]
	for a: StringName in bindings[profile]:
		if a != action and bindings[profile][a] == key:
			bindings[profile][a] = old
	bindings[profile][action] = key
	_save()
	rebound.emit()
	return true


## The physical key an event stands for, telling numpad keys apart.
static func event_key(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


func label(profile: StringName, action: StringName) -> String:
	return key_label(bindings[profile][action])


func key_label(key: Key) -> String:
	if SHORT.has(key):
		return SHORT[key]
	var shown := key
	if DisplayServer.get_name() != "headless":
		var mapped := DisplayServer.keyboard_get_label_from_physical(key)
		if mapped != KEY_NONE:
			shown = mapped
	return OS.get_keycode_string(shown)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for profile in PROFILES:
		var used := {}
		var next := {}
		for a: StringName in DEFAULTS[profile]:
			var k := int(cfg.get_value(String(profile), String(a), DEFAULTS[profile][a]))
			next[a] = k
			used[k] = true
		if used.size() == next.size(): # Ignore a file with doubled-up keys.
			bindings[profile] = next


func _save() -> void:
	if Settings.read_only:
		return
	var cfg := ConfigFile.new()
	for profile in PROFILES:
		for a: StringName in bindings[profile]:
			cfg.set_value(String(profile), String(a), int(bindings[profile][a]))
	cfg.save(PATH)
