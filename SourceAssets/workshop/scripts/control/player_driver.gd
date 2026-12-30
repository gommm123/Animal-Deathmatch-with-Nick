class_name PlayerDriver
extends AnimalDriver
## Keyboard -> joint commands.

var profile: StringName = &"solo"


func drive(_dt: float) -> void:
	for action: StringName in Controls.bindings[profile]:
		animal.commands[action] = 1.0 if Controls.is_pressed(profile, action) else 0.0
