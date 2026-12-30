class_name Animal
extends Node3D
## A complete articulated animal: builds bodies and joints from an AnimalSpec,
## turns joint commands into muscle torque and owns its own health. It lives in
## a full 3D arena and steers itself to face its opponent by really turning.

signal fell
signal got_up

enum Posture { STANDING, DOWN, RISING }

const TURN_RATE := 3.4
const SPIN_RATE := 11.0

var spec: AnimalSpec
var player_index := 0
var parts := {}                    ## StringName -> BodyPart
var part_list: Array[BodyPart] = []
var motors := {}                   ## StringName -> JointMotor
var health: AnimalHealth
var balance: BalanceController
var gait: GaitController
var bite: BiteSystem
var leap: LeapController
var paws: GrabSystem
var feet: FootingReflex
var skin: AnimalSkin
## 0..1: how hard it is thrashing about right now. Loosens grips on it.
var struggle := 0.0
## action -> 0..1, written by whoever is driving.
var commands := {}
## When false (countdown, defeat) commands are ignored.
var control_enabled := false
var opponent: Animal
var tuning: Tuning
## Seconds of simulated time this animal has existed.
var clock := 0.0
## 0..1 while a one-armed swing is carrying the body forward.
var lunging := 0.0
## Yaw it is trying to face, radians.
var heading := 0.0
## Which way "right" is for whoever watches; left/right keys follow the screen.
var screen_right := Vector3.RIGHT

var _turned := 0.0
var _turn_held := false
var _pressed := {}
var _tail: Array[JointMotor] = []
var _trunk: Array[BodyPart] = []
var _commands_smooth := {}


func build(p_spec: AnimalSpec, p_player: int, ground_point: Vector3, yaw: float) -> void:
	spec = p_spec
	player_index = p_player
	heading = yaw
	tuning = Tuning.active()
	name = "%s%d" % [spec.display_name.capitalize(), player_index + 1]
	var layer := 2 << player_index
	var enemy_layer := 2 << (1 - player_index)
	var pose := spec.rest_pose_3d()
	var base := Transform3D(Basis(Vector3.UP, yaw), ground_point + Vector3(0, 0.01, 0))
	for ps in spec.parts:
		var body := BodyPart.new()
		body.setup(self, ps, layer, enemy_layer)
		body.transform = base * (pose[ps.id] as Transform3D)
		add_child(body)
		parts[ps.id] = body
		part_list.append(body)
		if ps.parent != &"":
			body.parent_part = parts[ps.parent]
		if ps.group == &"torso":
			_trunk.append(body)
	for ps in spec.parts:
		if ps.parent != &"":
			var child: BodyPart = parts[ps.id]
			motors[ps.id] = JointMotor.new(child, child.parent_part)
			if ps.group == &"tail":
				_tail.append(motors[ps.id])
			if child.has_end:
				(motors[ps.parent] as JointMotor).beyond = child
	health = AnimalHealth.new(self)
	balance = BalanceController.new(self)
	gait = GaitController.new(self)
	bite = BiteSystem.new(self)
	leap = LeapController.new(self)
	paws = GrabSystem.new(self)
	feet = FootingReflex.new(self)


## The spine segments, hips first.
func trunk() -> Array[BodyPart]:
	return _trunk


func part(id: StringName) -> BodyPart:
	return parts[id]


func torso_center() -> Vector3:
	var sum := Vector3.ZERO
	var m := 0.0
	for p in _trunk:
		sum += p.world_com() * p.mass
		m += p.mass
	return sum / m


func center_of_mass() -> Vector3:
	var sum := Vector3.ZERO
	var m := 0.0
	for p in part_list:
		sum += p.world_com() * p.mass
		m += p.mass
	return sum / m


## Level direction it is meant to face, and its right-hand side.
func forward() -> Vector3:
	return Vector3(-sin(heading), 0, -cos(heading))


func rightward() -> Vector3:
	return forward().cross(Vector3.UP)


## +1 when facing the right of the screen, -1 when facing the left.
var facing: int:
	get:
		return 1 if forward().dot(screen_right) >= 0.0 else -1


func toward_opponent() -> Vector3:
	if opponent == null:
		return forward()
	var d := opponent.torso_center() - torso_center()
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else forward()


func command(action: StringName) -> float:
	return float(commands.get(action, 0.0)) if control_enabled and health.is_conscious() else 0.0


func _physics_process(delta: float) -> void:
	if spec == null:
		return
	clock += delta
	health.step(delta)
	_measure_struggle(delta)
	_steer(delta)
	leap.step(delta)
	feet.step(delta)
	balance.step(delta)
	_drive_joints(delta)
	bite.step(delta)
	paws.step(delta)
	for p in part_list:
		p.step_end(delta)


## Turning is a real turn: the heading swings round at a limited rate and the
## balance reflex twists the body after it.
func _steer(dt: float) -> void:
	_turned = maxf(0.0, _turned - dt)
	if opponent == null or not health.is_conscious() or not control_enabled or not balance.is_standing() or leap.leaping or bite.rolling:
		return
	var turning := command(&"turn") > 0.5
	if turning and not _turn_held:
		_turned = 0.0 if _turned > 0.0 else 2.2
	_turn_held = turning
	var to := toward_opponent()
	var want := atan2(-to.x, -to.z) + (PI if _turned > 0.0 else 0.0)
	want += sin(clock * 1.35) * 0.5 * reeling() # It cannot quite find its enemy.
	var err := wrapf(want - heading, -PI, PI)
	var rate := SPIN_RATE if _turned > 1.5 or absf(err) > 1.9 else TURN_RATE
	if bite.gripped or paws.is_holding():
		rate *= 0.35
	rate *= lerpf(0.4, 1.0, health.leg_support()) # Turning is done with the feet.
	var turn := clampf(err, -rate * dt, rate * dt)
	# Never aim more than a shoulder ahead of where the body has got to.
	var lead := wrapf(heading - _yaw_of(_trunk[0]), -PI, PI)
	if absf(lead) > 1.5 and signf(turn) == signf(lead):
		turn = 0.0
	heading = wrapf(heading + turn, -PI, PI)


func is_turned() -> bool:
	return _turned > 0.0


func _drive_joints(dt: float) -> void:
	var muscle := health.muscle()
	var awake := health.is_conscious()
	for id: StringName in motors:
		var m: JointMotor = motors[id]
		m.target = 0.0
		m.side_target = 0.0
		m.driven = false
		m.effort = tuning.hold_strength if awake else 0.0
	for side: String in ["_l", "_r"]:
		var shin := part(StringName("shin" + side))
		var on := shin.grounded or shin.propped
		(motors[StringName("shin" + side)] as JointMotor).planted = on
		(motors[StringName("thigh" + side)] as JointMotor).planted = on
	if awake:
		balance.pose_joints()
		gait.pose_joints(dt)
		leap.pose_joints()
		_pose_spine()
		for action: StringName in JointActions.JOINTS:
			var amount := command(action)
			# A dazed animal's limbs lag behind what it asked for.
			var lag := lerpf(60.0, 5.0, health.dizziness())
			var smooth := move_toward(float(_commands_smooth.get(action, 0.0)), amount, lag * dt)
			_commands_smooth[action] = smooth
			if smooth <= 0.05:
				continue
			var bind: Array = JointActions.JOINTS[action]
			var m: JointMotor = motors[bind[0]]
			var dir: float = bind[1]
			var limit := m.lo if dir < 0.0 else m.hi
			var previous := m.target if m.driven else 0.0
			m.target = previous + limit * smooth
			m.driven = true
			m.effort = 1.0
		for side: String in ["_l", "_r"]:
			# Pushing off: straighten the leg, do not kick the foot out in front.
			if command(StringName("hip%s_down" % side)) > 0.5 and command(StringName("knee%s_down" % side)) > 0.5:
				(motors[StringName("shin" + side)] as JointMotor).target *= 0.3
		if health.concussion > 0.05:
			_scramble(health.dizziness())
			_reel()
	# Two arms going up together would lift the whole animal off its feet.
	var both := command(&"shoulder_l_up") > 0.5 and command(&"shoulder_r_up") > 0.5
	for id: StringName in [&"upper_arm_l", &"upper_arm_r"]:
		(motors[id] as JointMotor).raise_pace = 0.5 if both else 1.0
	_aim_arms()
	_commit_weight()
	for id: StringName in motors:
		(motors[id] as JointMotor).step(dt, tuning, muscle)


## Swinging down from overhead throws the body in behind the blow, as long as
## there is ground to push off. Reach comes from commitment, not longer arms.
func _commit_weight() -> void:
	if not balance.is_standing() or feet_planted() == 0 or is_turned():
		return
	var lean := 0.0
	var swinging := 0
	for side: String in ["_l", "_r"]:
		var m: JointMotor = motors[StringName("upper_arm" + side)]
		var q := m.angle()
		if m.driven and m.target > q + 0.5 and q < -0.55:
			# Only as much body as there is arm speed: a lazy paw moves nobody.
			lean = maxf(lean, clampf((m.velocity() - 2.5) / 7.0, 0.0, 1.0) * m.power)
			swinging += 1
	# Two-handed smashes get most of their weight from the torso coming down.
	lunging = lean * (1.0 if swinging == 1 else 0.4)
	if lunging > 0.0:
		for p in _trunk:
			p.apply_central_force(forward() * p.mass * tuning.swing_lunge * lunging)


## A working arm reaches in toward the opponent instead of swinging past it.
func _aim_arms() -> void:
	if opponent == null:
		return
	var target := opponent.torso_center().lerp(opponent.part(&"head").world_com(), 0.6)
	for side: String in ["_l", "_r"]:
		var m: JointMotor = motors[StringName("upper_arm" + side)]
		if not m.driven and not leap.leaping:
			continue
		var to := target - m.child.global_position
		var ahead := maxf(to.dot(forward()), 0.55)
		if ahead > 3.2 or is_turned():
			continue
		m.side_target = clampf(atan2(to.dot(rightward()), ahead), -0.5, 0.5)


## Fresh key presses are what count: holding everything down is not thrashing.
func _measure_struggle(dt: float) -> void:
	struggle = maxf(0.0, struggle - dt * 0.7)
	for a: StringName in commands:
		var on := command(a) > 0.5
		if on and not _pressed.get(a, false):
			struggle = minf(1.0, struggle + 0.17)
		_pressed[a] = on
	for a: StringName in _pressed:
		if not commands.has(a):
			_pressed[a] = false


## Head and neck look at the opponent; the tail trails turns and answers keys.
func _pose_spine() -> void:
	var trunk_yaw := _yaw_of(_trunk[-1])
	if opponent and not is_turned():
		var to := toward_opponent()
		var off := wrapf(atan2(-to.x, -to.z) - trunk_yaw, -PI, PI)
		for id: StringName in [&"neck", &"head"]:
			(motors[id] as JointMotor).side_target = clampf(-off * 0.5, -0.5, 0.5)
	if _tail.is_empty():
		return
	var want := command(&"tail_up") - command(&"tail_down")
	var turn_speed := _trunk[0].angular_velocity.y
	var pel := balance.trunk_angles(_trunk[0])
	for i in _tail.size():
		var m := _tail[i]
		if absf(want) > 0.1:
			m.target = (m.hi if want > 0.0 else m.lo) * absf(want)
			m.driven = true
			m.effort = 1.0
		elif i == 0:
			m.target = clampf(-pel.x * 0.8, m.lo, m.hi)
		# Idle sway travelling down the tail; in a spin it cracks like a whip.
		var sway := sin(clock * 2.1 - i * 0.9) * 0.13 + sin(gait.phase - i * 0.8) * 0.16 * absf(gait.drive)
		m.side_target = clampf(sway + turn_speed * 0.1, -0.6, 0.6)
		if is_turned():
			m.effort = 1.0


static func _yaw_of(p: BodyPart) -> float:
	var f := -p.global_basis.z
	if absf(f.y) > 0.75: # Reared right up: the nose says nothing, the shoulders do.
		var r := p.global_basis.x
		return atan2(-r.z, r.x)
	return atan2(-f.x, -f.z)


## A damped spring between points on two bodies, with a breaking-strength cap.
static func tie(a: BodyPart, at_a: Vector3, b: BodyPart, at_b: Vector3, stiffness: float, damping: float, limit: float) -> void:
	var mu := a.mass * b.mass / (a.mass + b.mass)
	var f := ((at_b - at_a) * mu * stiffness + (b.velocity_at(at_b) - a.velocity_at(at_a)) * mu * damping).limit_length(limit)
	a.apply_force(f, at_a - a.global_position)
	b.apply_force(-f, at_b - b.global_position)


## Concussion: every joint wanders off on its own slow drift.
func _scramble(amount: float) -> void:
	var i := 0
	for id: StringName in motors:
		var m: JointMotor = motors[id]
		i += 1
		m.target += sin(clock * (2.1 + i * 0.37) + i * 1.7) * 0.5 * amount
		m.side_target += sin(clock * 1.7 + i) * 0.4 * amount


## A blow on something already hurt makes it let go for a moment.
func flinch(p: BodyPart, seconds: float) -> void:
	if not motors.has(p.spec.id) or p.spec.group == &"torso":
		return
	var worst := 0.0
	for z in p.injury.zones:
		worst = maxf(worst, z.severity())
	var m: JointMotor = motors[p.spec.id]
	m.numb = maxf(m.numb, seconds * smoothstep(6.0, 45.0, worst))


## 0..1: nothing below a light knock, everything after a real one.
func reeling() -> float:
	return smoothstep(0.25, 1.05, health.concussion)


## What a rattled brain does to a body: the head hangs and lolls, the jaw goes
## slack, a knee gives way, and it staggers off a line it cannot hold.
func _reel() -> void:
	var k := reeling()
	if k <= 0.01 or not balance.is_standing():
		return
	var neck: JointMotor = motors[&"neck"]
	var head: JointMotor = motors[&"head"]
	var loll := 0.65 + 0.35 * sin(clock * 1.15)
	neck.target = lerpf(neck.target, neck.hi * 0.55, k * 0.6 * loll)
	head.target = lerpf(head.target, head.hi * 0.45, k * 0.5 * loll)
	head.side_target += sin(clock * 1.55) * 0.42 * k
	neck.side_target += sin(clock * 1.55 - 0.7) * 0.30 * k
	var jaw: JointMotor = motors[&"jaw"]
	if not jaw.driven:
		jaw.target = jaw.hi * 0.32 * k
	# A knee goes now and then; which one, and how often, follows the damage.
	var beat := sin(clock * 2.7) * sin(clock * 1.13 + 0.6)
	if absf(beat) > 1.0 - 0.52 * k:
		var side := "_l" if beat > 0.0 else "_r"
		var shin: JointMotor = motors[StringName("shin" + side)]
		shin.target = lerpf(shin.target, shin.hi * 0.55, k)
		(motors[StringName("thigh" + side)] as JointMotor).effort *= lerpf(1.0, 0.4, k)
	if feet_planted() > 0:
		var drift := rightward() * sin(clock * 0.95) + forward() * 0.45 * sin(clock * 0.63 + 1.0)
		for p in _trunk:
			p.apply_central_force(drift * p.mass * 5.5 * k)


func feet_planted() -> int:
	var n := 0
	for p in part_list:
		if p.is_limb() and (p.grounded or p.propped):
			n += 1
	return n


func grounded_parts(group: StringName) -> int:
	var n := 0
	for p in part_list:
		if p.grounded and p.spec.group == group:
			n += 1
	return n


func any_grounded() -> bool:
	for p in part_list:
		if p.grounded:
			return true
	return false


## Worst joint gap right now, in metres.
func max_separation() -> float:
	var worst := 0.0
	for id: StringName in motors:
		worst = maxf(worst, (motors[id] as JointMotor).separation())
	return worst
