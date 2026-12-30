extends Node
## One staged blow, photographed all the way through its X-ray moment.
## args: <attacker> <victim> <part> <0 none|1 broken|2 shattered> <label> [force] [weather]
func run(args: PackedStringArray) -> void:
	seed(2)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.weather = int(args[6]) if args.size() > 6 and args[6].is_valid_int() else 1
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	m.labels.toggle()
	m.guide.visible = false
	for d in m.stage.drivers:
		d.animal = null
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	await get_tree().create_timer(1.2, true, false, true).timeout
	var a := m.stage.fighters[0]
	var v := m.stage.fighters[1]
	var p := v.part(StringName(args[2]))
	var s: Dictionary = p.spec.shapes[0]
	var core := p.shape_ends(s)[0].lerp(p.shape_ends(s)[1], 0.55)
	var r := HitResult.new()
	r.kind = &"blunt"
	r.attacker = a
	r.attacker_part = a.part(&"forearm_r")
	r.victim = v
	r.victim_part = p
	r.direction = (a.forward() + Vector3.DOWN * 0.3).normalized()
	# On the side the camera can see, toward the attacker.
	var lens := (m.stage.camera.global_position - core).normalized()
	r.position = core + (lens * 0.75 - r.direction * 0.55).normalized() * float(s.r) * PartSpec.M
	r.force = float(args[5]) if args.size() > 5 and args[5].is_valid_float() else 12.0
	r.damage = 18.0
	r.fracture = int(args[3]) as InjuryState.Fracture
	if "bite" in args:
		r.kind = &"bite"
		r.attacker_part = a.part(&"head")
	p.injury.trauma += 18.0
	if r.fracture != InjuryState.Fracture.NONE:
		p.injury.fracture = r.fracture
		p.injury.add_wound(&"fracture", p.to_local(r.position), p.global_basis.inverse() * r.direction, 1.0)
	p.skin_changed()
	m.stage.combat.hit.emit(r)
	print("verdict ", m.stage.fx.xray.kind)
	var times := [0.03, 0.10, 0.22, 0.34, 0.42, 0.60, 0.95, 1.45] if m.stage.fx.xray.kind == XrayMoment.Kind.FULL else [0.02, 0.06, 0.10, 0.16, 0.24, 0.34, 0.44, 0.7]
	var shots: Array[Image] = []
	var start := Time.get_ticks_msec()
	for t: float in times:
		while (Time.get_ticks_msec() - start) / 1000.0 < t:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
	var sheet := Image.create(2400, 675, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var img := shots[i]
		img.convert(Image.FORMAT_RGB8)
		if i == 5:
			img.save_png("res://screenshots/%s_big.png" % args[4])
		img.resize(600, 338, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, 600, 338), Vector2i((i % 4) * 600, (i / 4) * 338))
	sheet.save_png("res://screenshots/%s.png" % args[4])
	get_tree().quit()
