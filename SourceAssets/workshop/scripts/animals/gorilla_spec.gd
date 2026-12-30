class_name GorillaSpec
extends AnimalSpec
## GORILLA: huge shoulders on tiny legs, long arms like wrecking balls.
## Top-heavy and tippy, but what it hits stays broken.


func _init() -> void:
	id = &"gorilla"
	display_name = "GORILLA"
	title = "THE BONEBREAKER"
	blurb = "All shoulders, no patience.\nLift the fists, fall forward, listen for the crack."
	traits = PackedStringArray(["OVERHANDS shatter bones", "Longest REACH", "Top-heavy: can topple itself"])
	stats = {"SLASH": 0.05, "BITE": 0.7, "SMASH": 1.0, "REACH": 0.95, "BALANCE": 0.55}
	accent = Color("4fb3d9")

	rear_up_deg = -42.0
	lean_down_deg = 26.0
	righting_torque = 1.5e7
	stability = 0.85
	leap_speed = 520.0
	leap_angle_deg = 42.0
	gait_hz = 1.35
	hip_swing_deg = 26.0
	knee_lift_deg = 40.0
	shoulder_swing_deg = 19.0
	elbow_lift_deg = 34.0
	walk_speed_scale = 0.95

	claw_power = 0.0
	bite_power = 0.95
	mouth = Vector2(60, 21)
	mouth_radius = 34.8
	blunt_power = 1.0
	fracture_power = 1.25
	overhand_bonus = 1.6
	blood = 118.0
	front_carry = 0.75
	skull = 1.2

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "GUT", "rest_deg": -36.0, "mass": 8.0, "com": Vector2(18, 0), "inertia_radius": 36.0,
			"shapes": [PartSpec.capsule(Vector2(0, 0), Vector2(40, 0), 38.0)],
			"weapon": 0.7, "toughness": 1.74, "bone": 14.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(50, 0), "rest_deg": -44.0, "yaw_deg": 16.0, "roll_deg": 9.0, "lo_deg": -30.0, "hi_deg": 34.0,
			"torque": 6.0e6, "max_speed": 7.0, "mass": 17.0, "com": Vector2(46, 2), "inertia_radius": 52.0,
			"shapes": [PartSpec.capsule(Vector2(20, 2), Vector2(70, 6), 56.0)],
			"weapon": 0.8, "toughness": 2.50, "bone": 15.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(98, 10), "rest_deg": -40.0, "lo_deg": -40.0, "hi_deg": 52.0,
			"torque": 1.8e6, "max_speed": 8.0, "mass": 2.6, "com": Vector2(12, 0), "inertia_radius": 24.0,
			"shapes": [PartSpec.capsule(Vector2(2, 0), Vector2(18, 0), 30.0)],
			"group": &"neck", "yaw_deg": 30.0, "roll_deg": 14.0, "weapon": 0.5, "toughness": 1.5, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(24, 0), "rest_deg": -6.0, "lo_deg": -42.0, "hi_deg": 46.0,
			"torque": 1.1e6, "max_speed": 10.0, "mass": 4.2, "com": Vector2(20, -8), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(12, -24), Vector2(18, -8), 32.0), PartSpec.capsule(Vector2(36, 2), Vector2(50, 4), 15.0, &"snout")],
			"group": &"head", "yaw_deg": 24.0, "roll_deg": 14.0, "weapon": 0.95, "toughness": 2.38, "bone": 11.0, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(16, 18), "rest_deg": 6.0, "lo_deg": -3.0, "hi_deg": 42.0,
			"torque": 6.4e5, "max_speed": 15.0, "mass": 1.1, "com": Vector2(20, 6), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(8, 8), Vector2(38, 8), 10.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 1.0, "bone": 8.0,
		}),
	]
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FIST"], &"chest", Vector2(72, 24), Vector2(12, 10),
		{
			"half_width": 50.0, "roll_deg": 30.0, "rest_deg": 12.0, "far_deg": -20.0, "lo_deg": -185.0, "hi_deg": 60.0, "torque": 6.4e6, "max_speed": 14.0,
			"mass": 4.4, "com": Vector2(0, 38), "inertia_radius": 30.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 68), 24.0)], "weapon": 0.8, "bone": 8.6, "toughness": 1.15,
		},
		{
			"attach": Vector2(0, 78), "rest_deg": -8.0, "far_deg": 2.0, "lo_deg": -118.0, "hi_deg": 20.0, "torque": 2.9e6, "max_speed": 13.0,
			"mass": 4.6, "com": Vector2(2, 50), "inertia_radius": 34.0,
			"shapes": [PartSpec.capsule(Vector2(0, 6), Vector2(0, 58), 22.0), PartSpec.capsule(Vector2(0, 82), Vector2(8, 82), 22.0, &"fist")],
			"weapon": 1.25, "bone": 8.0, "toughness": 1.1, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "FOOT"], &"pelvis", Vector2(-4, 14), Vector2(16, 6),
		{
			"half_width": 25.0, "rest_deg": -34.0, "far_deg": 10.0, "lo_deg": -64.0, "hi_deg": 66.0, "torque": 4.2e6, "max_speed": 9.0,
			"mass": 3.2, "com": Vector2(0, 20), "inertia_radius": 20.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 36), 21.0)], "weapon": 0.6, "bone": 7.4, "toughness": 1.0,
		},
		{
			"attach": Vector2(0, 44), "rest_deg": 14.0, "far_deg": 4.0, "lo_deg": -40.0, "hi_deg": 90.0, "torque": 3.1e6, "max_speed": 11.0,
			"mass": 2.2, "com": Vector2(6, 28), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 32), 14.0), PartSpec.capsule(Vector2(-4, 44), Vector2(36, 38), 11.0, &"foot")],
			"weapon": 0.8, "bone": 6.8, "toughness": 0.95, "friction": 1.4,
		})
