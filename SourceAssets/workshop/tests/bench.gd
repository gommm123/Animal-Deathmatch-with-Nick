extends RefCounted
## Shared headless helpers: a bare 3D floor and animals on it. Test distances
## are in centimetres along X, the fighting line.

static func arena(root: Node) -> Node3D:
	var w := Node3D.new()
	root.add_child(w)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var mat := PhysicsMaterial.new()
	mat.friction = 1.5
	floor_body.physics_material_override = mat
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 4, 120)
	cs.shape = box
	cs.position = Vector3(0, -2, 0)
	floor_body.add_child(cs)
	w.add_child(floor_body)
	return w


## `facing` +1 looks along +X, -1 along -X.
static func animal(world: Node, id: StringName, player := 0, x := 0.0, facing := 1) -> Animal:
	var a := Animal.new()
	world.add_child(a)
	a.build(AnimalRegistry.get_spec(id), player, Vector3(x * 0.01, 0, 0), -PI * 0.5 * facing)
	a.control_enabled = true
	return a


static func x_of(a: Animal) -> float:
	return a.torso_center().x * 100.0
