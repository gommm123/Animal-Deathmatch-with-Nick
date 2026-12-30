extends Node
## Puts one animal through its paces in 3D and prints what the body did.
const Bench := preload("res://tests/bench.gd")

func run(args: PackedStringArray) -> void:
	for id in args:
		var w := Bench.arena(get_tree().root)
		var a := Bench.animal(w, StringName(id))
		print("== %s  %d bodies %d joints  %.0f kg" % [id, a.part_list.size(), a.motors.size(), a.spec.total_mass()])
		await phase(a, 1.5, {}, "stand")
		await phase(a, 2.0, {&"walk_right": 1.0}, "walk fwd")
		await phase(a, 1.0, {}, "idle")
		await phase(a, 1.5, {&"walk_left": 1.0}, "walk back")
		await phase(a, 1.5, {&"step_in": 1.0}, "sidestep")
		await phase(a, 1.2, {&"torso_up": 1.0}, "rear up")
		await phase(a, 0.6, {&"torso_up": 1.0, &"shoulder_r_up": 1.0, &"shoulder_l_up": 1.0}, "arms up")
		await phase(a, 0.5, {&"torso_down": 1.0, &"shoulder_r_down": 1.0, &"shoulder_l_down": 1.0}, "slam")
		await phase(a, 1.0, {}, "settle")
		await phase(a, 0.5, {&"jaw_open": 1.0}, "jaw open")
		a.heading += PI
		await phase(a, 1.2, {}, "turn 180")
		await phase(a, 0.5, {&"leap": 1.0}, "crouch")
		await phase(a, 1.2, {}, "leap")
		a.balance.knock_down()
		a.trunk()[0].apply_torque_impulse(a.trunk()[0].global_basis.z * 60.0)
		a.trunk()[-1].apply_torque_impulse(a.trunk()[0].global_basis.z * 60.0)
		await phase(a, 0.5, {}, "rolled over")
		await phase(a, 3.0, {}, "recover")
		w.free()
	get_tree().quit()

func phase(a: Animal, secs: float, cmd: Dictionary, label: String) -> void:
	a.commands = cmd
	var p0 := a.torso_center()
	var sep := 0.0
	var tip := 0.0
	var buzz := 0.0
	var n := int(secs * 120)
	for i in n:
		await get_tree().physics_frame
		sep = maxf(sep, a.max_separation())
		tip = maxf(tip, a.part(&"forearm_r").velocity_at(a.part(&"forearm_r").tip()).length())
		for p in a.part_list: buzz += p.angular_velocity.length() / n / a.part_list.size()
	var d := a.torso_center() - p0
	var t := a.balance.trunk_angles(a.trunk()[0]) * 57.3
	print("  %-11s moved (%5.2f,%5.2f,%5.2f) hipY %.2f  pitch %4.0f yawerr %4.0f roll %4.0f  jaw %3.0f  gap %.1f mm  tip %.1f m/s  spin %.2f  %s feet %d" % [label, d.x, d.y, d.z, a.trunk()[0].global_position.y, t.x, t.y, t.z, rad_to_deg(a.motors[&"jaw"].angle()), sep * 1000, tip, buzz, ["STAND", "DOWN", "RISING"][a.balance.posture], a.feet_planted()])
