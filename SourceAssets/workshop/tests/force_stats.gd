extends Node
## How hard do CPU fights really hit? Feeds the X-ray thresholds.
## args: <left> <right> [fights]
func run(args: PackedStringArray) -> void:
	var rows := {}
	var time := 0.0
	for n in int(args[2]) if args.size() > 2 else 2:
		seed(40 + n)
		Settings.difficulty = 2
		var stage := FightStage.new()
		add_child(stage)
		var ids: Array[StringName] = [StringName(args[0]), StringName(args[1])]
		var who: Array[StringName] = [&"cpu", &"cpu"]
		stage.setup(Game.ARENAS[&"jungle"], ids, who)
		stage.combat.hit.connect(func(r: HitResult) -> void:
			var g := String(r.victim_part.spec.group)
			var key := "%s %s" % [r.kind, g]
			(rows.get_or_add(key, []) as Array).append([r.force, int(r.fracture)]))
		stage.set_control(true)
		for i in 120 * 45:
			await get_tree().physics_frame
			time += 1.0 / 120.0
			if stage.fighters[0].health.dead or stage.fighters[1].health.dead:
				break
		stage.queue_free()
		await get_tree().process_frame
	print("%s v %s, %.0f s of fighting" % [args[0], args[1], time])
	for k: String in rows:
		var f: Array = rows[k].map(func(e: Array) -> float: return e[0])
		f.sort()
		var broke: int = rows[k].filter(func(e: Array) -> bool: return e[1] > 0).size()
		print("  %-14s n=%3d  median %.1f  p80 %.1f  p95 %.1f  max %.1f  fractures %d" % [k, f.size(), f[f.size() / 2], f[int(f.size() * 0.8)], f[int(f.size() * 0.95)], f[-1], broke])
	get_tree().quit()
