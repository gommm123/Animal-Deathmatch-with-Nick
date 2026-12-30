class_name EagleSpec
extends AnimalSpec
## HAAST'S EAGLE: on the ground a hunched thing on two feet and two wrists. In the
## air the only fighter here that decides where the fight is.


func _init() -> void:
	id = &"eagle"
	display_name = "HAAST'S EAGLE"
	title = "THE AERIAL GRAPPLER"
	blurb = "It hunted things ten times its weight. From above.\nLearn the wings. Everything else is falling."
	traits = PackedStringArray(["Real WINGS: beat, glide, bank, dive", "TALONS carry what they can lift", "Glass bones: do not get caught"])
	stats = {"TALONS": 1.0, "FLIGHT": 1.0, "SPEED": 0.95, "BITE": 0.5, "TOUGH": 0.1}
	accent = Color("d8a93a")

	rear_up_deg = -40.0
	lean_down_deg = 24.0
	righting_torque = 7.0e6
	stability = 0.8
	leap_speed = 420.0
	leap_angle_deg = 55.0
	leap_charge_time = 0.2
	gait_hz = 2.1
	hip_swing_deg = 24.0
	knee_lift_deg = 44.0
	shoulder_swing_deg = 20.0
	elbow_lift_deg = 26.0
	walk_speed_scale = 0.8

	claw_power = 1.7
	bite_power = 0.95
	mouth = Vector2(30, 8)
	mouth_radius = 17.0
	jaw_grip = 0.8
	jaw_hold_time = 1.0
	jaw_force = 40000.0
	blunt_power = 0.9
	fracture_power = 0.8
	blood = 74.0
	front_carry = 0.4
	skull = 0.75

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": -16.0, "mass": 5.0, "com": Vector2(12, 1), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(-4, 0), Vector2(28, 0), 17.0)],
			"weapon": 0.4, "toughness": 0.95, "bone": 7.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(34, 0), "rest_deg": -20.0, "yaw_deg": 16.0, "roll_deg": 8.0, "lo_deg": -24.0, "hi_deg": 24.0,
			"torque": 2.4e6, "max_speed": 9.0, "mass": 8.6, "com": Vector2(18, 3), "inertia_radius": 25.0,
			"shapes": [PartSpec.capsule(Vector2(4, 2), Vector2(34, 4), 20.0)],
			"weapon": 0.45, "toughness": 1.05, "bone": 7.4, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(42, -8), "rest_deg": -52.0, "lo_deg": -40.0, "hi_deg": 80.0,
			"torque": 7.0e5, "max_speed": 14.0, "mass": 1.2, "com": Vector2(14, 0), "inertia_radius": 14.0,
			"shapes": [PartSpec.capsule(Vector2(3, 0), Vector2(26, 0), 10.0)],
			"group": &"neck", "yaw_deg": 50.0, "roll_deg": 24.0, "weapon": 0.3, "toughness": 0.95, "bone": 6.0, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(30, 0), "rest_deg": 4.0, "lo_deg": -50.0, "hi_deg": 52.0,
			"torque": 4.4e5, "max_speed": 16.0, "mass": 1.6, "com": Vector2(12, -1), "inertia_radius": 13.0,
			"shapes": [PartSpec.capsule(Vector2(3, -3), Vector2(12, -3), 11.0), PartSpec.capsule(Vector2(20, 0), Vector2(32, 4), 5.5, &"snout")],
			"group": &"head", "yaw_deg": 40.0, "roll_deg": 24.0, "weapon": 0.8, "toughness": 1.4, "bone": 6.4, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(9, 6), "rest_deg": 8.0, "lo_deg": -3.0, "hi_deg": 40.0,
			"torque": 2.0e5, "max_speed": 18.0, "mass": 0.3, "com": Vector2(9, 2), "inertia_radius": 7.0,
			"shapes": [PartSpec.capsule(Vector2(3, 2), Vector2(18, 3), 3.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.7, "bone": 5.0,
		}),
	]
	add_tail(Vector2(-16, -4), [
		{"length": 26.0, "r": 7.0, "rest_deg": -8.0, "lo_deg": -50.0, "hi_deg": 50.0, "torque": 3.0e5, "max_speed": 12.0, "mass": 0.6, "weapon": 0.1, "bone": 4.0},
		{"length": 44.0, "r": 5.0, "rest_deg": -4.0, "lo_deg": -30.0, "hi_deg": 30.0, "torque": 1.6e5, "max_speed": 12.0, "mass": 0.4, "weapon": 0.1, "bone": 3.6},
	])
	# Wings. Folded they are front legs that stand on their wrists; the shoulder turns every way there is.
	add_limb_pair(&"arm", ["upper_arm", "forearm", "WING ARM", "WING HAND"], &"chest", Vector2(26, -6), Vector2(3, -1),
		{
			"half_width": 17.0, "yaw_deg": 110.0, "roll_deg": 140.0, "rest_deg": 44.0, "far_deg": -4.0, "lo_deg": -110.0, "hi_deg": 60.0, "torque": 3.0e6, "max_speed": 20.0,
			"mass": 1.6, "com": Vector2(0, 20), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 44), 8.0)], "weapon": 0.6, "bone": 5.4, "toughness": 0.8,
		},
		{
			"attach": Vector2(0, 48), "rest_deg": -24.0, "far_deg": -2.0, "lo_deg": -34.0, "hi_deg": 78.0, "torque": 2.0e6, "max_speed": 20.0,
			"mass": 1.3, "com": Vector2(0, 28), "inertia_radius": 22.0, "hinge": Vector2(0, 52),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 50), 6.0), PartSpec.capsule(Vector2(0, 57), Vector2(5, 59), 6.0, &"paw")],
			"weapon": 0.8, "bone": 4.8, "toughness": 0.75, "friction": 1.2,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "DRUMSTICK", "TALONS"], &"pelvis", Vector2(18, 8), Vector2(5, 0),
		{
			"half_width": 13.0, "roll_deg": 30.0, "rest_deg": 16.0, "far_deg": 5.0, "lo_deg": -112.0, "hi_deg": 40.0, "torque": 2.0e6, "max_speed": 18.0,
			"mass": 1.6, "com": Vector2(0, 14), "inertia_radius": 13.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 30), 9.5)], "weapon": 0.5, "bone": 6.2, "toughness": 0.95,
		},
		{
			"attach": Vector2(0, 34), "rest_deg": -16.0, "far_deg": -2.0, "lo_deg": -80.0, "hi_deg": 34.0, "torque": 1.5e6, "max_speed": 20.0,
			"mass": 1.2, "com": Vector2(2, 20), "inertia_radius": 15.0, "hinge": Vector2(0, 28),
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 26), 5.0), PartSpec.capsule(Vector2(-3, 32), Vector2(15, 36), 5.5, &"foot"), PartSpec.capsule(Vector2(14, 34), Vector2(25, 41), 3.0, &"claw")],
			"weapon": 1.1, "bone": 6.0, "toughness": 0.95, "friction": 1.5,
		})
