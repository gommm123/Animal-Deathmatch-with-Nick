class_name CrocodileSpec
extends AnimalSpec
## CROCODILE: a jaw with a tail attached. Three-part spine an arm's length off
## the ground, stubby legs, and nothing good happens to whatever it bites.


func _init() -> void:
	id = &"crocodile"
	display_name = "CROCODILE"
	title = "THE DEATH ROLL"
	blurb = "Bites first. Never lets go.\nClamp on, then twist until something comes off."
	traits = PackedStringArray(["Bite + hold TORSO: DEATH ROLL", "TURN to whip with the tail", "Hardest of all to knock over"])
	stats = {"BITE": 1.0, "GRAPPLE": 1.0, "SMASH": 0.55, "LEAP": 0.6, "SPEED": 0.35}
	accent = Color("8fc33a")

	rear_up_deg = -27.0
	lean_down_deg = 11.0
	righting_torque = 2.0e7
	stability = 2.5
	leap_speed = 760.0
	leap_angle_deg = 11.0
	leap_charge_time = 0.42
	jaw_grip = 2.7
	front_carry = 0.5
	jaw_hold_time = 6.2
	jaw_force = 150000.0
	crush_power = 0.74
	roll_power = 1.0
	gait_hz = 2.0
	hip_swing_deg = 30.0
	knee_lift_deg = 40.0
	shoulder_swing_deg = 28.0
	elbow_lift_deg = 36.0
	walk_speed_scale = 0.85

	claw_power = 0.0
	bite_power = 1.25
	mouth = Vector2(126, 12)
	mouth_radius = 37.2
	mouth_length = 76.0
	blunt_power = 0.95
	fracture_power = 0.8
	overhand_bonus = 1.0
	blood = 108.0
	skull = 1.35

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "HIPS", "rest_deg": 0.0, "mass": 8.5, "com": Vector2(24, 0), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(-4, 0), Vector2(52, 0), 27.0)],
			"weapon": 0.8, "toughness": 1.96, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"belly", {
			"parent": &"pelvis", "attach": Vector2(58, 0), "rest_deg": 0.0, "yaw_deg": 16.0, "roll_deg": 9.0, "lo_deg": -22.0, "hi_deg": 22.0,
			"torque": 5.4e6, "max_speed": 7.0, "mass": 10.0, "com": Vector2(32, 0), "inertia_radius": 36.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(60, 0), 31.0)],
			"weapon": 0.85, "toughness": 1.89, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"belly", "attach": Vector2(68, 0), "rest_deg": -2.0, "yaw_deg": 16.0, "roll_deg": 7.0, "lo_deg": -24.0, "hi_deg": 22.0,
			"torque": 5.4e6, "max_speed": 7.0, "mass": 9.0, "com": Vector2(28, 0), "inertia_radius": 33.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(52, 0), 29.0)],
			"weapon": 0.85, "toughness": 1.96, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(58, -4), "rest_deg": -4.0, "lo_deg": -42.0, "hi_deg": 28.0,
			"torque": 2.9e6, "max_speed": 11.0, "mass": 3.4, "com": Vector2(14, 0), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(2, 0), Vector2(26, 0), 25.0)],
			"group": &"neck", "yaw_deg": 30.0, "roll_deg": 14.0, "weapon": 0.6, "toughness": 1.7, "bone": 13.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(30, -2), "rest_deg": 2.0, "lo_deg": -40.0, "hi_deg": 30.0,
			"torque": 2.4e6, "max_speed": 12.0, "mass": 4.8, "com": Vector2(48, 0), "inertia_radius": 40.0,
			"shapes": [PartSpec.capsule(Vector2(8, -4), Vector2(32, -5), 22.0), PartSpec.capsule(Vector2(52, 0), Vector2(128, 2), 10.0, &"snout")],
			"group": &"head", "yaw_deg": 24.0, "roll_deg": 14.0, "weapon": 0.85, "toughness": 3.65, "bone": 13.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(14, 11), "rest_deg": 2.0, "lo_deg": -2.0, "hi_deg": 48.0,
			"torque": 1.2e6, "max_speed": 19.0, "mass": 1.6, "com": Vector2(56, 5), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(10, 6), Vector2(108, 5), 7.0)],
			"group": &"jaw", "weapon": 0.3, "toughness": 1.4, "bone": 12.0,
		}),
	]
	add_tail(Vector2(-24, -2), [
		{"length": 76.0, "r": 21.0, "rest_deg": -3.0, "lo_deg": -30.0, "hi_deg": 52.0, "torque": 6.8e6, "max_speed": 10.0, "mass": 5.4, "weapon": 1.0, "bone": 11.0, "toughness": 1.3},
		{"length": 74.0, "r": 15.0, "rest_deg": -4.0, "lo_deg": -34.0, "hi_deg": 48.0, "torque": 3.6e6, "max_speed": 13.0, "mass": 3.4, "weapon": 1.25, "bone": 9.0, "toughness": 1.2},
		{"length": 70.0, "r": 11.0, "rest_deg": 0.0, "lo_deg": -36.0, "hi_deg": 48.0, "torque": 1.5e6, "max_speed": 16.0, "mass": 2.0, "weapon": 1.5, "bone": 7.0, "toughness": 1.1},
		{"length": 62.0, "r": 8.0, "rest_deg": 4.0, "lo_deg": -36.0, "hi_deg": 44.0, "torque": 8.0e5, "max_speed": 18.0, "mass": 1.3, "weapon": 1.7, "bone": 6.0, "toughness": 1.0},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FORE FOOT"], &"chest", Vector2(32, 14), Vector2(12, -2),
		{
			"half_width": 31.0, "roll_deg": 30.0, "rest_deg": 38.0, "far_deg": -12.0, "lo_deg": -105.0, "hi_deg": 40.0, "torque": 2.0e6, "max_speed": 12.0,
			"mass": 1.5, "com": Vector2(0, 14), "inertia_radius": 13.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 26), 12.0)], "weapon": 0.5, "bone": 6.6, "toughness": 1.1,
		},
		{
			"attach": Vector2(0, 28), "rest_deg": -24.0, "far_deg": 4.0, "lo_deg": -75.0, "hi_deg": 38.0, "torque": 1.6e6, "max_speed": 13.0,
			"mass": 1.2, "com": Vector2(3, 14), "inertia_radius": 14.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 20), 9.0), PartSpec.offset_capsule(Vector2(-4, 28), Vector2(18, 31), 7.0, 8.0, &"foot")],
			"weapon": 0.55, "bone": 6.0, "toughness": 1.05, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND FOOT"], &"pelvis", Vector2(8, 12), Vector2(14, -2),
		{
			"half_width": 29.0, "rest_deg": -38.0, "far_deg": 12.0, "lo_deg": -52.0, "hi_deg": 72.0, "torque": 3.0e6, "max_speed": 11.0,
			"mass": 2.2, "com": Vector2(0, 15), "inertia_radius": 15.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 28), 15.0)], "weapon": 0.55, "bone": 7.4, "toughness": 1.15,
		},
		{
			"attach": Vector2(0, 32), "rest_deg": 30.0, "far_deg": -4.0, "lo_deg": -56.0, "hi_deg": 70.0, "torque": 2.4e6, "max_speed": 12.0,
			"mass": 1.5, "com": Vector2(4, 16), "inertia_radius": 16.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 20), 9.0), PartSpec.offset_capsule(Vector2(-6, 28), Vector2(20, 14), 7.0, 8.0, &"foot")],
			"weapon": 0.6, "bone": 6.6, "toughness": 1.05, "friction": 1.4,
		})
