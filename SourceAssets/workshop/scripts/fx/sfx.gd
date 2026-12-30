extends Node
## Sound, synthesised at start-up so the project ships without audio files.
## play(name) picks a free voice; every sound gets a little pitch variety.

const RATE := 22050
const VOICES := 14

## Overall level, lowered for the brawl behind the main menu.
var level := 1.0

var _bank := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _ambience: AudioStreamPlayer
var _task := -1
var _want_ambience := false
var _muffler: AudioEffectLowPassFilter
var _ringing := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_ambience = AudioStreamPlayer.new()
	add_child(_ambience)
	add_child(_ringing)
	Settings.changed.connect(_update_ambience)
	if DisplayServer.get_name() != "headless":
		_task = WorkerThreadPool.add_task(_build_all)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func play(sound: StringName, volume := 1.0, pitch := 1.0) -> void:
	if not _bank.has(sound) or volume <= 0.01:
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _bank[sound]
	p.volume_db = linear_to_db(clampf(volume * level, 0.0, 1.5))
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


## 0..1: the world heard through water, for a concussion or a bone moment.
func muffle(k: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _muffler == null:
		_muffler = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(0, _muffler)
	AudioServer.set_bus_effect_enabled(0, AudioServer.get_bus_effect_count(0) - 1, k > 0.02)
	_muffler.cutoff_hz = lerpf(9000.0, 520.0, sqrt(clampf(k, 0.0, 1.0)))
	if k > 0.45 and not _ringing.playing and _bank.has(&"ring"):
		_ringing.stream = _bank[&"ring"]
		_ringing.play()
	_ringing.volume_db = linear_to_db(clampf(k - 0.3, 0.0001, 1.0) * 0.35 * level)


func ambience(on: bool) -> void:
	_want_ambience = on
	_update_ambience()


func _update_ambience() -> void:
	if not _want_ambience or Settings.ambience_volume <= 0.01:
		_ambience.stop()
		return
	if not _bank.has(&"ambience"):
		return
	_ambience.volume_db = linear_to_db(Settings.ambience_volume * 0.5)
	if not _ambience.playing:
		_ambience.stream = _bank[&"ambience"]
		_ambience.play()


func _build_all() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var bank := {
		&"thud": _make(0.22, func(t: float, n: float) -> float: return sin(TAU * (95.0 - 190.0 * t) * t) * exp(-t * 20.0) + n * exp(-t * 60.0) * 0.5, r),
		&"smash": _make(0.55, func(t: float, n: float) -> float: return sin(TAU * (62.0 - 45.0 * t) * t) * exp(-t * 7.5) * 1.3 + n * exp(-t * 26.0) * 0.8, r),
		&"slash": _make(0.24, func(t: float, n: float) -> float: return n * exp(-t * 15.0) * (0.55 + 0.45 * sin(TAU * 38.0 * t)) + sin(TAU * (1900.0 - 5200.0 * t) * t) * exp(-t * 26.0) * 0.28, r),
		&"crack": _make(0.3, func(t: float, n: float) -> float: return n * (exp(-t * 95.0) + 0.9 * exp(-absf(t - 0.045) * 190.0) + 0.6 * exp(-absf(t - 0.1) * 150.0)) + sin(TAU * 420.0 * t) * exp(-t * 34.0) * 0.4, r),
		# Green wood, wet cloth and a floor giving way.
		&"bone": _make(0.62, func(t: float, n: float) -> float:
			var ticks := 0.0
			for at: float in [0.0, 0.035, 0.052, 0.098, 0.13, 0.21]:
				ticks += exp(-absf(t - at) * 260.0) * (1.0 - at * 2.6)
			return n * ticks * 1.1 + sin(TAU * (210.0 - 190.0 * t) * t) * exp(-t * 17.0) * 0.75 + sin(TAU * 58.0 * t) * exp(-t * 8.0) * 0.7, r),
		&"skull": _make(0.5, func(t: float, n: float) -> float: return (sin(TAU * 172.0 * t) + 0.55 * sin(TAU * 391.0 * t) + 0.3 * sin(TAU * 655.0 * t)) * exp(-t * 21.0) * 0.8 + n * exp(-t * 140.0) * 0.8 + sin(TAU * 52.0 * t) * exp(-t * 9.0) * 0.7, r),
		&"boom": _make(1.1, func(t: float, n: float) -> float: return sin(TAU * (54.0 - 17.0 * t) * t) * exp(-t * 3.1) * minf(1.0, t * 60.0) + n * exp(-t * 9.0) * 0.22, r, 0.12),
		&"ring": _make(3.2, func(t: float, _n: float) -> float: return (sin(TAU * 3150.0 * t) * 0.6 + sin(TAU * 3172.0 * t) * 0.4) * minf(1.0, t * 3.0) * exp(-t * 0.9) * 0.6, r),
		&"chomp": _make(0.26, func(t: float, n: float) -> float: return n * (exp(-t * 48.0) + 0.7 * exp(-absf(t - 0.07) * 80.0)) * 0.9 + sin(TAU * 150.0 * t) * exp(-t * 24.0) * 0.8, r),
		&"snap": _make(0.09, func(t: float, n: float) -> float: return n * exp(-t * 85.0) * 0.7 + sin(TAU * 900.0 * t) * exp(-t * 80.0) * 0.4, r),
		&"whoosh": _make(0.3, func(t: float, n: float) -> float: return n * pow(sin(PI * t / 0.3), 2.0) * 0.3, r, 0.35),
		&"roar_bear": _make(0.9, _growl.bind(78.0, 0.9), r),
		&"roar_gorilla": _make(0.75, _growl.bind(120.0, 0.75), r),
		&"roar_tiger": _make(0.8, _growl.bind(98.0, 0.8), r),
		&"roar_crocodile": _make(1.0, _growl.bind(52.0, 1.0), r),
		&"grunt": _make(0.22, _growl.bind(105.0, 0.22), r),
		&"gong": _make(1.5, func(t: float, _n: float) -> float: return (sin(TAU * 98.0 * t) + 0.6 * sin(TAU * 151.0 * t) + 0.4 * sin(TAU * 223.0 * t)) * exp(-t * 2.8) * 0.5, r),
		&"tick": _make(0.05, func(t: float, _n: float) -> float: return sin(TAU * 620.0 * t) * exp(-t * 90.0) * 0.5, r),
		&"select": _make(0.2, func(t: float, n: float) -> float: return sin(TAU * (190.0 + 900.0 * t) * t) * exp(-t * 14.0) * 0.7 + n * exp(-t * 70.0) * 0.3, r),
		&"splat": _make(0.14, func(t: float, n: float) -> float: return n * exp(-t * 34.0) * 0.6, r, 0.3),
		&"thunder": _make(2.6, func(t: float, n: float) -> float: return clampf(n * 6.0 * (exp(-t * 1.5) * (0.6 + 0.4 * sin(t * 17.0) * sin(t * 5.3)) + 0.8 * exp(-absf(t - 0.12) * 26.0)) + sin(TAU * 38.0 * t) * exp(-t * 1.9) * 0.5, -1.0, 1.0) * minf(1.0, t * 18.0) * 0.8, r, 0.06),
	}
	bank[&"ambience"] = _make_ambience(r)
	(func() -> void:
		_bank = bank
		_update_ambience()).call_deferred()


static func _growl(t: float, n: float, base: float, length: float) -> float:
	var env := pow(sin(PI * clampf(t / length, 0.0, 1.0)), 0.6)
	var f := base * (1.0 + 0.25 * sin(t * 9.0)) - 22.0 * t
	var saw := fposmod(f * t, 1.0) * 2.0 - 1.0
	return clampf((saw * 0.75 + n * 0.5) * (0.65 + 0.35 * sin(TAU * 27.0 * t)), -1.0, 1.0) * env * 0.8


## `smooth` low-passes the noise input (1 = raw).
func _make(length: float, fn: Callable, r: RandomNumberGenerator, smooth := 1.0) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var n := 0.0
	for i in count:
		n = lerpf(n, r.randf_range(-1.0, 1.0), smooth)
		var v: float = fn.call(float(i) / RATE, n)
		var fade := minf(1.0, (count - i) / 200.0)
		data.encode_s16(i * 2, int(clampf(v * fade, -1.0, 1.0) * 30000.0))
	return _wav(data, RATE)


func _wav(data: PackedByteArray, rate: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


## Insects, leaves and the odd bird, looping without a seam.
func _make_ambience(r: RandomNumberGenerator) -> AudioStreamWAV:
	var rate := 11025
	var length := 6.0
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var wind := 0.0
	var birds: Array = []
	for i in 7:
		birds.append([r.randf_range(0.3, 5.3), r.randf_range(1500.0, 2700.0), r.randf_range(0.1, 0.22)])
	for i in count:
		var t := float(i) / rate
		wind = lerpf(wind, r.randf_range(-1.0, 1.0), 0.04)
		var v := wind * 0.7
		v += sin(TAU * 4200.0 * t) * 0.035 * maxf(0.0, sin(TAU * 11.0 * t)) * (0.6 + 0.4 * sin(TAU * t / 3.0))
		for b: Array in birds:
			var u: float = t - b[0]
			if u > 0.0 and u < b[2]:
				v += sin(TAU * (b[1] + 700.0 * sin(u * 45.0)) * u) * sin(PI * u / b[2]) * 0.09
		var edge := minf(1.0, minf(i, count - i) / 900.0)
		data.encode_s16(i * 2, int(clampf(v * edge, -1.0, 1.0) * 26000.0))
	var w := _wav(data, rate)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = count
	return w
