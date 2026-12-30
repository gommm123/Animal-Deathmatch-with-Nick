extends "res://tests/suite.gd"
## Watch a CPU think. args: <a> <b> <seconds>
func run(args: PackedStringArray) -> void:
	var s: Dictionary = await pair(StringName(args[0]), StringName(args[1]), 200.0)
	var ds: Array[AIDriver] = []
	for an: Animal in [s.a, s.b]:
		var d := AIDriver.new()
		d.difficulty = 2 - an.player_index
		d.animal = an
		d.seed_rng(5 + an.player_index)
		d.watch(s.combat)
		s.world.add_child(d)
		ds.append(d)
	var used := {}
	for i in int(float(args[2]) * 4):
		if s.a.health.dead or s.b.health.dead:
			break
		for k in 60:
			await get_tree().physics_frame
			var r := ds[0].runner
			if not r.done:
				used[r.move_name] = int(used.get(r.move_name, 0)) + 1
		if i % 4 == 0 and args.size() > 3:
			var d := ds[0]
			print("t%4.1f gap %4.0f y %4.0f/%4.0f move %-12s strike %s t %.2f rest %.2f dodge %.2f threat %.2f open %s grip %s down %s/%s face %d/%d learned %s" % [i * 0.25, d.senses.gap, s.a.torso_center().y, s.b.torso_center().y, d.runner.move_name, d.runner.striking, d.runner.t, d._rest, d._dodge, d.senses.threat, d.senses.foe_open, s.a.bite.gripped != null, not s.a.balance.is_standing(), not s.b.balance.is_standing(), s.a.facing, s.b.facing, d.learned])
	var tally := {}
	for r: HitResult in s.hits:
		var k := "%s %s" % ["A" if r.attacker == s.a else "B", r.kind]
		tally[k] = int(tally.get(k, 0)) + 1
	var act := {}
	for an: Animal in [s.a, s.b]:
		act[an.name] = "blood %.0f down %s" % [an.health.blood, not an.balance.is_standing()]
	print(ds[0].stats, act)
	print(tally, " misses ", s.misses.size(), " time in moves ", used)
	get_tree().quit()
