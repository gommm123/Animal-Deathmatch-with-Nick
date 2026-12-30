extends Node
## Rakes and bites landed through the real damage code, then seen up close; then
## the same animal badly concussed. args: <attacker> <victim> <label>
func blow(m: Match, kind: StringName, part: StringName, at: float, way: Vector3) -> void:
	var a := m.stage.fighters[0]
	var v := m.stage.fighters[1]
	var p := v.part(part)
	var s: Dictionary = p.spec.shapes[0]
	var core := p.shape_ends(s)[0].lerp(p.shape_ends(s)[1], at)
	var lens := m.stage.camera.global_position - core
	lens.y *= 0.4
	var spot := core + lens.normalized() * float(s.r) * PartSpec.M
	if kind == &"bite":
		m.stage.combat._on_bite(p, spot, 8.0, a)
	else:
		var r := HitResult.new()
		r.kind = &"slash"
		r.attacker = a
		r.attacker_part = a.part(&"forearm_r")
		r.victim = v
		r.victim_part = p
		r.position = spot
		r.direction = way.normalized()
		r.force = 5.0
		r.damage = 12.0
		p.injury.cuts += 12.0
		p.injury.bleeding += 0.5
		p.injury.add_wound(&"scratch", p.to_local(spot), p.global_basis.inverse() * r.direction, 1.2)
		p.skin_changed()
		m.stage.combat.hit.emit(r)


func close(m: Match, part: StringName, dist: float) -> Image:
	var cam := Camera3D.new()
	add_child(cam)
	var at := m.stage.fighters[1].part(part).world_com()
	var from := m.stage.camera.global_position - at
	from.y = clampf(from.y, 0.1, 0.6)
	cam.fov = 34
	cam.global_position = at + from.normalized() * dist
	cam.look_at(at)
	cam.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	m.stage.camera.make_current()
	cam.queue_free()
	return img


func run(args: PackedStringArray) -> void:
	seed(5)
	Settings.xray = false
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
	await get_tree().create_timer(1.0, true, false, true).timeout
	var sheet := Image.create(2400, 1350, false, Image.FORMAT_RGB8)
	var shots: Array[Image] = []
	blow(m, &"slash", &"chest", 0.6, Vector3(0.5, -1.0, 0.1))
	await get_tree().create_timer(0.09, true, false, true).timeout
	shots.append(await close(m, &"chest", 2.6))
	blow(m, &"slash", &"pelvis", 0.5, Vector3(1.0, -0.4, 0.0))
	await get_tree().create_timer(0.3, true, false, true).timeout
	blow(m, &"bite", &"neck", 0.5, Vector3.ZERO)
	await get_tree().create_timer(0.10, true, false, true).timeout
	shots.append(await close(m, &"neck", 2.4))
	blow(m, &"bite", &"upper_arm_r", 0.5, Vector3.ZERO)
	blow(m, &"bite", &"upper_arm_l", 0.5, Vector3.ZERO)
	await get_tree().create_timer(3.0, true, false, true).timeout
	shots.append(await close(m, &"chest", 3.0))
	m.stage.fighters[1].health.concussion = 1.2
	m.stage.fighters[1].health.head_trauma = 60.0
	m.stage.fighters[0].health.concussion = 1.0
	m.stage.fighters[0].health.head_trauma = 60.0
	for t in 3:
		await get_tree().create_timer(1.1, true, false, true).timeout
		if t == 1:
			shots.append(await close(m, &"head", 1.7))
		else:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			shots.append(img)
	for i in shots.size():
		shots[i].resize(800, 450, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shots[i], Rect2i(0, 0, 800, 450), Vector2i((i % 3) * 800, (i / 3) * 460))
	sheet.crop(2400, 910)
	sheet.save_png("res://screenshots/%s.png" % args[2])
	get_tree().quit()
