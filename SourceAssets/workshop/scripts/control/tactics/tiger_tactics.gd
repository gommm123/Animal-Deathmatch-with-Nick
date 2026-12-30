class_name TigerTactics
extends Tactics
## In fast, hang on, bite, out again before the answer arrives.


func _init() -> void:
	spacing = 175.0
	facts = {&"pounce": [11, 0.95], &"leaping_maul": [10, 0.95], &"rake_r": [6, 0.15], &"rake_l": [5, 0.12], &"fury": [30, 0.5], &"downward_rake": [7, 0.2], &"throat_clamp": [9, 0.6], &"kick_off": [2, 0.4]}
	moves = {
		&"pounce": {"wind": [[&"leap", 0.0, -1.0]], "ready": 0.36, "wait": 0.5, "strike": [[&"shoulder_r_up", 0.0, 0.3], [&"shoulder_l_up", 0.0, 0.3]], "length": 0.75, "reach": [0, 215], "grab": true, "jaw": true},
		&"leaping_maul": {"wind": [[&"leap", 0.0, -1.0], [&"torso_up", 0.25, -1.0]], "ready": 0.38, "wait": 0.4, "strike": [[&"torso_up", 0.0, 0.1], [&"shoulder_r_up", 0.0, 0.28], [&"shoulder_l_up", 0.0, 0.34], [&"shoulder_r_down", 0.3, 0.7], [&"elbow_r_down", 0.3, 0.6], [&"shoulder_l_down", 0.38, 0.75], [&"elbow_l_down", 0.38, 0.7]], "length": 0.8, "reach": [-40, 50]},
		&"rake_r": arm_blow("r", 0.26, [], [], [-70, 4], 0.6, false),
		&"rake_l": arm_blow("l", 0.26, [], [], [-70, 4], 0.6, false),
		&"fury": {
			"wind": [[&"@in", 0.0, -1.0], [&"shoulder_r_up", 0.0, -1.0]], "ready": 0.18, "wait": 0.4,
			"strike": [[&"@in", 0.0, 0.5], [&"shoulder_r_down", 0.0, 0.22], [&"elbow_r_down", 0.0, 0.2], [&"shoulder_l_up", 0.0, 0.2], [&"shoulder_l_down", 0.22, 0.44], [&"elbow_l_down", 0.22, 0.42], [&"shoulder_r_up", 0.24, 0.44], [&"shoulder_r_down", 0.46, 0.68], [&"elbow_r_down", 0.46, 0.66], [&"shoulder_l_up", 0.46, 0.66], [&"shoulder_l_down", 0.68, 0.9], [&"elbow_l_down", 0.68, 0.9]], "length": 0.92, "reach": [-60, 32],
		},
		&"downward_rake": arm_blow("r", 0.36, [[&"torso_up", 0.0, -1.0]], [[&"torso_down", 0.05, 0.4]], [-50, 42]),
		&"throat_clamp": {"wind": [[&"@in", 0.0, -1.0], [&"neck_up", 0.0, -1.0], [&"head_down", 0.1, -1.0]], "ready": 0.16, "wait": 0.7, "strike": [[&"@in", 0.0, 0.5], [&"neck_down", 0.0, 0.25]], "length": 0.4, "reach": [-80, 12], "jaw": true, "grab": true},
		&"kick_off": {"wind": [[&"leap", 0.0, -1.0], [&"@out", 0.1, -1.0]], "ready": 0.22, "wait": 0.1, "strike": [[&"@out", 0.0, 0.3]], "length": 0.45, "reach": [-140, 40]},
	}


func value(m: StringName, c: CpuSenses) -> float:
	match m:
		&"pounce":
			return 2.0 if c.foe_open else (0.7 if c.foe_arm_up else 1.45)
		&"leaping_maul":
			return 1.5 if c.foe_down else 0.8
		&"rake_r":
			return 1.0 * arm_health(c.me, "r")
		&"rake_l":
			return 1.0 * arm_health(c.me, "l")
		&"fury":
			return (1.7 if c.foe_open or c.foe_down else 1.0) * arm_health(c.me, "r")
		&"downward_rake":
			return (1.4 if c.foe_down else 0.7) * arm_health(c.me, "r")
		&"throat_clamp":
			return 1.35 if c.gap < 5.0 else 0.6
		&"kick_off":
			return 2.4 if c.threat > 0.5 and c.gap < 25.0 else 0.0
	return 1.0


func wants_distance(c: CpuSenses) -> bool:
	return c.me.health.consciousness < 45.0 and not c.foe_down


func hold(me: Animal, c: CpuSenses, time: float, skill: int) -> bool:
	if me.bite.gripped == null:
		# Pinned but not biting yet: open up and go for the neck.
		press(me, [&"grab"])
		if me.bite.target_in_mouth() == null or not me.bite.armed:
			press(me, [&"jaw_open", &"neck_down"])
		return time < 2.2
	if skill < 2:
		press(me, [&"grab"])
		return time < 2.2
	# One paw pins, the other digs. Standing prey gets both.
	var beat := fposmod(time, 0.44)
	press(me, [&"shoulder_r_up", &"elbow_r_up"] if beat < 0.2 else [&"shoulder_r_down", &"elbow_r_down"])
	press(me, [&"shoulder_l_down", &"elbow_l_down"] if beat < 0.2 else [&"shoulder_l_up", &"elbow_l_up"])
	press(me, [toward(me)])
	return time < 3.0 and me.balance.footing > 0.18
