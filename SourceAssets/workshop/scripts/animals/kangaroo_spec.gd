class_name KangarooSpec
extends AnimalSpec
## KANGAROO: an upright boxer on two long feet and a tail that is a third leg.
## Light, quick hands; the legs are the real weapon.


## A forearm held up in guard. Everywhere else "past the wrist" means lower than
## it, but these fists are carried above their elbows, so here it means further
## along the arm. Otherwise the elbow would be skinned to the hand.
class RaisedForearm extends PartSpec:
	func past_ankle(local: Vector3) -> float:
		return ankle().y - local.y


func _init() -> void:
	id = &"kangaroo"
	display_name = "KANGAROO"
	title = "THE BOXER"
	blurb = "Ninety kilos of footwork and a bad attitude.\nSlip the swing, answer it twice, then use the legs."
	traits = PackedStringArray(["Fast HANDS wear bones down", "BOBS and WEAVES out of reach", "Tail-planted KICK folds anything"])
	stats = {"PUNCH": 0.85, "KICK": 1.0, "SPEED": 0.8, "DODGE": 0.95, "BITE": 0.15}
	accent = Color("d9643a")

	rear_up_deg = -20.0
	lean_down_deg = 40.0
	righting_torque = 1.3e7
	stability = 1.0
	leap_speed = 620.0
	leap_angle_deg = 40.0
	leap_charge_time = 0.4
	gait_hz = 2.1
	hip_swing_deg = 28.0
	knee_lift_deg = 34.0
	shoulder_swing_deg = 0.0
	elbow_lift_deg = 0.0
	walk_speed_scale = 2.6

	claw_power = 0.0
	bite_power = 0.4
	mouth = Vector2(40, 10)
	mouth_radius = 20.0
	blunt_power = 1.15
	fracture_power = 0.8
	blood = 106.0
	front_carry = 0.0
	skull = 1.05

	parts = [
		PartSpec.new(&"pelvis", {
			"label": "HIPS", "rest_deg": -52.0, "mass": 8.6, "com": Vector2(14, 2), "inertia_radius": 32.0,
			"shapes": [PartSpec.capsule(Vector2(0, 0), Vector2(32, 2), 26.0)],
			"weapon": 0.6, "toughness": 1.7, "bone": 13.0, "vital": true,
		}),
		PartSpec.new(&"chest", {
			"parent": &"pelvis", "attach": Vector2(42, 0), "rest_deg": -62.0, "yaw_deg": 26.0, "roll_deg": 20.0, "lo_deg": -30.0, "hi_deg": 42.0,
			"torque": 4.2e6, "max_speed": 10.0, "mass": 7.4, "com": Vector2(26, 2), "inertia_radius": 30.0,
			"shapes": [PartSpec.capsule(Vector2(10, 0), Vector2(40, 0), 25.0)],
			"weapon": 0.6, "toughness": 1.7, "bone": 11.5, "vital": true,
		}),
		PartSpec.new(&"neck", {
			"parent": &"chest", "attach": Vector2(54, -4), "rest_deg": -58.0, "lo_deg": -34.0, "hi_deg": 60.0,
			"torque": 1.2e6, "max_speed": 12.0, "mass": 1.8, "com": Vector2(15, 0), "inertia_radius": 18.0,
			"shapes": [PartSpec.capsule(Vector2(4, 0), Vector2(28, 0), 14.0)],
			"group": &"neck", "yaw_deg": 32.0, "roll_deg": 20.0, "weapon": 0.4, "toughness": 1.25, "bone": 8.5, "vital": true,
		}),
		PartSpec.new(&"head", {
			"parent": &"neck", "attach": Vector2(34, 0), "rest_deg": 8.0, "lo_deg": -42.0, "hi_deg": 44.0,
			"torque": 6.5e5, "max_speed": 13.0, "mass": 2.2, "com": Vector2(16, -2), "inertia_radius": 20.0,
			"shapes": [PartSpec.capsule(Vector2(6, -5), Vector2(16, -4), 15.0), PartSpec.capsule(Vector2(24, 1), Vector2(40, 4), 9.0, &"snout")],
			"group": &"head", "yaw_deg": 26.0, "roll_deg": 16.0, "weapon": 0.6, "toughness": 1.9, "bone": 8.5, "vital": true,
		}),
		PartSpec.new(&"jaw", {
			"parent": &"head", "attach": Vector2(14, 9), "rest_deg": 10.0, "lo_deg": -3.0, "hi_deg": 34.0,
			"torque": 3.0e5, "max_speed": 16.0, "mass": 0.5, "com": Vector2(12, 4), "inertia_radius": 11.0,
			"shapes": [PartSpec.capsule(Vector2(5, 4), Vector2(24, 4), 5.0)],
			"group": &"jaw", "weapon": 0.2, "toughness": 0.8, "bone": 6.0,
		}),
	]
	# The third leg: thick as a thigh where it starts, flat on the ground where it ends.
	add_tail(Vector2(-20, 6), [
		{"length": 44.0, "r": 15.0, "rest_deg": -33.0, "lo_deg": -40.0, "hi_deg": 50.0, "torque": 3.0e6, "max_speed": 8.0, "mass": 3.0, "weapon": 0.5, "bone": 9.0},
		{"length": 42.0, "r": 11.5, "rest_deg": -34.0, "lo_deg": -34.0, "hi_deg": 44.0, "torque": 2.0e6, "max_speed": 9.0, "mass": 2.0, "weapon": 0.5, "bone": 8.0},
		{"length": 40.0, "r": 8.5, "rest_deg": -16.0, "lo_deg": -34.0, "hi_deg": 44.0, "torque": 1.0e6, "max_speed": 10.0, "mass": 1.2, "weapon": 0.5, "bone": 7.0},
		{"length": 34.0, "r": 6.0, "rest_deg": -2.0, "lo_deg": -34.0, "hi_deg": 44.0, "torque": 4.0e5, "max_speed": 11.0, "mass": 0.6, "weapon": 0.4, "bone": 5.5},
	])
	add_limb_pair(&"arm", ["upper_arm", "forearm", "UPPER ARM", "FIST"], &"chest", Vector2(38, 14), Vector2(6, -2),
		{
			"half_width": 24.0, "roll_deg": 36.0, "rest_deg": -14.0, "far_deg": -12.0, "lo_deg": -100.0, "hi_deg": 52.0, "torque": 2.3e6, "max_speed": 24.0,
			"mass": 1.6, "com": Vector2(0, 15), "inertia_radius": 13.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 28), 10.5)], "weapon": 0.6, "bone": 8.4, "toughness": 0.95,
		},
		{
			"attach": Vector2(0, 32), "rest_deg": -112.0, "far_deg": -6.0, "lo_deg": -42.0, "hi_deg": 104.0, "torque": 1.5e6, "max_speed": 26.0,
			"mass": 1.5, "com": Vector2(1, 20), "inertia_radius": 15.0, "hinge": Vector2(0, 28),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 26), 8.3), PartSpec.capsule(Vector2(0, 35), Vector2(5, 36), 8.5, &"fist")],
			"weapon": 1.05, "bone": 8.4, "toughness": 0.95, "friction": 0.9,
		})
	add_limb_pair(&"leg", ["thigh", "shin", "THIGH", "HIND FOOT"], &"pelvis", Vector2(0, 14), Vector2(8, 0),
		{
			"half_width": 18.5, "roll_deg": 14.0, "rest_deg": -60.0, "far_deg": 5.0, "lo_deg": -72.0, "hi_deg": 78.0, "torque": 5.6e6, "max_speed": 16.0,
			"mass": 5.4, "com": Vector2(0, 20), "inertia_radius": 21.0,
			"shapes": [PartSpec.capsule(Vector2(0, 2), Vector2(0, 42), 18.0)], "weapon": 0.7, "bone": 11.5, "toughness": 1.3,
		},
		{
			"attach": Vector2(0, 48), "rest_deg": 38.0, "far_deg": 2.0, "lo_deg": -70.0, "hi_deg": 70.0, "torque": 4.4e6, "max_speed": 20.0,
			"mass": 3.0, "com": Vector2(4, 32), "inertia_radius": 24.0, "hinge": Vector2(0, 54),
			"shapes": [PartSpec.capsule(Vector2(0, 3), Vector2(0, 50), 9.0), PartSpec.capsule(Vector2(-2, 59), Vector2(30, 34), 6.5, &"foot")],
			"weapon": 1.15, "bone": 10.5, "toughness": 1.2, "friction": 1.4,
		})
	for i in parts.size():
		if not String(parts[i].id).begins_with("forearm"):
			continue
		var arm := RaisedForearm.new()
		for p in parts[i].get_property_list():
			if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				arm.set(p.name, parts[i].get(p.name))
		parts[i] = arm
