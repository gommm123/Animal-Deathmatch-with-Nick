class_name LeapController
extends RefCounted
## Crouch and spring. Holding the key folds the hind legs; letting go straightens
## them against the ground. The push is a real force shared over the body, scaled
## by how long it was loaded and how healthy the legs are.

signal launched(charge: float)
signal landed(clean: bool)

const PUSH_TIME := 0.13
const COOLDOWN := 0.45

var animal: Animal
var charge := 0.0
## In flight after a leap, until something solid is underfoot.
var leaping := false
## This leap has already hit the opponent.
var connected := false
## Clumsy moment after a leap that hit nothing.
var stagger := 0.0

var _push := 0.0
var _air := 0.0
var _cool := 0.0
var _force := Vector3.ZERO
var _loading := false
var _launch_dir := Vector3.FORWARD
var _launch_speed := 0.0
var _touch: BodyPart
var _touch_t := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal


func is_loading() -> bool:
	return _loading


func step(dt: float) -> void:
	_cool = maxf(0.0, _cool - dt)
	stagger = maxf(0.0, stagger - dt)
	_touch_t -= dt
	for p in animal.part_list:
		for c in p.contacts:
			if c.other is BodyPart:
				_touch = c.other
				_touch_t = 0.6
	if leaping:
		_air += dt
		# Low leaps skim the ground; they are over when the speed is gone.
		var spent := animal.trunk()[-1].linear_velocity.dot(_launch_dir) < _launch_speed * 0.4 or _air > 0.7
		if _air > PUSH_TIME + 0.1 and spent and animal.any_grounded():
			leaping = false
			if not connected:
				stagger = 0.4
				animal.balance.footing = minf(animal.balance.footing, 0.4)
			landed.emit(connected)
	var held := animal.command(&"leap") > 0.5
	if held and _cool <= 0.0 and _push <= 0.0 and animal.balance.is_standing():
		_loading = true
		charge = minf(1.0, charge + dt / animal.spec.leap_charge_time)
	elif _loading:
		_loading = false
		if not held and charge > 0.12:
			_launch()
		charge = 0.0
	if _push > 0.0:
		_push -= dt
		for p in animal.part_list:
			p.apply_central_force(_force * p.mass)


func _launch() -> void:
	if animal.feet_planted() == 0:
		return
	var s := animal.spec
	var fwd := (animal.command(&"walk_right") - animal.command(&"walk_left")) * animal.facing
	var side := (animal.command(&"step_out") - animal.command(&"step_in")) * animal.facing
	var away := fwd < -0.5
	var flat := animal.forward() * (-1.0 if away else 1.0)
	if absf(side) > 0.5:
		flat = (flat + animal.rightward() * signf(side) * 1.2).normalized()
	# Off one good leg it goes where that leg sends it.
	flat = flat.rotated(Vector3.UP, clampf(animal.health.bearing(&"leg", &"r") - animal.health.bearing(&"leg", &"l"), -1.0, 1.0) * 0.45)
	var angle := deg_to_rad(s.leap_angle_deg)
	angle += deg_to_rad(24.0) * animal.command(&"torso_up") - deg_to_rad(12.0) * animal.command(&"torso_down")
	if away:
		angle = deg_to_rad(32.0) # Springing away is always a hop.
	var speed := s.leap_speed * 0.01 * lerpf(0.4, 1.0, charge) * lerpf(0.12, 1.0, animal.health.leg_support()) * lerpf(0.5, 1.0, animal.health.muscle())
	var v := (flat * cos(angle) + Vector3.UP * sin(angle)) * speed
	_force = v / PUSH_TIME
	_launch_dir = flat
	_launch_speed = cos(angle) * speed
	_push = PUSH_TIME
	_cool = COOLDOWN
	_air = 0.0
	leaping = true
	connected = false
	_kick_off(v, away)
	launched.emit(charge)


## Newton's third law: if the hind feet (or anything braced on the opponent)
## are what it pushes off from, the opponent takes the other half.
func _kick_off(v: Vector3, away: bool) -> void:
	var target := _touch if _touch_t > 0.0 else null
	var held := animal.bite.gripped != null or animal.paws.is_holding()
	if target == null:
		return
	if away or held or target.global_position.y < animal.center_of_mass().y:
		var j := -v * animal.spec.total_mass() * 0.75
		target.apply_central_impulse(j * 0.25)
		target.animal.trunk()[-1].apply_central_impulse(j * 0.45)
		target.animal.balance.shake(v.length() * 0.9)
		if away:
			animal.bite.release()
			animal.paws.release_all()
			connected = true


func pose_joints() -> void:
	var m := animal.motors
	if _loading:
		var k := charge
		for side: String in ["_l", "_r"]:
			_aim(m[StringName("thigh" + side)], 0.62 * k, -1.0)
			_aim(m[StringName("shin" + side)], 0.72 * k, 1.0)
			_aim(m[StringName("upper_arm" + side)], 0.4 * k, 1.0)
			_aim(m[StringName("forearm" + side)], 0.34 * k, -1.0)
	elif leaping:
		for side: String in ["_l", "_r"]:
			_aim(m[StringName("thigh" + side)], 0.75 if _air < 0.3 else 0.1, 1.0)
			_aim(m[StringName("shin" + side)], 0.7 if _air < 0.3 else 0.0, -1.0)
			if animal.spec.leap_reach:
				_aim(m[StringName("upper_arm" + side)], 0.46, -1.0)
				_aim(m[StringName("forearm" + side)], 0.12, -1.0)


func _aim(j: JointMotor, amount: float, dir: float) -> void:
	j.target = (j.lo if dir < 0.0 else j.hi) * amount
	j.effort = 1.0
