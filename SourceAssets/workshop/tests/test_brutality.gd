extends "res://tests/suite.gd"
## What a blow shows must match what it did: where, how hard and with what.


func _pair() -> FightStage:
	var stage := FightStage.new()
	add_child(stage)
	var ids: Array[StringName] = [&"bear", &"gorilla"]
	var who: Array[StringName] = [&"cpu", &"cpu"]
	stage.setup(Game.ARENAS[&"jungle"], ids, who)
	return stage


func _blow(stage: FightStage, kind: StringName, part: StringName, force: float, broke := 0) -> HitResult:
	var r := HitResult.new()
	r.kind = kind
	r.attacker = stage.fighters[0]
	r.attacker_part = stage.fighters[0].part(&"head" if kind == &"bite" else &"forearm_r")
	r.victim = stage.fighters[1]
	r.victim_part = stage.fighters[1].part(part)
	r.position = r.victim_part.world_com() + Vector3(0, 0, 0.25)
	r.direction = Vector3(1, -0.4, 0).normalized()
	r.force = force
	r.damage = force * 2.0
	r.fracture = broke as InjuryState.Fracture
	return r


func test_only_heavy_blows_earn_an_xray() -> void:
	var s := _pair()
	var K := XrayMoment.Kind
	check(XrayMoment.verdict(_blow(s, &"blunt", &"head", 1.8)) == K.NONE, "a tap on the head shows nothing")
	check(XrayMoment.verdict(_blow(s, &"blunt", &"head", 5.0)) == K.GLANCE, "a solid head blow shows the skull for an instant")
	check(XrayMoment.verdict(_blow(s, &"blunt", &"head", 12.0)) == K.FULL, "a crushing head blow gets the full look")
	check(XrayMoment.verdict(_blow(s, &"blunt", &"chest", 4.0)) == K.NONE, "an ordinary body blow shows nothing")
	check(XrayMoment.verdict(_blow(s, &"blunt", &"chest", 11.0)) == K.GLANCE, "a huge body blow shows the ribs")
	check(XrayMoment.verdict(_blow(s, &"blunt", &"forearm_l", 7.0, 1)) == K.FULL, "a broken arm always counts")
	check(XrayMoment.verdict(_blow(s, &"slash", &"head", 9.0)) == K.NONE, "claws never do")
	s.queue_free()


func test_breaks_are_drawn_on_the_bone_that_broke() -> void:
	var s := _pair()
	var foe := s.fighters[1]
	s.fx.on_hit(_blow(s, &"blunt", &"forearm_l", 8.0, 1))
	s.fx.on_hit(_blow(s, &"blunt", &"head", 14.0, 2))
	var c := foe.skin.cracks()
	check(c.size() == 2, "two breaks, two cracks (%d)" % c.size())
	check(c[0].id == &"forearm_l" and (c[0].axis as Vector3).length() > 0.9, "a long bone snaps across its length")
	check(c[1].id == &"head" and (c[1].axis as Vector3).length() < 0.1, "a skull stars instead")
	check(s.fx.xray.kind != XrayMoment.Kind.NONE, "and the flesh opens")
	var near := foe.part(&"forearm_l").to_global((foe.skin._binds[&"forearm_l"] as Transform3D).affine_inverse() * (c[0].at as Vector3))
	check(near.distance_to(foe.part(&"forearm_l").world_com()) < 0.6, "at the place it was hit (%.2f m off centre)" % near.distance_to(foe.part(&"forearm_l").world_com()))
	for i in 200: # It has to end by itself.
		s.fx.xray.step(0.02)
	check(s.fx.xray.kind == XrayMoment.Kind.NONE and s.fx.xray.pace() == 1.0, "then everything returns to normal")
	check(is_equal_approx(foe.skin.cracks()[1].how, 2.0), "the break itself stays for the rest of the fight")
	s.queue_free()


func test_blood_goes_where_the_wound_is_and_stays() -> void:
	var s := _pair()
	var foe := s.fighters[1]
	var map := foe.skin.blood
	var bite := _blow(s, &"bite", &"upper_arm_r", 8.0)
	var at := map.to_bind(bite.victim_part, bite.position)
	var elsewhere := map.to_bind(foe.part(&"shin_l"), foe.part(&"shin_l").world_com())
	check(map.read(at) == 0.0, "clean to begin with")
	s.fx.on_hit(bite)
	var once := map.read(at)
	check(once > 0.4 and map.read(elsewhere) == 0.0, "a bite soaks that spot and no other (%.2f)" % once)
	var muzzle := s.fighters[0].skin.blood
	check(muzzle.read(muzzle.to_bind(s.fighters[0].part(&"head"), bite.position)) > 0.2 or bite.position.distance_to(s.fighters[0].bite.mouth_point()) > 0.4, "and the biter's mouth, if it is there")
	s.fx.on_hit(bite)
	check(map.read(at) >= once, "a second bite adds to it")
	var knock := _blow(s, &"blunt", &"pelvis", 9.0)
	var hip := map.to_bind(knock.victim_part, knock.position)
	s.fx.on_hit(knock)
	check(map.read(hip, 1) > 0.3 and map.read(hip) < 0.1, "a blunt blow bruises instead of bleeding")
	for i in 240:
		map.step(1.0 / 60.0, foe)
	check(map.read(at) >= once, "it does not wash off")
	# Wounds right on, and a hair off, the middle of a limb must still run.
	var arm := foe.part(&"upper_arm_r")
	for off: float in [0.0, 0.0005, 0.01, 0.028]:
		map.run_from(arm, Vector3(off, -0.3, 0), 0.4, 0.05)
	for i in 120:
		map.step(1.0 / 60.0, foe)
	check(map._runs.all(func(r: Dictionary) -> bool: return (r.at as Vector3).is_finite()), "blood runs cleanly from any depth")
	s.queue_free()


func test_concussion_follows_the_damage() -> void:
	var s := _pair()
	var a := s.fighters[0]
	check(a.reeling() == 0.0 and AnimalSkin.daze(a.health) == 0.0, "a clear head looks and acts clear")
	a.health.rattle_brain(2.0)
	var light := a.reeling()
	a.health.rattle_brain(7.0)
	var heavy := a.reeling()
	check(light < 0.1 and heavy > 0.5, "a knock is shrugged off, a real blow is not (%.2f, %.2f)" % [light, heavy])
	check(AnimalSkin.daze(a.health) > 0.5, "the eyes give it away")
	a.health._out = false
	var t := 0.0
	while a.reeling() > 0.05 and t < 60.0:
		a.health.step(0.1)
		a.health._out = false
		t += 0.1
	check(t > 4.0 and t < 30.0, "it clears in its own time (%.0f s)" % t)
	s.queue_free()


func test_nothing_arcade_is_left() -> void:
	var text := FileAccess.get_file_as_string("res://scripts/fx/fx_layer.gd")
	for gone: String in ["SMASH!", "CHOMP!", "SLAM!", "draw_arc", "draw_colored_polygon", "BoxMesh"]:
		check(not text.contains(gone), "no %s" % gone)
	for id: StringName in [&"bear", &"gorilla", &"tiger", &"crocodile"]:
		var spec := AnimalRegistry.get_spec(id)
		var bones := ModelLibrary.bones_for(spec)
		var used := {}
		for i in range(0, bones.bone_ids.size(), 4):
			used[bones.bone_ids[i]] = true
		check(used.size() == bones.bones.size() and bones.bones.size() == spec.parts.size() + 4, "%s has a bone in every part, hand and foot (%d of %d)" % [id, used.size(), spec.parts.size() + 4])
