extends Node
## The same fight framed under every weather. args: <left> <right> <label> [quality] [only]
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("res://screenshots/%s.png" % n)


func run(args: PackedStringArray) -> void:
	seed(9)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	if args.size() > 3 and args[3].is_valid_int():
		Settings.quality = int(args[3])
	var only := args[4] if args.size() > 4 and not args[4].begins_with("--") else ""
	Settings.weather = 1
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	m.labels.toggle()
	for d in m.stage.drivers:
		d.animal = null
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	await wait(1.0)
	var arena: JungleArena = m.stage.arena
	for k in 4:
		var label: String = Weather.NAMES[k].to_lower()
		if only != "" and only != label:
			continue
		arena.weather.begin(k + 1)
		await wait(1.2)
		await snap("%s_%s" % [args[2], label])
		if k == Weather.Kind.STORM:
			arena.weather.strike(get_viewport().get_camera_3d(), arena._target)
			await get_tree().process_frame
			await get_tree().process_frame
			await snap("%s_lightning" % args[2])
	get_tree().quit()
