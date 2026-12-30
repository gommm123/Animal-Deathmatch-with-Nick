extends Node
## Screenshots of the menus. args: menus | result
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://screenshots/%s.png" % n)

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func run(args: PackedStringArray) -> void:
	var tree := get_tree()
	if args[0] == "menus":
		tree.change_scene_to_file(Game.MENU)
		await wait(5.0)
		await shot("menu")
		tree.change_scene_to_file(Game.SELECT)
		await wait(2.0)
		await shot("select")
		tree.quit()
		return
	Game.picks = [&"tiger", &"gorilla"]
	tree.change_scene_to_file(Game.MATCH)
	await tree.scene_changed
	var m: Match = tree.current_scene
	await wait(0.7)
	await shot("intro")
	while m.state != Match.State.FIGHT:
		await tree.process_frame
	await wait(2.0)
	await shot("labels")
	m.stage.fighters[1].health.die(&"knockout")
	await wait(5.6)
	await shot("result")
	tree.quit()
