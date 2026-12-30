extends "res://tests/suite.gd"
## Phase 1 in 3D: articulated bodies, independent joints, balance, walking,
## circling, falling. Filter with a word from a test's name.


func test_bodies_and_joints() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		var expected: int = {&"bear": 13, &"gorilla": 13, &"tiger": 16, &"crocodile": 18}[id]
		check(a.part_list.size() == expected and a.motors.size() == expected - 1, "%s: %d rigid bodies, %d motorised joints" % [id, expected, expected - 1])
		check(a.max_separation() < 0.005, "%s joints are tight at rest (%.1f mm)" % [id, a.max_separation() * 1000])
		done(a)


func test_every_joint_answers_its_own_keys() -> void:
	for id in AnimalRegistry.ORDER:
		var weak: Array = []
		var world := Bench.arena(get_tree().root)
		var i := 0
		var crowd := {}
		# One animal per action, all tested at once on the same floor.
		for action: StringName in JointActions.JOINTS:
			var a := Bench.animal(world, id, 0, 0.0)
			for p in a.part_list:
				p.global_position += Vector3((i % 5) * 9.0 - 18.0, 0, (i / 5) * 6.0 - 12.0)
				p.collision_mask = 1
			crowd[action] = a
			i += 1
		await secs(0.6)
		var before := {}
		var moved := {}
		for action: StringName in crowd:
			before[action] = crowd[action].motors[JointActions.JOINTS[action][0]].angle()
			moved[action] = 0.0
			crowd[action].commands[action] = 1.0
		for t in 70:
			await get_tree().physics_frame
			for action: StringName in crowd:
				moved[action] = maxf(moved[action], (crowd[action].motors[JointActions.JOINTS[action][0]].angle() - before[action]) * float(JointActions.JOINTS[action][1]))
		for action: StringName in crowd:
			var driven := 0
			for k: StringName in crowd[action].motors:
				driven += int((crowd[action].motors[k] as JointMotor).driven)
			if moved[action] < 0.1 or driven != 1:
				weak.append("%s %.2f rad, %d driven" % [action, moved[action], driven])
		check(weak.is_empty(), "%s: all %d joint actions move exactly their own joint %s" % [id, crowd.size(), weak])
		world.free()


func test_torso_rears_and_leans() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		await hold(a, [&"torso_up"], 1.0)
		var up := rad_to_deg(a.balance.trunk_angles(a.trunk()[0]).x)
		await secs(1.8)
		var level := rad_to_deg(a.balance.trunk_angles(a.trunk()[0]).x)
		await hold(a, [&"torso_down"], 0.6)
		var down := rad_to_deg(a.balance.trunk_angles(a.trunk()[0]).x)
		check(up < a.spec.rear_up_deg * 0.5 and down > level + a.spec.lean_down_deg * 0.2, "%s torso rears (%.0f deg) and leans (%.0f deg)" % [id, up, down])
		done(a)


func test_walks_and_circles() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		var p := a.torso_center()
		await hold(a, [&"walk_right"], 2.0)
		var fwd := a.torso_center().x - p.x
		await secs(0.5)
		p = a.torso_center()
		await hold(a, [&"walk_left"], 2.0)
		var back := p.x - a.torso_center().x
		await secs(0.4)
		p = a.torso_center()
		await hold(a, [&"step_in"], 1.5)
		var deep := p.z - a.torso_center().z
		await secs(0.4)
		p = a.torso_center()
		await hold(a, [&"step_out"], 1.5)
		var out := a.torso_center().z - p.z
		check(fwd > 1.4 and back > 0.6, "%s walks forward %.1f m and back %.1f m" % [id, fwd, back])
		check(deep > 0.7 and out > 0.7, "%s sidesteps %.1f m into the screen and %.1f m out" % [id, deep, out])
		check(a.balance.is_standing(), "and stays up")
		done(a)


func test_circling_keeps_facing_the_enemy() -> void:
	for id in AnimalRegistry.ORDER:
		var s: Dictionary = await pair(id, AnimalRegistry.other(id), 120.0)
		s.combat.active = false
		s.a.commands = {&"step_in": 1.0}
		await secs(4.0)
		var swung := rad_to_deg(absf(atan2(s.a.torso_center().z - s.b.torso_center().z, s.b.torso_center().x - s.a.torso_center().x)))
		var off := rad_to_deg((-s.a.trunk()[-1].global_basis.z).slide(Vector3.UP).normalized().angle_to(s.a.toward_opponent()))
		check(swung > 14.0 and off < 32.0, "%s orbits %.0f deg round its opponent, still facing it (%.0f deg off)" % [id, swung, off])
		s.world.free()


func test_falls_every_way_and_recovers() -> void:
	for id in AnimalRegistry.ORDER:
		for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK]:
			var a: Animal = await solo(id)
			var fell := [false]
			a.fell.connect(func() -> void: fell[0] = true)
			a.balance.shake(20.0 if id != &"crocodile" else 45.0) # Built not to tip.
			a.trunk()[-1].apply_central_impulse((dir * 230.0 + Vector3.UP * 130.0))
			await secs(0.6)
			var t := 0.0
			while not a.balance.is_standing() and t < 9.0:
				await secs(0.1)
				t += 0.1
			check(fell[0] and a.balance.is_standing(), "%s knocked %s, back up in %.1f s" % [id, {Vector3.LEFT: "backward", Vector3.RIGHT: "forward", Vector3.BACK: "sideways"}[dir], t])
			done(a)


func test_recovers_from_upside_down() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		a.balance.knock_down()
		var c := a.center_of_mass()
		var axis := a.forward()
		for p in a.part_list: # Laid on its back.
			p.global_transform = Transform3D(Basis(axis, PI), c + Vector3.UP * 0.5) * Transform3D(Basis.IDENTITY, -c) * p.global_transform
		await secs(0.5)
		var t := 0.0
		while not a.balance.is_standing() and t < 10.0:
			await secs(0.1)
			t += 0.1
		check(a.balance.is_standing(), "%s gets up off its back (%.1f s)" % [id, t])
		check(a.max_separation() < 0.02, "in one piece")
		done(a)


## The check the 2D game never had: real fights, watching every single tick
## for parts that jump, joints that open and bodies that leave the arena.
func _autopsy(id: StringName, foe: StringName, seed_value: int, length: float) -> void:
	var s: Dictionary = await pair(id, foe, 180.0)
	for an: Animal in [s.a, s.b]:
		var d := AIDriver.new()
		d.difficulty = 2
		d.animal = an
		d.seed_rng(seed_value + an.player_index)
		d.watch(s.combat)
		s.world.add_child(d)
	var last := {}
	var jump := 0.0
	var gap := 0.0
	var gap_at := ""
	var high := 0.0
	var low := 9.0
	var n := 0
	while n < int(length * 120.0) and not s.a.health.dead and not s.b.health.dead:
		await get_tree().physics_frame
		n += 1
		for an: Animal in [s.a, s.b]:
			for p in an.part_list:
				if last.has(p):
					jump = maxf(jump, p.global_position.distance_to(last[p]))
				last[p] = p.global_position
				low = minf(low, p.global_position.y)
			for k: StringName in an.motors:
				var g: float = an.motors[k].separation()
				if g > gap:
					gap = g
					gap_at = "%s %s" % [an.spec.id, k]
			high = maxf(high, an.center_of_mass().y)
	check(jump < 0.24, "%s vs %s, %.0f s of fighting: no part ever jumps (worst step %.0f cm)" % [id, foe, n / 120.0, jump * 100.0])
	check(gap < 0.06, "no joint ever comes apart (worst %.0f mm, %s)" % [gap * 1000.0, gap_at])
	check(high < 4.5 and low > -0.25, "nobody is flung into orbit or through the floor (%.1f m high, %.2f m low)" % [high, low])
	s.world.free()


func test_real_fights_crocodile_stays_whole() -> void:
	await _autopsy(&"crocodile", &"bear", 5, 22.0)
	await _autopsy(&"crocodile", &"tiger", 11, 22.0)


func test_real_fights_crocodile_mirror_stays_whole() -> void:
	await _autopsy(&"crocodile", &"crocodile", 3, 22.0)
	await _autopsy(&"crocodile", &"gorilla", 21, 22.0)


func test_real_fights_others_stay_whole() -> void:
	await _autopsy(&"tiger", &"gorilla", 7, 20.0)
	await _autopsy(&"bear", &"gorilla", 9, 20.0)


func test_animals_differ() -> void:
	var b := AnimalRegistry.get_spec(&"bear")
	var g := AnimalRegistry.get_spec(&"gorilla")
	check(g.find_part(&"chest").mass / g.total_mass() > b.find_part(&"chest").mass / b.total_mass() + 0.03, "gorilla carries more of its weight up top")
	check(g.find_part(&"upper_arm_r").torque > b.find_part(&"upper_arm_r").torque, "gorilla shoulders are stronger")
	check(b.claw_power > 0.0 and g.claw_power == 0.0, "only the clawed animals have claws")
