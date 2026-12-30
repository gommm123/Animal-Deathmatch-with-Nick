class_name CpuSenses
extends RefCounted
## What the CPU can see. Snapshots queue up so it only ever acts on what was
## visible one reaction time ago, exactly like a person would.

var me: Animal
var foe: Animal
## Nose-to-nose distance; negative when bodies overlap.
var gap := 500.0
## How fast the foe is coming at us, px/s.
var closing := 0.0
var foe_down := false
var foe_arm_up := false
var foe_leaping := false
## Staggered, off balance or just missed: a free hit.
var foe_open := false
## 0..1: something is about to land on us.
var threat := 0.0

var _queue: Array[Dictionary] = []
var _missed_until := -1.0


## Reports that the foe swung and hit nothing.
func saw_miss() -> void:
	if me == null:
		return
	_missed_until = me.clock + 0.55


## How far the head and trunk reach along a level direction, in metres.
static func front(a: Animal, dir: Vector3) -> float:
	var best := -INF
	for p in a.part_list:
		if p.is_limb() or p.spec.group == &"tail" or p.spec.group == &"jaw":
			continue
		for s in p.spec.shapes:
			for e in p.shape_ends(s):
				best = maxf(best, e.dot(dir) + float(s.r) * PartSpec.M)
	return best


## Nose-to-nose air between two animals, in centimetres.
static func measure_gap(a: Animal, b: Animal) -> float:
	var dir := a.toward_opponent()
	return (-front(b, -dir) - front(a, dir)) * 100.0


func observe(delay: float) -> void:
	_queue.append(_look())
	while _queue.size() > 1 and float(_queue[1].at) <= me.clock - delay:
		_queue.pop_front()
	var s := _queue[0]
	gap = s.gap
	closing = s.closing
	foe_down = s.down
	foe_arm_up = s.arm
	foe_leaping = s.leaping
	foe_open = s.open
	threat = s.threat


func _look() -> Dictionary:
	var g := measure_gap(me, foe)
	var speed := -foe.part(&"chest").linear_velocity.dot(me.toward_opponent()) * 100.0
	var arm := false
	var swing := 0.0
	for side: String in ["_l", "_r"]:
		var m: JointMotor = foe.motors[StringName("upper_arm" + side)]
		if m.angle() < -0.75:
			arm = true
			swing = maxf(swing, clampf(m.velocity() / 6.0, 0.0, 1.0))
	var danger := 0.0
	if arm and g < 110.0:
		danger = 0.45 + swing * 0.5
	if foe.bite.jaw_open_ratio() > 0.4 and g < 70.0:
		danger = maxf(danger, 0.6)
	if foe.leap.leaping and speed > 200.0 and g < 320.0:
		danger = maxf(danger, 0.9)
	elif foe.leap.is_loading() and g < 320.0:
		danger = maxf(danger, 0.4)
	var down := not foe.balance.is_standing()
	return {
		"at": me.clock, "gap": g, "closing": speed, "down": down, "arm": arm, "leaping": foe.leap.leaping, "threat": danger,
		"open": down or foe.leap.stagger > 0.0 or foe.balance.footing < 0.45 or me.clock < _missed_until,
	}
