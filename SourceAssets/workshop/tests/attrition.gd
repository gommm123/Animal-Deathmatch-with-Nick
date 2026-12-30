extends Node
## Do fights grind animals down? CPU against CPU: how long, how it ended, and
## what was wrong with whom. args: <left> <right> <fights> [seed]
func run(args: PackedStringArray) -> void:
	var n := int(args[2])
	var length := 0.0
	var wins := {}
	var causes := {}
	var late := [0.0, 0.0]
	var hurt := 0
	var bad := 0
	var fresh_v := 0.0
	var tired_v := 0.0
	var glitch := 0
	var source := {}
	var winner_hurt := 0
	var winner_bad := 0
	for i in n:
		var base := (int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 100) + i
		seed(base)
		Settings.difficulty = 2
		var stage := FightStage.new()
		add_child(stage)
		var ids: Array[StringName] = [StringName(args[i % 2]), StringName(args[1 - i % 2])]
		var who: Array[StringName] = [&"cpu", &"cpu"]
		stage.setup(Game.ARENAS[&"jungle"], ids, who)
		stage.set_control(true)
		var t := 0.0
		stage.combat.hit.connect(func(r: HitResult) -> void:
			if r.zone:
				var key := "%s>%s" % [r.kind, r.zone.id]
				source[key] = float(source.get(key, 0.0)) + r.damage + (30.0 if r.fracture else 0.0))
		while t < 120.0:
			await get_tree().physics_frame
			t += 1.0 / 120.0
			for a in stage.fighters:
				if a.max_separation() > 0.25 or not a.part(&"pelvis").global_position.is_finite():
					glitch += 1
			if stage.fighters[0].health.dead or stage.fighters[1].health.dead:
				break
		length += t
		for a in stage.fighters:
			if a.health.dead:
				causes[a.health.cause] = int(causes.get(a.health.cause, 0)) + 1
				var w := a.opponent.spec.id
				wins[w] = int(wins.get(w, 0)) + 1
			var list := []
			for p in a.part_list:
				for z in p.injury.zones:
					if z.stage() >= ZoneInjury.Stage.MODERATE:
						hurt += 1
						winner_hurt += int(not a.health.dead)
						winner_bad += int(not a.health.dead and z.stage() >= ZoneInjury.Stage.SEVERE)
						list.append("%s %s" % [z.label.to_lower(), ZoneInjury.Stage.find_key(z.stage()).to_lower()])
					bad += int(z.stage() >= ZoneInjury.Stage.SEVERE)
			print("   %s%s: %s" % [a.spec.id, " (lost)" if a.health.dead else "", ", ".join(list)])
		stage.queue_free()
		await get_tree().process_frame
	print("%s v %s: %.0f s a fight, wins %s, ends %s, regions moderate+ %.1f and severe+ %.1f per animal; the winner has %.1f and %.1f; joint glitches %d" % [args[0], args[1], length / n, wins, causes, hurt / (n * 2.0), bad / (n * 2.0), winner_hurt / float(n), winner_bad / float(n), glitch])
	var top := source.keys()
	top.sort_custom(func(x: String, y: String) -> bool: return source[x] > source[y])
	print("      hurt most by: ", ", ".join(top.slice(0, 9).map(func(k: String) -> String: return "%s %.0f" % [k, source[k] / n])))
	get_tree().quit()
