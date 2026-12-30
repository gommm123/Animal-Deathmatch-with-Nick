extends Node
## Nine frames from a real CPU fight at fixed times: how it looks when nobody
## is posing. args: <left> <right> <label> [seed]
func run(args: PackedStringArray) -> void:
	seed(int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 4)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.difficulty = 2
	Settings.weather = int(args[4]) if args.size() > 4 and args[4].is_valid_int() else 0
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	m.labels.toggle()
	m.guide.visible = false
	var ai := AIDriver.new()
	ai.difficulty = 2
	ai.animal = m.stage.fighters[0]
	ai.watch(m.stage.combat)
	m.stage.drivers[0].queue_free()
	m.stage.add_child(ai)
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	var sheet := Image.create(2132, 1200, false, Image.FORMAT_RGB8)
	var cut := 0
	var frames := 0
	var small := 0
	var tall := 0.0
	var wide := 0.0
	var feet := 0.0
	var looks := 0
	for i in 16:
		await get_tree().create_timer(float(args[5]) if args.size() > 5 and args[5].is_valid_float() else 1.3, true, false, true).timeout
		if m.state == Match.State.RESULT:
			break
		await RenderingServer.frame_post_draw
		var frame := Rect2(m.stage.camera.unproject_position(m.stage.fighters[0].torso_center()), Vector2.ZERO)
		for f in m.stage.fighters:
			for p in f.part_list:
				for s in p.spec.shapes:
					frame = frame.expand(m.stage.camera.unproject_position(p.shape_ends(s)[1]))
		tall += frame.size.y / 900.0
		wide += frame.size.x / 1600.0
		feet += frame.end.y / 900.0
		looks += 1
		# Are both animals properly in shot?
		for a in m.stage.fighters:
			frames += 1
			var top := INF
			var bottom := -INF
			for p in a.part_list:
				var q := m.stage.camera.unproject_position(p.global_position)
				top = minf(top, q.y)
				bottom = maxf(bottom, q.y)
				if p.spec.group in [&"head", &"torso"] and not Rect2(0, 60, 1600, 840).has_point(q):
					cut += 1
			small += int(bottom - top < 110.0)
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(533, 300, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, 533, 300), Vector2i((i % 4) * 533, (i / 4) * 300))
	sheet.save_png("res://screenshots/play_%s.png" % args[2])
	print("%s: fight fills %.0f%% of the height and %.0f%% of the width on average, feet at %.0f%%" % [args[2], tall / looks * 100, wide / looks * 100, feet / looks * 100])
	print("%s: heads/torsos outside the frame %d, fighters too small %d of %d, fps %d" % [args[2], cut, small, frames, Engine.get_frames_per_second()])
	get_tree().quit()
