extends "res://tests/scenario.gd"
## Injuries are only real if the body can no longer do what it did. Every rule
## here is checked on all four animals, through the physics.


func run(args: PackedStringArray) -> void: # The suite's runner, not the report's.
	await _run_suite(args)


func fine(_a: Animal) -> void:
	pass


func test_neck_break_drops_the_head() -> void:
	for id in AnimalRegistry.ORDER:
		var well := await head(id, fine)
		var broke := await head(id, func(a: Animal) -> void: hurt(a, &"neck", false, BROKEN))
		var gone := await head(id, func(a: Animal) -> void: hurt(a, &"neck", false, SHATTERED))
		check(broke.rest < well.rest - 20.0, "%s: a broken neck hangs (%.0f cm lower)" % [id, well.rest - broke.rest])
		check(broke.lift < maxf(well.lift * 0.45, 12.0), "%s: and barely answers (%.0f cm of lift, was %.0f)" % [id, broke.lift, well.lift])
		check(gone.lift < maxf(well.lift * 0.3, 9.0), "%s: shattered, it does not answer at all (%.0f cm)" % [id, gone.lift])


func test_one_foot_spoils_walking() -> void:
	for id in AnimalRegistry.ORDER:
		var well := await walk(id, fine)
		var bad := await walk(id, func(a: Animal) -> void: hurt(a, &"shin_r", true, SHATTERED))
		check(bad.cm < well.cm * 0.85, "%s: walks %.0f cm on a ruined foot, not %.0f" % [id, bad.cm, well.cm])
		check(bad.cm > 30.0, "%s: but can still try" % id)
		check(bad.falls > 0 or bad.lean > well.lean + 1.0, "%s: lurching (%.0f deg) or falling (%d)" % [id, bad.lean, bad.falls])


func test_two_feet_make_standing_a_struggle() -> void:
	var both := func(a: Animal) -> void:
		hurt(a, &"shin_r", true, SHATTERED)
		hurt(a, &"shin_l", true, SHATTERED)
	for id in AnimalRegistry.ORDER:
		var well := await walk(id, fine, 5.0)
		var bad := await walk(id, both, 5.0)
		check(bad.falls >= 1 and bad.up < 75.0, "%s: down %d times in 5 s, up %.0f%% of it" % [id, bad.falls, bad.up])
		check(bad.cm < well.cm * 0.45, "%s: gets %.0f cm instead of %.0f" % [id, bad.cm, well.cm])


func test_bites_ruin_an_arm_by_stages() -> void:
	for id in AnimalRegistry.ORDER:
		var s: Dictionary = await pair(id, &"bear" if id != &"bear" else &"gorilla", 120)
		var a: Animal = s.a
		var arm := a.part(&"forearm_r")
		var m: JointMotor = a.motors[&"forearm_r"]
		var last := 1.0
		var steady := true
		var seen := {}
		for i in 14:
			s.combat._on_bite(arm, arm.to_global(arm.spec.ankle() * 0.5), 5.0, s.b)
			m.diagnose()
			steady = steady and m.hold <= last + 0.001
			last = m.hold
			seen[arm.injury.main().stage()] = true
		check(steady and last < 0.25, "%s: each bite leaves the arm weaker, down to %.0f%%" % [id, last * 100.0])
		check(seen.size() >= 3 and seen.has(ZoneInjury.Stage.CRITICAL), "%s: passing through %d stages" % [id, seen.size()])
		check(arm.injury.main().flesh > 40.0 and arm.injury.joint().flesh == 0.0, "%s: flesh is gone from the forearm and not the paw" % id)
		(a.motors[&"forearm_l"] as JointMotor).diagnose()
		check((a.motors[&"forearm_l"] as JointMotor).hold > 0.99, "%s: the other arm is untouched" % id)
		s.world.free()


func test_shoulder_spoils_punch_and_grip() -> void:
	for id in AnimalRegistry.ORDER:
		var well := await swing(id, fine)
		var bad := await swing(id, func(a: Animal) -> void: hurt(a, &"upper_arm_r", true, BROKEN))
		var other := await swing(id, func(a: Animal) -> void: hurt(a, &"upper_arm_l", true, BROKEN))
		check(bad.raise < well.raise * 0.65 and bad.speed < well.speed * 0.8, "%s: broken shoulder lifts %.0f deg not %.0f, swings %.0f m/s not %.0f" % [id, bad.raise, well.raise, bad.speed, well.speed])
		check(other.raise > well.raise * 0.95, "%s: breaking the other one changes nothing here" % id)
		var a: Animal = await solo(id)
		var grip := a.paws.strength_of(&"r")
		hurt(a, &"forearm_r", true, BROKEN)
		check(a.paws.strength_of(&"r") < grip * 0.4 and a.paws.strength_of(&"l") > grip * 0.99, "%s: a broken paw cannot hold on" % id)
		done(a)


func test_leg_spoils_walk_and_leap() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		var before := a.health.leg_support()
		hurt(a, &"thigh_l", false, BROKEN)
		await secs(0.1)
		check(a.health.leg_support() < before * 0.75, "%s: a broken thigh leaves %.0f%% of its footing" % [id, a.health.leg_support() * 100.0])
		check(a.health.bearing(&"leg", &"r") > 0.99 and a.health.bearing(&"arm", &"l") > 0.99, "%s: the other limbs still carry" % id)
		done(a)


func test_kinds_of_injury_differ() -> void:
	var z := func(f: Dictionary) -> ZoneInjury:
		var q := ZoneInjury.new(&"x", "X")
		for k: String in f:
			q.set(k, f[k])
		return q
	var cut: ZoneInjury = z.call({"cuts": 60.0})
	var bite: ZoneInjury = z.call({"flesh": 60.0})
	var knock: ZoneInjury = z.call({"trauma": 60.0})
	var snap: ZoneInjury = z.call({"fracture": BROKEN})
	check(cut.pace() < bite.pace() + 0.05 and cut.force() > 0.85, "a slash slows it more than it weakens it")
	check(bite.force() < 0.6 and bite.shake() > cut.shake() + 0.2, "a bite takes strength and leaves it shaking")
	check(knock.reach() < cut.reach() and knock.laxity() == 0.0, "a bruise stiffens the joint")
	check(snap.laxity() > 0.4 and snap.force() < 0.35, "a break makes it loose and useless")


func test_bones_go_at_once_or_little_by_little() -> void:
	var s: Dictionary = await pair(&"gorilla", &"tiger", 120)
	var arm: BodyPart = s.b.part(&"upper_arm_l")
	var spec := arm.spec
	check(DamageModel.fracture_from(spec.bone * 1.3, spec, arm.injury, s.combat.tuning, arm.injury.main()) == InjuryState.Fracture.BROKEN, "one great blow breaks it")
	var r := HitResult.new()
	r.victim = s.b
	r.victim_part = arm
	r.zone = arm.injury.main()
	var n := 0
	while r.fracture == InjuryState.Fracture.NONE and n < 60:
		s.combat._strain_bone(r, spec.bone * 0.55)
		n += 1
	check(n > 2 and n < 20, "and so do %d lesser ones" % n)
	s.world.free()


func test_regions_and_combinations() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		var names := {}
		for p in a.part_list:
			for z in p.injury.zones:
				names[z.label] = true
		var want := ["LEFT SHOULDER", "RIGHT SHOULDER", "LEFT UPPER ARM", "RIGHT LOWER ARM", "LEFT PAW", "RIGHT HIP", "LEFT UPPER LEG", "RIGHT LOWER LEG", "LEFT FOOT", "RIGHT FOOT"]
		check(want.all(func(w: String) -> bool: return names.has(w)), "%s has %d separate regions" % [id, names.size()])
		var shin := a.part(&"shin_l")
		check(shin.zone_at(shin.tip()).id == &"foot" and shin.zone_at(shin.global_position).id == &"lower_leg", "%s: foot and shin are told apart" % id)
		hurt(a, &"neck", false, BROKEN)
		hurt(a, &"shin_l", true, BROKEN)
		hurt(a, &"forearm_r", false, NONE, 70.0)
		await secs(0.2)
		var hurt_ones := []
		for m: StringName in a.motors:
			if (a.motors[m] as JointMotor).hold < 0.97:
				hurt_ones.append(String(m))
		hurt_ones.sort()
		check(hurt_ones == ["forearm_r", "head", "neck", "shin_l", "upper_arm_r"], "%s: three injuries weaken only what they touch %s" % [id, hurt_ones])
		done(a)


func test_a_wreck_stays_in_one_piece() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		for p in a.part_list:
			for z in p.injury.zones:
				z.fracture = InjuryState.Fracture.SHATTERED
				z.flesh = 60.0
		var gap := 0.0
		var fast := 0.0
		var sound := true
		var keys := JointActions.JOINTS.keys()
		for i in 720:
			if i % 20 == 0:
				a.commands = {keys[(i / 20 * 7) % keys.size()]: 1.0, keys[(i / 20 * 3 + 1) % keys.size()]: 1.0, &"walk_right": 1.0}
			await get_tree().physics_frame
			gap = maxf(gap, a.max_separation())
			for p in a.part_list:
				sound = sound and p.global_position.is_finite()
				fast = maxf(fast, p.linear_velocity.length())
		check(sound and gap < 0.12 and fast < 16.0, "%s: every bone gone, still whole (joints %.0f mm apart, %.0f m/s)" % [id, gap * 1000.0, fast])
		done(a)
