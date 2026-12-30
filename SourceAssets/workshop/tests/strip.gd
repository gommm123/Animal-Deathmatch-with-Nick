extends "res://tests/injured.gd"
## One injured animal over time, twelve frames, keys held as given.
## args: <animal> <label> <both|foot|neck|leg|arm|many> <actions,comma> [step seconds]
func run(args: PackedStringArray) -> void:
	Settings.xray = false
	Settings.weather = 1
	seed(3)
	var id := StringName(args[0])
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
	match args[2]:
		"both":
			strike(m, &"blunt", &"shin_r", true, 20.0)
			strike(m, &"blunt", &"shin_l", true, 20.0)
		"foot":
			strike(m, &"blunt", &"shin_r", true, 20.0)
		"neck":
			strike(m, &"blunt", &"neck", false, 20.0)
		"leg":
			strike(m, &"blunt", &"thigh_r", false, 20.0)
		"many":
			strike(m, &"blunt", &"shin_r", true, 20.0)
			strike(m, &"blunt", &"neck", false, 10.0)
			strike(m, &"blunt", &"forearm_l", true, 20.0)
	await wait(0.4)
	for k in args[3].split(","):
		if JointActions.all().has(StringName(k)):
			a.commands[StringName(k)] = 1.0
	var step := float(args[4]) if args.size() > 4 and args[4].is_valid_float() else 0.35
	var sheet := Image.create(2400, 1350, false, Image.FORMAT_RGB8)
	var line := ""
	for i in 12:
		await wait(step)
		line += "%s%.2f " % [["S", "D", "R"][a.balance.posture], a.balance.footing]
		var img := await look(m, 5.6 if id != &"crocodile" else 7.0, 0.9)
		img.resize(600, 338, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, 600, 338), Vector2i((i % 4) * 600, (i / 4) * 340))
	print(id, " ", line)
	sheet.crop(2400, 1020)
	sheet.save_png("res://screenshots/%s.png" % args[1])
	get_tree().quit()
