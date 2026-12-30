extends Node
## What each injury looks like, through the real damage code, on one animal.
## Six fresh matches: healthy, neck, one foot (walking), both feet, an arm
## bitten again and again, a broken shoulder being raised.
## args: <animal> <label>
func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## A blow or bite from the other animal, delivered to one exact place.
func strike(m: Match, kind: StringName, part: StringName, end: bool, force: float) -> void:
	var a := m.stage.fighters[0]
	var p := a.part(part)
	var spine: Dictionary = p.spec.shapes[0]
	var e := p.shape_ends(spine)
	var at := e[0].lerp(e[1], 0.6)
	if end:
		at = e[0].lerp(e[1], 0.05) if not p.has_end else p.shape_ends(p.spec.shapes[1])[0]
	var lens := (m.stage.camera.global_position - at)
	lens.y *= 0.3
	at += lens.normalized() * float(spine.r) * PartSpec.M * 0.9
	if kind == &"bite":
		m.stage.combat._on_bite(p, at, force, m.stage.fighters[1])
		return
	var r := HitResult.new()
	r.kind = &"blunt"
	r.attacker = m.stage.fighters[1]
	r.attacker_part = r.attacker.part(&"forearm_r")
	r.victim = a
	r.victim_part = p
	r.position = at
	r.direction = (Vector3.DOWN * 0.6 + r.attacker.forward()).normalized()
	r.force = force
	r.damage = 14.0
	r.zone = p.zone_at(at)
	r.fracture = InjuryState.Fracture.SHATTERED if force > 15.0 else InjuryState.Fracture.BROKEN
	m.stage.combat._wound(r, &"bruise", 0.0)
	m.stage.combat.hit.emit(r)


func look(m: Match, dist: float, low := 0.95) -> Image:
	var a := m.stage.fighters[0]
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 36
	var c := a.torso_center() + a.forward() * 0.35
	c.y = low
	var side := (m.stage.camera.global_position - c)
	side.y = 0
	cam.global_position = c + side.normalized().rotated(Vector3.UP, 0.15) * dist + Vector3.UP * 0.35
	cam.look_at(c)
	cam.make_current()
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	m.stage.camera.make_current()
	cam.queue_free()
	return img


func run(args: PackedStringArray) -> void:
	Settings.xray = false
	Settings.weather = 1
	var id := StringName(args[0])
	var far := 6.6 if id == &"crocodile" else 5.0
	var sheet := Image.create(2400, 1350, false, Image.FORMAT_RGB8)
	for i in 6:
		if args.size() > 2 and args[2].is_valid_int() and int(args[2]) != i:
			continue
		seed(3)
		Game.picks = [id, &"bear" if id != &"bear" else &"gorilla"]
		get_tree().change_scene_to_file(Game.MATCH)
		await get_tree().scene_changed
		var m: Match = get_tree().current_scene
		m.labels.visible = false
		m.guide.visible = false
		m._clock = Match.INTRO_TIME
		for d in m.stage.drivers:
			d.animal = null
		var a := m.stage.fighters[0]
		await wait(0.9)
		var walk := func(on: bool) -> void:
			a.commands.clear()
			if on:
				a.commands[&"walk_right"] = 1.0
		match i:
			1:
				strike(m, &"blunt", &"neck", false, 20.0)
				await wait(2.4)
			2:
				strike(m, &"blunt", &"shin_r", true, 20.0)
				await wait(0.8)
				walk.call(true)
				await wait(1.1)
			3:
				strike(m, &"blunt", &"shin_r", true, 20.0)
				strike(m, &"blunt", &"shin_l", true, 20.0)
				await wait(2.0)
				walk.call(true)
				await wait(0.7)
			4:
				for n in 6:
					strike(m, &"bite", &"forearm_r" if n % 3 else &"upper_arm_r", false, 6.0)
					await wait(0.16)
				await wait(1.6)
			5:
				strike(m, &"blunt", &"upper_arm_r", true, 20.0)
				await wait(0.4)
				a.commands = {&"shoulder_r_up": 1.0, &"shoulder_l_up": 1.0}
				await wait(1.0)
		var note := ""
		for p in a.part_list:
			for z in p.injury.zones:
				if z.stage() > ZoneInjury.Stage.FINE:
					note += "%s %s; " % [z.label, ZoneInjury.Stage.find_key(z.stage())]
		print("%d: standing %s  %s" % [i, a.balance.is_standing(), note])
		var img := await look(m, far if i != 4 else far * 0.62, 0.95 if id != &"crocodile" else 0.6)
		if i == 4:
			img.save_png("res://screenshots/%s_arm.png" % args[1])
		img.resize(800, 450, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, 800, 450), Vector2i((i % 3) * 800, (i / 3) * 460))
	sheet.crop(2400, 910)
	sheet.save_png("res://screenshots/%s.png" % args[1])
	get_tree().quit()
