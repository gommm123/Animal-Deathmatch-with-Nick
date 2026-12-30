extends Node
## Player preferences, saved to user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const DIFFICULTIES: Array[String] = ["CUB", "BRUTE", "APEX"]
const QUALITIES: Array[String] = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const WEATHERS: Array[String] = ["CHANGING", "CLEAR", "MIST", "RAIN", "STORM"]

var master_volume := 0.8
var ambience_volume := 0.6
var screen_shake := 1.0
var gore := true
var hit_stop := true
var fullscreen := false
var show_guide := true
var difficulty := 1
## 0 low, 1 medium, 2 high, 3 ultra.
var quality := 2
## 0 changes during the match; 1 clear, 2 mist, 3 rain, 4 storm.
var weather := 0
## Lightning can be switched off for anyone sensitive to flashing light.
var flashes := true
## Slow-motion looks inside when a bone goes. Off = damage still happens, unseen.
var xray := true
## Set by tests so they never touch the player's real preferences.
var read_only := false

const KEYS: Array[String] = ["master_volume", "ambience_volume", "screen_shake", "gore", "hit_stop", "fullscreen", "show_guide", "difficulty", "quality", "weather", "flashes", "xray"]


func _ready() -> void:
	read_only = DisplayServer.get_name() == "headless" or "--no-save" in OS.get_cmdline_user_args()
	if not read_only:
		load_file()
	apply()


func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in KEYS:
		var v: Variant = cfg.get_value("settings", k, get(k))
		if typeof(v) == typeof(get(k)):
			set(k, v)
	difficulty = clampi(difficulty, 0, DIFFICULTIES.size() - 1)
	quality = clampi(quality, 0, QUALITIES.size() - 1)
	weather = clampi(weather, 0, WEATHERS.size() - 1)


func save_file() -> void:
	if read_only:
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	for k in KEYS:
		cfg.set_value("settings", k, get(k))
	cfg.save(PATH)


func update(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	save_file()
	changed.emit()


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	if DisplayServer.get_name() == "headless" or read_only:
		return
	var mode := DisplayServer.window_get_mode()
	if fullscreen and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
