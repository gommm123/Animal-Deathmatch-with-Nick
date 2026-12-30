extends Node
## The visual benchmark: the same six situations every time, so iterations can
## be judged against each other and against the reference match.
## args: <left> <right> <label>

var sheet := Image.create(1600, 1350, false, Image.FORMAT_RGB8)
var shots := 0
var m: Match


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func snap(full_name := "") -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if full_name != "":
		img.save_png("res://screenshots/%s.png" % full_name)
	img.resize(800, 450, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(img, Rect2i(0, 0, 800, 450), Vector2i((shots % 2) * 800, (shots / 2) * 450))
	shots += 1


## Puts both animals back on their marks, `gap` metres hip to hip.
func hold_keys(a: Animal, keys: Array, t: float) -> void:
	a.commands.clear()
	for k: StringName in keys:
		a.commands[k] = 1.0
	await wait(t)
	a.commands.clear()


func perform(a: Animal, move: StringName, until: float) -> void:
	var tac := AIDriver.tactics_for(a.spec.id)
	var r := MoveRunner.new()
	r.begin(move, tac.moves[move])
	var t := 0.0
	while t < until and not r.done:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		a.commands.clear()
		r.step(1.0 / 120.0, a, true)


func run(args: PackedStringArray) -> void:
	Game.picks = [StringName(args[0]), StringName(args[1])]
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	m = get_tree().current_scene
	m.labels.toggle()
	for d in m.stage.drivers:
		d.animal = null
	var a := m.stage.fighters[0]
	var b := m.stage.fighters[1]
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	await wait(1.0)
	await snap("bench_%s_neutral" % args[2])            # 1 neutral, starting distance
	a.commands = {&"walk_right": 1.0}
	b.commands = {&"walk_left": 1.0}
	await wait(0.9)
	a.commands.clear()
	b.commands.clear()
	await wait(0.4)
	await snap()                                          # 2 close quarters
	a.commands = {&"step_in": 1.0}
	b.commands = {&"step_in": 1.0}
	await wait(1.5)
	await snap()                                          # 3 circling into depth
	a.commands.clear()
	b.commands.clear()
	var move: StringName = {&"bear": &"maul", &"gorilla": &"overhand", &"tiger": &"downward_rake", &"crocodile": &"snap"}[a.spec.id]
	a.commands = {&"torso_up": 1.0, &"shoulder_r_up": 1.0, &"shoulder_l_up": 1.0, Tactics.toward(a): 1.0} if a.spec.id != &"crocodile" else {&"jaw_open": 1.0, &"neck_up": 1.0, Tactics.toward(a): 1.0}
	await wait(0.6)
	await snap()                                          # 4 wind-up
	var landed := [false]
	m.stage.combat.hit.connect(func(r: HitResult) -> void:
		if r.attacker != null and r.weight() > 0.3:
			landed[0] = true)
	for tries in 6:
		perform(a, move, 1.5)
		var t := 0.0
		while t < 1.5 and not landed[0]:
			await get_tree().process_frame
			t += get_process_delta_time() / maxf(Engine.time_scale, 0.02)
		if landed[0]:
			break
	for i in 4:
		await get_tree().process_frame
	await snap("bench_%s_impact" % args[2])             # 5 impact
	a.commands.clear()
	await wait(0.6)
	b.health.die(&"knockout")
	await wait(1.3)
	await snap()                                          # 6 finish
	sheet.save_png("res://screenshots/bench_%s.png" % args[2])
	print("fps %d  draw calls %d  primitives %d  landed %s" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), landed])
	get_tree().quit()
