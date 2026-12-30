extends "res://tests/suite.gd"
## The injury scenarios, measured. One animal alone on the floor, hurt in one
## way, asked to do ordinary things. args: <animal>
## Every row is healthy first, then hurt, so the difference is the point.

const NONE := 0
const BROKEN := 1
const SHATTERED := 2


func hurt(a: Animal, part: StringName, end: bool, fracture: int, flesh := 0.0, trauma := 0.0) -> void:
	var inj := a.part(part).injury
	if "zones" in inj:
		var z: Object = inj.zones[-1 if end else 0]
		z.fracture = fracture
		z.trauma = trauma + (25.0 if fracture else 0.0)
		z.flesh = flesh
	else: # Before regions existed.
		inj.fracture = fracture as InjuryState.Fracture
		inj.trauma = trauma + (25.0 if fracture else 0.0)
		inj.cuts = flesh


## Walks for `t` seconds; says how far it got and how it fared on the way.
func walk(id: StringName, setup: Callable, t := 6.0) -> Dictionary:
	var a: Animal = await solo(id)
	setup.call(a)
	var falls := [0]
	a.fell.connect(func() -> void: falls[0] += 1)
	await secs(1.0)
	var x := along(a)
	var up := 0
	var lean := 0.0
	var n := 0
	a.commands[&"walk_right"] = 1.0
	for i in int(t * 120):
		await get_tree().physics_frame
		up += int(a.balance.is_standing())
		lean += absf(a.balance.trunk_angles(a.trunk()[0]).z)
		n += 1
	var out := {"cm": along(a) - x, "falls": falls[0], "up": 100.0 * up / n, "lean": rad_to_deg(lean / n)}
	done(a)
	return out


func stand(id: StringName, setup: Callable, t := 6.0) -> Dictionary:
	var a: Animal = await solo(id)
	setup.call(a)
	var falls := [0]
	a.fell.connect(func() -> void: falls[0] += 1)
	var up := 0
	var foot := 0.0
	var hip := 0.0
	for i in int(t * 120):
		await get_tree().physics_frame
		up += int(a.balance.is_standing())
		foot += a.balance.footing
		hip += a.part(&"pelvis").global_position.y
	var out := {"up": 100.0 * up / (t * 120), "falls": falls[0], "footing": foot / (t * 120), "hip": hip / (t * 120)}
	done(a)
	return out


## Where the head hangs, and whether "neck up" still means anything.
func head(id: StringName, setup: Callable) -> Dictionary:
	var a: Animal = await solo(id)
	setup.call(a)
	await secs(2.0)
	var h := a.part(&"head")
	var drop := 0.0
	for i in 60:
		await get_tree().physics_frame
		drop += (h.world_com().y - a.part(&"neck").global_position.y) / 60.0
	a.commands[&"neck_up"] = 1.0
	a.commands[&"head_up"] = 1.0
	await secs(1.0)
	var lift := h.world_com().y - a.part(&"neck").global_position.y - drop
	done(a)
	return {"rest": drop * 100.0, "lift": lift * 100.0}


## Raise the right arm, then swing it down: how high, how fast.
func swing(id: StringName, setup: Callable) -> Dictionary:
	var a: Animal = await solo(id)
	setup.call(a)
	await secs(0.5)
	a.commands[&"shoulder_r_up"] = 1.0
	var m: JointMotor = a.motors[&"upper_arm_r"]
	var top := 0.0
	for i in 130:
		await get_tree().physics_frame
		top = minf(top, m.angle())
	a.commands = {&"shoulder_r_down": 1.0, &"elbow_r_down": 1.0}
	var fast := 0.0
	for i in 60:
		await get_tree().physics_frame
		var p := a.part(&"forearm_r")
		fast = maxf(fast, (p.velocity_at(p.tip()) - a.part(&"chest").linear_velocity).length())
	done(a)
	return {"raise": -rad_to_deg(top), "speed": fast}


func show(name_: String, r: Dictionary) -> void:
	var s := ""
	for k: String in r:
		s += "  %s %.1f" % [k, r[k]]
	print("%-26s%s" % [name_, s])


func run(args: PackedStringArray) -> void:
	var id := StringName(args[0])
	print("== ", id)
	var fine := func(_a: Animal) -> void: pass
	var one := func(a: Animal) -> void: hurt(a, &"shin_r", true, BROKEN)
	var one_bad := func(a: Animal) -> void: hurt(a, &"shin_r", true, SHATTERED)
	var both := func(a: Animal) -> void:
		hurt(a, &"shin_r", true, SHATTERED)
		hurt(a, &"shin_l", true, SHATTERED)
	var leg := func(a: Animal) -> void: hurt(a, &"thigh_l", false, BROKEN)
	show("walk healthy", await walk(id, fine))
	show("walk one broken foot", await walk(id, one))
	show("walk one shattered foot", await walk(id, one_bad))
	show("walk both feet gone", await walk(id, both))
	show("walk broken thigh", await walk(id, leg))
	show("stand healthy", await stand(id, fine))
	show("stand one shattered", await stand(id, one_bad))
	show("stand both feet gone", await stand(id, both))
	show("head healthy", await head(id, fine))
	show("head neck broken", await head(id, func(a: Animal) -> void: hurt(a, &"neck", false, BROKEN)))
	show("head neck shattered", await head(id, func(a: Animal) -> void: hurt(a, &"neck", false, SHATTERED)))
	show("arm healthy", await swing(id, fine))
	show("arm bitten 35", await swing(id, func(a: Animal) -> void: hurt(a, &"forearm_r", false, NONE, 35.0)))
	show("arm bitten 80", await swing(id, func(a: Animal) -> void: hurt(a, &"forearm_r", false, NONE, 80.0)))
	show("shoulder broken", await swing(id, func(a: Animal) -> void: hurt(a, &"upper_arm_r", true, BROKEN)))
	show("other shoulder broken", await swing(id, func(a: Animal) -> void: hurt(a, &"upper_arm_l", true, BROKEN)))
	get_tree().quit()
