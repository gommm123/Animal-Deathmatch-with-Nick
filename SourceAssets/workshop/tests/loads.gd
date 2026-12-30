extends Node
## Loads the match again and again and checks the first second of each: does the
## arena's one light snapshot ever come out poisoned?
## args: <label> [weather 0-4] [try: none|beasts|sky|floor|force|empty|late] [seconds] [quality]
func run(args: PackedStringArray) -> void:
	var tree := get_tree()
	Settings.weather = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 0
	var hide := args[2] if args.size() > 2 else "none"
	if args.size() > 4 and args[4].is_valid_int():
		Settings.quality = int(args[4])
	var finder := preload("res://tests/whiteout.gd").new()
	add_child(finder)
	var loads := 0
	var bad := 0
	var notes := []
	var ids: Array[StringName] = [&"gorilla", &"bear", &"tiger", &"crocodile"]
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < float(args[3] if args.size() > 3 and args[3].is_valid_float() else "35") * 1000.0:
		Game.picks = [ids[loads % 4], ids[(loads / 4) % 4]]
		tree.change_scene_to_file(Game.MATCH)
		await tree.scene_changed
		var m: Match = tree.current_scene
		if hide == "beasts":
			for a in m.stage.fighters:
				a.skin.visible = false
		var probe: ReflectionProbe = m.stage.arena.find_children("*", "ReflectionProbe", true, false)[0]
		match hide:
			"sky": # Finish the sky in one go instead of over several frames.
				m.stage.arena.weather.environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY
			"floor":
				probe.cull_mask = 1 | JungleArena.CANOPY
			"force": # Skip the warm-up: does the shader's own guard hold?
				m.stage.arena._floor.set_shader_parameter("mirror_on", 1.0)
			"empty":
				probe.cull_mask = 0
			"late":
				probe.visible = false
				get_tree().create_timer(0.25).timeout.connect(func() -> void: probe.visible = true)
		var v := Vector2.ZERO
		for i in 7:
			await tree.create_timer(0.1, true, false, true).timeout
			v = v.max(await finder.level())
		loads += 1
		if finder.bad(v):
			bad += 1
			notes.append("load %d weather %d bright %.2f dark %.2f" % [loads, m.stage.arena.weather.kind, v.x, v.y])
	print("%s hide=%s weather=%s: %d of %d loads poisoned  %s" % [args[0], hide, args[1], bad, loads, notes])
	print("Results: %d passed, %d failed" % [loads - bad, bad + int(loads < 5)])
	tree.quit()
