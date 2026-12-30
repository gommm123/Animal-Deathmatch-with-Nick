class_name TitanisSpec
extends AnimalSpec
## TITANIS: a terror bird. Three metres of leg and neck with an axe on the end.
## Taller than anything else here and no heavier than the gorilla.


func _init() -> void:
	id = &"titanis"
	display_name = "TITANIS"
	title = "THE TERROR BIRD"
	blurb = "Forgot how to fly. Never needed to.\nKeep them at the end of the beak, then bring it down."
	traits = PackedStringArray(["HOOKED BEAK drags them off their feet", "Tallest of all: REACH from above", "Long LEGS kick hard, and break"])
	stats = {"BEAK": 1.0, "REACH": 1.0, "KICK": 0.85, "SPEED": 0.7, "BALANCE": 0.45}
	accent = Color("c8432f")

	rear_up_deg = -22.0
	lean_down_deg = 46.0
	righting_torque = 1.9e7
	stability = 1.15
	leap_speed = 560.0
	leap_angle_deg = 24.0
	leap_charge_time = 0.45
	gait_hz = 1.45
	hip_swing_deg = 27.0
	knee_lift_deg = 62.0
	shoulder_swing_deg = 0.0
	elbow_lift_deg = 0.0
	walk_speed_scale = 1.25

	claw_power = 0.0
	bite_power = 1.35
	mouth = Vector2(62, 11)
	mouth_radius = 21.0
	mouth_length = 30.0
	jaw_grip = 1.5
	jaw_hold_time = 2.2
	jaw_force = 90000.0
	crush_power = 0.35
	blunt_power = 1.1
	fracture_power = 1.1
	blood = 112.0
	front_carry = 0.0
	skull = 1.25

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "HIPS", "rest_deg": -18.0, "mass": 14.4, "com": Vector2(9, 2), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(-12, 0), Vector2(38, 2), 27.0)],
			"weapon": 0.6, "toughness": 1.6, "bone": 12.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(48, 0), "rest_deg": -30.0, "yaw_deg": 20.0, "roll_deg": 10.0, "lo_deg": -30.0, "hi_deg": 40.0,
			"torque": 5.4e6, "max_speed": 9.0, "mass": 12.7, "com": Vector2(18, 2), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(4, 3), Vector2(36, 5), 29.0)],
			"weapon": 0.6, "toughness": 1.6, "bone": 11.5, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(44, -8), "rest_deg": -82.0, "lo_deg": -34.0, "hi_deg": 112.0,
			"torque": 3.4e6, "max_speed": 13.0, "mass": 4.2, "com": Vector2(36, 0), "inertia_radius": 30.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(70, 0), 13.0)],
			"group": &"neck", "yaw_deg": 52.0, "roll_deg": 20.0, "weapon": 0.5, "toughness": 1.35, "bone": 9.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(76, 0), "rest_deg": 6.0, "lo_deg": -58.0, "hi_deg": 62.0,
			"torque": 2.2e6, "max_speed": 15.0, "mass": 6.0, "com": Vector2(28, -1), "inertia_radius": 30.0,
			"shapes": [PartSpec.capsule(Vector2(4, -5), Vector2(22, -5), 16.5), PartSpec.capsule(Vector2(36, -7), Vector2(66, -3), 13.5, &"snout"), PartSpec.capsule(Vector2(78, 6), Vector2(83, 24), 5.0, &"snout")],
			"group": &"head", "yaw_deg": 34.0, "roll_deg": 22.0, "weapon": 1.35, "toughness": 2.2, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(12, 10), "rest_deg": 9.0, "lo_deg": -3.0, "hi_deg": 44.0,
			"torque": 8.0e5, "max_speed": 18.0, "mass": 1.2, "com": Vector2(24, 4), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(6, 4), Vector2(54, 2.5), 5.5)],
			"group": &"jaw", "weapon": 0.2, "toughness": 1.1, "bone": 8.0,
		}),
	]
	add_tail(Vector2(-34, -6), [
		{"length": 40.0, "r": 10.0, "rest_deg": -4.0, "lo_deg": -34.0, "hi_deg": 40.0, "torque": 4.0e5, "max_speed": 10.0, "mass": 0.7, "weapon": 0.2, "bone": 5.0},
	])
	# What is left of the wings: hooked little arms, good for balance and not much else.
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER WING", "WING HOOK"], &"chest", Vector2(26, 6), Vector2(4, -1),
		{
			"half_width": 27.0, "roll_deg": 34.0, "rest_deg": 38.0, "far_deg": -4.0, "lo_deg": -90.0, "hi_deg": 40.0, "torque": 5.0e5, "max_speed": 14.0,
			"mass": 0.5, "com": Vector2(0, 11), "inertia_radius": 10.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 22), 7.0)], "weapon": 0.2, "bone": 5.0, "toughness": 0.8,
		},
		{
			"attach": Vector2(0, 25), "rest_deg": -46.0, "far_deg": -3.0, "lo_deg": -50.0, "hi_deg": 80.0, "torque": 3.0e5, "max_speed": 14.0,
			"mass": 0.35, "com": Vector2(0, 12), "inertia_radius": 9.0, "hinge": Vector2(0, 21),
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 20), 5.0), PartSpec.capsule(Vector2(0, 26), Vector2(4, 28), 4.5, &"fist")],
			"weapon": 0.3, "bone": 4.6, "toughness": 0.8, "friction": 0.4,
		})
	# Drumstick down and back to the hock, long foot bone down and forward to three toes.
	add_limb_pair(&"leg", ["thigh", "shin", "DRUMSTICK", "FOOT"], &"pelvis", Vector2(42, 12), Vector2(9, 0),
		{
			"half_width": 19.0, "roll_deg": 18.0, "rest_deg": 26.0, "far_deg": -6.0, "lo_deg": -96.0, "hi_deg": 44.0, "torque": 6.6e6, "max_speed": 15.0,
			"mass": 6.2, "com": Vector2(0, 26), "inertia_radius": 26.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 76), 14.0)], "weapon": 0.7, "bone": 12.0, "toughness": 1.45,
		},
		{
			"attach": Vector2(0, 84), "rest_deg": -17.0, "far_deg": -6.0, "lo_deg": -88.0, "hi_deg": 26.0, "torque": 5.0e6, "max_speed": 19.0,
			"mass": 4.2, "com": Vector2(2, 46), "inertia_radius": 34.0, "hinge": Vector2(0, 86),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 82), 7.5), PartSpec.capsule(Vector2(-6, 91), Vector2(28, 101), 7.0, &"foot")],
			"weapon": 1.25, "bone": 10.6, "toughness": 1.35, "friction": 1.4,
		})
