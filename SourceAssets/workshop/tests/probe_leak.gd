extends Node
## Makes the arena retake its light snapshot nonstop, with fighters in it, and
## counts how often that poisons the picture.
## args: <animal> <keep: all|none|hide|coat|teeth|eyes> [seconds]
func run(args: PackedStringArray) -> void:
	var tree := get_tree()
	seed(2)
	Settings.weather = 0
	Settings.difficulty = 2
	Game.picks = [StringName(args[0]), StringName(args[0])]
	tree.change_scene_to_file(Game.MATCH)
	await tree.scene_changed
	var m: Match = tree.current_scene
	var ai := AIDriver.new()
	ai.difficulty = 2
	ai.animal = m.stage.fighters[0]
	ai.watch(m.stage.combat)
	m.stage.drivers[0].queue_free()
	m.stage.add_child(ai)
	var probe: ReflectionProbe = m.stage.arena.find_children("*", "ReflectionProbe", true, false)[0]
	probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	probe.cull_mask |= 6 # Fighters, on purpose.
	var finder := preload("res://tests/whiteout.gd").new()
	add_child(finder)
	for a in m.stage.fighters:
		var s := a.skin
		for n: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			var is_eye := n.get_parent() == s
			var what := "eyes" if is_eye else ("coat" if n.material_override == s._coat else ("teeth" if n.material_override == s._teeth else "hide"))
			if args[1] != "all" and args[1] != what:
				n.visible = false
	var bad := 0
	var n := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < float(args[2] if args.size() > 2 and args[2].is_valid_float() else "14") * 1000.0 and m.state != Match.State.RESULT:
		bad += int(finder.bad(await finder.level()))
		n += 1
	print("%s keep=%s: %d of %d frames poisoned" % [args[0], args[1], bad, n])
	tree.quit()
