extends Node
## Full-size portraits of the faces, mouth shut and mouth open.
## args: <label> animal...
func run(args: PackedStringArray) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f7f7a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c4ccd0")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 205, 0)
	sun.light_energy = 1.35
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24
	add_child(cam)
	for id in args.slice(1):
		if id.begins_with("--"):
			continue
		var skin := AnimalSkin.create(AnimalRegistry.get_spec(StringName(id)))
		add_child(skin)
		var sheet := Image.create(1600, 1400, false, Image.FORMAT_RGB8)
		for i in 4:
			skin.idle_roar = [-0.36, -0.36, 1.0, 1.0][i]
			skin.idle_time = 0.0
			for f in 2:
				await get_tree().process_frame
			var croc := id == "crocodile"
			var h := skin.bone_transform(&"head") * Vector3(0, -0.02, -0.7 if croc else -0.42)
			cam.position = h + [Vector3(0.25, 0.05, -2.6), Vector3(1.7, 0.25, -2.0), Vector3(0.3, -0.15, -2.6), Vector3(1.9, 0.1, -1.7)][i] * (1.35 if croc else 1.0)
			cam.look_at(h)
			for f in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(400, 100, 800, 700), Vector2i((i % 2) * 800, (i / 2) * 700))
		sheet.save_png("res://screenshots/%s_%s.png" % [args[0], id])
		skin.queue_free()
	get_tree().quit()
