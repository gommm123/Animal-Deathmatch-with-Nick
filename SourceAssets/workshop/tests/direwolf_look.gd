extends Node
## The dire wolf seen large: args <label> <body|face|poses> [animal]. Poses bend
## every joint near its limit, to look for holes and collapsed skin.

const POSES := [
	# name, camera offset, aim bone, {part: [pitch, yaw, roll] in degrees from rest}
	["neck up, jaw wide", Vector3(3.6, 0.5, -2.2), &"neck", {&"neck": [-46, 0, 0], &"head": [40, 0, 0], &"jaw": [48, 0, 0]}],
	["neck down, head back", Vector3(3.6, 0.9, -2.2), &"neck", {&"neck": [64, 0, 0], &"head": [-46, 0, 0], &"jaw": [-3, 0, 0]}],
	["neck and head aside", Vector3(2.6, 1.6, -3.2), &"neck", {&"neck": [0, 34, 15], &"head": [0, 27, 16], &"chest": [0, 20, 8], &"jaw": [20, 0, 0]}],
	["head aside, far side", Vector3(-3.4, 1.0, -2.2), &"neck", {&"neck": [-10, 34, -15], &"head": [10, 27, -16], &"jaw": [50, 0, 0]}],
	["forelegs folded", Vector3(4.0, 0.2, -1.8), &"upper_arm_r", {&"upper_arm_r": [-80, 0, 0], &"forearm_r": [-100, 0, 0], &"hand_r": [55, 0, 0], &"upper_arm_l": [54, 0, 0], &"forearm_l": [20, 0, 0], &"hand_l": [-30, 0, 0]}],
	["forelegs swapped", Vector3(4.0, 0.6, 1.8), &"upper_arm_r", {&"upper_arm_r": [54, 0, 12], &"forearm_r": [-60, 0, 0], &"hand_r": [70, 0, 0], &"upper_arm_l": [-80, 0, 0], &"forearm_l": [0, 0, 0]}],
	["hindlegs folded", Vector3(4.0, 0.2, 1.6), &"thigh_r", {&"thigh_r": [-66, 0, 0], &"shin_r": [80, 0, 0], &"foot_r": [-45, 0, 0], &"thigh_l": [64, 0, 0], &"shin_l": [-46, 0, 0], &"foot_l": [35, 0, 0], &"tail_1": [60, 0, 0], &"tail_2": [45, 0, 0], &"tail_3": [45, 0, 0]}],
	["hindlegs swapped", Vector3(3.4, 1.0, 3.0), &"thigh_r", {&"thigh_r": [64, 0, 14], &"shin_r": [-20, 0, 0], &"foot_r": [40, 0, 0], &"thigh_l": [-60, 0, 0], &"shin_l": [60, 0, 0], &"tail_1": [-40, 30, 0], &"tail_2": [-35, 30, 0], &"tail_3": [-35, 30, 0]}],
	["trunk bent up", Vector3(4.6, 0.4, 0.4), &"chest", {&"chest": [-34, 0, 0], &"tail_1": [40, 0, 0]}],
	["trunk bent down", Vector3(4.6, 0.4, 0.4), &"chest", {&"chest": [34, 0, 0], &"tail_1": [-40, 0, 0]}],
	["trunk aside, above", Vector3(1.2, 4.4, 0.6), &"chest", {&"chest": [0, 23, 9], &"neck": [0, 30, 0], &"tail_1": [0, 32, 0], &"tail_2": [0, 32, 0]}],
	["belly", Vector3(2.2, -2.8, -1.6), &"chest", {&"jaw": [30, 0, 0]}],
]

var cam := Camera3D.new()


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
	var id := StringName(args[2]) if args.size() > 2 and not args[2].begins_with("--") else &"direwolf"
	var spec := AnimalRegistry.get_spec(id)
	var skin := AnimalSkin.create(spec)
	add_child(skin)
	await get_tree().process_frame
	if kind != "poses":
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.mesh = PlaneMesh.new()
		(floor_mesh.mesh as PlaneMesh).size = Vector2(30, 30)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color("6a6459")
		floor_mesh.material_override = fm
		add_child(floor_mesh)
	skin.set_process(false)
	if args.has("bare"): # The skin alone, as an engine without hair shows it.
		for mi: MeshInstance3D in skin._skeleton.get_children():
			mi.visible = mi.material_override != skin._coat
	var tiles: Array[Image] = []
	if kind == "bones":
		skin.queue_free()
		var flesh := ModelLibrary.sculpt_for(spec)
		var inside := ModelLibrary.bones_for(spec)
		flesh.links()
		var out := {}
		for i in range(0, inside.vertices.size(), 35):
			var x := inside.vertices[i]
			var gap := INF
			for p in flesh.prims:
				if p.op == Sculpt.SOLID or p.op == Sculpt.LATE:
					gap = minf(gap, Sculpt._dist(p, x))
			if gap > 0.004:
				var part: StringName = inside.bones[inside.bone_ids[i * 4]]
				out[part] = maxf(out.get(part, 0.0), gap * 100.0)
		print("bone outside the flesh, worst in cm: ", out)
		for mesh: ArrayMesh in [inside.to_mesh(), flesh.bake_spikes().to_mesh()]:
			var mi := MeshInstance3D.new()
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mi.mesh = mesh
			mi.material_override = mat
			add_child(mi)
		var h := (spec.rest_pose_3d()[&"head"] as Transform3D) * Vector3(0, 0, -0.25)
		for s: Array in [[Vector3(5.6, 0.2, -0.2), Vector3(0, 0.75, -0.4)], [Vector3(2.2, 0.1, 0), h], [Vector3(1.5, 0.6, -1.7), h], [Vector3(1.6, 0.2, -1.2), Vector3(0.2, 0.2, -0.4)]]:
			tiles.append(await _shoot(s[1] + s[0], s[1]))
	match kind:
		"bones":
			pass
		"body":
			for s: Array in [[Vector3(6.4, 0.2, -0.2), Vector3(0, 0.8, -0.4)], [Vector3(3.2, 0.5, -5.2), Vector3(0, 0.85, -0.4)], [Vector3(0.0, 0.2, -6.2), Vector3(0, 0.9, -0.4)], [Vector3(4.0, 1.4, 4.4), Vector3(0, 0.8, -0.3)]]:
				_pose(skin, spec, {&"jaw": [4, 0, 0]})
				var mid: Vector3 = s[1] + (Vector3(0, 0.2, -0.45) if id in [&"lion", &"hippo"] else Vector3.ZERO)
				tiles.append(await _shoot(mid + (s[0] as Vector3) * (1.42 if id in [&"lion", &"hippo"] else 1.0), mid))
		"face":
			var h := (spec.rest_pose_3d()[&"head"] as Transform3D) * Vector3(0, 0.02, -0.30)
			for s: Array in [[Vector3(3.0, 0.1, -0.2), 0.0], [Vector3(1.7, 0.4, -2.4), 0.0], [Vector3(0, 0.1, -3.0), 0.0], [Vector3(1.9, -0.1, -2.1), 44.0], [Vector3(-2.2, 0.9, -1.8), 20.0], [Vector3(1.2, 2.4, 1.0), 0.0]]:
				_pose(skin, spec, {&"jaw": [s[1], 0, 0]})
				tiles.append(await _shoot(h + s[0], h))
		"jaws": # Shut, half open and wide, from the front, the side and the players' angle.
			var far := 1.75 if id == &"hippo" else 1.1
			var h := (spec.rest_pose_3d()[&"head"] as Transform3D) * Vector3(0, -0.05, -0.55 if id == &"hippo" else -0.3)
			for s: Array in [[Vector3(3.0, 0.1, -0.2), 0.0], [Vector3(3.0, 0.1, -0.2), 40.0], [Vector3(3.0, 0.1, -0.2), 80.0], [Vector3(1.4, 0.2, -2.8), 0.0], [Vector3(1.4, 0.2, -2.8), 80.0], [Vector3(0, 0.0, -3.0), 80.0]]:
				var most := minf(s[1], spec.find_part(&"jaw").hi_deg)
				_pose(skin, spec, {&"neck": [-most * 0.16, 0, 0], &"head": [-most * 0.36, 0, 0], &"jaw": [most, 0, 0]})
				tiles.append(await _shoot(h + (s[0] as Vector3) * far, h))
		"feet":
			for s: Array in [[Vector3(2.0, 0.15, -0.5), Vector3(0.2, 0.2, -1.0)], [Vector3(0.9, 0.7, -1.9), Vector3(0.2, 0.15, -1.0)], [Vector3(2.0, 0.15, -0.3), Vector3(0.2, 0.25, -0.05)], [Vector3(1.4, 0.4, 1.6), Vector3(0.2, 0.25, -0.05)]]:
				_pose(skin, spec, {})
				tiles.append(await _shoot(s[1] + s[0], s[1]))
		_:
			for p: Array in POSES:
				_pose(skin, spec, p[3])
				var at := skin.bone_transform(p[2]).origin
				tiles.append(await _shoot(at + (p[1] as Vector3) * 1.05, at))
	var wide := 2 if tiles.size() == 4 else 3
	var tile := Vector2i(960, 640) if wide == 2 else Vector2i(720, 480)
	var sheet := Image.create(tile.x * wide, tile.y * ceili(tiles.size() / float(wide)), false, Image.FORMAT_RGB8)
	for i in tiles.size():
		tiles[i].resize(tile.x, tile.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(tiles[i], Rect2i(Vector2i.ZERO, tile), Vector2i(i % wide, i / wide) * tile)
	sheet.save_png("res://screenshots/%s_%s.png" % [args[0], id])
	get_tree().quit()


func _pose(skin: AnimalSkin, spec: AnimalSpec, bends: Dictionary) -> void:
	var rest := spec.rest_pose_3d()
	var out := {}
	for p in spec.parts:
		var b: Array = bends.get(p.id, [0, 0, 0])
		var turn := Basis(Vector3.UP, deg_to_rad(b[1])) * Basis(Vector3.RIGHT, -deg_to_rad(b[0])) * Basis(Vector3.BACK, deg_to_rad(b[2]))
		if p.parent == &"":
			out[p.id] = rest[p.id]
		else:
			var local := (rest[p.parent] as Transform3D).affine_inverse() * (rest[p.id] as Transform3D)
			local.basis = local.basis * turn
			out[p.id] = (out[p.parent] as Transform3D) * local
		skin._skeleton.set_bone_pose(skin._skeleton.find_bone(p.id), out[p.id])
		if p.end_id() != &"":
			var e: Array = bends.get(p.end_id(), [0, 0, 0])
			skin._skeleton.set_bone_pose(skin._skeleton.find_bone(p.end_id()), AnimalSkin._end_pose(p, out[p.id], Basis(Vector3.RIGHT, -deg_to_rad(e[0]))))
	for e: Array in skin._eyes:
		(e[0] as MeshInstance3D).transform = (out[&"head"] as Transform3D) * (e[1] as Transform3D)


func _shoot(from: Vector3, at: Vector3) -> Image:
	cam.position = from
	cam.look_at(at)
	for f in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img.get_region(Rect2i(125, 0, 1350, 900))
