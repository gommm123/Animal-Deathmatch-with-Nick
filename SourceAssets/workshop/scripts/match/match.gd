class_name Match
extends Node
## Runs one deathmatch: countdown, fight, the finishing moment, the verdict.

signal state_changed(state: State)

enum State { INTRO, FIGHT, FINISH, RESULT }

const INTRO_TIME := 2.6
const FINISH_TIME := 3.0

var state := State.INTRO
var stage: FightStage
var hud: MatchHud
var guide: ControlGuide
var labels: JointLabels
var winner := -1
var fight_time := 0.0
## Per player: hits, slashes, bites, fractures, best force, damage, knockouts.
var stats: Array[Dictionary] = [{}, {}]

var _clock := 0.0
var _slow := 1.0
var _ui := CanvasLayer.new()
var _pause: PauseMenu
var _tuning: TuningPanel


func _ready() -> void:
	var versus := Game.mode == Game.Mode.VERSUS
	var controllers: Array[StringName] = [Controls.SOLO, &"cpu"]
	if versus:
		controllers = [Controls.P1, Controls.P2]
	stage = FightStage.new()
	add_child(stage)
	stage.setup(Game.ARENAS[Game.arena], Game.picks, controllers)
	stage.combat.hit.connect(_count_hit)
	stage.fx.xray.cinematic = true
	for a in stage.fighters:
		a.health.terminal.connect(_on_terminal.bind(a))
		a.health.knocked_out.connect(func(_s: float) -> void:
			_bump(1 - a.player_index, "knockouts")
			Sfx.play(&"gong", 0.7, 1.2))
	add_child(_ui)
	hud = MatchHud.new()
	hud.setup(self, ["PLAYER 1", "PLAYER 2"] if versus else ["YOU", "CPU " + Settings.DIFFICULTIES[Settings.difficulty]])
	labels = JointLabels.new()
	labels.setup(stage, controllers)
	_ui.add_child(labels)
	_ui.add_child(hud)
	guide = ControlGuide.new()
	guide.setup(controllers, [stage.fighters[0].spec, stage.fighters[1].spec])
	guide.visible = Settings.show_guide
	_ui.add_child(guide)
	_pause = PauseMenu.new()
	_pause.setup(self)
	_ui.add_child(_pause)
	_tuning = TuningPanel.new()
	_ui.add_child(_tuning)
	Sfx.ambience(true)
	Sfx.play(&"roar_" + stage.fighters[0].spec.id, 0.6)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_ESCAPE:
			if state != State.RESULT:
				_pause.open()
		KEY_TAB:
			labels.toggle()
		KEY_F1:
			guide.visible = not guide.visible
			Settings.update("show_guide", guide.visible)
		KEY_F3:
			_tuning.visible = not _tuning.visible


func _guide_room() -> void:
	stage.camera.room.z = 0.60 if guide.visible else 0.78


func _process(delta: float) -> void:
	Engine.time_scale = 0.02 if stage.fx.is_frozen() else minf(_slow, stage.fx.xray.pace())
	# Phase timing ignores hit-stop and slow motion.
	var real := delta / maxf(Engine.time_scale, 0.001) if DisplayServer.get_name() != "headless" else delta
	_clock += minf(real, 0.1)
	_guide_room()
	match state:
		State.INTRO:
			# Open wide and to the side, then sweep in to the fighting view.
			var k := 1.0 - smoothstep(0.0, INTRO_TIME * 0.85, _clock)
			stage.camera.orbit_offset = k * 1.15
			stage.camera.min_distance = 4.0 + k * 6.5
			if _clock >= INTRO_TIME:
				_enter(State.FIGHT)
		State.FINISH:
			_slow = lerpf(0.22, 1.0, clampf((_clock - 0.5) / 1.4, 0.0, 1.0))
			stage.camera.finale = minf(1.0, stage.camera.finale + minf(real, 0.05) * 3.5)
			if _clock >= FINISH_TIME:
				_enter(State.RESULT)


func _physics_process(delta: float) -> void:
	if state == State.FIGHT:
		fight_time += delta


func _enter(next: State) -> void:
	state = next
	_clock = 0.0
	match next:
		State.FIGHT:
			stage.set_control(true)
			Sfx.play(&"gong", 0.9)
		State.FINISH:
			# Nothing after this moment can hurt anyone.
			stage.combat.active = false
			stage.fighters[1 - winner].control_enabled = false
			stage.fighters[1 - winner].commands.clear()
			stage.fx.add_shake(0.8)
			stage.camera.punch(stage.fighters[1 - winner].part(&"chest").global_position, 1.0)
			Sfx.play(&"smash", 1.0, 0.7)
		State.RESULT:
			_slow = 1.0
			stage.camera.finale = 0.0
			stage.set_control(false)
			_pause.close()
			var panel := ResultPanel.new()
			panel.setup(self)
			_ui.add_child(panel)
			Sfx.play(&"roar_" + stage.fighters[winner].spec.id, 0.9)
	state_changed.emit(next)


func intro_left() -> float:
	return maxf(0.0, INTRO_TIME - _clock) if state == State.INTRO else 0.0


func _on_terminal(_cause: StringName, loser: Animal) -> void:
	if state != State.FIGHT:
		return
	winner = 1 - loser.player_index
	_enter(State.FINISH)


func _bump(who: int, key: String, by := 1.0) -> void:
	stats[who][key] = float(stats[who].get(key, 0.0)) + by


func _count_hit(r: HitResult) -> void:
	if r.attacker == null:
		return
	var who := r.attacker.player_index
	_bump(who, "hits")
	_bump(who, "damage", r.damage)
	if r.kind == &"slash":
		_bump(who, "slashes")
	elif r.kind == &"bite":
		_bump(who, "bites")
	if r.fracture != InjuryState.Fracture.NONE:
		_bump(who, "fractures")
	stats[who]["best"] = maxf(float(stats[who].get("best", 0.0)), r.force)


func rematch() -> void:
	Game.goto(Game.MATCH)


func to_select() -> void:
	Game.goto(Game.SELECT)


func to_menu() -> void:
	Game.goto(Game.MENU)
