class_name PartSpec
extends Resource
## One rigid body of an animal and the joint that ties it to its parent.
## Authored as a side view in centimetres, facing right: x is forward, y is down.
## `lateral` gives it its place across the body. to_local() turns that into 3D,
## where every part looks down -Z with +X to its right.
## The local origin is the joint itself: limbs run down, trunk and head forward.

const M := 0.01


@export var id: StringName
@export var label := ""
@export var parent: StringName = &""
## Joint position in the parent's local frame.
@export var attach := Vector2.ZERO
## Distance from the midline, + to the animal's right, relative to the parent.
@export var lateral := 0.0
## Sideways and twisting give of the joint, for spines, necks and tails.
@export var yaw_deg := 0.0
@export var roll_deg := 0.0
## Absolute orientation in the resting stance.
@export var rest_deg := 0.0
## Joint range, relative to the resting stance. Negative = counter-clockwise.
@export var lo_deg := -30.0
@export var hi_deg := 30.0
@export var torque := 100000.0
@export var max_speed := 12.0
@export var mass := 1.0
@export var com := Vector2.ZERO
@export var inertia_radius := 20.0
## [{a: Vector2, b: Vector2, r: float, tag: StringName}] capsules, in local space.
@export var shapes: Array[Dictionary] = []
@export var friction := 0.35
## Where the hand or foot is hinged, if not worked out from the shapes.
@export var hinge := Vector2.INF
## &"torso", &"neck", &"head", &"jaw", &"arm", &"leg" or &"tail"
@export var group: StringName = &"torso"
## &"l", &"r" or empty for the trunk.
@export var side: StringName = &""
## Blunt damage multiplier when this part is what lands.
@export var weapon := 0.6
## Force needed to break this bone.
@export var bone := 6.0
## Share of damage absorbed; higher is tougher.
@export var toughness := 1.0
## Losing this part entirely is fatal.
@export var vital := false


func _init(p_id: StringName = &"", props: Dictionary = {}) -> void:
	id = p_id
	for key: String in props:
		if key == "shapes":
			for s: Dictionary in props[key]:
				shapes.append(s)
		else:
			set(key, props[key])
	if label == "":
		label = String(id).replace("_", " ").to_upper()


## Side-view centimetres to local metres.
static func to_local(p: Vector2, side_offset := 0.0) -> Vector3:
	return Vector3(side_offset, -p.y, -p.x) * M


static func capsule(a: Vector2, b: Vector2, r: float, tag: StringName = &"body") -> Dictionary:
	return {"a": a, "b": b, "r": r, "tag": tag}


## A capsule sitting `z` centimetres out from the limb's own centre line.
static func offset_capsule(a: Vector2, b: Vector2, r: float, z: float, tag: StringName = &"body") -> Dictionary:
	return {"a": a, "b": b, "r": r, "tag": tag, "z": z}


## The hand or foot this piece ends in, if it does.
func end_id() -> StringName:
	if shapes.size() < 2 or not (group == &"arm" or group == &"leg"):
		return &""
	return StringName(("hand_" if group == &"arm" else "foot_") + side)


## Where that hand or foot is hinged, in this piece's own space.
func ankle() -> Vector3:
	var foot := shapes[1]
	if hinge != Vector2.INF:
		return to_local(hinge, float(foot.get("z", 0.0)))
	var shaft: Vector2 = shapes[0].b
	var at := shaft.lerp(((foot.a as Vector2) + (foot.b as Vector2)) * 0.5, 0.35)
	return to_local(at, float(foot.get("z", 0.0)))


## How far below the wrist or ankle a point is, as the animal stands (m). Feet
## that point forward are told apart from the leg by height, not by length.
func past_ankle(local: Vector3) -> float:
	var down := Vector2(0, 1).rotated(-deg_to_rad(rest_deg))
	return (local - ankle()).dot(to_local(down) / M)
