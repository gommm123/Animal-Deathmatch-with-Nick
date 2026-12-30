class_name JointMotor
extends RefCounted
## Muscle for one joint: a real 6-axis constraint whose own motor drives it.
## The bend axis follows the player; spines, necks and tails also get motors
## for swinging sideways. Angles are side-view radians from the resting stance,
## + being nose-down / swung-back, matching the specs.

const GAIN := 15.0

var child: BodyPart
var parent: BodyPart
var spec: PartSpec
var joint: Generic6DOFJoint3D
var lo: float
var hi: float
## Where the muscle is trying to go, and how hard (0..1).
var target := 0.0
var effort := 0.0
## Sideways aim for flexible joints, + to the animal's right.
var side_target := 0.0
## True while a player or AI is directly driving this joint.
var driven := false
## The foot at the end of this limb has something to push against.
var planted := false
## Share of full speed used when lifting an arm.
var raise_pace := 1.0
## Total strength actually available last tick, for the HUD and tests.
var power := 1.0

## What is wrong with this joint right now, worked out from the regions on
## either side of it. 1 is healthy for the first three, 0 for the rest.
var hold := 1.0    ## share of its strength
var pace := 1.0    ## share of its speed
var reach := 1.0   ## share of its range it can be driven through
var laxity := 0.0  ## how loosely it hangs: bends past and across its limits
var shake := 0.0   ## trembling under effort
var lag := 0.0     ## how late it answers
## Seconds of helplessness left from a fresh blow.
var numb := 0.0

## The segment this one carries, for shoulders and hips.
var beyond: BodyPart
var _aim := 0.0
var _lax_set := 0.0
var _seed := 0.0
var _rest_inv: Basis
var _attach_local: Vector3


func _init(p_child: BodyPart, p_parent: BodyPart) -> void:
	child = p_child
	parent = p_parent
	spec = child.spec
	lo = deg_to_rad(spec.lo_deg)
	hi = deg_to_rad(spec.hi_deg)
	_seed = float(hash(spec.id) % 97)
	_rest_inv = (parent.global_basis.inverse() * child.global_basis).inverse()
	_attach_local = PartSpec.to_local(spec.attach, spec.lateral)
	joint = Generic6DOFJoint3D.new()
	joint.name = "Joint" + child.name
	child.animal.add_child(joint)
	joint.global_transform = child.global_transform
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, lo)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, hi)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -deg_to_rad(spec.yaw_deg))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(spec.yaw_deg))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -deg_to_rad(spec.roll_deg))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(spec.roll_deg))
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	if flexible():
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	joint.node_a = joint.get_path_to(parent)
	joint.node_b = joint.get_path_to(child)


func flexible() -> bool:
	return spec.yaw_deg > 0.0 or spec.roll_deg > 0.0


## Bend, sideways swing and twist, side-view signs: x + is nose-down.
func angles() -> Vector3:
	var d := parent.global_basis.inverse() * child.global_basis * _rest_inv
	var bend := -atan2(d.y.z, d.y.y)
	if lo < -PI * 0.7:
		bend = wrapf(bend, -PI * 1.25, PI * 0.75)
	if not flexible():
		return Vector3(bend, 0, 0)
	# Sideways angles in the limb's own frame, so they keep their sign even
	# with an arm swung right up overhead.
	var rel := parent.global_basis.inverse() * child.global_basis
	return Vector3(bend, asin(clampf(rel.z.x, -1.0, 1.0)), -asin(clampf(rel.y.x, -1.0, 1.0)))


func angle() -> float:
	return angles().x


func velocity() -> float:
	return -(child.angular_velocity - parent.angular_velocity).dot(parent.global_basis.x)


## Each joint fails by its own anatomy: a shoulder by the shoulder and the bone
## hanging from it, an elbow by the bones above and below, a neck by itself.
func diagnose() -> void:
	var c := child.injury
	var own := c.main()
	match spec.group:
		&"arm", &"leg":
			var end := c.joint()
			if child.has_end: # Elbow or knee, with a hand or foot beyond it.
				var above := parent.injury.main()
				hold = own.force() * lerpf(1.0, above.force(), 0.55) * lerpf(1.0, end.force(), 0.60 if spec.group == &"leg" else 0.20)
				pace = own.pace() * lerpf(1.0, above.pace(), 0.4) * lerpf(1.0, end.pace(), 0.25)
				reach = own.reach() * lerpf(1.0, above.reach(), 0.3)
				laxity = maxf(own.laxity(), above.laxity() * 0.75)
				shake = maxf(own.shake(), maxf(above.shake(), end.shake() * 0.5))
				lag = maxf(own.lag(), above.lag() * 0.7)
			else: # Shoulder or hip.
				var trunk := parent.injury.main()
				hold = end.force() * lerpf(1.0, own.force(), 0.85) * lerpf(1.0, trunk.force(), 0.35)
				pace = end.pace() * lerpf(1.0, own.pace(), 0.7)
				reach = end.reach() * lerpf(1.0, own.reach(), 0.88)
				laxity = maxf(end.laxity(), own.laxity() * 0.5)
				shake = maxf(end.shake(), own.shake())
				lag = maxf(end.lag(), own.lag())
				if beyond: # Nobody swings a shredded forearm as if it were whole.
					var low := beyond.injury.main()
					hold *= lerpf(1.0, low.force(), 0.50)
					pace *= lerpf(1.0, low.pace() * low.force(), 0.42)
					reach *= lerpf(1.0, low.reach(), 0.45)
					shake = maxf(shake, low.shake() * 0.7)
					lag = maxf(lag, low.lag() * 0.75)
		&"neck":
			# Broken, it cannot hold up a skull at all; that is the point.
			hold = own.force() * float([1.0, 0.34, 0.12][own.fracture])
			pace = own.pace()
			reach = own.reach()
			laxity = own.laxity()
			shake = own.shake()
			lag = own.lag()
		&"head":
			var neck := parent.injury.main()
			hold = lerpf(1.0, own.force(), 0.35) * lerpf(1.0, neck.force(), 0.92) * float([1.0, 0.5, 0.15][neck.fracture])
			pace = neck.pace()
			reach = neck.reach()
			laxity = neck.laxity() * 0.7
			shake = neck.shake()
			lag = maxf(neck.lag(), own.lag() * 0.4)
		&"torso":
			var below := parent.injury.main()
			hold = minf(own.force(), below.force())
			pace = minf(own.pace(), below.pace())
			reach = minf(own.reach(), below.reach())
			laxity = 0.0
			shake = maxf(own.shake(), below.shake()) * 0.5
			lag = maxf(own.lag(), below.lag()) * 0.6
		_: # Jaw and tail
			hold = own.force()
			pace = own.pace()
			reach = own.reach()
			laxity = own.laxity() * 0.6
			shake = own.shake()
			lag = own.lag()


## A torn or broken joint gives in directions a sound one cannot. Neck and jaw
## mostly give downward.
func _loosen() -> void:
	if absf(laxity - _lax_set) < 0.04:
		return
	_lax_set = laxity
	var over := laxity * (0.65 if spec.group == &"neck" or spec.group == &"head" else 0.30)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, lo - laxity * 0.22)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, hi + over)
	var wide := deg_to_rad(spec.yaw_deg) + laxity * 0.42
	var roll := deg_to_rad(spec.roll_deg) + laxity * 0.42
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -wide)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, wide)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -roll)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, roll)
	if not flexible(): # Loose, but not frictionless.
		for on: bool in [laxity > 0.05]:
			joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, on)
			joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, on)
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
			var rub := spec.torque * 1.0e-4 * 0.03
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, rub)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, rub)


func step(dt: float, tuning: Tuning, muscle: float) -> void:
	var q := angles()
	diagnose()
	_loosen()
	numb = maxf(0.0, numb - dt)
	power = muscle * hold * (0.12 if numb > 0.0 else 1.0)
	var torque := spec.torque * 1.0e-4 * tuning.joint_strength
	var max_tq := torque * power * effort
	if driven and spec.group == &"leg" and planted:
		max_tq *= tuning.planted_leg_boost
	# Torn muscle answers late, and shakes when it does.
	var want := clampf(target, lo * reach, hi * reach)
	_aim = want if lag < 0.02 else move_toward(_aim, want, lerpf(40.0, 2.4, sqrt(lag)) * dt)
	var goal := _aim
	if shake > 0.02 and effort > 0.0:
		var t := child.animal.clock
		goal += shake * (0.10 * sin(t * 47.0 + _seed) + 0.13 * sin(t * 6.1 + _seed * 1.7) * float(driven))
	var vmax := spec.max_speed * tuning.joint_speed * pace
	if spec.group == &"arm" and goal < q.x - 0.3:
		vmax *= raise_pace # Lifting is the wind-up; the violence is on the way down.
	# A limp joint still has a little friction, so bodies fold instead of flail.
	var limp := torque * 0.012
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, clampf((goal - q.x) * GAIN, -vmax, vmax) if max_tq > limp else 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, maxf(max_tq, limp))
	if flexible():
		var side := maxf(max_tq * 0.8, limp)
		# Spines swing about their upright axis; arms swing across the chest.
		var arm := spec.group == &"arm"
		var aim := 0.0 if arm else clampf(side_target, -deg_to_rad(spec.yaw_deg), deg_to_rad(spec.yaw_deg))
		var cross := clampf(side_target, -deg_to_rad(spec.roll_deg), deg_to_rad(spec.roll_deg)) if arm else 0.0
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, clampf((aim + q.y) * GAIN, -vmax, vmax) if max_tq > limp else 0.0)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, side)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, clampf((q.z - cross) * GAIN, -vmax, vmax) if max_tq > limp else 0.0)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, side)


## How far the two halves of the joint have been pulled apart, in metres.
func separation() -> float:
	return child.global_position.distance_to(parent.global_transform * _attach_local)
