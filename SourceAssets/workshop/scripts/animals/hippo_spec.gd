class_name HippoSpec
extends AnimalSpec
## HIPPOPOTAMUS: twice the weight of anything else here, low to the ground, and a
## third of it is mouth. Slow to turn, slow to stop, very hard to argue with.


## Modelled at 1; stands beside the others at this size. Weight grows less than the
## cube of it: past a point it would only be a wall.
const SIZE := 1.2


func _init(size := SIZE) -> void:
	id = &"hippo"
	display_name = "HIPPOPOTAMUS"
	title = "THE RIVER BUTCHER"
	blurb = "Two tons of temper behind half-metre tusks.\nWalk through them. Close the mouth."
	traits = PackedStringArray(["Enormous JAWS that clamp and crush", "CHARGES: get out of the way", "Turns and stops like a barge"])
	stats = {"BITE": 1.0, "MASS": 1.0, "SMASH": 0.85, "SPEED": 0.35, "AGILITY": 0.1}
	accent = Color("c07a86")

	rear_up_deg = -38.0
	lean_down_deg = 8.0
	righting_torque = 3.4e7
	stability = 3.0
	leap_speed = 420.0
	leap_angle_deg = 14.0
	leap_charge_time = 0.5
	jaw_grip = 2.2
	jaw_hold_time = 4.6
	jaw_force = 240000.0
	crush_power = 0.9
	front_carry = 0.5
	gait_hz = 1.55
	hip_swing_deg = 19.0
	knee_lift_deg = 34.0
	shoulder_swing_deg = 19.0
	elbow_lift_deg = 34.0
	walk_speed_scale = 0.95

	claw_power = 0.0
	bite_power = 1.7
	mouth = Vector2(80, 20)
	mouth_radius = 42.0
	mouth_length = 44.0
	blunt_power = 0.8
	fracture_power = 0.85
	blood = 155.0
	skull = 1.7

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": 0.0, "mass": 25.0, "com": Vector2(30, 4), "inertia_radius": 54.0,
			"shapes": [PartSpec.capsule(Vector2(-6, 0), Vector2(72, 3), 62.0)],
			"weapon": 0.85, "toughness": 2.5, "bone": 20.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(88, 0), "rest_deg": -2.0, "yaw_deg": 13.0, "roll_deg": 7.0, "lo_deg": -17.0, "hi_deg": 14.0,
			"torque": 1.3e7, "max_speed": 5.5, "mass": 27.0, "com": Vector2(44, 2), "inertia_radius": 54.0,
			"shapes": [PartSpec.capsule(Vector2(10, 2), Vector2(74, 0), 64.0)],
			"weapon": 0.9, "toughness": 2.6, "bone": 20.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(96, -10), "rest_deg": 0.0, "lo_deg": -38.0, "hi_deg": 32.0,
			"torque": 6.0e6, "max_speed": 8.0, "mass": 8.0, "com": Vector2(18, 2), "inertia_radius": 33.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(34, 2), 46.0)],
			"group": &"neck", "yaw_deg": 34.0, "roll_deg": 14.0, "weapon": 0.7, "toughness": 2.3, "bone": 16.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(40, -2), "rest_deg": 10.0, "lo_deg": -46.0, "hi_deg": 34.0,
			"torque": 4.6e6, "max_speed": 9.0, "mass": 10.0, "com": Vector2(48, -2), "inertia_radius": 42.0,
			"shapes": [PartSpec.capsule(Vector2(14, -8), Vector2(42, -7), 33.0), PartSpec.capsule(Vector2(62, -2), Vector2(96, 0), 23.0, &"snout")],
			"group": &"head", "yaw_deg": 28.0, "roll_deg": 16.0, "weapon": 0.95, "toughness": 3.0, "bone": 15.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(18, 20), "rest_deg": 10.0, "lo_deg": -2.0, "hi_deg": 82.0,
			"torque": 2.6e6, "max_speed": 13.0, "mass": 3.4, "com": Vector2(48, 8), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(20, 12), Vector2(88, 9), 14.0)],
			"group": &"jaw", "weapon": 0.5, "toughness": 1.7, "bone": 13.0,
		}),
	]
	add_tail(Vector2(-58, -16), [
		{"length": 30.0, "r": 8.0, "rest_deg": -66.0, "lo_deg": -30.0, "hi_deg": 40.0, "torque": 5.0e5, "max_speed": 10.0, "mass": 0.9, "weapon": 0.2, "bone": 5.0},
		{"length": 26.0, "r": 5.0, "rest_deg": -78.0, "lo_deg": -35.0, "hi_deg": 45.0, "torque": 2.0e5, "max_speed": 11.0, "mass": 0.6, "weapon": 0.2, "bone": 4.0},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER FORELEG", "FOREFOOT"], &"chest", Vector2(58, 36), Vector2(10, -2),
		{
			"half_width": 38.0, "roll_deg": 20.0, "rest_deg": 9.0, "far_deg": -8.0, "lo_deg": -72.0, "hi_deg": 46.0, "torque": 6.4e6, "max_speed": 9.5,
			"mass": 5.2, "com": Vector2(0, 20), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 34), 23.0)], "weapon": 0.8, "bone": 11.0, "toughness": 1.5,
		},
		{
			"attach": Vector2(0, 40), "rest_deg": -6.0, "far_deg": -2.0, "lo_deg": -84.0, "hi_deg": 16.0, "torque": 5.0e6, "max_speed": 11.0,
			"mass": 3.8, "com": Vector2(3, 24), "inertia_radius": 21.0, "hinge": Vector2(1, 26),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 24), 17.5), PartSpec.capsule(Vector2(2, 34), Vector2(14, 36), 15.5, &"paw")],
			"weapon": 1.1, "bone": 10.0, "toughness": 1.4, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND FOOT"], &"pelvis", Vector2(-8, 32), Vector2(12, -2),
		{
			"half_width": 36.0, "rest_deg": -15.0, "far_deg": 7.0, "lo_deg": -52.0, "hi_deg": 54.0, "torque": 7.2e6, "max_speed": 9.0,
			"mass": 6.0, "com": Vector2(0, 22), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 36), 27.0)], "weapon": 0.7, "bone": 12.0, "toughness": 1.5,
		},
		{
			"attach": Vector2(0, 43), "rest_deg": 9.0, "far_deg": 3.0, "lo_deg": -30.0, "hi_deg": 76.0, "torque": 5.6e6, "max_speed": 10.0,
			"mass": 4.0, "com": Vector2(4, 24), "inertia_radius": 21.0, "hinge": Vector2(1, 26),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 24), 17.0), PartSpec.capsule(Vector2(3, 35), Vector2(17, 33), 15.0, &"foot")],
			"weapon": 0.95, "bone": 10.5, "toughness": 1.4, "friction": 1.4,
		})
	if size == 1.0:
		return
	var heavier := 1.25
	var stronger := heavier * size
	for p in parts:
		p.attach *= size
		p.lateral *= size
		p.com *= size
		p.inertia_radius *= size
		p.mass *= heavier
		p.torque *= stronger
		if p.hinge != Vector2.INF:
			p.hinge *= size
		for s in p.shapes:
			s.a *= size
			s.b *= size
			s.r *= size
	mouth *= size
	mouth_radius *= size
	mouth_length *= size
	righting_torque *= stronger
