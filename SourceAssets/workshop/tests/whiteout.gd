extends Node
## Hunts for frames where the picture blows out or goes black during real
## fights, and names the lighting feature responsible.
## args: <left> <right> <seed> <menu|direct> [seconds] [weather] [quality]
var seen := 0
var frames := 0
var worst := 0.0


func level() -> Vector2:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var bright := 0
	var dark := 0
	var n := 0
	for y in range(img.get_height() / 5, int(img.get_height() * 0.8), 24):
		for x in range(0, img.get_width(), 24):
			var l := img.get_pixel(x, y).get_luminance()
			bright += int(l > 0.93)
			dark += int(l < 0.02)
			n += 1
	return Vector2(bright, dark) / n


func bad(v: Vector2) -> bool:
	return v.x > 0.5 or v.y > 0.7


func diagnose(m: Match) -> void:
	var e: Environment = m.stage.arena.weather.environment
	for what: String in ["glow_enabled", "volumetric_fog_enabled", "ssao_enabled", "ssil_enabled", "fog_enabled"]:
		var was: bool = e.get(what)
		e.set(what, false)
		for i in 6:
			await get_tree().process_frame
		print("  without %s: %s" % [what, await level()])
		e.set(what, was)
	for f in m.stage.find_children("*", "ReflectionProbe", true, false):
		f.visible = false
	for i in 6:
		await get_tree().process_frame
	print("  without reflection probe: ", await level())
	for f in m.stage.find_children("*", "ReflectionProbe", true, false):
		f.visible = true
	for a in m.stage.fighters:
		a.skin.visible = false
	for i in 30:
		await get_tree().process_frame
	print("  without animals: ", await level())
	for a in m.stage.fighters:
		a.skin.visible = true
		var finite := true
		for p in a.part_list:
			finite = finite and p.global_transform.is_finite()
		print("  %s bodies finite: %s" % [a.spec.id, finite])


func run(args: PackedStringArray) -> void:
	var tree := get_tree()
	seed(int(args[2]))
	Settings.difficulty = 2
	Settings.weather = int(args[5]) if args.size() > 5 and args[5].is_valid_int() else 0
	if args.size() > 6 and args[6].is_valid_int():
		Settings.quality = int(args[6])
	if args[3] == "menu":
		tree.change_scene_to_file(Game.MENU)
		await tree.create_timer(3.0, true, false, true).timeout
		tree.change_scene_to_file(Game.SELECT)
		await tree.create_timer(2.0, true, false, true).timeout
	Game.picks = [StringName(args[0]), StringName(args[1])]
	tree.change_scene_to_file(Game.MATCH)
	await tree.scene_changed
	var m: Match = tree.current_scene
	var ai := AIDriver.new()
	ai.difficulty = 2
	ai.animal = m.stage.fighters[0]
	ai.watch(m.stage.combat)
	m.stage.drivers[0].queue_free()
	m.stage.add_child(ai)
	var name_ := "%s-%s s%s %s" % [args[0], args[1], args[2], args[3]]
	var start := Time.get_ticks_msec()
	var limit := float(args[4]) if args.size() > 4 and args[4].is_valid_float() else 25.0
	while (Time.get_ticks_msec() - start) / 1000.0 < limit and is_instance_valid(m) and m.state != Match.State.RESULT:
		var v := await level()
		frames += 1
		worst = maxf(worst, v.x)
		if bad(v):
			seen += 1
			if seen == 1:
				print("WHITEOUT %s at %.1f s, bright %.2f dark %.2f, weather %s" % [name_, (Time.get_ticks_msec() - start) / 1000.0, v.x, v.y, m.stage.arena.weather.kind])
				get_viewport().get_texture().get_image().save_png("res://screenshots/whiteout_%s_%s.png" % [args[0], args[2]])
				await diagnose(m)
				break
		await tree.create_timer(0.1, true, false, true).timeout
	print("%s: %d of %d frames blown out, brightest %.2f" % [name_, seen, frames, worst])
	tree.quit()
