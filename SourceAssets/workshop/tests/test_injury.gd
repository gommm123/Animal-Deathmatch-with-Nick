extends "res://tests/suite.gd"
## Phase 4: injuries change what the body can physically do, and can end it.


func _raise(id: StringName, setup_injury: Callable) -> Dictionary:
	var a: Animal = await solo(id)
	setup_injury.call(a)
	var m: JointMotor = a.motors[&"upper_arm_r"]
	a.commands[&"shoulder_r_up"] = 1.0
	var best := 0.0
	var fastest := 0.0
	for i in 200:
		await get_tree().physics_frame
		best = minf(best, m.angle())
		fastest = maxf(fastest, -m.velocity())
	done(a)
	return {"angle": -rad_to_deg(best), "speed": fastest}


func test_broken_arm_cannot_swing() -> void:
	for id in AnimalRegistry.ORDER:
		var fine: Dictionary = await _raise(id, func(_a: Animal) -> void: pass)
		var broken: Dictionary = await _raise(id, func(a: Animal) -> void:
			a.part(&"upper_arm_r").injury.fracture = InjuryState.Fracture.BROKEN)
		var ruined: Dictionary = await _raise(id, func(a: Animal) -> void:
			a.part(&"upper_arm_r").injury.fracture = InjuryState.Fracture.SHATTERED)
		check(broken.angle < fine.angle * 0.75, "%s broken arm raises %.0f deg instead of %.0f" % [id, broken.angle, fine.angle])
		check(broken.speed < fine.speed * 0.8, "%s broken arm is slower" % id)
		check(ruined.angle < broken.angle * 0.8, "%s shattered arm barely lifts (%.0f deg)" % [id, ruined.angle])


func test_cut_arm_is_weaker_and_slower() -> void:
	var fine: Dictionary = await _raise(&"gorilla", func(_a: Animal) -> void: pass)
	var cut: Dictionary = await _raise(&"gorilla", func(a: Animal) -> void: a.part(&"upper_arm_r").injury.cuts = 70.0)
	check(cut.speed < fine.speed * 0.9 and cut.angle < fine.angle, "slashed arm: %.1f rad/s vs %.1f, %.0f deg vs %.0f" % [cut.speed, fine.speed, cut.angle, fine.angle])


func test_broken_legs_ruin_walking() -> void:
	for id in AnimalRegistry.ORDER:
		var dist := []
		for broken in [false, true]:
			var a: Animal = await solo(id)
			if broken:
				for p: StringName in [&"thigh_r", &"shin_l"]:
					a.part(p).injury.fracture = InjuryState.Fracture.BROKEN
			var x := along(a)
			await hold(a, [&"walk_right"], 2.5)
			dist.append(along(a) - x)
			if broken:
				await secs(2.0)
				check(a.balance.footing < 0.8, "%s with broken legs has poor footing (%.2f)" % [id, a.balance.footing])
			done(a)
		check(dist[1] < dist[0] * 0.65, "%s walks %.0f cm on broken legs instead of %.0f" % [id, dist[1], dist[0]])


func test_blood_loss_weakens_then_kills() -> void:
	var a: Animal = await solo(&"gorilla")
	var full := a.health.muscle()
	a.health.blood = a.spec.blood * 0.25
	check(a.health.muscle() < full * 0.75, "low blood saps every muscle")
	a.part(&"chest").injury.bleeding = 60.0
	await secs(1.0)
	check(a.health.dead and a.health.cause == &"bled_out", "bleeding out is fatal")
	done(a)


func test_concussion_disorients() -> void:
	var sway := []
	for c: float in [0.0, 1.2]:
		var a: Animal = await solo(&"bear")
		a.health.concussion = c
		var total := 0.0
		for i in 480:
			await get_tree().physics_frame
			total += absf(a.motors[&"upper_arm_r"].angle()) + absf(a.balance.tilt_error())
		sway.append(total / 480.0)
		done(a)
	check(sway[1] > sway[0] * 2.0, "a concussed bear sways (%.3f vs %.3f)" % [sway[1], sway[0]])


func test_knockouts_escalate() -> void:
	var a: Animal = await solo(&"bear")
	a.health.rattle_brain(22.0)
	check(not a.health.is_conscious() and not a.health.dead, "a huge head hit knocks it out")
	a.commands = {&"shoulder_r_up": 1.0}
	await secs(0.5)
	check(a.motors[&"upper_arm_r"].power == 0.0, "an unconscious body is limp")
	var first := a.health.ko_length
	await secs(first + 0.2)
	check(a.health.is_conscious(), "it wakes up after %.1f s" % first)
	a.commands.clear()
	a.health.rattle_brain(30.0)
	check(a.health.ko_length > first, "the next knockout lasts longer (%.1f s)" % a.health.ko_length)
	a.health.rattle_brain(30.0)
	a.health.ko_length = 99.0
	await secs(a.tuning.knockout_count + 0.2)
	check(a.health.dead and a.health.cause == &"knockout", "missing the count is a complete knockout")
	done(a)


func test_fatal_and_crippling_injuries() -> void:
	var a: Animal = await solo(&"gorilla")
	a.part(&"chest").injury.trauma = 100.0
	a.health.check_fatal(a.part(&"chest"))
	check(a.health.dead and "CHEST" in a.health.cause_text(), "a destroyed chest is fatal: " + a.health.cause_text())
	done(a)
	a = await solo(&"gorilla")
	a.part(&"forearm_l").injury.trauma = 100.0
	a.health.check_fatal(a.part(&"forearm_l"))
	check(not a.health.dead, "a destroyed forearm is not")
	for p: StringName in [&"forearm_l", &"upper_arm_r", &"thigh_l", &"shin_r"]:
		a.part(p).injury.fracture = InjuryState.Fracture.BROKEN
	await secs(6.5)
	check(not a.health.dead, "four broken limbs leave it a while to struggle on")
	await secs(5.5)
	check(a.health.dead and a.health.cause == &"crippled", "and then end the fight")
	done(a)


func test_dead_animals_deal_nothing() -> void:
	var s: Dictionary = await pair(&"gorilla", &"bear", 6)
	s.a.health.die(&"fatal_injury")
	s.a.commands = {&"shoulder_r_up": 1.0, &"torso_up": 1.0}
	await secs(0.6)
	s.a.commands = {&"shoulder_r_down": 1.0}
	await secs(1.5)
	check(not s.hits.any(func(r: HitResult) -> bool: return r.attacker == s.a), "a defeated animal lands nothing")
	check(s.a.motors.values().all(func(m: JointMotor) -> bool: return m.power == 0.0), "and has no muscle left")
	s.world.free()


func test_turns_to_face_an_opponent_behind_it() -> void:
	for id in AnimalRegistry.ORDER:
		var s: Dictionary = await pair(id, AnimalRegistry.other(id), 200)
		s.combat.active = false
		var last := {}
		for p: BodyPart in s.a.part_list:
			last[p] = p.global_position
		for p: BodyPart in s.b.part_list:
			p.global_position.x -= 16.0
		var jump := 0.0
		var gap := 0.0
		for i in 240:
			await get_tree().physics_frame
			gap = maxf(gap, s.a.max_separation())
			for p: BodyPart in s.a.part_list:
				jump = maxf(jump, p.global_position.distance_to(last[p]))
				last[p] = p.global_position
		var off := rad_to_deg((-s.a.trunk()[-1].global_basis.z).slide(Vector3.UP).normalized().angle_to(s.a.toward_opponent()))
		check(off < 35.0, "%s turns round to face what is behind it (%.0f deg off)" % [id, off])
		check(jump < 0.2 and gap < 0.03, "by really turning: nothing jumps (%.0f cm) or comes apart (%.0f mm)" % [jump * 100.0, gap * 1000.0])
		s.world.free()
