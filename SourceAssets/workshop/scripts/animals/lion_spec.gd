class_name LionSpec
extends AnimalSpec
## LION: a wrestler with hooks for hands. Heavy in front, slower off the mark
## than the tiger; it wins by getting hold of something and not giving it back.


func _init() -> void:
	id = &"lion"
	display_name = "LION"
	title = "THE CLAW GRAPPLER"
	blurb = "It does not chase. It takes hold.\nHook them, haul them in, put them on the ground."
	traits = PackedStringArray(["Hold HOOK: claws dig in and stay in", "WALK BACK to haul them off balance", "Hooked prey is easy to BITE"])
	stats = {"GRAPPLE": 1.0, "BITE": 0.9, "SLASH": 0.65, "SMASH": 0.6, "SPEED": 0.55}
	accent = Color("e8a23a")

	rear_up_deg = -58.0
	lean_down_deg = 18.0
	righting_torque = 1.35e7
	stability = 1.5
	leap_speed = 760.0
	leap_angle_deg = 20.0
	leap_charge_time = 0.42
	leap_reach = true
	jaw_grip = 1.7
	jaw_hold_time = 3.6
	jaw_force = 90000.0
	crush_power = 0.5
	paw_grip = 1.5
	gait_hz = 1.85
	hip_swing_deg = 25.0
	knee_lift_deg = 42.0
	shoulder_swing_deg = 25.0
	elbow_lift_deg = 42.0
	walk_speed_scale = 1.3

	claw_power = 1.0
	bite_power = 1.45
	mouth = Vector2(69, 16)
	mouth_radius = 35.0
	blunt_power = 0.80
	fracture_power = 0.6
	overhand_bonus = 1.15
	blood = 122.0
	front_carry = 0.4
	skull = 1.15

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": -2.0, "mass": 8.6, "com": Vector2(24, 2), "inertia_radius": 39.0,
			"shapes": [PartSpec.capsule(Vector2(0, 0), Vector2(58, 3), 34.0)],
			"weapon": 0.7, "toughness": 1.85, "bone": 13.5, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(68, 2), "rest_deg": -6.0, "yaw_deg": 17.0, "roll_deg": 9.0, "lo_deg": -36.0, "hi_deg": 32.0,
			"torque": 5.0e6, "max_speed": 8.0, "mass": 13.0, "com": Vector2(42, 0), "inertia_radius": 44.0,
			"shapes": [PartSpec.capsule(Vector2(12, 0), Vector2(66, -3), 45.0)],
			"weapon": 0.8, "toughness": 2.0, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(86, -18), "rest_deg": -32.0, "lo_deg": -54.0, "hi_deg": 62.0,
			"torque": 2.0e6, "max_speed": 10.0, "mass": 3.8, "com": Vector2(20, 0), "inertia_radius": 27.0,
			"shapes": [PartSpec.capsule(Vector2(4, 0), Vector2(36, 0), 32.0)],
			"group": &"neck", "yaw_deg": 30.0, "roll_deg": 15.0, "weapon": 0.5, "toughness": 1.7, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(44, -2), "rest_deg": 5.0, "lo_deg": -50.0, "hi_deg": 50.0,
			"torque": 1.2e6, "max_speed": 11.5, "mass": 4.2, "com": Vector2(27, -4), "inertia_radius": 31.0,
			"shapes": [PartSpec.capsule(Vector2(11, -8), Vector2(26, -8), 32.0), PartSpec.capsule(Vector2(42, -1), Vector2(62, 1), 15.0, &"snout")],
			"group": &"head", "yaw_deg": 24.0, "roll_deg": 15.0, "weapon": 0.8, "toughness": 2.3, "bone": 10.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(23, 13), "rest_deg": 7.0, "lo_deg": -3.0, "hi_deg": 58.0,
			"torque": 7.0e5, "max_speed": 17.0, "mass": 1.0, "com": Vector2(22, 6), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(8, 8), Vector2(41, 8), 8.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.95, "bone": 8.0,
		}),
	]
	add_tail(Vector2(-31, -14), [
		{"length": 54.0, "r": 8.0, "rest_deg": -44.0, "lo_deg": -45.0, "hi_deg": 70.0, "torque": 6.0e5, "max_speed": 10.0, "mass": 1.0, "weapon": 0.3, "bone": 5.0},
		{"length": 52.0, "r": 6.5, "rest_deg": -22.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 3.0e5, "max_speed": 11.0, "mass": 0.7, "weapon": 0.3, "bone": 4.5},
		{"length": 46.0, "r": 8.0, "rest_deg": 14.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 1.5e5, "max_speed": 12.0, "mass": 0.6, "weapon": 0.3, "bone": 4.0},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FOREPAW"], &"chest", Vector2(64, 20), Vector2(12, -3),
		{
			"half_width": 30.0, "roll_deg": 32.0, "rest_deg": 18.0, "far_deg": -14.0, "lo_deg": -166.0, "hi_deg": 66.0, "torque": 3.6e6, "max_speed": 14.0,
			"mass": 3.5, "com": Vector2(0, 26), "inertia_radius": 23.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 50), 20.0)], "weapon": 0.7, "bone": 7.4, "toughness": 1.05,
		},
		{
			"attach": Vector2(0, 58), "rest_deg": -10.0, "far_deg": -4.0, "lo_deg": -116.0, "hi_deg": 24.0, "torque": 2.4e6, "max_speed": 15.5,
			"mass": 2.8, "com": Vector2(4, 36), "inertia_radius": 25.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(1, 50), 15.0), PartSpec.capsule(Vector2(5, 59), Vector2(14, 61), 15.5, &"paw"), PartSpec.capsule(Vector2(29, 60), Vector2(38, 67), 5.5, &"claw")],
			"weapon": 1.0, "bone": 6.8, "toughness": 1.0, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND PAW"], &"pelvis", Vector2(-8, 17), Vector2(17, -3),
		{
			"half_width": 21.0, "rest_deg": -31.0, "far_deg": 9.0, "lo_deg": -74.0, "hi_deg": 68.0, "torque": 4.1e6, "max_speed": 12.0,
			"mass": 3.6, "com": Vector2(0, 24), "inertia_radius": 23.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 45), 22.0)], "weapon": 0.6, "bone": 8.0, "toughness": 1.08,
		},
		{
			"attach": Vector2(0, 56), "rest_deg": 17.0, "far_deg": 4.0, "lo_deg": -42.0, "hi_deg": 96.0, "torque": 3.1e6, "max_speed": 14.0,
			"mass": 2.2, "com": Vector2(6, 35), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 47), 12.0), PartSpec.capsule(Vector2(-2, 60), Vector2(29, 53), 11.0, &"foot")],
			"weapon": 0.85, "bone": 6.8, "toughness": 1.0, "friction": 1.4,
		})
