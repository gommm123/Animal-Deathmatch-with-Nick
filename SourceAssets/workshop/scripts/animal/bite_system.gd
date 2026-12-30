class_name BiteSystem
extends RefCounted
## Teeth. Nothing happens until the jaw has really been opened, really has an
## opponent's body part between its teeth, and really swings shut. After that
## the bite is a breakable hold: it can crush, drag and, for a crocodile, roll.

signal bit(victim: BodyPart, point: Vector3, force: float)
signal crushed(victim: BodyPart, point: Vector3, force: float)
signal wrenched(victim: BodyPart, point: Vector3, force: float)
signal roll_started
signal snapped_air(point: Vector3)
signal let_go(victim: BodyPart, torn: bool)

const OPEN_ENOUGH := 0.45
const CRUSH_EVERY := 0.5
const ROLL_SPEED := 9.0

var animal: Animal
var gripped: BodyPart
var hold_time := 0.0
## 1 = locked on, 0 = shaken off.
var grip := 1.0
## True once the jaw has opened wide enough to be worth closing.
var armed := false
var cooldown := 0.0
## Breath left for rolling, 0..1.
var roll_fuel := 1.0
var rolling := false
## Signed radians turned about the spine in the current roll.
var rolled := 0.0

var _grip_local := Vector3.ZERO
var _peak_close_speed := 0.0
var _crush := 0.0
var _winded := false
var _last_wrench := 0.0
var _roll_time := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal


func jaw_open_ratio() -> float:
	var m: JointMotor = animal.motors[&"jaw"]
	return clampf(m.angle() / m.hi, 0.0, 1.0)


func mouth_point() -> Vector3:
	return animal.part(&"head").spec_to_global(animal.spec.mouth)


## The opposing part currently between the teeth, nearest first.
func target_in_mouth(slack := 0.0) -> BodyPart:
	if animal.opponent == null:
		return null
	var head := animal.part(&"head")
	var m0 := head.spec_to_global(animal.spec.mouth)
	var m1 := head.spec_to_global(animal.spec.mouth - Vector2(animal.spec.mouth_length + 0.1, 0))
	var best: BodyPart = null
	var best_d := (animal.spec.mouth_radius + slack) * PartSpec.M
	for p in animal.opponent.part_list:
		if p.spec.group == &"jaw" or p.global_position.distance_squared_to(m0) > 4.0:
			continue
		for s in p.spec.shapes:
			if s.tag == &"claw":
				continue
			var e := p.shape_ends(s)
			var pts := Geometry3D.get_closest_points_between_segments(m0, m1, e[0], e[1])
			var d := pts[0].distance_to(pts[1]) - float(s.r) * PartSpec.M
			if d < best_d:
				best_d = d
				best = p
	return best


func step(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	if not rolling:
		roll_fuel = minf(1.0, roll_fuel + dt * 0.16)
		if roll_fuel > 0.45:
			_winded = false
	var m: JointMotor = animal.motors[&"jaw"]
	var ratio := jaw_open_ratio()
	var opening := animal.command(&"jaw_open") > 0.1
	if gripped:
		_hold(dt, opening)
		return
	rolling = false
	if not animal.health.is_conscious() or not animal.control_enabled:
		armed = false
		return
	if ratio > OPEN_ENOUGH and opening:
		armed = true
		_peak_close_speed = 0.0
	if not armed or opening:
		return
	_peak_close_speed = maxf(_peak_close_speed, -m.velocity())
	if ratio > 0.42:
		return
	# Teeth meet here.
	armed = false
	if cooldown > 0.0:
		return
	var victim := target_in_mouth()
	if victim == null:
		cooldown = 0.12
		snapped_air.emit(mouth_point())
		return
	cooldown = 0.45
	gripped = victim
	hold_time = 0.0
	grip = 1.0
	_crush = 0.0
	rolled = 0.0
	_last_wrench = 0.0
	_grip_local = victim.to_local(mouth_point())
	var speed := clampf(_peak_close_speed / 9.0, 0.35, 1.3)
	bit.emit(victim, mouth_point(), 7.0 * speed * animal.spec.bite_power * lerpf(0.14, 1.0, m.power))
	_wince(victim)


## Biting down on a broken jaw is its own punishment.
func _wince(_victim: BodyPart) -> void:
	var jaw := animal.part(&"jaw")
	var z := jaw.injury.main()
	if z.severity() >= ZoneInjury.STEPS[ZoneInjury.Stage.MODERATE]:
		z.trauma = minf(100.0, z.trauma + 3.0)
		(animal.motors[&"jaw"] as JointMotor).numb = 0.12


## A neck that cannot hold its own head cannot haul on anything either.
func _haul() -> float:
	return lerpf(0.22, 1.0, (animal.motors[&"neck"] as JointMotor).hold)


## While the teeth are in, head and victim are tied by a stiff, breakable spring.
func _hold(dt: float, opening: bool) -> void:
	hold_time += dt
	var s := animal.spec
	var head := animal.part(&"head")
	var from := mouth_point()
	var to := gripped.to_global(_grip_local)
	var gap := (to - from).length()
	if opening or hold_time > s.jaw_hold_time or not animal.health.is_conscious() or gripped.animal.health.dead:
		release(false)
		return
	# Thrashing and being hauled about both work the teeth loose.
	var power: float = maxf((animal.motors[&"jaw"] as JointMotor).power, 0.12) * lerpf(0.6, 1.0, _haul())
	grip -= dt * (0.08 + gripped.animal.struggle * 0.7 + maxf(0.0, gap - 0.2) * (0.4 if rolling else 2.0)) / (s.jaw_grip * power)
	if grip <= 0.0:
		release(false) # Shaken off cleanly: fighting free is never a mistake.
		return
	if gap > (1.1 if rolling else 0.85):
		release(true)
		return
	Animal.tie(head, from, gripped, to, 1500.0 if rolling else 700.0, 45.0 if rolling else 28.0, s.jaw_force * 0.01 * (2.0 if rolling else 1.0) * _haul())
	if animal.gait.drive < -0.3 and s.jaw_grip > 2.0: # Being hauled backward by a crocodile.
		gripped.animal.balance.shake(dt * 5.0)
	_crush += dt
	if s.crush_power > 0.0 and _crush >= CRUSH_EVERY:
		_crush = 0.0
		crushed.emit(gripped, from, 3.2 * s.crush_power * power)
	if s.roll_power > 0.0 and gripped:
		_roll(dt, from)


## Death roll: torso and tail keys, while clamped on, spin the whole body about
## its own spine. The victim is not moved by script; it is dragged and twisted
## by the part that is in the crocodile's teeth.
func _roll(dt: float, at: Vector3) -> void:
	var drive := animal.command(&"torso_down") - animal.command(&"torso_up")
	drive += 0.6 * (animal.command(&"tail_down") - animal.command(&"tail_up"))
	drive = clampf(drive, -1.25, 1.25)
	if absf(drive) < 0.3 or _winded:
		_end_roll()
		return
	if not rolling:
		rolling = true
		_roll_time = 0.0
		roll_started.emit()
	roll_fuel -= dt * 0.36
	if roll_fuel <= 0.0:
		_winded = true
		_end_roll()
		return
	_roll_time += dt
	var strength := animal.spec.roll_power * animal.health.muscle() * lerpf(0.4, 1.0, _haul())
	# The spine from hips to snout is the axle.
	var trunk := animal.trunk()
	var axis := (animal.part(&"head").global_position - trunk[0].global_position).normalized()
	var spin := 0.0
	for p in trunk:
		spin += p.angular_velocity.dot(axis) / trunk.size()
	rolled += spin * dt
	var accel := clampf((ROLL_SPEED * drive - spin) * 9.0, -70.0, 70.0) * strength
	for p in animal.part_list:
		if p.is_limb() or p.spec.group == &"jaw":
			continue
		# Spin each link about the shared axle, wherever it sits on it.
		var own := accel * (p.inertia.x + p.mass * 0.03)
		p.apply_torque(axis * own)
	var foe := gripped.animal
	foe.balance.shake(dt * 9.0)
	if _roll_time > 0.12: # The first jerk takes its feet away.
		foe.balance.knock_down()
	# Clamped teeth turn what they hold; the head feels the same in reverse.
	var wring := clampf((spin - gripped.angular_velocity.dot(axis)) * gripped.inertia.x * 26.0, -90.0, 90.0) * strength
	gripped.apply_torque(axis * wring)
	animal.part(&"head").apply_torque(-axis * wring)
	if absf(rolled - _last_wrench) > PI:
		_last_wrench = rolled
		wrenched.emit(gripped, at, 4.6 * strength * clampf(absf(spin) / 7.0, 0.4, 1.3))


func _end_roll() -> void:
	if rolling:
		rolling = false
		if animal.balance.is_standing() and animal.balance.tilt_error() > 0.7:
			animal.balance.knock_down()
			animal.balance.down_timer = 0.15 # Used to it.


func release(torn := false) -> void:
	if gripped == null:
		return
	var v := gripped
	gripped = null
	cooldown = 0.35
	_end_roll()
	let_go.emit(v, torn)
