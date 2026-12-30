extends Node
func run(_a: PackedStringArray) -> void:
	add_child(SettingsPanel.new())
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://screenshots/settings.png")
	get_tree().quit()
