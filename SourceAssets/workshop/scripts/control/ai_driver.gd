class_name AIDriver
extends AnimalDriver
## The CPU opponent. Same body, same keys, same rules as a player. Difficulty
## changes how quickly it sees, how well it judges and how much it learns,
## never how hard it hits.

## One row per trait: CUB, BRUTE, APEX.
const TRAITS := {
	"reaction": [0.45, 0.28, 0.16],   ## seconds behind what it sees
	"think": [0.36, 0.2, 0.05],      ## seconds between decisions
	"rest": [1.3, 0.65, 0.05],       ## breather after each move
	"noise": [1.0, 0.5, 0.12],        ## misjudgement when comparing moves
	"jaw_delay": [0.3, 0.14, 0.08],   ## how late a full mouth shuts
	"thrash": [2.5, 4.5, 7.0],        ## fresh key presses per second when held
	"guard": [0.15, 0.55, 0.92],      ## how often it bothers to defend
	"learn": [0.0, 0.12, 0.25],       ## how fast it adapts to you
	"lead": [0.0, 0.0, 0.12],         ## seconds of aiming ahead
	"slop": [45.0, 18.0, 4.0],        ## px of misjudged range
	"abort": [0.0, 0.0, 0.08],        ## bails out of a doomed wind-up
	"caution": [0.0, 0.0, 1.0],       ## avoids slow moves under threat
	"insight": [0.0, 0.25, 1.0],     ## judges moves by what they take from you now
	"poise": [0.0, 0.0, 0.38],       ## backs off below this much footing
	"stalk": [1.0, 0.8, 0.12],       ## 1 = winds up from anywhere, 0 = closes in first
	"sidestep": [0.0, 0.35, 0.75],    ## dodges round you instead of straight back
}

var difficulty := 1:
	set(v):
		difficulty = clampi(v, 0, 2)
		for k: String in TRAITS:
			brain[k] = TRAITS[k][difficulty]
		runner.jaw_delay = brain.jaw_delay
## This CPU's traits; copied from TRAITS, free to tweak per fight.
var brain := {}
var tactics: Tactics
var senses := CpuSenses.new()
var runner := MoveRunner.new()
## Learned worth of each move against this opponent, 0.45..1.8.
var learned := {}

var _rng := RandomNumberGenerator.new()
var _think := 0.0
var _rest := 0.4
var _dodge := 0.0
var _hold_time := 0.0
var _thrash := 0.0
var _thrash_pick: Array[StringName] = []
var _scored := 0.0
var _suffered := 0.0
var _hooked := false
var _dodge_side: StringName = &""
var _circle_in := true
var want_circle := 240.0
## Seconds spent per activity, for tuning.
var stats := {}


func _init() -> void:
	super()
	difficulty = difficulty
	_rng.randomize()


func seed_rng(s: int) -> void:
	_rng.seed = s


static func tactics_for(id: StringName) -> Tactics:
	match id:
		&"bear":
			return BearTactics.new()
		&"gorilla":
			return GorillaTactics.new()
		&"tiger":
			return TigerTactics.new()
		&"crocodile":
			return CrocodileTactics.new()
	return BearTactics.new()


## Lets it notice misses and learn which of its own moves actually work.
func watch(combat: CombatSystem) -> void:
	combat.hit.connect(func(r: HitResult) -> void:
		if r.attacker == animal:
			_scored += r.damage + (9.0 if r.fracture != InjuryState.Fracture.NONE else 0.0)
		elif r.victim == animal and r.attacker != null:
			_suffered += r.damage)
	combat.whiffed.connect(func(a: Animal, _p: BodyPart, _v: Vector3) -> void:
		if a != animal:
			senses.saw_miss())
	combat.bite_missed.connect(func(a: Animal, _p: Vector3) -> void:
		if a != animal:
			senses.saw_miss())


func _note(what: String, dt: float) -> void:
	stats[what] = snappedf(float(stats.get(what, 0.0)) + dt, 0.0001)


func drive(dt: float) -> void:
	animal.commands.clear()
	var foe := animal.opponent
	if foe == null or not animal.control_enabled or not animal.health.is_conscious():
		runner.cancel()
		return
	if tactics == null:
		tactics = tactics_for(animal.spec.id)
		runner.jaw_delay = brain.jaw_delay
	senses.me = animal
	senses.foe = foe
	senses.observe(brain.reaction * (1.0 + 1.5 * animal.reeling())) # A rattled brain sees late.
	if not animal.balance.is_standing() and not animal.bite.rolling and animal.bite.gripped == null:
		runner.cancel()
		_note("down", dt)
		_get_up(dt)
		return
	if foe.bite.gripped or foe.paws.is_holding():
		stats["held"] = float(stats.get("held", 0.0)) + dt
		_shake_off(dt)
		if animal.bite.gripped == null and runner.done and _rest <= 0.0:
			_consider(true)
	if animal.bite.gripped or animal.paws.is_holding():
		_note("holding", dt)
		if not _hooked:
			_hooked = true
			_hold_time = 0.0
			_finish_move()
			runner.cancel()
		_hold_time += dt
		if not tactics.hold(animal, senses, _hold_time, difficulty):
			animal.commands.erase(&"grab")
			animal.commands[&"jaw_open"] = 1.0
		return
	_hooked = false
	if not runner.done:
		_note(("strike " if runner.striking else "windup ") + String(runner.move_name), dt)
		_run_move(dt)
		return
	_rest -= dt
	_dodge -= dt
	_think -= dt
	if _think <= 0.0:
		_think = brain.think
		_consider(false)
	if runner.done:
		_note("dodge" if _dodge > 0.0 else "footwork", dt)
		_move_feet()


func _run_move(dt: float) -> void:
	var reach: Array = runner.move.reach
	# Lead the target: judge by where it will be when the blow arrives.
	var lead: float = brain.lead
	var g := senses.gap - senses.closing * lead
	var slop: float = brain.slop
	var go := g > float(reach[0]) - slop and g < float(reach[1]) + slop
	if not runner.striking:
		if g > float(reach[1]) - 6.0:
			_walk(1.0)
		elif g < float(reach[0]):
			_walk(-1.0)
		# Abandon a wind-up that is about to get it hurt.
		if senses.threat > 0.85 and runner.t < float(runner.move.ready) * 0.5 and _rng.randf() < float(brain.abort):
			_finish_move()
			runner.cancel()
			_dodge = 0.3
			return
	elif not runner.move.get("jaw", false) or g > 20.0:
		_walk(0.8 if g > float(reach[0]) + 10.0 else 0.0)
	runner.step(dt, animal, go)
	if runner.done:
		_finish_move()
		_rest = float(brain.rest) * _rng.randf_range(0.5, 1.5)
		if _rng.randf() < 0.3:
			_circle_in = not _circle_in


## Running average of what each move earned minus what it cost.
func _finish_move() -> void:
	if runner.move_name == &"":
		return
	var gain := clampf((_scored - _suffered * 0.5) / 9.0, -0.6, 1.4)
	var old := float(learned.get(runner.move_name, 1.0))
	var rate: float = brain.learn
	learned[runner.move_name] = clampf(lerpf(old, 0.75 + gain, rate), 0.45, 1.8)
	_scored = 0.0
	_suffered = 0.0
	runner.move_name = &""


func _consider(cornered: bool) -> void:
	var c := senses
	if not cornered and c.threat > 0.55 and not c.foe_open and _rng.randf() < float(brain.guard):
		var kick: float = tactics.value(&"kick_off", c) if tactics.moves.has(&"kick_off") else 0.0
		if kick > 1.0 and _rng.randf() < 0.6:
			_start(&"kick_off")
			return
		# Step out of the arc; the counter comes from seeing the miss.
		if c.gap < 90.0 and _rng.randf() < 0.55:
			_dodge = 0.3
			_dodge_side = (&"step_in" if _rng.randf() < 0.5 else &"step_out") if _rng.randf() < float(brain.sidestep) else &""
			return
	# Wobbling: get the feet back before trading again.
	if not cornered and animal.balance.footing < float(brain.poise) and not c.foe_down and c.gap < 120.0:
		_dodge = 0.22
		return
	var eager := c.foe_open and difficulty > 0
	if _rest > 0.0 and not eager and not cornered:
		return
	if not cornered and difficulty > 0 and tactics.wants_distance(c) and not c.foe_open and c.gap < 160.0:
		_dodge = 0.35
		return
	var best: StringName = &""
	var best_score := 0.0
	for m: StringName in tactics.moves:
		var s := _score(m)
		if s > best_score:
			best_score = s
			best = m
	if best != &"" and best_score > 0.25:
		_start(best)


func _score(m: StringName) -> float:
	var mv: Dictionary = tactics.moves[m]
	var c := senses
	var reach: Array = mv.reach
	# Ground that can be covered while winding up counts as in range.
	var stride := animal.tuning.walk_speed * animal.spec.walk_speed_scale * 0.7
	var travel := stride * (float(mv.ready) + float(mv.get("wait", 0.5)) * 0.5 * float(brain.stalk))
	var g := c.gap - c.closing * float(brain.lead) * 1.6
	var fit := 1.0
	if g > float(reach[1]):
		fit = clampf(1.0 - (g - float(reach[1])) / maxf(travel, 1.0), 0.0, 1.0)
	elif g < float(reach[0]):
		fit = clampf(1.0 - (float(reach[0]) - g) / 60.0, 0.0, 1.0)
	if fit <= 0.0:
		return 0.0
	var v := tactics.value(m, c) * fit * tactics.fitness(m, animal)
	if difficulty == 0:
		v = fit # Knows the moves, not when to use them.
	v *= lerpf(1.0, tactics.insight(m, c), float(brain.insight))
	v *= float(learned.get(m, 1.0))
	# Slow moves are only for openings.
	if float(brain.caution) > 0.0 and c.threat > 0.4 and not c.foe_open:
		v *= clampf(1.25 - float(mv.ready), 0.45, 1.1)
	return v * _rng.randf_range(1.0 - float(brain.noise) * 0.6, 1.0 + float(brain.noise))


func _start(m: StringName) -> void:
	_scored = 0.0
	_suffered = 0.0
	runner.begin(m, tactics.moves[m])


func _move_feet() -> void:
	var c := senses
	if _dodge > 0.0:
		# Round the side if it is quick enough to think of it, else straight back.
		if _dodge_side != &"":
			animal.commands[_dodge_side] = 1.0
			_walk(-0.4)
		else:
			_walk(-1.0)
		return
	if difficulty > 0 and _rest > 0.1 and c.gap < want_circle:
		animal.commands[&"step_in" if _circle_in else &"step_out"] = 0.7
	var want := tactics.spacing if _rest > 0.1 and not c.foe_open else 0.0
	if c.gap > want + 22.0:
		_walk(1.0)
	elif c.gap < want - 40.0 and difficulty > 0:
		_walk(-0.8)


## Mashing joints while down shortens the fall; better CPUs mash better.
func _get_up(dt: float) -> void:
	_pick_keys(dt, 3.0 + difficulty * 2.0, difficulty + 1)


func _shake_off(dt: float) -> void:
	_pick_keys(dt, brain.thrash, 1 + mini(difficulty, 1))


func _pick_keys(dt: float, per_second: float, count: int) -> void:
	_thrash -= dt
	if _thrash <= 0.0:
		_thrash = 1.0 / per_second
		_thrash_pick.clear()
		var keys := JointActions.JOINTS.keys()
		keys.erase(&"jaw_open")
		for i in count:
			_thrash_pick.append(keys[_rng.randi() % keys.size()])
	# Leave a gap before the next press, or it is just one long press.
	if _thrash > 0.35 / per_second:
		for k in _thrash_pick:
			animal.commands[k] = 1.0


func _walk(amount: float) -> void:
	if absf(amount) < 0.05:
		return
	var right := (animal.toward_opponent().dot(animal.screen_right) > 0.0) == (amount > 0.0)
	animal.commands[&"walk_right" if right else &"walk_left"] = absf(amount)
