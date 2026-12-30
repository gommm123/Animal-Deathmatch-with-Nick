extends "res://tests/suite.gd"
## Phase 3: damage comes from real contact, scaled by real force.


func test_damage_scales_with_force() -> void:
	var t := Tuning.new()
	var spec := AnimalRegistry.get_spec(&"gorilla").find_part(&"chest")
	var clean := InjuryState.new()
	var slow := DamageModel.impact_force(6.0, 20.0, 350.0)
	var fast := DamageModel.impact_force(6.0, 20.0, 1400.0)
	check(is_equal_approx(fast, slow * 4.0), "force follows closing speed")
	check(DamageModel.impact_force(9.0, 20.0, 700.0) > DamageModel.impact_force(3.0, 20.0, 700.0), "force follows attacking mass")
	check(DamageModel.blunt_damage(fast, spec, clean, t) > DamageModel.blunt_damage(slow, spec, clean, t) * 4.0, "a full swing hurts far more than a tap")
	check(DamageModel.blunt_damage(t.min_impact_force * 0.9, spec, clean, t) == 0.0, "a nudge does nothing")
	var hurt := InjuryState.new()
	hurt.trauma = 60.0
	check(DamageModel.blunt_damage(fast, spec, hurt, t) > DamageModel.blunt_damage(fast, spec, clean, t), "existing injuries make new hits worse")
	var arm := AnimalRegistry.get_spec(&"bear").find_part(&"forearm_r")
	check(DamageModel.fracture_from(arm.bone * 1.1, arm, clean, t) == InjuryState.Fracture.BROKEN, "enough force breaks an arm")
	check(DamageModel.fracture_from(arm.bone * 0.8, arm, clean, t) == InjuryState.Fracture.NONE, "less force does not")
	check(DamageModel.fracture_from(arm.bone * 0.8, arm, hurt, t) == InjuryState.Fracture.BROKEN, "but it breaks an already battered arm")


func _swipe(a: Animal, side: String) -> void:
	await hold(a, [StringName("shoulder_%s_up" % side), StringName("elbow_%s_up" % side), &"torso_up", &"walk_right"], 0.42)
	await hold(a, [StringName("shoulder_%s_down" % side), StringName("elbow_%s_down" % side), &"walk_right"], 0.45)
	await secs(0.35)


func test_bear_scratches_bleed() -> void:
	for side: String in ["l", "r"]:
		var s: Dictionary = await pair(&"bear", &"gorilla", 6)
		for i in 6:
			await _swipe(s.a, side)
		var cut: Array = s.hits.filter(func(r: HitResult) -> bool: return r.kind == &"slash" and r.attacker == s.a and r.attacker_part.spec.side == StringName(side))
		check(cut.size() > 0, "bear %s claw scratches (%d)" % [side, cut.size()])
		if cut.size() > 0:
			var inj: InjuryState = cut[0].victim_part.injury
			check(inj.bleeding > 0.0 and inj.cuts > 0.0, "the scratch bleeds")
			check(inj.wounds.any(func(w: Dictionary) -> bool: return w.kind == &"scratch"), "the scratch is visible")
		var before: float = s.b.health.blood
		await secs(1.0)
		check(s.b.health.blood < before, "blood keeps draining")
		s.world.free()


func test_gorilla_never_scratches() -> void:
	var s: Dictionary = await pair(&"gorilla", &"bear", 6)
	for i in 5:
		await _swipe(s.a, "r")
	check(not s.hits.any(func(r: HitResult) -> bool: return r.kind == &"slash" and r.attacker == s.a), "gorilla hits are never scratches")
	check(s.hits.any(func(r: HitResult) -> bool: return r.kind == &"blunt" and r.attacker == s.a), "they are blunt")
	s.world.free()


func _overhand(a: Animal) -> void:
	await hold(a, [&"torso_up", &"shoulder_r_up", &"shoulder_l_up", &"walk_right"], 0.75)
	await hold(a, [&"torso_down", &"shoulder_r_down", &"shoulder_l_down", &"elbow_r_down", &"elbow_l_down", &"walk_right"], 0.5)
	await secs(0.5)


func test_gorilla_overhands_break_bones() -> void:
	var fractures := 0
	var overhands := 0
	var best := 0.0
	for gap: float in [5.0, 60.0, 120.0]:
		var s: Dictionary = await pair(&"gorilla", &"bear", gap)
		for i in 5:
			await _overhand(s.a)
			if s.b.health.dead:
				break
		for r: HitResult in s.hits:
			if r.attacker == s.a:
				overhands += int(r.overhand)
				best = maxf(best, r.force)
				fractures += int(r.fracture != InjuryState.Fracture.NONE)
		s.world.free()
	check(overhands > 0, "overhead swings land as overhand smashes (%d, hardest %.1f)" % [overhands, best])
	check(fractures > 0, "and fracture bones (%d)" % fractures)


## A half-hearted paw against a full two-fisted smash, on a target that cannot
## flinch, from the same distances.
func test_strong_swing_beats_weak_one() -> void:
	var force := {}
	for committed: bool in [false, true]:
		var total := 0.0
		var up: Array = [&"torso_up", &"shoulder_r_up", &"shoulder_l_up"] if committed else [&"shoulder_r_up"]
		var down: Array = [&"torso_down", &"shoulder_r_down", &"shoulder_l_down", &"elbow_r_down", &"elbow_l_down"] if committed else [&"shoulder_r_down"]
		for gap: float in [-30.0, -15.0, 0.0, 15.0]:
			var s: Dictionary = await pair(&"gorilla", &"bear", 220.0)
			await hold(s.a, up, 1.0 if committed else 0.16)
			var slide := (CpuSenses.measure_gap(s.a, s.b) - gap) * 0.01
			for p: BodyPart in s.b.part_list:
				p.freeze = true
				p.global_position.x -= slide
			s.hits.clear()
			await hold(s.a, down, 0.55)
			var best := 0.0
			for r: HitResult in s.hits:
				if r.attacker == s.a and r.attacker_part.spec.group == &"arm" and r.kind == &"blunt":
					best = maxf(best, r.force)
			total += best / 4.0
			s.world.free()
		force[committed] = total
	check(force[true] > maxf(force[false], 1.0) * 1.8, "committed smash %.1f vs half-hearted paw %.1f" % [force[true], force[false]])


func test_misses_are_misses() -> void:
	for id in AnimalRegistry.ORDER:
		var s: Dictionary = await pair(id, AnimalRegistry.other(id), 500)
		await _swipe(s.a, "r")
		await hold(s.a, [&"jaw_open"], 0.4)
		await secs(0.4)
		check(not s.hits.any(func(r: HitResult) -> bool: return r.attacker == s.a) and s.b.part_list.all(func(p: BodyPart) -> bool: return p.injury.total() == 0.0), "%s swinging at air hurts nobody" % id)
		check(s.misses.size() >= 2, "%s swing and bite both register as misses (%d)" % [id, s.misses.size()])
		s.world.free()


func test_both_can_bite() -> void:
	for id in AnimalRegistry.ORDER:
		var landed: HitResult = null
		var held := false
		for gap: float in [5.0, 25.0, 50.0]:
			# A tall biter gets a tall target; reaching down to a crocodile is a neck job.
			var s: Dictionary = await pair(id, &"bear" if id != &"bear" else &"gorilla", gap)
			for i in 3:
				await hold(s.a, [&"jaw_open", &"walk_right"], 0.5)
				await secs(0.06)
				held = held or s.a.bite.gripped != null
				await secs(0.5)
			for r: HitResult in s.hits:
				if r.kind == &"bite" and r.attacker == s.a:
					landed = r
			s.world.free()
			if landed:
				break
		check(landed != null, "%s bites when the jaw closes on flesh" % id)
		check(landed != null and landed.damage > 3.0 and landed.bled, "%s bite does real, bleeding damage" % id)


func test_bite_needs_an_open_then_closed_jaw() -> void:
	var s: Dictionary = await pair(&"bear", &"gorilla", 10)
	await hold(s.a, [&"walk_right"], 1.0)
	check(not s.hits.any(func(r: HitResult) -> bool: return r.kind == &"bite"), "a shut mouth never bites")
	await hold(s.a, [&"jaw_open"], 1.0)
	check(not s.hits.any(func(r: HitResult) -> bool: return r.kind == &"bite"), "an open one does not either, until it closes")
	s.world.free()


func test_hits_push_and_unbalance() -> void:
	var s: Dictionary = await pair(&"gorilla", &"bear", 6)
	var low := 1.0
	for i in 3:
		s.a.commands = {&"torso_up": 1.0, &"shoulder_r_up": 1.0, &"walk_right": 1.0}
		await secs(0.5)
		s.a.commands = {&"torso_down": 1.0, &"shoulder_r_down": 1.0}
		for f in 120:
			await get_tree().physics_frame
			low = minf(low, s.b.balance.footing)
	check(low < 0.9, "taking hits costs footing (down to %.2f)" % low)
	s.world.free()


## Regression: player 1's claws used to cancel player 2's when paws met.
func test_neither_side_is_favoured() -> void:
	var dealt := [0.0, 0.0]
	for air: float in [6.0, 20.0, 34.0]:
		var s: Dictionary = await pair(&"bear", &"bear", air)
		for i in 4:
			for phase: Array in [[[&"shoulder_r_up", &"elbow_r_up", &"torso_up"], 0.42], [[&"shoulder_r_down", &"elbow_r_down"], 0.45]]:
				s.a.commands = {&"walk_right": 1.0}
				s.b.commands = {&"walk_left": 1.0}
				for k: StringName in phase[0]:
					s.a.commands[k] = 1.0
					s.b.commands[k] = 1.0
				await secs(phase[1])
			s.a.commands.clear()
			s.b.commands.clear()
			await secs(0.3)
		for r: HitResult in s.hits:
			if r.kind == &"slash":
				dealt[r.attacker.player_index] += r.damage
		s.world.free()
	check(dealt[0] > 0.0 and dealt[1] > 0.0 and absf(dealt[0] - dealt[1]) < maxf(dealt[0], dealt[1]) * 0.35, "identical bears making identical swipes cut each other equally (%.0f vs %.0f)" % dealt)
