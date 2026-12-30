class_name CrocodileModel
extends RefCounted
## One long armoured animal, low and wide: the hide runs unbroken from nostrils
## to tail tip. A flat arrowhead of a skull, jaw muscles like sandbags, and
## teeth that never quite fit behind the lips.

const HIDE := Color("57523a")
const DARK := Color("33301f")
const LIGHT := Color("746b4b")
const BELLY := Color("a0936c")
const TOOTH := Color("aa9c80")
const GUM := Color("7a4a40")
const MOUTH := Color("8a5a4c")
const THROAT := Color("120504")
const TONGUE := Color("9a6a5a")
const INK := Color("0b0c08")
const CLAW := Color("2b271c")


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Sculpt.new(spec, 24.0)
	m.nose = Vector3(134, 0, 0)
	_trunk(m)
	_armour(m)
	_legs(m)
	_head(m)
	return m


static func _trunk(m: Sculpt) -> void:
	# Barrel: wider than tall, belly slung between the legs, skin in folds
	m.ball("pelvis", Vector3(22, 1, 0), Vector3(54, 25, 35), HIDE, 14)
	m.cone("pelvis", Vector3(-24, 0, 0), Vector3(58, 0, 0), 24, 27, HIDE, 12)
	m.ball("belly", Vector3(34, 4, 0), Vector3(58, 28, 44), HIDE, 14)
	m.cone("belly", Vector3(0, 0, 0), Vector3(66, 0, 0), 28, 28, HIDE, 12)
	m.ball("chest", Vector3(26, 2, 0), Vector3(48, 27, 39), HIDE, 14)
	m.cone("chest", Vector3(0, 0, 0), Vector3(58, -2, 0), 28, 26, HIDE, 12)
	for p: Array in [["pelvis", 22, 34], ["belly", 34, 38], ["chest", 26, 34]]:
		m.ball(p[0], Vector3(p[1], 16, 0), Vector3(46, 17, p[2] * 0.88), BELLY, 6)
	for x: float in [2.0, 22.0, 44.0]:
		m.groove("belly", [Vector3(x, -8, 45), Vector3(x + 5, 8, 47), Vector3(x + 1, 22, 38)], 2.0, 5)
	m.groove("chest", [Vector3(52, -14, 34), Vector3(58, 4, 36), Vector3(54, 22, 28)], 2.4, 5)
	# Neck as thick as the skull, jowls of solid jaw muscle
	m.cone("neck", Vector3(-4, 0, 0), Vector3(30, -1, 0), 27, 25, HIDE, 12)
	m.ball("neck", Vector3(16, 4, 17), Vector3(24, 18, 17), HIDE, 7)
	m.ball("neck", Vector3(14, 16, 0), Vector3(24, 12, 22), BELLY, 6)
	m.groove("neck", [Vector3(2, -14, 28), Vector3(6, 6, 34), Vector3(2, 20, 24)], 2.2, 5)
	# Tail: four links, one flattened muscle
	m.cone("tail_1", Vector3(14, 0, 0), Vector3(-76, 0, 0), 25, 18, HIDE, 14)
	m.ball("tail_1", Vector3(-6, 4, 15), Vector3(40, 15, 11), HIDE, 7)
	m.ball("tail_1", Vector3(-30, 10, 0), Vector3(50, 11, 15), BELLY, 6)
	m.cone("tail_2", Vector3(6, 0, 0), Vector3(-74, 0, 0), 18, 13, HIDE, 12)
	m.ball("tail_2", Vector3(-34, 8, 0), Vector3(44, 8, 10), BELLY, 6)
	m.cone("tail_3", Vector3(6, 0, 0), Vector3(-70, 0, 0), 13, 9, HIDE, 10)
	m.cone("tail_4", Vector3(6, 0, 0), Vector3(-62, 0, 0), 9, 3.2, HIDE, 8)
	for p: Array in [["pelvis", 18, 60, 20], ["belly", 32, 66, 24], ["chest", 28, 60, 22], ["neck", 10, 40, 22], ["tail_1", -32, 60, 12], ["tail_2", -34, 60, 9], ["tail_3", -30, 60, 7]]:
		m.stain(p[0], Vector3(p[1], -26, 0), Vector3(p[2], 15, p[3]), Color(DARK, 0.85), 9)


## Bony keels in uneven rows: worn, chipped, some longer than others.
static func _armour(m: Sculpt) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for p: Array in [["pelvis", 0, 5, -26, 34], ["belly", 4, 5, -28, 42], ["chest", 2, 4, -27, 37]]:
		for i in int(p[2]):
			var x := float(p[1]) + i * 13.5
			for row: Array in [[6.0, 0.0, 6.0], [17.0, 2.6, 5.4], [28.0, 8.5, 4.6]]:
				var tall := rng.randf_range(3.0, 7.0)
				var at := Vector3(x + rng.randf_range(-1.5, 1.5) + (6.0 if row[0] == 17.0 else 0.0), float(p[3]) + float(row[1]) + 2.0, row[0])
				m.cone(p[0], at + Vector3(4, 1, 0), at + Vector3(-5, -tall, row[0] * 0.05), row[2], 1.3, DARK, 3.0)
	for i in 3:
		for z: float in [7.0, 18.0]:
			m.cone("neck", Vector3(4 + i * 10, -22 + z * 0.12, z), Vector3(-2 + i * 10, -31 + z * 0.2 + i, z * 1.05), 6.0, 1.4, DARK, 3.0)
	for p: Array in [["tail_1", 6, 21], ["tail_2", 5, 15], ["tail_3", 5, 11]]:
		for i in int(p[1]):
			var tall := rng.randf_range(8.0, 13.0)
			var z := 6.5 - i * 0.7 if p[0] == "tail_1" else 0.0
			m.cone(p[0], Vector3(-2 - i * 13.5, -float(p[2]) + 5 + i * 0.7, z), Vector3(-13 - i * 13.5, -float(p[2]) - tall + 4 + i * 0.7, z * 1.2), 6.0, 1.2, DARK, 3.0)
	for i in 4:
		m.cone("tail_4", Vector3(-4 - i * 13, -6 + i * 1.3, 0), Vector3(-13 - i * 13, -15 + i * 1.9, 0), 4.6 - i * 0.7, 0.9, DARK, 2.5)


static func _legs(m: Sculpt) -> void:
	m.cone("upper_arm", Vector3(0, -6, -10), Vector3(0, 4, 4), 17, 15, HIDE, 11)
	m.ball("upper_arm", Vector3(5, 6, 8), Vector3(13, 16, 11), HIDE, 5)
	m.cone("upper_arm", Vector3(0, 2, 4), Vector3(0, 27, 4), 14, 11, HIDE, 8)
	m.cone("forearm", Vector3(0, 0, 4), Vector3(0, 22, 7), 11.5, 8, HIDE, 7)
	m.ball("forearm", Vector3(4, 30, 8), Vector3(14, 6.5, 13), DARK, 5)
	m.cone("thigh", Vector3(0, -6, -10), Vector3(0, 6, 4), 21, 18, HIDE, 11)
	m.ball("thigh", Vector3(6, 8, 8), Vector3(16, 19, 13), HIDE, 5)
	m.cone("thigh", Vector3(0, 4, 4), Vector3(0, 30, 4), 17, 12, HIDE, 8)
	m.cone("shin", Vector3(0, 0, 4), Vector3(-2, 22, 7), 12, 8, HIDE, 7)
	m.ball("shin", Vector3(6, 23, 8), Vector3(16, 6.5, 14), DARK, 5, 28)
	for i in 4:
		var z := 8 + (i - 1.5) * 8.2
		m.cone("forearm", Vector3(10, 30, z), Vector3(23, 32, z * 1.12), 4.6, 3.6, DARK, 1.8)
		m.cone("shin", Vector3(13, 19, z), Vector3(27, 15, z * 1.12), 4.6, 3.6, DARK, 1.8)
		m.spike("forearm", Vector3(24, 31, z * 1.12), Vector3(35, 37, z * 1.22), 2.7, CLAW, Vector3(2, -2.5, 0))
		m.spike("shin", Vector3(28, 14, z * 1.12), Vector3(39, 15, z * 1.22), 2.7, CLAW, Vector3(2, -2.5, 0))


static func _head(m: Sculpt) -> void:
	# Flat table of a skull with a hard edge, cheeks bulging out behind the jaw
	m.ball("head", Vector3(12, -8, 0), Vector3(28, 14, 27), HIDE, 7)
	m.strip("head", [Vector3(-8, -17, 17), Vector3(10, -18, 18), Vector3(24, -19, 14)], 6.0, 5.0, DARK, 4)
	m.ball("head", Vector3(2, 2, 25), Vector3(24, 16, 14), HIDE, 7)
	m.ball("head", Vector3(24, 4, 20), Vector3(22, 11, 10), HIDE, 6)
	# Snout: broad wedge, pinched, then a blunt club at the nostrils
	m.cone("head", Vector3(34, -2, 0), Vector3(94, 0, 0), 15, 9.5, HIDE, 8)
	m.ball("head", Vector3(56, 1, 10), Vector3(36, 8.5, 13), HIDE, 6, 0, -5)
	m.ball("head", Vector3(84, 2, 9), Vector3(18, 7, 9), HIDE, 5)
	m.ball("head", Vector3(118, 0, 0), Vector3(18, 9, 16), HIDE, 7)
	m.ball("head", Vector3(127, -7, 6), Vector3(8, 5, 5.5), DARK, 3)
	m.dent("head", Vector3(131, -12, 6), Vector3(5, 3.2, 2.4), 1.4, INK, 0, 24)
	m.strip("head", [Vector3(38, -15, 9), Vector3(58, -11, 6), Vector3(78, -9, 5), Vector3(96, -9, 4)], 3.4, 2.4, DARK, 3)
	for i in 6:
		m.cone("head", Vector3(44 + i * 12, -6 + i * 0.3, 14 - i * 0.7), Vector3(40 + i * 12, -10 + i * 0.5, 15 - i * 0.7), 3.6, 1.6, DARK, 2.4)
	m.groove("head", [Vector3(38, -10, 17), Vector3(66, -4, 17), Vector3(94, -3, 12)], 1.4, 3)
	# Eyes: on top, hooded by bone, no wider than they need to be
	m.ball("head", Vector3(26, -20, 14), Vector3(13, 8.5, 9), HIDE, 4)
	m.ball("head", Vector3(27, -26, 14), Vector3(12, 3.4, 6.4), DARK, 4, 8, 14, -16)
	m.lids(Vector3(28.6, -20.4, 16.6), 4.9, Vector3(0.75, 0.0, 0.72), HIDE, INK, 14, 0.56)
	m.eye(Vector3(28.6, -20.4, 16.6), 4.9, Vector3(0.75, 0.0, 0.72), Color("8f7012"), 0.9)
	m.groove("head", [Vector3(18, -14, 24), Vector3(30, -13, 23), Vector3(42, -12, 17)], 1.4, 2.6)
	# Lip line wanders over every root
	m.strip("head", [Vector3(26, 11, 24), Vector3(44, 8, 21.5), Vector3(62, 10, 19), Vector3(78, 7, 15), Vector3(92, 8, 13), Vector3(108, 9, 15.5), Vector3(122, 8, 13), Vector3(133, 6, 4)], 3.4, 3.0, LIGHT, 2.4)
	# Mouth
	m.dent("head", Vector3(76, 13, 0), Vector3(62, 9, 13), 2, MOUTH)
	m.dent("head", Vector3(24, 14, 0), Vector3(20, 10, 15), 3, THROAT)
	m.dent("jaw", Vector3(48, -3, 0), Vector3(56, 7, 10), 2, MOUTH)
	m.ball("jaw", Vector3(-4, 3, 20), Vector3(20, 13, 11), HIDE, 7)
	m.cone("jaw", Vector3(-8, 6, 0), Vector3(40, 7, 0), 15, 11, BELLY, 8)
	m.ball("jaw", Vector3(48, 7, 8), Vector3(46, 7, 10), BELLY, 6, 0, -4)
	m.ball("jaw", Vector3(100, 6, 0), Vector3(17, 7, 14), BELLY, 6)
	m.strip("jaw", [Vector3(4, -1, 20), Vector3(24, 1, 17), Vector3(46, 2, 15.5), Vector3(70, 1, 12.5), Vector3(94, 2, 13), Vector3(112, 2, 9), Vector3(117, 3, 2)], 3.6, 3.0, HIDE, 2.6)
	m.late = true
	m.strip("head", [Vector3(40, 8, 17), Vector3(70, 8, 14), Vector3(92, 7, 11), Vector3(110, 7, 12.5), Vector3(127, 6, 6)], 2.8, 2.4, GUM, 1.5)
	m.strip("jaw", [Vector3(14, 1, 14), Vector3(46, 1, 12), Vector3(74, 1, 9.5), Vector3(98, 1, 10), Vector3(112, 1, 4)], 2.8, 2.4, GUM, 1.5)
	m.ball("jaw", Vector3(38, 1, 0), Vector3(40, 3.6, 8), TONGUE, 3)
	m.late = false
	# Teeth: crooked, stained, some snapped short, big fourth fangs outside the lip
	var up := [7.0, 10.0, 6.0, 9.0, 15.0, 7.5, 5.0, 8.0, 14.0, 11.0, 6.5, 8.0]
	for i in 12:
		var x := 40.0 + i * 7.6
		var w: float = lerpf(18.5, 12.0, i / 8.0) if i < 8 else [13.2, 14.2, 13.2, 10.0][i - 8]
		m.spike("head", Vector3(x, 9, w), Vector3(x + [1.5, -1.0, 2.0][i % 3], 9 + up[i], w + 1.6), 2.0 + up[i] * 0.09, TOOTH, Vector3(0.4, 0, 0.9))
	for z: float in [2.6, 6.4]:
		m.spike("head", Vector3(133 - z * 0.7, 7, z), Vector3(135 - z * 0.7, 15 + z * 0.4, z * 1.15), 2.1, TOOTH, Vector3(1, 0, 0))
	var down := [6.0, 8.5, 5.5, 9.0, 6.0, 11.0, 5.0, 7.0, 6.0, 9.0, 15.0]
	for i in 11:
		var x := 18.0 + i * 8.0
		var w: float = lerpf(16.5, 11.5, i / 8.0) if i < 9 else [12.6, 13.4][i - 9]
		m.spike("jaw", Vector3(x, 0, w), Vector3(x + [-1.0, 1.6, 0.4][i % 3], -down[i], w + 1.4), 1.9 + down[i] * 0.09, TOOTH, Vector3(0.4, 0, 0.9))
	m.spike("jaw", Vector3(113, 1, 4.0), Vector3(116, -9, 4.8), 2.2, TOOTH, Vector3(1, 0, 0))
