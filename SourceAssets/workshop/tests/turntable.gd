extends Node
## Studio shots of the sculpts: three body angles, then the face roaring from
## two sides, closed in profile and closed from the front.
## args: <label> animal...
const SHOTS := [
	# offset from target, target, roar, face?
	[Vector3(3.6, 0.95, -4.6), Vector3(0, 0.95, -0.4), 0.0, false],
	[Vector3(7.0, 0.45, 0.0), Vector3(0, 0.95, -0.6), 0.0, false],
	[Vector3(4.2, 1.5, 4.8), Vector3(0, 0.9, -0.2), 0.0, false],
	[Vector3(1.5, 0.25, -2.4), Vector3.ZERO, 1.0, true],
	[Vector3(0.35, 0.05, -2.8), Vector3.ZERO, 0.0, true],
	[Vector3(2.8, 0.2, -0.7), Vector3.ZERO, -0.36, true],
]


func run(args: PackedStringArray) -> void:
	var vp := get_viewport()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f7f7a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("a9c8d8")
	env.environment.ambient_light_energy = 0.42
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.ssao_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, 38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("6b5540")
	floor_mesh.material_override = fm
	add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.fov = 32
	add_child(cam)
	for id in args.slice(1):
		if id.begins_with("--"):
			continue
		var skin := AnimalSkin.create(AnimalRegistry.get_spec(StringName(id)))
		add_child(skin)
		await get_tree().process_frame
		var croc := id == "crocodile"
		var sheet := Image.create(2400, 1000, false, Image.FORMAT_RGB8)
		for i in SHOTS.size():
			var s: Array = SHOTS[i]
			skin.idle_roar = s[2]
			skin.idle_time = 0.0
			for f in 2:
				await get_tree().process_frame
			if s[3]:
				var h := skin.bone_transform(&"head") * Vector3(0, 0.02, -0.6 if croc else -0.34)
				cam.position = h + (s[0] as Vector3) * (1.35 if croc else 1.0)
				cam.look_at(h)
			else:
				cam.position = (s[1] as Vector3) + (s[0] as Vector3) * (1.3 if croc else 1.0)
				cam.look_at(s[1])
			for f in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img = img.get_region(Rect2i(80, 0, 1440, 900))
			img.resize(800, 500, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 800, 500), Vector2i((i % 3) * 800, (i / 3) * 500))
		sheet.save_png("res://screenshots/%s_%s.png" % [args[0], id])
		skin.queue_free()
	get_tree().quit()
