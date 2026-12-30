extends "res://tests/direwolf_look.gd"
## Titanis seen large, framed for a tall bird: args <label> <body|face|jaws|feet|wing|poses|pair> [animal] [bare]

const LIMITS := [
	["neck down, jaw wide", Vector3(4.6, 0.3, -1.6), &"chest", {&"neck": [104, 0, 0], &"head": [-30, 0, 0], &"jaw": [44, 0, 0]}],
	["neck back, head down", Vector3(4.6, 0.6, -1.6), &"neck", {&"neck": [-32, 0, 0], &"head": [60, 0, 0], &"jaw": [-3, 0, 0]}],
	["neck forward, head back", Vector3(4.6, 0.6, -1.6), &"neck", {&"neck": [50, 0, 0], &"head": [-56, 0, 0], &"jaw": [20, 0, 0]}],
	["neck and head aside", Vector3(2.6, 1.6, -3.6), &"neck", {&"neck": [0, 48, 18], &"head": [0, 32, 20], &"chest": [0, 18, 8], &"jaw": [20, 0, 0]}],
	["far side", Vector3(-3.6, 1.0, -2.6), &"neck", {&"neck": [20, 48, -18], &"head": [10, 32, -20], &"jaw": [44, 0, 0]}],
	["legs folded", Vector3(4.6, 0.2, -1.2), &"thigh_r", {&"thigh_r": [-92, 0, 0], &"shin_r": [24, 0, 0], &"thigh_l": [42, 0, 0], &"shin_l": [-84, 0, 0], &"foot_r": [40, 0, 0], &"foot_l": [-40, 0, 0]}],
	["legs swapped", Vector3(4.4, 0.4, 1.8), &"thigh_r", {&"thigh_r": [42, 0, 16], &"shin_r": [-84, 0, 0], &"thigh_l": [-92, 0, 0], &"shin_l": [0, 0, 0], &"foot_r": [-40, 0, 0]}],
	["wings", Vector3(4.2, 0.5, -1.0), &"upper_arm_r", {&"upper_arm_r": [-86, 0, 30], &"forearm_r": [76, 0, 0], &"upper_arm_l": [38, 0, -30], &"forearm_l": [-46, 0, 0]}],
	["wings swapped", Vector3(4.0, 0.9, 1.8), &"upper_arm_r", {&"upper_arm_r": [38, 0, 30], &"forearm_r": [-48, 0, 0], &"upper_arm_l": [-86, 0, 0]}],
	["trunk up", Vector3(4.8, 0.4, 0.4), &"chest", {&"chest": [-30, 0, 0], &"tail_1": [38, 0, 0]}],
	["trunk down", Vector3(4.8, 0.4, 0.4), &"chest", {&"chest": [40, 0, 0], &"tail_1": [-32, 0, 0]}],
	["trunk aside, above", Vector3(1.2, 4.8, 0.6), &"chest", {&"chest": [0, 20, 9], &"neck": [0, 50, 0], &"tail_1": [0, 25, 0]}],
]


func _shoot(from: Vector3, at: Vector3) -> Image:
	return await super._shoot(from, at)


func run(args: PackedStringArray) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8b9894")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c4ccd0")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	for turn: Vector3 in [Vector3(-42, 50, 0), Vector3(-20, 200, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = turn
		sun.light_energy = 1.3 if turn.x < -30 else 0.5
		sun.shadow_enabled = turn.x < -30
		add_child(sun)
	cam.fov = 26
	add_child(cam)
	var kind := args[1]
	var id := StringName(args[2]) if args.size() > 2 and not args[2].begins_with("--") else &"titanis"
	var spec := AnimalRegistry.get_spec(id)
	var skin := AnimalSkin.create(spec)
	add_child(skin)
	if kind == "pair":
		var other := AnimalSkin.create(AnimalRegistry.get_spec(&"lion"))
		add_child(other)
		other.position.x = -1.6
		other.set_process(false)
		await get_tree().process_frame
		_pose(other, other.spec, {})
	await get_tree().process_frame
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(40, 40)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("6a6459")
	floor_mesh.material_override = fm
	if kind != "poses":
		add_child(floor_mesh)
	skin.set_process(false)
	if args.has("bare"):
		for mi: MeshInstance3D in skin._skeleton.get_children():
			mi.visible = mi.material_override != skin._coat
	var tiles: Array[Image] = []
	var rest := spec.rest_pose_3d()
	var head: Transform3D = rest[&"head"]
	match kind:
		"body":
			for s: Array in [[Vector3(1, 0.05, 0), 0.0], [Vector3(0.62, 0.08, -0.8), 26.0], [Vector3(0, 0.02, -1), 0.0], [Vector3(0.7, 0.18, 0.7), 0.0]]:
				_pose(skin, spec, {&"jaw": [s[1], 0, 0]})
				var mid := Vector3(0, 1.62, -0.2)
				tiles.append(await _shoot(mid + (s[0] as Vector3).normalized() * 8.0, mid))
		"pair":
			_pose(skin, spec, {&"jaw": [20, 0, 0]})
			for d: Vector3 in [Vector3(1, 0.05, -0.15), Vector3(0.6, 0.1, -0.8), Vector3(0, 0.05, -1), Vector3(0.7, 0.3, 0.7)]:
				var mid := Vector3(-0.7, 1.55, -0.2)
				tiles.append(await _shoot(mid + d.normalized() * 9.0, mid))
		"face", "jaws":
			var h := head * Vector3(0, 0.02, -0.33)
			var set_ := [[Vector3(3.6, 0.1, -0.2), 0.0], [Vector3(2.0, 0.4, -2.9), 0.0], [Vector3(0, 0.1, -3.6), 0.0], [Vector3(2.3, -0.1, -2.5), 34.0], [Vector3(-2.6, 0.9, -2.2), 20.0], [Vector3(1.4, 3.0, 1.0), 0.0]]
			if kind == "jaws":
				set_ = [[Vector3(3.6, 0.1, -0.2), -3.0], [Vector3(3.6, 0.1, -0.2), 20.0], [Vector3(3.6, 0.1, -0.2), 44.0], [Vector3(1.7, 0.2, -3.2), -3.0], [Vector3(1.7, -0.5, -3.2), 44.0], [Vector3(0.2, -1.6, -3.2), -3.0]]
			for s: Array in set_:
				_pose(skin, spec, {&"jaw": [s[1], 0, 0]})
				tiles.append(await _shoot(h + s[0], h))
		"feet":
			_pose(skin, spec, {})
			var foot: Vector3 = (rest[&"shin_r"] as Transform3D) * Vector3(0, -0.92, -0.10)
			for s: Array in [[Vector3(2.4, 0.3, -0.4), 0.05], [Vector3(1.2, 0.9, -2.1), 0.05], [Vector3(3.4, 0.2, 0.2), 0.55], [Vector3(1.8, 0.4, 2.6), 0.5]]:
				var c := foot + Vector3.UP * float(s[1])
				tiles.append(await _shoot(c + s[0], c))
		"wing":
			_pose(skin, spec, {})
			var w: Vector3 = (rest[&"chest"] as Transform3D).origin
			for d: Vector3 in [Vector3(4.2, 0.2, 0.2), Vector3(2.6, 1.8, -2.8), Vector3(2.6, 1.6, 2.8), Vector3(0.6, 4.2, 0.8)]:
				tiles.append(await _shoot(w + d, w))
		_:
			for p: Array in LIMITS:
				_pose(skin, spec, p[3])
				var at := skin.bone_transform(p[2]).origin
				tiles.append(await _shoot(at + (p[1] as Vector3) * 1.3, at))
	var wide := 2 if tiles.size() == 4 else 3
	var tile := Vector2i(960, 640) if wide == 2 else Vector2i(720, 480)
	var sheet := Image.create(tile.x * wide, tile.y * ceili(tiles.size() / float(wide)), false, Image.FORMAT_RGB8)
	for i in tiles.size():
		tiles[i].resize(tile.x, tile.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(tiles[i], Rect2i(Vector2i.ZERO, tile), Vector2i(i % wide, i / wide) * tile)
	sheet.save_png("res://screenshots/%s_%s.png" % [args[0], id])
	get_tree().quit()
