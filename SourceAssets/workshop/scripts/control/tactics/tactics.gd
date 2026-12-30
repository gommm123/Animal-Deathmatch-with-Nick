class_name Tactics
extends RefCounted
## How one species thinks: which moves it knows, when it likes them and what it
## does with something in its grip. One subclass per animal.

var moves := {}
## Measured in tests/lab.gd: move -> [typical damage, footing taken].
var facts := {}
## Nose-to-nose gap it hovers at between attacks.
var spacing := 60.0


## Desirability of a move right now; 1 is ordinary, 0 is pointless.
func value(_move: StringName, _c: CpuSenses) -> float:
	return 1.0


## What a move is really worth against this opponent at this moment: the hurt
## it does, plus a lot extra if it is the one that finally knocks them down.
func insight(m: StringName, c: CpuSenses) -> float:
	var f: Array = facts.get(m, [5.0, 0.2])
	var worth := float(f[0]) / 7.0
	if c.foe_down:
		worth *= 1.5 # Cannot answer back.
	elif c.foe.balance.footing - float(f[1]) <= 0.08:
		worth += 1.9
	else:
		worth += float(f[1]) * 0.7
	var time: float = float(moves[m].ready) + float(moves[m].length)
	return worth / (0.45 + time * 0.7)


## Keys while teeth or paws are locked on. Return true to keep holding.
func hold(_me: Animal, _c: CpuSenses, _time: float, _skill: int) -> bool:
	return false


## Wants to keep away right now (bleeding them out, catching breath).
func wants_distance(_c: CpuSenses) -> bool:
	return false


## How well a whole arm still works, paw to shoulder.
static func arm_health(a: Animal, side: String) -> float:
	return (a.motors[StringName("upper_arm_" + side)] as JointMotor).hold * lerpf(0.3, 1.0, (a.motors[StringName("forearm_" + side)] as JointMotor).hold) * lerpf(0.3, 1.0, a.part(StringName("forearm_" + side)).injury.joint().force())


## Whether the body can still do what a move asks: nobody throws a punch with a
## broken arm while the other one works. 0..1.
func fitness(m: StringName, a: Animal) -> float:
	var mv: Dictionary = moves[m]
	var keys := {}
	for k: Array in mv.get("wind", []) + mv.strike:
		keys[k[0]] = true
	var f := 1.0
	var arms := 0.0
	var used := 0
	for side: String in ["l", "r"]:
		if keys.has(StringName("shoulder_%s_down" % side)) or keys.has(StringName("shoulder_%s_up" % side)):
			arms += arm_health(a, side)
			used += 1
	if used > 0:
		f *= lerpf(0.15, 1.0, arms / used)
	if mv.get("jaw", false):
		f *= lerpf(0.1, 1.0, (a.motors[&"jaw"] as JointMotor).hold * lerpf(0.3, 1.0, (a.motors[&"neck"] as JointMotor).hold))
	if mv.get("grab", false):
		f *= lerpf(0.4, 1.0, maxf(a.paws.strength_of(&"l"), a.paws.strength_of(&"r")))
	if keys.has(&"leap"):
		f *= lerpf(0.15, 1.0, a.health.leg_support())
	return f


static func press(a: Animal, actions: Array) -> void:
	for k: StringName in actions:
		a.commands[k] = 1.0


static func backward(a: Animal) -> StringName:
	return &"walk_left" if a.facing > 0 else &"walk_right"


static func forward(a: Animal) -> StringName:
	return &"walk_right" if a.facing > 0 else &"walk_left"


## A one-armed blow: lift, then bring it down. Mirrored for either side.
static func arm_blow(s: String, lift: float, extra_wind: Array, extra_strike: Array, reach: Array, wait := 0.6, curl_in := true) -> Dictionary:
	var up := StringName("shoulder_%s_up" % s)
	var down := StringName("shoulder_%s_down" % s)
	var curl := StringName("elbow_%s_up" % s)
	var extend := StringName("elbow_%s_down" % s)
	return {
		"wind": [[&"@in", 0.0, -1.0], [up, 0.0, -1.0], [curl, 0.0, lift * 0.8 if curl_in else 0.0]] + extra_wind, "ready": lift, "wait": wait,
		"strike": [[&"@in", 0.0, 0.42], [down, 0.03, 0.42], [extend, 0.0, 0.34]] + extra_strike, "length": 0.42, "reach": reach,
	}


static func toward(a: Animal) -> StringName:
	return &"walk_right" if a.toward_opponent().dot(a.screen_right) > 0.0 else &"walk_left"


static func away(a: Animal) -> StringName:
	return &"walk_left" if a.toward_opponent().dot(a.screen_right) > 0.0 else &"walk_right"
