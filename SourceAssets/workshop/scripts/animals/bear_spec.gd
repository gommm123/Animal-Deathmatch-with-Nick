class_name BearSpec
extends AnimalSpec
## BEAR: long low barrel, heavy front end, quick clawed paws. Cuts and bleeds.


func _init() -> void:
	id = &"bear"
	display_name = "BEAR"
	title = "THE SHREDDER"
	blurb = "Half a ton of bad mood with knives for fingers.\nOpen wounds, keep moving, let them leak."
	traits = PackedStringArray(["CLAWS open bleeding wounds", "Devastating BITE", "Hard to topple"])
	stats = {"SLASH": 1.0, "BITE": 0.95, "SMASH": 0.5, "REACH": 0.55, "BALANCE": 0.85}
	accent = Color("f08a24")

	rear_up_deg = -62.0
	lean_down_deg = 20.0
	righting_torque = 1.2e7
	stability = 1.55
	leap_speed = 580.0
	leap_angle_deg = 30.0
	gait_hz = 1.7
	hip_swing_deg = 24.0
	knee_lift_deg = 46.0
	shoulder_swing_deg = 22.0
	elbow_lift_deg = 46.0
	walk_speed_scale = 1.1

	claw_power = 1.5
	bite_power = 1.35
	mouth = Vector2(88, 16)
	mouth_radius = 36.0
	blunt_power = 0.72
	fracture_power = 0.5
	overhand_bonus = 1.1
	blood = 140.0
	skull = 1.3

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": -6.0, "mass": 11.0, "com": Vector2(22, 4), "inertia_radius": 44.0,
			"shapes": [PartSpec.capsule(Vector2(-4, 0), Vector2(56, 4), 45.0)],
			"weapon": 0.7, "toughness": 1.96, "bone": 15.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(64, 2), "rest_deg": -10.0, "yaw_deg": 16.0, "roll_deg": 9.0, "lo_deg": -34.0, "hi_deg": 26.0,
			"torque": 5.2e6, "max_speed": 7.0, "mass": 13.0, "com": Vector2(42, 0), "inertia_radius": 46.0,
			"shapes": [PartSpec.capsule(Vector2(14, 0), Vector2(64, -4), 51.0)],
			"weapon": 0.75, "toughness": 2.17, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(88, -18), "rest_deg": -22.0, "lo_deg": -52.0, "hi_deg": 58.0,
			"torque": 1.7e6, "max_speed": 9.0, "mass": 3.2, "com": Vector2(20, 0), "inertia_radius": 26.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(34, 0), 32.0)],
			"group": &"neck", "yaw_deg": 30.0, "roll_deg": 14.0, "weapon": 0.5, "toughness": 1.75, "bone": 11.5, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(42, -2), "rest_deg": 6.0, "lo_deg": -48.0, "hi_deg": 48.0,
			"torque": 1.1e6, "max_speed": 11.0, "mass": 4.0, "com": Vector2(30, -4), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(16, -8), Vector2(28, -8), 35.0), PartSpec.capsule(Vector2(44, -4), Vector2(82, -3), 14.0, &"snout")],
			"group": &"head", "yaw_deg": 24.0, "roll_deg": 14.0, "weapon": 0.8, "toughness": 2.38, "bone": 10.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(30, 14), "rest_deg": 8.0, "lo_deg": -3.0, "hi_deg": 46.0,
			"torque": 6.0e5, "max_speed": 16.0, "mass": 0.9, "com": Vector2(26, 5), "inertia_radius": 20.0,
			"shapes": [PartSpec.capsule(Vector2(10, 8), Vector2(48, 8), 8.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.8, "bone": 7.0,
		}),
	]
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FOREPAW"], &"chest", Vector2(70, 22), Vector2(8, -4),
		{
			"half_width": 34.0, "roll_deg": 30.0, "rest_deg": 16.0, "far_deg": -14.0, "lo_deg": -165.0, "hi_deg": 62.0, "torque": 3.4e6, "max_speed": 13.0,
			"mass": 3.4, "com": Vector2(0, 28), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 50), 22.0)], "weapon": 0.7, "bone": 7.4, "toughness": 1.0,
		},
		{
			"attach": Vector2(0, 58), "rest_deg": -10.0, "far_deg": -4.0, "lo_deg": -112.0, "hi_deg": 24.0, "torque": 2.1e6, "max_speed": 15.0,
			"mass": 2.8, "com": Vector2(4, 36), "inertia_radius": 26.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(1, 48), 17.0), PartSpec.capsule(Vector2(4, 58), Vector2(12, 60), 16.0, &"paw"), PartSpec.capsule(Vector2(28, 58), Vector2(38, 65), 6.0, &"claw")],
			"weapon": 1.0, "bone": 6.6, "toughness": 0.95, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND PAW"], &"pelvis", Vector2(-10, 22), Vector2(18, -4),
		{
			"half_width": 27.0, "rest_deg": -26.0, "far_deg": 8.0, "lo_deg": -78.0, "hi_deg": 62.0, "torque": 3.8e6, "max_speed": 10.0,
			"mass": 4.0, "com": Vector2(0, 24), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 42), 25.0)], "weapon": 0.6, "bone": 8.6, "toughness": 1.1,
		},
		{
			"attach": Vector2(0, 52), "rest_deg": 14.0, "far_deg": 4.0, "lo_deg": -36.0, "hi_deg": 95.0, "torque": 2.9e6, "max_speed": 12.0,
			"mass": 2.6, "com": Vector2(6, 34), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 40), 15.0), PartSpec.capsule(Vector2(-2, 52), Vector2(34, 46), 12.0, &"foot")],
			"weapon": 0.85, "bone": 7.2, "toughness": 1.0, "friction": 1.4,
		})
