extends Node
## Photographs the real thing: every full X-ray moment of a CPU fight, half a
## second in. args: <left> <right> <label> [seed] [weather]
func run(args: PackedStringArray) -> void:
	seed(int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 3)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.difficulty = 2
	Settings.weather = int(args[4]) if args.size() > 4 and args[4].is_valid_int() else 1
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
	var x := m.stage.fx.xray
	var shots: Array[Image] = []
	var last := 0
	var start := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < 38.0 and shots.size() < 6 and m.state != Match.State.RESULT:
		await get_tree().process_frame
		var n := x.shown + x.glances
		if n != last and x.age > (0.62 if x.kind == XrayMoment.Kind.FULL else 0.2):
			last = n
			print("%s on %s, force %.1f, fracture %d" % [x.hit.kind, x.hit.victim_part.spec.id, x.hit.force, x.hit.fracture])
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			shots.append(img)
	var sheet := Image.create(2400, 900, false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, 800, 450), Vector2i((i % 3) * 800, (i / 3) * 450))
	sheet.save_png("res://screenshots/%s.png" % args[2])
	get_tree().quit()
