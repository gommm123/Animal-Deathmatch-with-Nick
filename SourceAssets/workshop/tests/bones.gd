extends Node
## The skeletons alone, from the side and the front three-quarter, with the
## skull close up. args: <label> animal...
func run(args: PackedStringArray) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("10161a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("a9c8d8")
	env.environment.ambient_light_energy = 0.35
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, 38, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 32
	add_child(cam)
	for id in args.slice(1):
		if id.begins_with("--"):
			continue
		var spec := AnimalRegistry.get_spec(StringName(id))
		var sculpt := ModelLibrary.sculpt_for(spec)
		var root := Node3D.new()
		add_child(root)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		for mesh: ArrayMesh in [ModelLibrary.bones_for(spec).to_mesh(), sculpt.bake_spikes().to_mesh()]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			root.add_child(mi)
		var croc := id == "crocodile"
		var sheet := Image.create(2400, 500, false, Image.FORMAT_RGB8)
		var h := sculpt.bind_pose(&"head") * Vector3(0, 0.05, -0.6 if croc else -0.34)
		var shots := [[Vector3(7.0, 0.45, 0) * (1.3 if croc else 1.0), Vector3(0, 0.95, -0.6)], [Vector3(3.6, 0.95, -4.6) * (1.3 if croc else 1.0), Vector3(0, 0.95, -0.4)], [Vector3(1.7, 0.35, -2.0) * (1.3 if croc else 0.85), h]]
		for i in 3:
			cam.position = shots[i][1] + shots[i][0]
			cam.look_at(shots[i][1])
			for f in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img = img.get_region(Rect2i(80, 0, 1440, 900))
			img.resize(800, 500, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 800, 500), Vector2i(i * 800, 0))
		sheet.save_png("res://screenshots/%s_%s.png" % [args[0], id])
		root.queue_free()
	get_tree().quit()
