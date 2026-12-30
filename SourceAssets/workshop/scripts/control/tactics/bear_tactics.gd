class_name BearTactics
extends Tactics
## Open wounds, keep them open, let time do the rest.


func _init() -> void:
	spacing = 35.0
	facts = {&"claw_r": [16, 0.4], &"claw_l": [10, 0.3], &"maul": [32, 0.9], &"bite": [8, 0.6], &"charge": [22, 1.0]}
	moves = {
		&"claw_r": arm_blow("r", 0.3, [], [], [-75, 10], 0.6, false),
		&"claw_l": arm_blow("l", 0.3, [], [], [-75, 10], 0.6, false),
		&"maul": {
			"wind": [[&"@in", 0.0, -1.0], [&"torso_up", 0.0, -1.0], [&"shoulder_r_up", 0.0, -1.0], [&"shoulder_l_up", 0.08, -1.0]], "ready": 0.56, "wait": 0.6,
			"strike": [[&"@in", 0.0, 0.5], [&"shoulder_r_down", 0.0, 0.4], [&"elbow_r_down", 0.0, 0.35], [&"shoulder_l_down", 0.14, 0.5], [&"elbow_l_down", 0.14, 0.46], [&"torso_down", 0.1, 0.5]], "length": 0.5, "reach": [-50, 70],
		},
		&"bite": {"wind": [[&"@in", 0.0, -1.0], [&"neck_up", 0.0, 0.2]], "ready": 0.24, "wait": 0.7, "strike": [[&"@in", 0.0, 0.5], [&"neck_down", 0.0, 0.3], [&"torso_down", 0.0, 0.3]], "length": 0.5, "reach": [-80, 14], "jaw": true},
		&"charge": {"wind": [[&"leap", 0.0, -1.0]], "ready": 0.5, "wait": 0.3, "strike": [[&"shoulder_r_up", 0.0, 0.25], [&"shoulder_r_down", 0.3, 0.6], [&"elbow_r_down", 0.3, 0.6]], "length": 0.7, "reach": [-20, 210]},
	}


func value(m: StringName, c: CpuSenses) -> float:
	match m:
		&"claw_r":
			return 1.25 * arm_health(c.me, "r")
		&"claw_l":
			return 1.25 * arm_health(c.me, "l")
		&"maul":
			return (1.7 if c.foe_down else 0.7) * maxf(arm_health(c.me, "l"), arm_health(c.me, "r"))
		&"bite":
			return 1.1 if c.gap < 5.0 else 0.6
		&"charge":
			return 1.3 if c.gap > 30.0 else 0.8
	return 1.0


## Already leaking badly: stay just out of reach and make them come.
func wants_distance(c: CpuSenses) -> bool:
	return c.foe.health.bleeding() > 1.6 and c.foe.health.blood_ratio() < 0.45 and not c.foe_down and c.me.health.bleeding() < 1.0


func hold(me: Animal, c: CpuSenses, time: float, skill: int) -> bool:
	# Teeth in, then rake with both paws; the good ones alternate.
	var beat := fposmod(time, 0.56)
	if beat < 0.26:
		press(me, [&"shoulder_r_up", &"elbow_r_up"])
		if skill == 2:
			press(me, [&"shoulder_l_down", &"elbow_l_down"])
	else:
		press(me, [&"shoulder_r_down", &"elbow_r_down"])
		if skill == 2:
			press(me, [&"shoulder_l_up", &"elbow_l_up"])
	if skill == 2:
		press(me, [toward(me)])
		return time < 1.5 and me.balance.footing > 0.2 and not (c.threat > 0.8 and time > 0.5)
	return time < 1.0
