class_name BodyPart
extends RigidBody3D
## One independently simulated piece of an animal. Records its contacts every
## physics tick; CombatSystem decides what they mean.

const WORLD_LAYER := 1
const MAX_SPEED := 22.0
const MAX_SPIN := 24.0

var spec: PartSpec
var animal: Animal
var parent_part: BodyPart
var injury := InjuryState.new()
## Whoever draws this part; told when wounds change or a blow lands.
var skin: AnimalSkin
var grounded := false
## Resting on top of the opponent.
var propped := false
## Contacts reported by the last physics step.
## [{other: Object, pos: Vector3, normal: Vector3, tag: StringName, other_tag: StringName}]
var contacts: Array[Dictionary] = []
## Motion before the last solver step, i.e. what it was carrying INTO a contact.
var pre_linear := Vector3.ZERO
var pre_angular := Vector3.ZERO

## Where the wrist or ankle is, for the pieces that end in a hand or foot.
var ankle := Vector3.ZERO
var has_end := false
## How far a broken hand or foot has folded: (pitch, roll), radians.
var end_bend := Vector2.ZERO

var _end_speed := Vector2.ZERO
var _end_set := Vector2.ZERO
var _end_shapes: Array = []
var _crook := 1.0
var _now_linear := Vector3.ZERO
var _now_angular := Vector3.ZERO
var _tags: Array[StringName] = []
var _com_local := Vector3.ZERO


func setup(p_animal: Animal, p_spec: PartSpec, layer: int, enemy_layer: int) -> void:
	animal = p_animal
	spec = p_spec
	name = String(spec.id).to_pascal_case()
	mass = spec.mass
	inertia = Vector3.ONE * spec.mass * pow(spec.inertia_radius * PartSpec.M, 2.0)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_com_local = PartSpec.to_local(spec.com)
	center_of_mass = _com_local
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = spec.group in [&"arm", &"tail"]
	linear_damp = 0.05
	angular_damp = 0.5
	collision_layer = layer
	# The jaw passes through flesh so it can close around it; BiteSystem handles contact.
	collision_mask = WORLD_LAYER | (0 if spec.group == &"jaw" else enemy_layer)
	if spec.group == &"jaw":
		collision_layer = 0
	var mat := PhysicsMaterial.new()
	mat.friction = spec.friction
	mat.bounce = 0.0
	physics_material_override = mat
	_name_regions()
	for s in spec.shapes:
		var a := PartSpec.to_local(s.a, float(s.get("z", 0.0)))
		var b := PartSpec.to_local(s.b, float(s.get("z", 0.0)))
		var r := float(s.r) * PartSpec.M
		var cs := CollisionShape3D.new()
		cs.position = (a + b) * 0.5
		if a.distance_to(b) < 0.01:
			var ball := SphereShape3D.new()
			ball.radius = r
			cs.shape = ball
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = a.distance_to(b) + r * 2.0
			cs.shape = cap
			cs.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
		add_child(cs)
		_tags.append(s.tag)
		if has_end and _tags.size() > 1:
			_end_shapes.append([cs, cs.transform])


## Which anatomical regions this piece is made of.
func _name_regions() -> void:
	var side: String = {&"l": "LEFT ", &"r": "RIGHT "}.get(spec.side, "")
	var upper := spec.shapes.size() == 1
	var z: Array[ZoneInjury] = []
	match spec.group:
		&"arm":
			z.append(ZoneInjury.new(&"upper_arm" if upper else &"lower_arm", side + ("UPPER ARM" if upper else "LOWER ARM")))
			z.append(ZoneInjury.new(&"shoulder", side + "SHOULDER", 1.2) if upper else ZoneInjury.new(&"hand", side + "PAW", 0.8))
		&"leg":
			z.append(ZoneInjury.new(&"upper_leg" if upper else &"lower_leg", side + ("UPPER LEG" if upper else "LOWER LEG")))
			z.append(ZoneInjury.new(&"hip", side + "HIP", 1.25) if upper else ZoneInjury.new(&"foot", side + "FOOT", 0.8))
		_:
			z.append(ZoneInjury.new(spec.id, spec.label, 1.0, spec.group == &"torso"))
	injury.zones = z
	if is_limb() and not upper:
		has_end = true
		ankle = spec.ankle()
		_crook = 1.0 if spec.side == &"r" else -1.0


## The region a point in the world belongs to.
func zone_at(point: Vector3) -> ZoneInjury:
	if injury.zones.size() < 2:
		return injury.zones[0]
	if has_end:
		return injury.zones[1] if spec.past_ankle(to_local(point)) > 0.0 else injury.zones[0]
	var down := -to_local(point).y
	var length := -PartSpec.to_local(spec.shapes[0].b).y
	return injury.zones[1] if down < length * 0.36 else injury.zones[0]


## Rotation of the hand or foot about its wrist or ankle.
func end_basis() -> Basis:
	return Basis(Vector3.RIGHT, -end_bend.x) * Basis(Vector3.BACK, end_bend.y)


## A broken wrist or ankle is a loose hinge. In the air the paw hangs from it
## and swings; under load it rolls over and the animal stands on the side of
## it. The collision shapes go with it, so the ground feels the difference.
func step_end(dt: float) -> void:
	if not has_end:
		return
	var z := injury.joint()
	var loose := z.laxity()
	if loose < 0.2:
		if end_bend != Vector2.ZERO:
			end_bend = end_bend.move_toward(Vector2.ZERO, dt * 2.0)
			_fold_shapes()
		return
	var goal: Vector2
	if grounded or propped:
		goal = Vector2(-0.30, 0.62 * _crook) * loose
	else:
		# Down, as the paw itself feels it; swinging the limb throws it about.
		var pull := global_basis.inverse() * (Vector3.DOWN * 9.8 - (linear_velocity - pre_linear) / maxf(dt, 0.001) * 0.25)
		goal = Vector2(clampf(atan2(pull.z, -pull.y) * 0.8 + 0.5, -0.5, 1.15), clampf(atan2(pull.x, -pull.y) * 0.8, -0.7, 0.7)) * loose
	var stiff := lerpf(150.0, 55.0, loose)
	_end_speed += ((goal - end_bend) * stiff - _end_speed * 7.5) * dt
	end_bend = (end_bend + _end_speed * dt).clamp(Vector2(-0.9, -0.95), Vector2(1.25, 0.95))
	_fold_shapes()


func _fold_shapes() -> void:
	# Rebuilding a body's shape is dear; small swings are for the eye only.
	if end_bend.distance_to(_end_set) < (0.10 if end_bend != Vector2.ZERO else 0.0001):
		return
	_end_set = end_bend
	var turn := Transform3D(Basis.IDENTITY, ankle) * Transform3D(end_basis(), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -ankle)
	for e: Array in _end_shapes:
		(e[0] as CollisionShape3D).transform = turn * (e[1] as Transform3D)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	pre_linear = _now_linear
	pre_angular = _now_angular
	# A hard cap: nothing with muscles moves faster than this.
	if state.linear_velocity.length_squared() > MAX_SPEED * MAX_SPEED:
		state.linear_velocity = state.linear_velocity.limit_length(MAX_SPEED)
	if state.angular_velocity.length_squared() > MAX_SPIN * MAX_SPIN:
		state.angular_velocity = state.angular_velocity.limit_length(MAX_SPIN)
	_now_linear = state.linear_velocity
	_now_angular = state.angular_velocity
	contacts.clear()
	grounded = false
	propped = false
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		if other == null:
			continue
		var n := state.get_contact_local_normal(i)
		var entry := {
			"other": other,
			"pos": state.get_contact_local_position(i),
			"normal": n,
			"tag": shape_tag(state.get_contact_local_shape(i)),
			"other_tag": &"",
		}
		if other is BodyPart:
			entry.other_tag = (other as BodyPart).shape_tag(state.get_contact_collider_shape(i))
			propped = propped or n.y > 0.45
		elif n.y > 0.4:
			grounded = true
		contacts.append(entry)


func shape_tag(index: int) -> StringName:
	return _tags[index] if index >= 0 and index < _tags.size() else &"body"


## World velocity at a point just before the last solver step.
func pre_velocity_at(point: Vector3) -> Vector3:
	return pre_linear + pre_angular.cross(point - world_com())


func velocity_at(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - world_com())


func world_com() -> Vector3:
	return global_transform * _com_local


## Side-view centimetres on this part to world, and back.
func spec_to_global(p: Vector2, z := 0.0) -> Vector3:
	return global_transform * PartSpec.to_local(p, z)


func shape_ends(s: Dictionary) -> Array[Vector3]:
	var z := float(s.get("z", 0.0))
	return [spec_to_global(s.a, z), spec_to_global(s.b, z)]


## Mass that gets behind a blow: a fist brings some of its arm with it.
func effective_mass() -> float:
	var m := mass
	var p := parent_part
	var share := 0.5
	while p != null and share > 0.1:
		m += p.mass * share
		p = p.parent_part
		share *= 0.4
	return m


func is_limb() -> bool:
	return spec.group == &"arm" or spec.group == &"leg"


## The outermost working point: claw tips, knuckles, tail tip.
func tip() -> Vector3:
	var s: Dictionary = spec.shapes[mini(1, spec.shapes.size() - 1)]
	var at := PartSpec.to_local(s.b, float(s.get("z", 0.0)))
	if end_bend != Vector2.ZERO:
		at = ankle + end_basis() * (at - ankle)
	return global_transform * at


func skin_changed() -> void:
	if skin:
		skin.refresh_wounds(self)
