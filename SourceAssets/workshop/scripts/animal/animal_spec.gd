class_name AnimalSpec
extends Resource
## Everything that makes one animal different from another. To add an animal,
## subclass this, fill in `parts`, point `art` at an AnimalArt and register it
## in AnimalRegistry.

@export var id: StringName
@export var display_name := ""
@export var title := ""
@export var blurb := ""
@export var traits: PackedStringArray = []
## 0..1 values for the selection screen.
@export var stats: Dictionary = {}
@export var accent := Color.WHITE
@export var parts: Array[PartSpec] = []

@export_group("Stance")
## How far the torso keys pitch the body, in degrees from rest.
@export var rear_up_deg := -60.0
@export var lean_down_deg := 22.0
@export var righting_torque := 4.0e6
## 1 = plants like a boulder, 0 = tips over at a touch.
@export var stability := 1.0


@export_group("Leaping")
## Take-off speed of a fully loaded leap, px/s. Every animal can hop a little.
@export var leap_speed := 420.0
## Launch angle above the horizon.
@export var leap_angle_deg := 38.0
## Seconds of crouching needed for full power.
@export var leap_charge_time := 0.5
## Throw the front paws forward in flight (pouncers).
@export var leap_reach := false

@export_group("Grappling")
## How stubborn the bite is once teeth are in. 1 = lets go after a tug.
@export var jaw_grip := 1.0
@export var jaw_hold_time := 1.5
@export var jaw_force := 60000.0
## Extra damage per crush while the bite is held (0 = none).
@export var crush_power := 0.0
## Whole-body spin available while biting (death roll). 0 = none.
@export var roll_power := 0.0
## Strength of a front-paw hold. 0 = cannot grab.
@export var paw_grip := 0.0

@export_group("Gait")
@export var gait_hz := 1.5
@export var hip_swing_deg := 24.0
@export var knee_lift_deg := 45.0
@export var shoulder_swing_deg := 20.0
@export var elbow_lift_deg := 40.0
@export var walk_speed_scale := 1.0

@export_group("Combat")
@export var claw_power := 0.0
@export var bite_power := 1.0
## Mouth zone in head-local space.
@export var mouth := Vector2(40, 10)
@export var mouth_radius := 22.0
## How far the biting zone runs back along a long snout.
@export var mouth_length := 0.0
@export var blunt_power := 1.0
@export var fracture_power := 1.0
## Extra multiplier for downward blows thrown from above.
@export var overhand_bonus := 1.0
@export var blood := 100.0
## How much of its weight an animal can take on its front limbs when a hind leg
## fails it: a knuckle-walker a lot, a cat or bear some. 0..1.
@export var front_carry := 0.25
@export var skull := 1.0


func find_part(part_id: StringName) -> PartSpec:
	for p in parts:
		if p.id == part_id:
			return p
	return null


## Forward kinematics of the resting stance, facing right, feet on y = 0.
## Returns {part_id: Transform2D}.
func rest_pose() -> Dictionary:
	var out := {}
	for p in parts:
		var rot := deg_to_rad(p.rest_deg)
		if p.parent == &"":
			out[p.id] = Transform2D(rot, Vector2.ZERO)
		else:
			var parent_xf: Transform2D = out[p.parent]
			out[p.id] = Transform2D(rot, parent_xf * p.attach)
	var lowest := -INF
	for p in parts:
		var xf: Transform2D = out[p.id]
		for s in p.shapes:
			lowest = maxf(lowest, maxf((xf * (s.a as Vector2)).y, (xf * (s.b as Vector2)).y) + float(s.r))
	for k: StringName in out:
		var xf: Transform2D = out[k]
		xf.origin.y -= lowest
		out[k] = xf
	return out


## A chain of tail segments hanging off the hips, each running backward (-X).
func add_tail(attach: Vector2, segments: Array[Dictionary]) -> void:
	var parent: StringName = &"pelvis"
	var at := attach
	for i in segments.size():
		var s := segments[i]
		var length: float = s.length
		var r: float = s.r
		var props := {"parent": parent, "attach": at, "group": &"tail", "label": "TAIL", "com": Vector2(-length * 0.5, 0), "inertia_radius": length * 0.42, "yaw_deg": 34.0, "roll_deg": 6.0,
			"shapes": [PartSpec.capsule(Vector2(-4, 0), Vector2(-length, 0), r)]}
		for k: String in s:
			if k != "length" and k != "r":
				props[k] = s[k]
		var id := StringName("tail_%d" % (i + 1))
		parts.append(PartSpec.new(id, props))
		parent = id
		at = Vector2(-length, 0)


func has_tail() -> bool:
	return find_part(&"tail_1") != null


## Actions that do something for this animal; the guide hides the rest.
func uses(action: StringName) -> bool:
	match action:
		&"tail_up", &"tail_down":
			return has_tail()
		&"grab":
			return paw_grip > 0.0
	return true


## The resting stance in 3D, looking down -Z from the origin with feet on y = 0.
func rest_pose_3d() -> Dictionary:
	var out := {}
	var lowest := INF
	for p in parts:
		var basis := Basis(Vector3.RIGHT, -deg_to_rad(p.rest_deg))
		if p.parent == &"":
			out[p.id] = Transform3D(basis, Vector3.ZERO)
		else:
			out[p.id] = Transform3D(basis, (out[p.parent] as Transform3D) * PartSpec.to_local(p.attach, p.lateral))
		for s in p.shapes:
			for q: Vector2 in [s.a, s.b]:
				lowest = minf(lowest, ((out[p.id] as Transform3D) * PartSpec.to_local(q, float(s.get("z", 0.0)))).y - float(s.r) * PartSpec.M)
	for k: StringName in out:
		var xf: Transform3D = out[k]
		xf.origin.y -= lowest
		out[k] = xf
	return out


func total_mass() -> float:
	var m := 0.0
	for p in parts:
		m += p.mass
	return m


## Adds a mirrored-name pair of two-joint limbs. `upper`/`lower` are PartSpec
## property dictionaries; `far_offset` nudges the far-side limb so both read.
func add_limb_pair(group: StringName, names: Array[String], parent: StringName, attach: Vector2, far_offset: Vector2, upper: Dictionary, lower: Dictionary) -> void:
	for side: StringName in [&"r", &"l"]:
		var is_left := side == &"l"
		var word := "LEFT" if is_left else "RIGHT"
		var u := upper.duplicate(true)
		u.merge({"parent": parent, "attach": attach + (far_offset * 0.35 if is_left else Vector2.ZERO), "group": group, "side": side, "lateral": float(upper.get("half_width", 24.0)) * (-1.0 if is_left else 1.0), "label": "%s %s" % [word, names[2]]}, true)
		if is_left:
			u["rest_deg"] = float(u["rest_deg"]) + float(upper.get("far_deg", 0.0))
		u.erase("far_deg")
		u.erase("half_width")
		_mirror(u, is_left)
		var upper_id := StringName("%s_%s" % [names[0], side])
		parts.append(PartSpec.new(upper_id, u))
		var l := lower.duplicate(true)
		l.merge({"parent": upper_id, "group": group, "side": side, "label": "%s %s" % [word, names[3]]}, true)
		if is_left:
			l["rest_deg"] = float(l["rest_deg"]) + float(lower.get("far_deg", 0.0))
		l.erase("far_deg")
		_mirror(l, is_left)
		parts.append(PartSpec.new(StringName("%s_%s" % [names[1], side]), l))


## Shapes may sit off the limb's centre line; mirror that for the left side.
static func _mirror(limb: Dictionary, is_left: bool) -> void:
	for s: Dictionary in limb["shapes"]:
		if s.has("z") and is_left:
			s["z"] = -float(s["z"])
