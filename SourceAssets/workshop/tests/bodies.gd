extends Node
## Does the body alone tell you how hurt it is? Same pose, rising damage.
## args: <left> <right> <label>
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func hurt(a: Animal, id: StringName, kind: StringName, n: int, amount: float) -> void:
	var p := a.part(id)
	for i in n:
		var s: Dictionary = p.spec.shapes[0]
		var core := PartSpec.to_local(s.a).lerp(PartSpec.to_local(s.b), (i + 0.5) / n)
		for side: float in [-1.0, 1.0]:
			p.injury.add_wound(kind, core + Vector3(side * float(s.r) * PartSpec.M, 0.02, 0), Vector3(-side, 0, 0), 0.9)
		if kind == &"scratch":
			p.injury.cuts += amount
			p.injury.bleeding += amount * 0.02
		else:
			p.injury.trauma += amount
	p.skin.refresh_wounds(p)


func run(args: PackedStringArray) -> void:
	seed(2)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.weather = 1
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	m.labels.toggle()
	m.guide.visible = false
	for d in m.stage.drivers:
		d.animal = null
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	await wait(1.0)
	var sheet := Image.create(1600, 1350, false, Image.FORMAT_RGB8)
	for stage in 6:
		for a in m.stage.fighters:
			var h := a.health
			match stage:
				1:
					hurt(a, &"chest", &"scratch", 2, 8.0)
					h.blood = a.spec.blood * 0.75
				2:
					hurt(a, &"forearm_r", &"fracture", 1, 45.0)
					a.part(&"forearm_r").injury.fracture = InjuryState.Fracture.BROKEN
					h.blood = a.spec.blood * 0.55
				3:
					h.blood = a.spec.blood * 0.3
				4:
					h.blood = a.spec.blood * 0.12
				5:
					h.blood = a.spec.blood * 0.6
					h.consciousness = 20.0
					h.concussion = 0.9
		for i in 60:
			for a in m.stage.fighters:
				a.health.blood = maxf(a.health.blood, a.spec.blood * [1.0, 0.75, 0.55, 0.3, 0.12, 0.6][stage])
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if stage == 4: # Faces up close: do the eyes look spent?
			var faces := Image.create(1200, 450, false, Image.FORMAT_RGB8)
			for i in 2:
				var c := m.stage.camera.unproject_position(m.stage.fighters[i].part(&"head").global_position)
				var crop := img.get_region(Rect2i(Vector2i(c - Vector2(140, 105)).clamp(Vector2i.ZERO, Vector2i(1320, 690)), Vector2i(280, 210)))
				crop.resize(600, 450, Image.INTERPOLATE_LANCZOS)
				faces.blit_rect(crop, Rect2i(0, 0, 600, 450), Vector2i(i * 600, 0))
			faces.save_png("res://screenshots/faces_%s.png" % args[2])
		img.resize(800, 450, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, 800, 450), Vector2i((stage % 2) * 800, (stage / 2) * 450))
	sheet.save_png("res://screenshots/bodies_%s.png" % args[2])
	get_tree().quit()
