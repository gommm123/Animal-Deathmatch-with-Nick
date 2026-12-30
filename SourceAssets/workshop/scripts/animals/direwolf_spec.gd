class_name DirewolfSpec
extends AnimalSpec
## DIRE WOLF, Aenocyon dirus: broad skull, deep chest, bone-cracking jaws on four
## feet that the player runs one by one. In, bite, out again.


func _init() -> void:
	id = &"direwolf"
	display_name = "DIRE WOLF"
	title = "THE BLEEDER"
	blurb = "Ten thousand years extinct and still not finished with you.\nFour feet, one bite, gone before you swing."
	traits = PackedStringArray(["Every FOOT is yours: learn to RUN", "Deep BITES that keep bleeding", "One clean hit ruins its night"])
	stats = {"BITE": 0.95, "BLEED": 1.0, "SPEED": 1.0, "AGILITY": 1.0, "TOUGH": 0.3}
	accent = Color("b8c4d0")

	rear_up_deg = -34.0
	lean_down_deg = 16.0
	righting_torque = 1.0e7
	stability = 0.95
	leap_speed = 820.0
	leap_angle_deg = 20.0
	leap_charge_time = 0.28
	leap_reach = false
	jaw_grip = 1.6
	jaw_hold_time = 2.6
	jaw_force = 80000.0
	crush_power = 0.5
	gait_hz = 2.35
	hip_swing_deg = 17.0
	knee_lift_deg = 44.0
	shoulder_swing_deg = 16.0
	elbow_lift_deg = 42.0
	walk_speed_scale = 1.0

	claw_power = 0.0
	bite_power = 1.45
	mouth = Vector2(58, 13)
	mouth_radius = 27.0
	mouth_length = 16.0
	blunt_power = 0.55
	fracture_power = 0.5
	blood = 92.0
	front_carry = 0.4
	skull = 0.95

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": -1.0, "mass": 6.6, "com": Vector2(20, 2), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(0, 0), Vector2(46, 3), 29.0)],
			"weapon": 0.6, "toughness": 1.5, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(54, 0), "rest_deg": -4.0, "yaw_deg": 24.0, "roll_deg": 10.0, "lo_deg": -36.0, "hi_deg": 36.0,
			"torque": 4.4e6, "max_speed": 10.0, "mass": 9.0, "com": Vector2(34, 2), "inertia_radius": 36.0,
			"shapes": [PartSpec.capsule(Vector2(10, 4), Vector2(52, 2), 36.0)],
			"weapon": 0.7, "toughness": 1.6, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(68, -12), "rest_deg": -34.0, "lo_deg": -50.0, "hi_deg": 70.0,
			"torque": 1.8e6, "max_speed": 12.0, "mass": 2.8, "com": Vector2(20, 0), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(36, 0), 26.0)],
			"group": &"neck", "yaw_deg": 36.0, "roll_deg": 18.0, "weapon": 0.5, "toughness": 1.3, "bone": 9.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(42, -2), "rest_deg": 4.0, "lo_deg": -50.0, "hi_deg": 50.0,
			"torque": 1.1e6, "max_speed": 13.0, "mass": 3.2, "com": Vector2(24, -2), "inertia_radius": 26.0,
			"shapes": [PartSpec.capsule(Vector2(8, -6), Vector2(20, -6), 22.0), PartSpec.capsule(Vector2(32, 0), Vector2(58, 3), 11.0, &"snout")],
			"group": &"head", "yaw_deg": 28.0, "roll_deg": 18.0, "weapon": 0.75, "toughness": 2.0, "bone": 9.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(16, 11), "rest_deg": 6.0, "lo_deg": -3.0, "hi_deg": 52.0,
			"torque": 6.6e5, "max_speed": 20.0, "mass": 0.9, "com": Vector2(22, 5), "inertia_radius": 17.0,
			"shapes": [PartSpec.capsule(Vector2(8, 6), Vector2(44, 6), 6.5)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.95, "bone": 8.0,
		}),
	]
	add_tail(Vector2(-24, -8), [
		{"length": 36.0, "r": 10.0, "rest_deg": -44.0, "lo_deg": -45.0, "hi_deg": 70.0, "torque": 4.0e5, "max_speed": 11.0, "mass": 0.7, "weapon": 0.2, "bone": 4.5},
		{"length": 32.0, "r": 11.0, "rest_deg": -52.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 2.2e5, "max_speed": 12.0, "mass": 0.5, "weapon": 0.2, "bone": 4.0},
		{"length": 28.0, "r": 8.5, "rest_deg": -38.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 1.0e5, "max_speed": 13.0, "mass": 0.3, "weapon": 0.2, "bone": 3.5},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER FORELEG", "FOREFOOT"], &"chest", Vector2(50, 14), Vector2(8, -2),
		{
			"half_width": 23.0, "roll_deg": 26.0, "rest_deg": 22.0, "far_deg": -8.0, "lo_deg": -84.0, "hi_deg": 58.0, "torque": 2.8e6, "max_speed": 17.0,
			"mass": 2.2, "com": Vector2(0, 20), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 38), 14.0)], "weapon": 0.5, "bone": 8.4, "toughness": 0.95,
		},
		{
			"attach": Vector2(0, 46), "rest_deg": -5.0, "far_deg": -2.0, "lo_deg": -104.0, "hi_deg": 22.0, "torque": 1.9e6, "max_speed": 19.0,
			"mass": 1.7, "com": Vector2(2, 28), "inertia_radius": 21.0, "hinge": Vector2(0, 45),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 42), 8.0), PartSpec.capsule(Vector2(1, 53), Vector2(12, 60), 8.0, &"paw")],
			"weapon": 0.6, "bone": 7.8, "toughness": 0.9, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND FOOT"], &"pelvis", Vector2(-6, 12), Vector2(10, -2),
		{
			"half_width": 18.0, "roll_deg": 24.0, "rest_deg": -31.0, "far_deg": 6.0, "lo_deg": -70.0, "hi_deg": 68.0, "torque": 3.8e6, "max_speed": 15.0,
			"mass": 3.2, "com": Vector2(0, 20), "inertia_radius": 20.0,
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 40), 18.5)], "weapon": 0.5, "bone": 9.4, "toughness": 1.0,
		},
		{
			"attach": Vector2(0, 46), "rest_deg": 38.5, "far_deg": 2.0, "lo_deg": -50.0, "hi_deg": 84.0, "torque": 3.0e6, "max_speed": 17.0,
			"mass": 1.9, "com": Vector2(5, 30), "inertia_radius": 23.0, "hinge": Vector2(0, 41),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 38), 8.5), PartSpec.capsule(Vector2(4.7, 46.3), Vector2(28.2, 54), 7.0, &"foot")],
			"weapon": 0.6, "bone": 8.2, "toughness": 0.95, "friction": 1.4,
		})
