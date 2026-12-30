extends Node
## Contact sheet of one CPU move in the real arena, six frames.
## args: <attacker> <foe> <move> <nose gap cm> <t,t,t,t,t,t>
func run(args: PackedStringArray) -> void:
	Game.picks = [StringName(args[0]), StringName(args[1])]
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	m.labels.toggle()
	m.guide.visible = false
	for d in m.stage.drivers:
		d.animal = null
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	var a := m.stage.fighters[0]
	var b := m.stage.fighters[1]
	var shift := (CpuSenses.measure_gap(a, b) - float(args[3])) * 0.01
	for p in b.part_list:
		p.global_position.x -= shift
	await get_tree().create_timer(1.0).timeout
	var tac := AIDriver.tactics_for(a.spec.id)
	var c := CpuSenses.new()
	c.me = a
	c.foe = b
	var runner := MoveRunner.new()
	runner.begin(StringName(args[2]), tac.moves[StringName(args[2])])
	var times := args[4].split_floats(",")
	var sheet := Image.create(1600, 900, false, Image.FORMAT_RGB8)
	var shot := 0
	var t := 0.0
	var held := 0.0
	while shot < times.size() and shot < 6:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		a.commands.clear()
		if a.bite.gripped or a.paws.is_holding():
			c.observe(0.0)
			held += 1.0 / 120.0
			tac.hold(a, c, held, 2)
		else:
			runner.step(1.0 / 120.0, a, true)
		if t >= times[shot]:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			var full := img.get_size()
			img = img.get_region(Rect2i(int(full.x * 0.08), int(full.y * 0.10), int(full.x * 0.84), int(full.y * 0.84)))
			img.resize(533, 300, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 533, 300), Vector2i((shot % 3) * 533, (shot / 3) * 300))
			shot += 1
	sheet.crop(1600, 600)
	sheet.save_png("res://screenshots/film_%s.png" % args[2])
	get_tree().quit()
