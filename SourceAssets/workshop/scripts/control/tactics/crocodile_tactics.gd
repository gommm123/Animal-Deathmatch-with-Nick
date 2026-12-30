class_name CrocodileTactics
extends Tactics
## Get the teeth in. Everything else is a way of getting the teeth in.


func _init() -> void:
	spacing = 90.0
	facts = {&"snap": [10, 0.35], &"snap_lunge": [15, 0.85], &"ambush": [15, 1.0], &"body_slam": [3, 1.0], &"tail_whip": [18, 1.0]}
	moves = {
		&"snap": {"wind": [[&"@in", 0.0, -1.0], [&"neck_up", 0.0, 0.14]], "ready": 0.2, "wait": 0.9, "strike": [[&"@in", 0.0, 0.5], [&"neck_down", 0.0, 0.18]], "length": 0.4, "reach": [-70, 0], "jaw": true},
		&"snap_lunge": {"wind": [[&"leap", 0.0, -1.0]], "ready": 0.26, "wait": 0.5, "strike": [], "length": 0.55, "reach": [-40, 140], "jaw": true},
		&"ambush": {"wind": [[&"leap", 0.0, -1.0], [&"torso_down", 0.0, -1.0]], "ready": 0.42, "wait": 0.7, "strike": [], "length": 0.7, "reach": [20, 160], "jaw": true},
		&"body_slam": {"wind": [[&"leap", 0.0, -1.0], [&"torso_up", 0.0, -1.0]], "ready": 0.42, "wait": 0.4, "strike": [[&"torso_up", 0.0, 0.16], [&"torso_down", 0.22, 0.6]], "length": 0.7, "reach": [-40, 140]},
		&"tail_whip": {"wind": [[&"turn", 0.0, 0.06]], "ready": 0.08, "wait": 0.1, "strike": [[&"@in", 0.0, 0.7], [&"tail_up", 0.1, 0.6], [&"tail_down", 0.6, 0.9], [&"turn", 0.95, 1.02]], "length": 1.1, "reach": [-60, 140]},
	}


func value(m: StringName, c: CpuSenses) -> float:
	var jaw: float = c.me.part(&"jaw").injury.strength()
	match m:
		&"snap":
			return 1.7 * jaw
		&"snap_lunge":
			return (2.0 if c.foe_open else 1.5) * jaw
		&"ambush":
			return (1.8 if c.closing > 60.0 or c.foe_open else 1.1) * jaw
		&"body_slam":
			return 1.3 if c.foe_down else 0.55
		&"tail_whip":
			return 1.3 if c.threat > 0.4 else 0.5
	return 1.0


func hold(me: Animal, c: CpuSenses, time: float, skill: int) -> bool:
	var mouth := me.bite
	var ready_to_roll := mouth.roll_fuel > (0.35 if mouth.rolling else 0.6)
	if skill == 0 and time < 1.2:
		ready_to_roll = false
	if (time > 0.12 and ready_to_roll) or (mouth.rolling and mouth.roll_fuel > 0.04):
		press(me, [&"torso_down", &"tail_down"])
	else:
		press(me, [backward(me)]) # Drag them somewhere they do not want to be.
		if c.foe.struggle > 0.6:
			press(me, [&"torso_down"] if fposmod(time, 0.4) < 0.2 else [&"torso_up"])
	return true
