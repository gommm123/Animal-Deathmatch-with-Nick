class_name Arena
extends Node3D
## Base for fighting grounds: a floor at y = 0 inside a round wall, and spawn
## points facing each other across the middle. A new arena overrides decorate().

@export var radius := 10.5
@export var spawn_distance := 3.4
@export var ground_friction := 1.5

var display_name := "ARENA"
## Scenery that may drift between the lens and the fight:
## [node, [GeometryInstance3D...], how visible 0..1].
var occluders: Array = []


func _ready() -> void:
	var ground := _solid()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 6, 80)
	_shape(ground, box, Transform3D(Basis.IDENTITY, Vector3(0, -3, 0)))
	var wall := _solid()
	const SIDES := 28
	for i in SIDES:
		var a := TAU * i / SIDES
		var slab := BoxShape3D.new()
		slab.size = Vector3(TAU * (radius + 1.0) / SIDES + 0.4, 14, 2)
		_shape(wall, slab, Transform3D(Basis(Vector3.UP, a), Basis(Vector3.UP, a) * Vector3(0, 6, radius + 1.0)))
	if DisplayServer.get_name() != "headless":
		decorate()


func decorate() -> void:
	pass


func set_drama(_k: float) -> void:
	pass


## 0..1: lights out, so only what is under the skin is seen.
func set_dark(_k: float) -> void:
	pass


## Keeps the view clear: anything between the camera and the fighters fades.
func clear_view(eye: Vector3, target: Vector3, delta: float) -> void:
	var to := target - eye
	var reach := to.length()
	to /= maxf(reach, 0.01)
	for o: Array in occluders:
		var n: Node3D = o[0]
		var d := n.global_position - eye
		d.y = 0.0
		var along := d.dot(Vector3(to.x, 0, to.z).normalized())
		var side := (d - Vector3(to.x, 0, to.z).normalized() * along).length()
		var blocking := along > -2.0 and along < reach - 0.5 and side < 2.2 + along * 0.62
		var now: float = o[2]
		now = move_toward(now, 0.0 if blocking else 1.0, delta * 3.0)
		if now != o[2]:
			o[2] = now
			for g: GeometryInstance3D in o[1]:
				g.set_instance_shader_parameter("fade", now)
			n.visible = now > 0.02


func _solid() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mat := PhysicsMaterial.new()
	mat.friction = ground_friction
	body.physics_material_override = mat
	add_child(body)
	return body


func _shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	body.add_child(cs)
