extends Node3D
## Loads the exported files back through Godot's own glTF importer, puts the
## painted maps on them, bends some joints and photographs the result.
## args: <animal> <output folder>
func run(args: PackedStringArray) -> void:
	var id := args[0]
	var name_ := id.capitalize()
	var dir := ProjectSettings.globalize_path("res://ue5_migration/assets/characters/%s/" % id)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("30363a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8fa0aa")
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.tonemap_exposure = 1.5
	add_child(env)
	for l: Array in [[Vector3(-35, 40, 0), 3.0], [Vector3(-20, 200, 0), 1.6]]:
		var s := DirectionalLight3D.new()
		s.rotation_degrees = l[0]
		s.light_energy = l[1]
		s.shadow_enabled = true
		add_child(s)
	var cam := Camera3D.new()
	cam.fov = 32
	add_child(cam)
	cam.make_current()
	var body := _load(dir + "SK_%s.glb" % name_)
	var bones := _load(dir + "SK_%s_Bones.glb" % name_)
	bones.visible = false
	var m := StandardMaterial3D.new()
	for pair: Array in [["albedo_texture", "BC"], ["normal_texture", "N"], ["orm", "ORM"]]:
		var img := Image.load_from_file(dir + "T_%s_%s.png" % [name_, pair[1]])
		if pair[1] == "N": # Painted for Unreal (green down); Godot wants it up.
			img.resize(2048, 2048)
			for y in 2048:
				for x in 2048:
					var c := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(c.r, 1.0 - c.g, c.b))
		img.generate_mipmaps()
		var t := ImageTexture.create_from_image(img)
		if pair[1] == "ORM":
			m.roughness_texture = t
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.ao_enabled = true
			m.ao_texture = t
			m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		else:
			m.set(pair[0], t)
	m.normal_enabled = true
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0]
	print("%s: %d surfaces, %d bones, first bone %s" % [id, mi.mesh.get_surface_count(), _skel(body).get_bone_count(), _skel(body).get_bone_name(0)])
	mi.set_surface_override_material(0, m)
	mi.set_surface_override_material(1, m)
	var long := id == "crocodile"
	var shots: Array[Image] = []
	for shot: Array in [[Vector3(1.0, 0.25, 0.35), "rest"], [Vector3(0.45, 0.2, 1.0), "rest"], [Vector3(1.0, 0.25, 0.35), "posed"], [Vector3(1.0, 0.25, 0.35), "bones"]]:
		body.visible = shot[1] != "bones"
		bones.visible = not body.visible
		if shot[1] == "posed":
			_pose(_skel(body))
			_pose(_skel(bones))
		var look := Vector3(0, 0.45 if long else 1.1, -0.4 if long else 0.75)
		cam.position = look + (shot[0] as Vector3).normalized() * (11.5 if long else 7.6)
		cam.look_at(look)
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 2, h * 2, false, shots[0].get_format())
	for i in 4:
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(w * (i % 2), h * (i / 2)))
	sheet.resize(w, h)
	print(error_string(sheet.save_png(args[1].path_join("roundtrip_%s.png" % id))))
	get_tree().quit()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	print(path.get_file(), " import ", error_string(doc.append_from_file(path, state)))
	var n: Node3D = doc.generate_scene(state)
	add_child(n)
	return n


static func _skel(n: Node3D) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0]


## Only a real tree of bones carries the hand when the shoulder turns.
static func _pose(s: Skeleton3D) -> void:
	for p: Array in [["neck", -30], ["jaw", 14], ["upper_arm_r", 70], ["forearm_r", 45], ["thigh_l", -25], ["shin_l", 40], ["foot_l", 40], ["tail_1", -25], ["tail_2", -25]]:
		var b := s.find_bone(p[0])
		if b >= 0:
			s.set_bone_pose_rotation(b, s.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, deg_to_rad(p[1])))
