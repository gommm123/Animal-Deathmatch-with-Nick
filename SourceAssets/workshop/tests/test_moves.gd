extends "res://tests/suite.gd"
## Every signature move, performed with the player's own keys, judged by what
## it physically does. Filter with: test_moves tiger | croc | shared


## Two animals with a set nose-to-nose gap.
func face(left: StringName, right: StringName, gap: float) -> Dictionary:
	var s: Dictionary = await pair(left, right, 260.0)
	var shift := CpuSenses.measure_gap(s.a, s.b) - gap
	for p: BodyPart in s.b.part_list:
		p.global_position.x -= shift * 0.01
	var pounces: Array = []
	s.combat.pounced.connect(func(a: Animal, _b: Animal, _p: Vector3, f: float) -> void: pounces.append([a, f]))
	s["pounces"] = pounces
	await secs(0.15)
	s.hits.clear()
	return s


func perform(s: Dictionary, move: StringName, after := 0.4) -> void:
	var tac := AIDriver.tactics_for(s.a.spec.id)
	var r := MoveRunner.new()
	r.begin(move, tac.moves[move])
	while not r.done:
		s.a.commands.clear()
		if s.a.bite.gripped:
			break
		r.step(1.0 / 120.0, s.a, true)
		await get_tree().physics_frame
	if s.a.bite.gripped == null:
		s.a.commands.clear()
		await secs(after)


func dealt(s: Dictionary, kind: StringName) -> int:
	return s.hits.filter(func(r: HitResult) -> bool: return r.kind == kind and r.attacker == s.a).size()


## Tries a move from several distances; returns the first scene where `ok` holds.
func attempt(left: StringName, right: StringName, gaps: Array, move: StringName, ok: Callable) -> Dictionary:
	for g: float in gaps:
		var s: Dictionary = await face(left, right, g)
		await perform(s, move)
		if ok.call(s):
			return s
		s.world.free()
	return {}


func clamp_on(foe: StringName) -> Dictionary:
	return await attempt(&"crocodile", foe, [60.0, 90.0, 30.0], &"snap_lunge", func(s: Dictionary) -> bool: return s.a.bite.gripped != null)


# --- Tiger -------------------------------------------------------------------

func test_tiger_body() -> void:
	var t := AnimalRegistry.get_spec(&"tiger")
	var b := AnimalRegistry.get_spec(&"bear")
	check(t.has_tail() and t.find_part(&"tail_3") != null, "tiger has an articulated tail")
	check(t.total_mass() < b.total_mass() * 0.85, "and is much lighter than the bear")
	check(t.blunt_power * t.find_part(&"forearm_r").mass < AnimalRegistry.get_spec(&"gorilla").blunt_power * AnimalRegistry.get_spec(&"gorilla").find_part(&"forearm_r").mass * 0.5, "with far less punch than the gorilla")
	var speeds := {}
	for id: StringName in [&"tiger", &"bear"]:
		var a: Animal = await solo(id)
		var x := along(a)
		await hold(a, [&"walk_right"], 1.5)
		speeds[id] = along(a) - x
		done(a)
	check(speeds[&"tiger"] > speeds[&"bear"] * 1.2, "tiger outruns the bear (%.0f vs %.0f cm)" % [speeds[&"tiger"], speeds[&"bear"]])


func test_tiger_tail_moves_and_balances() -> void:
	var a: Animal = await solo(&"tiger")
	var tip := a.part(&"tail_3")
	var y := -tip.global_position.y * 100.0
	await hold(a, [&"tail_up"], 0.5)
	var up := y + tip.global_position.y * 100.0
	await hold(a, [&"tail_down"], 0.6)
	check(up > 25.0 and -tip.global_position.y * 100.0 > y - up + 25.0, "tail swings up %.0f cm and back down" % up)
	done(a)


func test_tiger_crouch_loads_the_leap() -> void:
	var far := []
	for t: float in [0.12, 0.45]:
		var a: Animal = await solo(&"tiger")
		var x := along(a)
		await hold(a, [&"leap"], t)
		var high := 0.0
		for i in 240:
			await get_tree().physics_frame
			high = maxf(high, tall(a))
		far.append(along(a) - x)
		done(a)
	check(far[1] > far[0] * 1.3 and far[1] > 450.0, "a full crouch leaps %.0f cm, a tap %.0f" % [far[1], far[0]])


func test_tiger_predator_pounce() -> void:
	for foe: StringName in [&"bear", &"gorilla", &"crocodile"]:
		var s: Dictionary = await attempt(&"tiger", foe, [150.0, 220.0, 100.0], &"pounce", func(q: Dictionary) -> bool: return q.pounces.size() > 0)
		check(not s.is_empty(), "pounce reaches the %s" % foe)
		if not s.is_empty():
			check(s.pounces[0][1] > 6.0, "with real momentum (%.1f)" % s.pounces[0][1])
			s.world.free()
	var s2: Dictionary = await face(&"tiger", &"bear", 110.0)
	var fell := [false]
	s2.b.fell.connect(func() -> void: fell[0] = true)
	await perform(s2, &"pounce")
	check(fell[0] or s2.b.balance.footing < 0.5, "and bowls the bear over or nearly (footing %.2f)" % s2.b.balance.footing)
	s2.world.free()


func test_tiger_missed_pounce_is_punishable() -> void:
	var s: Dictionary = await face(&"tiger", &"bear", 1400.0)
	await hold(s.a, [&"leap"], 0.45)
	var stagger := 0.0
	for i in 300:
		await get_tree().physics_frame
		stagger = maxf(stagger, s.a.leap.stagger)
	check(stagger > 0.25, "a pounce that hits nothing staggers the tiger")
	s.world.free()


func test_tiger_raking_fury_either_paw() -> void:
	for side: String in ["r", "l"]:
		var s: Dictionary = await attempt(&"tiger", &"gorilla", [-20.0, -40.0, 0.0], StringName("rake_" + side), func(q: Dictionary) -> bool:
			return q.hits.any(func(r: HitResult) -> bool: return r.kind == &"slash" and r.attacker == q.a and r.attacker_part.spec.side == StringName(side)))
		check(not s.is_empty(), "%s paw rakes on its own and draws blood" % side)
		if not s.is_empty():
			s.world.free()
	var s3: Dictionary = await attempt(&"tiger", &"gorilla", [-30.0, -10.0, -50.0], &"fury", func(q: Dictionary) -> bool: return dealt(q, &"slash") >= 2)
	check(not s3.is_empty(), "alternating swipes land several cuts")
	if not s3.is_empty():
		s3.world.free()


func test_tiger_downward_rake() -> void:
	var s: Dictionary = await attempt(&"tiger", &"gorilla", [-30.0, 0.0, 30.0], &"downward_rake", func(q: Dictionary) -> bool:
		return q.hits.any(func(r: HitResult) -> bool: return r.kind == &"slash" and r.attacker == q.a and r.damage > 5.0))
	check(not s.is_empty(), "a raised paw brought down cuts deep")
	if not s.is_empty():
		s.world.free()


func test_tiger_leaping_maul() -> void:
	var s: Dictionary = await attempt(&"tiger", &"gorilla", [0.0, -25.0, 25.0, 60.0], &"leaping_maul", func(q: Dictionary) -> bool:
		return q.pounces.size() > 0 and q.hits.any(func(r: HitResult) -> bool: return r.attacker == q.a and not r.victim_part.is_limb()))
	check(not s.is_empty(), "leaping maul lands on the upper body")
	if not s.is_empty():
		s.world.free()


func test_tiger_pounce_and_pin() -> void:
	var held := {}
	for foe: StringName in [&"bear", &"gorilla"]:
		for thrash: bool in [false, true]:
			var s: Dictionary = await face(&"tiger", foe, -30.0)
			s.a.commands = {&"grab": 1.0, &"walk_right": 1.0}
			var t := 0.0
			while not s.a.paws.is_holding() and t < 1.5:
				await secs(0.05)
				t += 0.05
			if not s.a.paws.is_holding():
				check(false, "tiger gets hold of the %s" % foe)
				s.world.free()
				continue
			s.b.balance.knock_down()
			var pinned := false
			t = 0.0
			while s.a.paws.is_holding() and t < 4.0:
				if thrash:
					s.b.commands = {&"shoulder_r_up": 1.0} if fposmod(t, 0.2) < 0.1 else {&"hip_l_up": 1.0}
				await secs(0.05)
				t += 0.05
				pinned = pinned or s.a.paws.is_pinning()
			held[[foe, thrash]] = t
			if not thrash:
				check(pinned, "front paws pin a fallen %s" % foe)
			s.world.free()
		check(held.get([foe, true], 9.0) < held.get([foe, false], 0.0) * 0.75, "thrashing breaks the hold sooner (%.1f s vs %.1f s)" % [held.get([foe, true], -1.0), held.get([foe, false], -1.0)])


func test_tiger_throat_clamp() -> void:
	var s: Dictionary = await attempt(&"tiger", &"bear", [-20.0, -40.0, 0.0, 15.0, -60.0], &"throat_clamp", func(q: Dictionary) -> bool:
		return q.hits.any(func(r: HitResult) -> bool: return r.kind == &"bite" and r.attacker == q.a and r.victim_part.spec.group in [&"neck", &"head", &"torso"]))
	check(not s.is_empty(), "throat clamp bites the neck, head or chest")
	if not s.is_empty():
		s.world.free()


func test_tiger_hind_leg_launch() -> void:
	var s: Dictionary = await face(&"tiger", &"bear", -25.0)
	s.a.commands = {&"walk_right": 1.0}
	await secs(0.3)
	var gap := CpuSenses.measure_gap(s.a, s.b)
	var foe_x: float = along(s.b)
	await perform(s, &"kick_off", 0.0)
	var pushed: float = along(s.b) - foe_x
	var footing: float = s.b.balance.footing
	await secs(0.5)
	check(CpuSenses.measure_gap(s.a, s.b) > gap + 80.0, "kicking off opens up %.0f cm" % (CpuSenses.measure_gap(s.a, s.b) - gap))
	check(pushed > 5.0 and footing < 0.95, "and shoves the bear back %.0f cm (footing %.2f)" % [pushed, footing])
	s.world.free()


# --- Crocodile ---------------------------------------------------------------

func test_croc_body() -> void:
	var a: Animal = await solo(&"crocodile")
	var bear: Animal = Bench.animal(a.get_parent(), &"bear", 1, 2000.0, -1)
	await secs(0.4)
	check(a.trunk().size() == 3, "crocodile has a three-part spine")
	check(a._tail.size() == 4, "and a four-part tail")
	check(tall(a) < tall(bear) * 0.6, "it rides low (%.0f vs %.0f cm)" % [tall(a), tall(bear)])
	a.balance.shake(8.0)
	bear.balance.shake(8.0)
	check(a.balance.footing > bear.balance.footing + 0.1, "and is harder to unbalance")
	done(a)


func test_croc_snap_lunge() -> void:
	for foe: StringName in [&"bear", &"gorilla", &"tiger"]:
		var s: Dictionary = await clamp_on(foe)
		check(not s.is_empty() and dealt(s, &"bite") > 0, "snap lunge clamps onto the %s" % foe)
		if not s.is_empty():
			s.world.free()


func test_croc_jaw_crush() -> void:
	var s: Dictionary = await clamp_on(&"gorilla")
	check(not s.is_empty(), "got a grip")
	if s.is_empty():
		return
	var part: BodyPart = s.a.bite.gripped
	var before := part.injury.total()
	s.a.commands.clear()
	await secs(1.8)
	check(dealt(s, &"crush") >= 2 and part.injury.total() > before + 4.0, "holding on keeps crushing (%d times, %.0f to %.0f)" % [dealt(s, &"crush"), before, part.injury.total()])
	s.a.commands = {&"jaw_open": 1.0}
	await secs(0.2)
	check(s.a.bite.gripped == null, "opening the jaw lets go")
	s.world.free()


func test_croc_clamp_and_drag() -> void:
	var s: Dictionary = await clamp_on(&"tiger")
	check(not s.is_empty(), "got a grip")
	if s.is_empty():
		return
	var x: float = along(s.b)
	s.a.commands = {&"walk_left": 1.0}
	await secs(2.0)
	check(along(s.b) < x - 35.0, "backing up drags the tiger %.0f cm" % (x - along(s.b)))
	s.world.free()


func test_croc_death_roll() -> void:
	for foe: StringName in [&"bear", &"gorilla", &"tiger"]:
		var s: Dictionary = await clamp_on(foe)
		if s.is_empty():
			check(false, "crocodile clamps the %s" % foe)
			continue
		var fell := false
		var at: Vector3 = s.b.torso_center()
		var moved := 0.0
		var spun := 0.0
		var sep := 0.0
		s.a.commands = {&"torso_down": 1.0, &"tail_down": 1.0}
		for i in 330:
			await get_tree().physics_frame
			fell = fell or not s.b.balance.is_standing()
			spun = maxf(spun, absf(s.a.bite.rolled))
			moved = maxf(moved, at.distance_to(s.b.torso_center()) * 100.0)
			sep = maxf(sep, maxf(s.a.max_separation(), s.b.max_separation()) * 1000.0)
		check(spun > PI, "death roll on the %s turns the whole body (%.0f degrees)" % [foe, rad_to_deg(spun)])
		check(dealt(s, &"wrench") > 0 and fell, "wrenches the bite and throws it down (%d)" % dealt(s, &"wrench"))
		check(moved > 60.0, "hauling it %.0f cm" % moved)
		check(sep < 60.0, "without tearing anyone apart (%.0f mm)" % sep)
		s.world.free()


func test_croc_roll_needs_a_grip() -> void:
	var s: Dictionary = await face(&"crocodile", &"bear", 400.0)
	s.a.commands = {&"torso_down": 1.0, &"tail_down": 1.0}
	await secs(1.0)
	check(not s.a.bite.rolling and absf(s.a.balance.tilt_error()) < 0.6, "no grip, no roll")
	s.world.free()


func test_croc_grip_can_be_broken() -> void:
	var held := []
	for thrash: bool in [false, true]:
		var s: Dictionary = await clamp_on(&"gorilla")
		if s.is_empty():
			check(false, "got a grip")
			return
		s.a.commands.clear()
		var t := 0.0
		while s.a.bite.gripped != null and t < 8.0:
			if thrash:
				s.b.commands = {&"shoulder_r_up": 1.0} if fposmod(t, 0.2) < 0.1 else {&"hip_l_up": 1.0}
			await secs(0.05)
			t += 0.05
		held.append(t)
		s.world.free()
	check(held[1] < held[0] * 0.75, "mashing breaks the clamp in %.1f s instead of %.1f" % [held[1], held[0]])


func test_croc_tail_whip() -> void:
	for foe: StringName in [&"gorilla", &"bear"]:
		var s: Dictionary = await attempt(&"crocodile", foe, [10.0, 40.0, -10.0, 70.0], &"tail_whip", func(q: Dictionary) -> bool:
			return q.hits.any(func(r: HitResult) -> bool: return r.attacker == q.a and r.attacker_part.spec.group == &"tail"))
		check(not s.is_empty(), "tail whip strikes the %s" % foe)
		if not s.is_empty():
			check(s.b.balance.footing < 0.95 or not s.b.balance.is_standing(), "and costs it footing (%.2f)" % s.b.balance.footing)
			s.world.free()


func test_croc_ambush_and_slam() -> void:
	for m: StringName in [&"ambush", &"body_slam"]:
		var s: Dictionary = await attempt(&"crocodile", &"bear", [120.0, 60.0, 90.0, 160.0], m, func(q: Dictionary) -> bool: return q.pounces.size() > 0)
		check(not s.is_empty() and s.pounces[0][1] > 5.0, "%s crashes in with body weight" % m)
		if not s.is_empty():
			check(s.b.balance.footing < 0.9 or not s.b.balance.is_standing(), "and rocks the bear (footing %.2f)" % s.b.balance.footing)
			s.world.free()


# --- Shared ------------------------------------------------------------------

func test_shared_turn_around() -> void:
	for id in AnimalRegistry.ORDER:
		var s: Dictionary = await face(id, AnimalRegistry.other(id), 60.0)
		var f: int = s.a.facing
		s.a.commands = {&"turn": 1.0}
		await secs(0.2)
		s.a.commands.clear()
		check(s.a.facing == -f and s.a.max_separation() < 0.03, "%s turns on command" % id)
		await secs(3.4)
		check(s.a.facing == f, "and faces the fight again by itself")
		s.world.free()


func test_shared_leg_keys_matter() -> void:
	for id in AnimalRegistry.ORDER:
		var a: Animal = await solo(id)
		var x := along(a)
		for i in 5:
			await hold(a, [&"hip_r_down", &"hip_l_up", &"knee_l_up"], 0.24)
			await hold(a, [&"hip_l_down", &"hip_r_up", &"knee_r_up"], 0.24)
		var d := along(a) - x
		check(d > 90.0, "%s strides %.0f cm on hip and knee keys alone" % [id, d])
		check(a.balance.is_standing(), "and stays up")
		done(a)
