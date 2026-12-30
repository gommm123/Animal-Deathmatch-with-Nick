class_name BalanceController
extends RefCounted
## The inner ear. Twists the trunk toward "upright, facing my heading" with a
## limited torque while the feet are planted, and gives up when the animal is
## knocked past its tipping point: forward, backward or sideways.

var animal: Animal
var posture := Animal.Posture.STANDING
## 1 = rock solid, 0 = about to go over.
var footing := 1.0
var down_timer := 0.0
var time_down := 0.0
## Current torso pitch command, smoothed. Side-view radians, - = rearing up.
var pitch := 0.0

const LEGS: Array = [[&"leg", &"shin_l", &"l", 1.0], [&"leg", &"shin_r", &"r", 1.0], [&"arm", &"forearm_l", &"l", 0.45], [&"arm", &"forearm_r", &"r", 0.45]]

var _loaded := {}
var _rise := 1.0
var _recent_rear := 0.0
var _steady := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal


func is_standing() -> bool:
	return posture == Animal.Posture.STANDING


## How a trunk part sits compared with its resting stance, in the heading's own
## frame: x = nose-down pitch, y = yaw off the heading, z = roll to the side.
func trunk_angles(p: BodyPart) -> Vector3:
	# Worked out from directions, not Euler angles, which fall apart when a
	# rearing animal points straight up.
	var f := -p.global_basis.z
	var fwd := animal.forward()
	var right := animal.rightward()
	var level := Vector3(f.x, 0, f.z)
	var yaw := 0.0
	if level.length() > 0.35 and p.global_basis.y.y > 0.0:
		# Upright: judge lean along its own nose, however far it has yet to turn.
		yaw = atan2(level.dot(-right), level.dot(fwd))
		right = level.normalized().cross(Vector3.UP)
	var nose_down := atan2(-f.y, f.dot(right.cross(Vector3.DOWN)))
	var flat_right := (right - f * right.dot(f)).normalized()
	var r := p.global_basis.x
	return Vector3(wrapf(nose_down - deg_to_rad(p.spec.rest_deg), -PI, PI), yaw, flat_right.signed_angle_to(r, f))


## Total lean away from where the torso was told to be, radians.
func tilt_error() -> float:
	var a := trunk_angles(animal.trunk()[0])
	return maxf(absf(a.x - pitch), absf(a.z))


## Lean beyond anything the torso keys could have asked for: really falling.
func fall_error() -> float:
	var a := trunk_angles(animal.trunk()[0])
	var low := minf(deg_to_rad(animal.spec.rear_up_deg), pitch) if pitch < -0.1 or _recent_rear > 0.0 else 0.0
	return maxf(absf(a.x - clampf(a.x, low, maxf(pitch, 0.0))), absf(a.z) * 1.15)


## Called for every solid hit taken. `force` is in combat units.
func shake(force: float) -> void:
	footing = maxf(0.0, footing - force * animal.tuning.balance_loss_per_force / animal.spec.stability)


func knock_down() -> void:
	if posture != Animal.Posture.DOWN:
		posture = Animal.Posture.DOWN
		down_timer = animal.tuning.down_time
		animal.fell.emit()


## Lost its footing. If a leg gave way it goes down on that side.
func _topple() -> void:
	knock_down()
	var bad := lopsided()
	var worst := 1.0
	for g: Array in LEGS:
		worst = minf(worst, animal.health.bearing(g[0], g[2]))
	if worst > 0.6:
		return
	down_timer += 0.25 * (1.0 - worst)
	var way := animal.rightward() * (bad if absf(bad) > 0.15 else sin(animal.clock * 5.0)) * 1.5 - Vector3.UP * 0.6
	for p in animal.trunk():
		p.apply_central_impulse(way * p.mass * (1.0 - worst))


func step(dt: float) -> void:
	var t := animal.tuning
	var want := animal.command(&"torso_up") * deg_to_rad(animal.spec.rear_up_deg) + animal.command(&"torso_down") * deg_to_rad(animal.spec.lean_down_deg)
	pitch = move_toward(pitch, want, 3.6 * dt)
	_recent_rear = 0.6 if pitch < -0.1 else _recent_rear - dt
	if not animal.health.is_conscious():
		if posture != Animal.Posture.DOWN:
			knock_down()
		down_timer = maxf(down_timer, 0.35)
		return
	var legs := animal.health.leg_support()
	footing = move_toward(footing, lerpf(0.30, 1.0, legs), t.balance_recovery * dt)
	_totter(dt)
	if animal.bite.rolling:
		return # Upright means nothing in the middle of a death roll.
	# Feet that skip off the ground for an instant have not lost it.
	_steady = maxf(_support(), _steady - dt * 3.2)
	var support := _steady
	var pinned := animal.opponent != null and animal.opponent.paws.is_pinning()
	match posture:
		Animal.Posture.STANDING:
			if fall_error() > deg_to_rad(t.fall_angle):
				knock_down()
			elif footing <= 0.02:
				_topple()
		Animal.Posture.DOWN:
			time_down += dt
			var flail := 0.0
			for a: StringName in JointActions.JOINTS:
				flail += animal.command(a)
			down_timer -= dt * (1.0 + minf(flail, 3.0) * 0.33 * t.flail_recovery) * (0.4 if pinned else 1.0)
			if down_timer <= 0.0 and animal.any_grounded():
				posture = Animal.Posture.RISING
				_rise = 0.0
				# Get up facing whichever way the body already points.
				animal.heading = Animal._yaw_of(animal.trunk()[0])
		Animal.Posture.RISING:
			time_down += dt
			_rise = minf(_rise + dt * (0.3 if pinned else 1.0), 1.0)
			# With bad legs, up on its elbows has to count as up.
			if tilt_error() < 0.4 and support > lerpf(0.20, 0.4, legs) and _rise > 0.35:
				posture = Animal.Posture.STANDING
				footing = maxf(footing, 0.55)
				time_down = 0.0
				animal.got_up.emit()
			elif _rise >= 1.0 and time_down > 5.0:
				time_down = 0.0 # Try again from scratch.
				posture = Animal.Posture.DOWN
				down_timer = 0.3
	var gain := 0.0
	match posture:
		Animal.Posture.STANDING:
			gain = lerpf(0.25, 1.0, footing) * support
			if animal.leap.leaping: # Cats twist in the air.
				gain = maxf(gain, 0.5)
		Animal.Posture.RISING:
			gain = _rise * 1.3 * maxf(support, 0.65 if animal.any_grounded() else 0.0)
	if gain <= 0.0:
		return
	# Folded legs let the hips drop instead of hanging in mid-air.
	gain *= lerpf(1.0, 0.1, animal.feet.slack)
	# Rolling over is done with the back and the front legs; staying up is not.
	gain *= t.righting_strength * lerpf(0.72 if posture == Animal.Posture.RISING else 0.22, 1.0, legs) * lerpf(0.5, 1.0, animal.health.muscle())
	# Swinging heavy arms down pushes the body up and back; plant and drive
	# through it, or the blow throws the one who threw it.
	var brace := _arm_effort()
	if brace > 0.0 and posture == Animal.Posture.STANDING and not animal.leap.leaping:
		gain = maxf(gain, 0.6) * (1.0 + 0.7 * brace)
		for p in animal.trunk():
			p.apply_central_force(Vector3.DOWN * p.mass * 13.0 * brace)
	_apply_righting(gain, dt)


## 0..1: how hard both arms are being thrown about together, up or down.
func _arm_effort() -> float:
	var l: JointMotor = animal.motors[&"upper_arm_l"]
	var r: JointMotor = animal.motors[&"upper_arm_r"]
	if not (l.driven and r.driven) or maxf(l.angle(), r.angle()) > -0.5:
		return 0.0 # One arm the body can carry by itself.
	return clampf(maxf(absf(l.velocity()), absf(r.velocity())) / 5.0, 0.0, 1.0)


func _apply_righting(gain: float, dt: float) -> void:
	# A dazed animal reels from side to side more than it tips back and forth.
	var sway := 0.0
	var reel := 0.0
	var dizzy := animal.health.dizziness()
	if dizzy > 0.05:
		sway = sin(animal.clock * 2.3) * 0.22 * dizzy
		reel = sin(animal.clock * 1.7 + 0.8) * 0.34 * dizzy
	# It sags toward the leg that will not hold it, and bobs as it catches itself.
	var bad := lopsided()
	reel += bad * (0.22 + 0.12 * absf(animal.gait.drive) * (1.0 + sin(animal.gait.phase))) / maxf(animal.spec.stability, 1.0)
	var trunk := animal.trunk()
	var total_i := 0.0
	for p in trunk:
		total_i += p.inertia.x + p.mass * 0.16
	var limit := animal.spec.righting_torque * 1.0e-4 * gain / trunk.size()
	var spinning := animal.is_turned() and absf(wrapf(animal.heading - Animal._yaw_of(trunk[0]), -PI, PI)) > 0.25
	var behind := absf(wrapf(animal.heading - Animal._yaw_of(trunk[0]), -PI, PI)) > 0.45 and not spinning
	var yaw := Basis(Vector3.UP, animal.heading)
	for p in trunk:
		var goal := yaw * Basis(Vector3.RIGHT, -(deg_to_rad(p.spec.rest_deg) + pitch + sway)) * Basis(Vector3.BACK, reel)
		var err := (goal * p.global_basis.inverse()).orthonormalized().get_rotation_quaternion()
		if err.w < 0.0:
			err = -err
		var angle := err.get_angle()
		var twist := err.get_axis() * angle if angle > 0.0001 else Vector3.ZERO
		var kp := minf(limit / 0.45, total_i * 0.06 / (dt * dt))
		var kd := 1.5 * sqrt(kp * total_i)
		p.apply_torque((twist * kp).limit_length(limit) - (p.angular_velocity * kd).limit_length(limit))
		if behind: # Shuffle the hips round after the head.
			var pace := signf(wrapf(animal.heading - Animal._yaw_of(p), -PI, PI)) * 3.6 - p.angular_velocity.y
			p.apply_torque(Vector3.UP * clampf(pace * total_i * 1.6 / (dt * 60.0), -limit * 1.4, limit * 1.4))
		if spinning: # Throw the hips round; the tail follows whether it likes it or not.
			var rate := signf(wrapf(animal.heading - Animal._yaw_of(p), -PI, PI)) * 9.0 - p.angular_velocity.y
			p.apply_torque(Vector3.UP * clampf(rate * total_i * 1.6 / (dt * 60.0), -limit * 2.5, limit * 2.5))
			if animal.spec.has_tail() and animal.opponent: # ...and lean into it, so it arrives.
				p.apply_central_force(animal.toward_opponent() * p.mass * 16.0)


## Weight on a limb that cannot take it. Standing on it wears the footing down
## slowly, walking on it quickly, and each step onto it lets the knee go. Low,
## wide animals have less far to fall and more to fall onto.
func _totter(dt: float) -> void:
	if posture != Animal.Posture.STANDING:
		_loaded.clear()
		return
	var moving := clampf(absf(animal.gait.drive) + absf(animal.gait.strafe) * 0.7, 0.0, 1.0)
	var trouble := 0.0
	for g: Array in LEGS:
		var foot := animal.part(g[1])
		var weak := 1.0 - animal.health.bearing(g[0], g[2])
		if weak < 0.18:
			continue
		var on := foot.grounded or foot.propped
		var share: float = g[3]
		if g[0] == &"arm" and pitch < -0.3: # Reared up, the front paws carry nothing.
			continue
		trouble += share * pow(weak, 1.4) * (0.44 + 0.62 * moving) * (1.0 if on else 0.35)
		if on and not _loaded.get(foot, false) and moving > 0.2:
			footing = maxf(0.0, footing - share * weak * weak * 0.16 / animal.spec.stability)
			(animal.motors[g[1]] as JointMotor).numb = maxf((animal.motors[g[1]] as JointMotor).numb, 0.16 * weak * share)
		_loaded[foot] = on
	# Sound front limbs, planted, take over some of what a bad hind leg drops.
	var arms := 0.0
	if pitch > -0.3:
		for g: Array in LEGS:
			if g[0] == &"arm" and animal.part(g[1]).grounded:
				arms += 0.5 * animal.health.bearing(g[0], g[2])
	trouble *= 1.0 - 0.62 * arms * animal.spec.front_carry
	footing = maxf(0.0, footing - trouble * dt * animal.tuning.bad_leg_drain / pow(animal.spec.stability, 0.8))


## +1 when all the trouble is on the right, -1 on the left.
func lopsided() -> float:
	return clampf(animal.health.bearing(&"leg", &"l") - animal.health.bearing(&"leg", &"r") + 0.45 * (animal.health.bearing(&"arm", &"l") - animal.health.bearing(&"arm", &"r")), -1.0, 1.0)


## 0..1: how much of the animal is actually standing on something that holds.
func _support() -> float:
	var s := 0.0
	for g: Array in LEGS:
		var foot := animal.part(g[1])
		var base := 0.55 if g[0] == &"leg" else 0.3
		if foot.grounded:
			s += base * lerpf(0.10, 1.0, animal.health.bearing(g[0], g[2]))
		elif foot.parent_part.grounded: # Down on a knee or an elbow
			s += base * 0.6
	var props := 0
	for p in animal.part_list:
		props += int(p.propped and not p.grounded)
	return clampf(s + minf(props, 3) * 0.22, 0.0, 1.0)


## Reflexes: keep the hind legs under the body whatever the trunk is doing.
func pose_joints() -> void:
	if posture == Animal.Posture.DOWN:
		for id: StringName in animal.motors:
			(animal.motors[id] as JointMotor).effort *= 0.35
		for g: Array in LEGS: # Legs that cannot carry it fold under it.
			var k := lerpf(0.02, 1.0, animal.health.bearing(g[0], g[2]))
			var low: JointMotor = animal.motors[g[1]]
			low.effort *= k
			(animal.motors[low.parent.spec.id] as JointMotor).effort *= k
		return
	var lean := clampf(trunk_angles(animal.trunk()[0]).x, -1.2, 0.7)
	for id: StringName in [&"thigh_l", &"thigh_r"]:
		var m: JointMotor = animal.motors[id]
		m.target = clampf(-lean, m.lo, m.hi)
		m.effort = 1.0
	for id: StringName in [&"shin_l", &"shin_r"]:
		(animal.motors[id] as JointMotor).effort = 1.0
