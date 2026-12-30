class_name GaitController
extends RefCounted
## The shuffle keys: swings the same hip, knee, shoulder and elbow motors the
## player has on individual keys, in a clumsy rhythm, forward, backward or
## sidestepping round the opponent. Any joint the player is holding is left alone.

var animal: Animal
var phase := 0.0
## Signed blend, + is forward (the way the animal faces).
var drive := 0.0
## Signed blend, + is to the animal's own right.
var strafe := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal


func pose_joints(dt: float) -> void:
	var want := (animal.command(&"walk_right") - animal.command(&"walk_left")) * animal.facing
	# "In" is away from the camera: to the left of someone facing screen right.
	var side := (animal.command(&"step_out") - animal.command(&"step_in")) * animal.facing
	if not animal.balance.is_standing() or animal.leap.stagger > 0.0 or animal.leap.is_loading():
		want = 0.0
		side = 0.0
	drive = move_toward(drive, want, 5.0 * dt)
	strafe = move_toward(strafe, side, 6.0 * dt)
	var amp := clampf(absf(drive) + absf(strafe), 0.0, 1.0)
	if amp < 0.02:
		_hold_ground()
		return
	var s := animal.spec
	var dir := signf(drive) if absf(drive) > 0.05 else 1.0
	# A limp: hurry off the bad leg, linger on the good one.
	var bad := animal.balance.lopsided()
	var on_right := cos(phase) * dir > 0.0
	var hurry := 1.0 + 0.9 * absf(bad) * (1.0 if on_right == (bad > 0.0) else -0.35)
	phase = fposmod(phase + TAU * s.gait_hz * animal.tuning.gait_rate * dir * hurry * dt, TAU)
	# Sidestepping is mostly picking the feet up and putting them down again.
	var stride := maxf(absf(drive), 0.22)
	_leg(&"thigh_r", &"shin_r", phase, dir, amp, s.hip_swing_deg * stride, s.knee_lift_deg, 1.0)
	_leg(&"thigh_l", &"shin_l", phase + PI, dir, amp, s.hip_swing_deg * stride, s.knee_lift_deg, 1.0)
	# Front limbs only join in while they are down on the ground.
	if animal.balance.pitch > deg_to_rad(-20.0):
		_leg(&"upper_arm_l", &"forearm_l", phase, dir, amp, s.shoulder_swing_deg * stride, s.elbow_lift_deg, -1.0)
		_leg(&"upper_arm_r", &"forearm_r", phase + PI, dir, amp, s.shoulder_swing_deg * stride, s.elbow_lift_deg, -1.0)
	if animal.motors.has(&"belly"): # Long bodies snake along.
		(animal.motors[&"belly"] as JointMotor).side_target += sin(phase) * 0.2 * amp
		(animal.motors[&"chest"] as JointMotor).side_target -= sin(phase) * 0.2 * amp
	_push()


## Standing still means standing still: planted feet soak up the recoil of
## rearing and swinging instead of skating.
func _hold_ground() -> void:
	if not animal.balance.is_standing() or animal.leap.leaping or animal.lunging > 0.05 or animal.feet.striding or animal.is_turned() or animal.feet_planted() == 0:
		return
	if animal.bite.gripped or animal.paws.is_holding() or animal.balance.footing < 0.6:
		return # Being shoved is another matter.
	for p in animal.trunk():
		var v := Vector3(p.linear_velocity.x, 0, p.linear_velocity.z)
		p.apply_central_force((-v * p.mass * 9.0).limit_length(p.mass * 7.0))


func _leg(upper: StringName, lower: StringName, ph: float, dir: float, amp: float, swing_deg: float, lift_deg: float, bend: float) -> void:
	var mu: JointMotor = animal.motors[upper]
	var ml: JointMotor = animal.motors[lower]
	# A leg that cannot carry takes short steps, puts its foot down in the wrong
	# place, and drags it because it cannot pick it up.
	var good := minf(mu.hold, ml.hold) * lerpf(0.35, 1.0, ml.child.injury.joint().force())
	var stray := (1.0 - good) * amp
	amp *= lerpf(0.30, 1.0, good)
	lift_deg *= lerpf(0.08, 1.0, good)
	mu.target += sin(ph) * deg_to_rad(swing_deg) * amp + stray * 0.30 * sin(animal.clock * 3.7 + ph * 0.5)
	mu.side_target += stray * 0.22 * sin(animal.clock * 2.9 + float(ml.spec.side == &"l") * 2.0)
	mu.effort = 1.0
	ml.target += maxf(0.0, -cos(ph) * dir) * deg_to_rad(lift_deg) * bend * amp
	ml.effort = 1.0


## Traction help, only while feet are planted and only up to walking pace.
func _push() -> void:
	var t := animal.tuning
	var feet := animal.grounded_parts(&"leg") + animal.grounded_parts(&"arm")
	if feet == 0 or t.walk_assist <= 0.0:
		return
	# Only feet that are down, and can push, push.
	var drive_r := 0.0
	var drive_l := 0.0
	var could := 0.0
	for g: Array in BalanceController.LEGS:
		if animal.part(g[1]).grounded:
			var b := animal.health.bearing(g[0], g[2]) * float(g[3])
			could += float(g[3])
			if g[2] == &"r":
				drive_r += b
			else:
				drive_l += b
	var legs := lerpf(0.05, 1.0, clampf((drive_r + drive_l) / maxf(could, 0.01), 0.0, 1.0) if could > 0.0 else animal.health.leg_support()) * lerpf(0.45, 1.0, animal.health.leg_support())
	var pace := t.walk_speed * 0.01 * animal.spec.walk_speed_scale * legs
	# Backing up is slower, and circling slower still, but both have to work.
	var goal := animal.forward() * pace * (drive if drive > 0.0 else drive * 0.72) + animal.rightward() * pace * strafe * 0.8
	var trunk := animal.trunk()
	for p in trunk:
		var gap := goal - Vector3(p.linear_velocity.x, 0, p.linear_velocity.z)
		if gap.dot(goal) <= 0.0:
			continue
		var stiff := 2.6 if drive > 0.05 else 7.0
		var f := (gap * animal.spec.total_mass() * stiff).limit_length(900.0) * 2.0 / trunk.size() * t.walk_assist * legs
		if animal.bite.gripped: # Dig in and haul.
			f *= 1.0 + 1.6 * minf(animal.spec.jaw_grip / 2.7, 1.0)
		p.apply_central_force(f)
		# Pushed from one side only, it slews round.
		p.apply_torque(Vector3.UP * clampf(drive_r - drive_l, -1.0, 1.0) * f.length() * 0.10 * signf(drive if absf(drive) > 0.05 else 1.0))
