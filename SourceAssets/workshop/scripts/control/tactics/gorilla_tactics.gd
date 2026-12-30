class_name GorillaTactics
extends Tactics
## One huge blow at a time. Break an arm, then break the other one.


func _init() -> void:
	spacing = 70.0
	facts = {&"overhand": [22, 0.9], &"hammer_r": [30, 1.0], &"hammer_l": [24, 0.9], &"bite": [5, 0.5], &"drop": [6, 0.4]}
	moves = {
		&"overhand": {
			"wind": [[&"@in", 0.0, -1.0], [&"torso_up", 0.0, -1.0], [&"shoulder_r_up", 0.0, -1.0], [&"shoulder_l_up", 0.06, -1.0]], "ready": 0.62, "wait": 0.8,
			"strike": [[&"@in", 0.0, 0.5], [&"shoulder_r_down", 0.0, 0.45], [&"elbow_r_down", 0.0, 0.4], [&"shoulder_l_down", 0.07, 0.5], [&"elbow_l_down", 0.05, 0.45], [&"torso_down", 0.0, 0.42]], "length": 0.5, "reach": [-60, 25],
		},
		&"hammer_r": arm_blow("r", 0.4, [[&"torso_up", 0.0, 0.4]], [[&"torso_down", 0.05, 0.4]], [-50, 38], 0.8),
		&"hammer_l": arm_blow("l", 0.4, [[&"torso_up", 0.0, 0.4]], [[&"torso_down", 0.05, 0.4]], [-50, 38], 0.8),
		&"bite": {"wind": [[&"@in", 0.0, -1.0], [&"neck_up", 0.0, 0.2]], "ready": 0.24, "wait": 0.6, "strike": [[&"@in", 0.0, 0.5], [&"neck_down", 0.0, 0.3], [&"torso_down", 0.0, 0.3]], "length": 0.45, "reach": [-80, 8], "jaw": true},
		&"drop": {"wind": [[&"leap", 0.0, -1.0], [&"shoulder_r_up", 0.2, -1.0], [&"shoulder_l_up", 0.2, -1.0]], "ready": 0.5, "wait": 0.3, "strike": [[&"shoulder_r_up", 0.0, 0.22], [&"shoulder_l_up", 0.0, 0.22], [&"shoulder_r_down", 0.24, 0.65], [&"shoulder_l_down", 0.24, 0.65], [&"torso_down", 0.24, 0.6]], "length": 0.7, "reach": [-50, 25]},
	}


func value(m: StringName, c: CpuSenses) -> float:
	var arms := maxf(arm_health(c.me, "l"), arm_health(c.me, "r"))
	match m:
		&"overhand":
			return (2.2 if c.foe_down or c.foe_open else 1.15) * arms * (1.25 if c.foe.health.concussion > 0.4 else 1.0)
		&"hammer_r":
			return 1.35 * arm_health(c.me, "r")
		&"hammer_l":
			return 1.35 * arm_health(c.me, "l")
		&"bite":
			return 0.9 if arms > 0.3 else 1.8
		&"drop":
			return 0.9 if c.foe_down else 0.45
	return 1.0


## Broken bones do not mend: once the arms are gone it is safe to walk in.
func hold(me: Animal, _c: CpuSenses, time: float, skill: int) -> bool:
	# Hold the head still and hammer it.
	var beat := fposmod(time, 0.7)
	press(me, [&"shoulder_r_up", &"shoulder_l_up"] if beat < 0.36 else [&"shoulder_r_down", &"elbow_r_down", &"shoulder_l_down", &"elbow_l_down"])
	return time < (1.4 if skill == 2 else 0.7)
