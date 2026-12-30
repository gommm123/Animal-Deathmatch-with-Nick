class_name TigerSpec
extends AnimalSpec
## TIGER: light, long-legged, all spring. Wins by arriving, hanging on and
## biting; loses if it stands still and trades blows.


func _init() -> void:
	id = &"tiger"
	display_name = "TIGER"
	title = "THE AMBUSH"
	blurb = "Coiled spring, bad intentions.\nCrouch, launch, hold on, bite."
	traits = PackedStringArray(["POUNCES from across the clearing", "PINS with its front paws", "Misses land it in trouble"])
	stats = {"SLASH": 0.8, "BITE": 0.85, "SMASH": 0.25, "LEAP": 1.0, "GRAPPLE": 0.75}
	accent = Color("ff7a1a")

	rear_up_deg = -58.0
	lean_down_deg = 16.0
	righting_torque = 1.0e7
	stability = 1.1
	leap_speed = 980.0
	leap_angle_deg = 27.0
	leap_charge_time = 0.38
	leap_reach = true
	jaw_grip = 1.2
	jaw_hold_time = 3.2
	jaw_force = 70000.0
	crush_power = 0.45
	paw_grip = 1.2
	gait_hz = 2.3
	hip_swing_deg = 28.0
	knee_lift_deg = 48.0
	shoulder_swing_deg = 26.0
	elbow_lift_deg = 44.0
	walk_speed_scale = 1.75

	claw_power = 0.90
	bite_power = 1.3
	mouth = Vector2(66, 15)
	mouth_radius = 33.6
	blunt_power = 0.62
	fracture_power = 0.45
	overhand_bonus = 1.15
	blood = 108.0
	skull = 1.05

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "BELLY", "rest_deg": -2.0, "mass": 7.6, "com": Vector2(24, 2), "inertia_radius": 38.0,
			"shapes": [PartSpec.capsule(Vector2(0, 0), Vector2(56, 3), 34.0)],
			"weapon": 0.7, "toughness": 1.81, "bone": 13.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(64, 2), "rest_deg": -5.0, "yaw_deg": 16.0, "roll_deg": 9.0, "lo_deg": -38.0, "hi_deg": 34.0,
			"torque": 4.4e6, "max_speed": 9.0, "mass": 9.4, "com": Vector2(38, 0), "inertia_radius": 40.0,
			"shapes": [PartSpec.capsule(Vector2(12, 0), Vector2(62, -2), 40.0)],
			"weapon": 0.75, "toughness": 1.89, "bone": 13.0, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(80, -14), "rest_deg": -30.0, "lo_deg": -58.0, "hi_deg": 66.0,
			"torque": 1.5e6, "max_speed": 11.0, "mass": 2.4, "com": Vector2(20, 0), "inertia_radius": 23.0,
			"shapes": [PartSpec.capsule(Vector2(6, 0), Vector2(34, 0), 25.0)],
			"group": &"neck", "yaw_deg": 30.0, "roll_deg": 14.0, "weapon": 0.5, "toughness": 1.35, "bone": 9.5, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(40, -2), "rest_deg": 4.0, "lo_deg": -52.0, "hi_deg": 52.0,
			"torque": 9.5e5, "max_speed": 12.0, "mass": 3.0, "com": Vector2(24, -4), "inertia_radius": 28.0,
			"shapes": [PartSpec.capsule(Vector2(10, -7), Vector2(24, -7), 30.0), PartSpec.capsule(Vector2(38, 0), Vector2(56, 1), 13.0, &"snout")],
			"group": &"head", "yaw_deg": 24.0, "roll_deg": 14.0, "weapon": 0.75, "toughness": 2.17, "bone": 9.5, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(22, 12), "rest_deg": 6.0, "lo_deg": -3.0, "hi_deg": 52.0,
			"torque": 5.6e5, "max_speed": 18.0, "mass": 0.8, "com": Vector2(20, 5), "inertia_radius": 16.0,
			"shapes": [PartSpec.capsule(Vector2(8, 7), Vector2(36, 7), 7.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.8, "bone": 7.0,
		}),
	]
	add_tail(Vector2(-30, -14), [
		{"length": 52.0, "r": 9.0, "rest_deg": -30.0, "lo_deg": -45.0, "hi_deg": 70.0, "torque": 6.0e5, "max_speed": 11.0, "mass": 1.0, "weapon": 0.3, "bone": 5.0},
		{"length": 50.0, "r": 8.0, "rest_deg": -4.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 3.0e5, "max_speed": 12.0, "mass": 0.7, "weapon": 0.3, "bone": 4.5},
		{"length": 48.0, "r": 8.0, "rest_deg": 26.0, "lo_deg": -40.0, "hi_deg": 55.0, "torque": 1.4e5, "max_speed": 13.0, "mass": 0.5, "weapon": 0.3, "bone": 4.0},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FOREPAW"], &"chest", Vector2(58, 18), Vector2(13, -3),
		{
			"half_width": 25.0, "roll_deg": 30.0, "rest_deg": 18.0, "far_deg": -14.0, "lo_deg": -168.0, "hi_deg": 66.0, "torque": 2.7e6, "max_speed": 16.5,
			"mass": 2.4, "com": Vector2(0, 26), "inertia_radius": 21.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 50), 17.0)], "weapon": 0.65, "bone": 6.4, "toughness": 0.95,
		},
		{
			"attach": Vector2(0, 58), "rest_deg": -10.0, "far_deg": -4.0, "lo_deg": -116.0, "hi_deg": 24.0, "torque": 1.7e6, "max_speed": 18.0,
			"mass": 1.9, "com": Vector2(3, 34), "inertia_radius": 23.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(1, 50), 12.0), PartSpec.capsule(Vector2(4, 58), Vector2(12, 60), 13.0, &"paw"), PartSpec.capsule(Vector2(24, 59), Vector2(31, 64), 5.0, &"claw")],
			"weapon": 0.85, "bone": 5.8, "toughness": 0.9, "friction": 1.4,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND PAW"], &"pelvis", Vector2(-8, 16), Vector2(17, -3),
		{
			"half_width": 20.0, "rest_deg": -32.0, "far_deg": 9.0, "lo_deg": -74.0, "hi_deg": 70.0, "torque": 3.8e6, "max_speed": 13.0,
			"mass": 3.2, "com": Vector2(0, 24), "inertia_radius": 22.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 44), 21.0)], "weapon": 0.6, "bone": 7.6, "toughness": 1.05,
		},
		{
			"attach": Vector2(0, 54), "rest_deg": 18.0, "far_deg": 4.0, "lo_deg": -44.0, "hi_deg": 98.0, "torque": 2.9e6, "max_speed": 15.0,
			"mass": 1.9, "com": Vector2(6, 34), "inertia_radius": 23.0,
			"shapes": [PartSpec.capsule(Vector2(0, 4), Vector2(0, 46), 11.0), PartSpec.capsule(Vector2(-2, 58), Vector2(28, 51), 10.0, &"foot")],
			"weapon": 0.9, "bone": 6.4, "toughness": 0.95, "friction": 1.4,
		})
