extends Node
## Frame cost during a real CPU fight. args: <left> <right> [weather] [quality]
func run(args: PackedStringArray) -> void:
	seed(4)
	Game.picks = [StringName(args[0]), StringName(args[1])]
	Settings.difficulty = 2
	if args.size() > 2 and "weather" in Settings:
		Settings.set("weather", int(args[2]))
	if args.size() > 3 and "quality" in Settings and args[3].is_valid_int():
		Settings.set("quality", int(args[3]))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_tree().change_scene_to_file(Game.MATCH)
	await get_tree().scene_changed
	var m: Match = get_tree().current_scene
	var ai := AIDriver.new()
	ai.difficulty = 2
	ai.animal = m.stage.fighters[0]
	m.stage.drivers[0].queue_free()
	m.stage.add_child(ai)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	while m.state != Match.State.FIGHT:
		await get_tree().process_frame
	await get_tree().create_timer(1.5, true, false, true).timeout
	var gpu: Array[float] = []
	var cpu := 0.0
	var ft: Array[float] = []
	var last := Time.get_ticks_usec()
	var t0 := last
	print("  viewport ", get_viewport().size, " omni shadows ", get_viewport().positional_shadow_atlas_size)
	while Time.get_ticks_usec() - t0 < 7000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ft.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	gpu.sort()
	ft.sort()
	var n := gpu.size()
	print("%s: fps %.0f  frame p99 %.1f ms  gpu median %.2f ms p99 %.2f ms  render cpu %.2f ms  draws %d  prims %.2fM  vram %d MB" % [" ".join(args), n / 7.0, ft[int(n * 0.99)], gpu[n / 2], gpu[int(n * 0.99)], cpu / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1.0e6, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	print("  textures %d MB  buffers %d MB" % [Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576])
	get_tree().quit()
