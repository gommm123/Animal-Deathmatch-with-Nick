extends "res://tests/suite.gd"
## What does each CPU move do from each distance? args: <animal> <foe> [move filter]
func run(args: PackedStringArray) -> void:
	var id := StringName(args[0])
	var foe := StringName(args[1])
	var tac := AIDriver.tactics_for(id)
	for m: StringName in tac.moves:
		if args.size() > 2 and not String(m).contains(args[2]):
			continue
		var row := "%-14s" % m
		for gap: float in [-40.0, 0.0, 40.0, 90.0, 150.0, 220.0]:
			var s: Dictionary = await pair(id, foe, 260.0)
			var a: Animal = s.a
			var b: Animal = s.b
			var shift := CpuSenses.measure_gap(a, b) - gap
			for p in b.part_list:
				p.global_position.x -= shift * 0.01
			await secs(0.1)
			s.hits.clear()
			var runner := MoveRunner.new()
			runner.begin(m, tac.moves[m])
			var fell := 0
			var foot := 1.0
			var took := 0.0
			for f in 260:
				a.commands.clear()
				runner.step(1.0 / 120.0, a, true)
				await get_tree().physics_frame
				if not b.balance.is_standing(): fell = 1
				foot = minf(foot, b.balance.footing)
				if runner.done and f > 150: break
			var dmg := 0.0
			var kinds := {}
			for r: HitResult in s.hits:
				if r.attacker == a:
					dmg += r.damage
					kinds[String(r.kind)[0]] = true
			row += "|%4d:%4.0f%-3s f%.1f%s" % [gap, dmg, "".join(PackedStringArray(kinds.keys())), foot, "!" if fell else " "]
			s.world.free()
		print(row)
	get_tree().quit()
