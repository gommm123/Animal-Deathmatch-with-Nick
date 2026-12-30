extends AnimalDriver
## A beginner: walks at the enemy and mashes a few random joints at a time.
var rng := RandomNumberGenerator.new()
var _t := 0.0
var _held: Array[StringName] = []

func drive(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = rng.randf_range(0.18, 0.5)
		_held.clear()
		var all := JointActions.JOINTS.keys()
		for i in rng.randi_range(1, 4):
			_held.append(all[rng.randi() % all.size()])
		if rng.randf() < 0.3:
			_held.append(&"torso_up" if rng.randf() < 0.6 else &"torso_down")
	animal.commands.clear()
	for k in _held:
		animal.commands[k] = 1.0
	if animal.opponent and absf(animal.opponent.torso_center().x - animal.torso_center().x) > 270.0:
		animal.commands[&"walk_right" if animal.facing > 0 else &"walk_left"] = 1.0
