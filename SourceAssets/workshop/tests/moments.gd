extends Node
## How often do real matches stop to look inside? args: <left> <right> [seconds] [seed]
func run(args: PackedStringArray) -> void:
	seed(int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 3)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.difficulty = 2
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	var ai := AIDriver.new()
	ai.difficulty = 2
	ai.animal = m.stage.fighters[0]
	ai.watch(m.stage.combat)
	m.stage.drivers[0].queue_free()
	m.stage.add_child(ai)
	var log := []
	m.stage.combat.hit.connect(func(r: HitResult) -> void:
		if XrayMoment.verdict(r) != XrayMoment.Kind.NONE:
			log.append("%.0fs %s %s %.1f%s" % [m.fight_time, r.kind, r.victim_part.spec.id, r.force, " BROKE" if r.fracture else ""]))
	var start := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < (float(args[2]) if args.size() > 2 and args[2].is_valid_float() else 40.0) and m.state != Match.State.RESULT:
		await get_tree().process_frame
	print("%s v %s: %.0f s of fight, %d full moments, %d glances, worst concussion %.2f/%.2f" % [args[0], args[1], m.fight_time, m.stage.fx.xray.shown, m.stage.fx.xray.glances, m.stage.fighters[0].health.head_trauma, m.stage.fighters[1].health.head_trauma])
	print("  candidates: ", log)
	get_tree().quit()
