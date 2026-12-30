class_name BearModel
extends RefCounted
## From reference/bear_body.jpg and bear_face.jpg: a black mountain with a maned
## hump, pale strokes over the shoulder, legs like tree trunks, and a face that
## is mostly mouth.

const FUR := Color("43301f")
const DARK := Color("21160f")
const LIGHT := Color("84694a")
const MUZZLE := Color("7d5f45")
const NOSE := Color("2b2422")
const LIP := Color("1a1010")
const GUM := Color("5e1d20")
const MOUTH := Color("260708")
const THROAT := Color("070202")
const TONGUE := Color("8c3f40")
const SOCKET := Color("0f0a08")
const HORN := Color("8f7a58")
const TOOTH := Color("b8a98c")


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Sculpt.new(spec, 26.0)
	m.nose = Vector3(92, -8, 0)
	_trunk(m)
	_limbs(m)
	_head(m)
	return m


static func _trunk(m: Sculpt) -> void:
	m.fur = 9.0
	m.ball("pelvis", Vector3(4, -4, 0), Vector3(48, 44, 42), FUR, 14)
	m.ball("pelvis", Vector3(48, 4, 0), Vector3(52, 56, 49), FUR, 16)
	m.ball("pelvis", Vector3(-14, 2, 24), Vector3(34, 40, 23), FUR, 9)
	m.ball("pelvis", Vector3(-46, -8, 0), Vector3(10, 13, 8), DARK, 6)
	m.fur = 13.0
	m.ball("pelvis", Vector3(44, 40, 0), Vector3(48, 22, 30), DARK, 12)
	m.fur = 9.0
	m.ball("chest", Vector3(34, 4, 0), Vector3(54, 53, 46), FUR, 14)
	m.ball("chest", Vector3(18, 8, 36), Vector3(34, 32, 15), FUR, 8)
	m.ball("chest", Vector3(54, -10, 30), Vector3(24, 38, 17), FUR, 12, 0, 0, 10)
	# The hump: muscle over the shoulder blades under a standing mane
	m.fur = 15.0
	m.ball("chest", Vector3(48, -38, 0), Vector3(48, 37, 28), FUR, 18)
	m.ball("chest", Vector3(74, -30, 0), Vector3(30, 28, 26), DARK, 12)
	m.fur = 12.0
	m.ball("chest", Vector3(76, 24, 0), Vector3(30, 34, 36), DARK, 12)
	m.fur = 17.0
	m.cone("neck", Vector3(-6, 2, 0), Vector3(34, 0, 0), 39, 36, DARK, 12)
	m.ball("neck", Vector3(20, 26, 0), Vector3(30, 18, 28), DARK, 10)
	# Pale strokes raking over shoulder and flank, black underneath
	m.stain("chest", Vector3(34, -24, 38), Vector3(34, 34, 26), Color(LIGHT, 0.65), 12)
	m.stain("pelvis", Vector3(34, -20, 32), Vector3(40, 28, 26), Color(LIGHT, 0.55), 14)
	m.stain("chest", Vector3(56, -74, 0), Vector3(50, 16, 14), Color(DARK, 0.9), 8, 17.0)


static func _limbs(m: Sculpt) -> void:
	m.fur = 8.0
	m.ball("upper_arm", Vector3(3, -4, -1), Vector3(29, 33, 23), FUR, 11)
	m.ball("upper_arm", Vector3(-13, 24, 3), Vector3(15, 27, 15), DARK, 5)
	m.ball("upper_arm", Vector3(11, 26, 4), Vector3(14, 24, 14), DARK, 5)
	m.cone("upper_arm", Vector3(0, 8, 0), Vector3(0, 56, 0), 24, 21, DARK, 8)
	m.fur = 7.0
	m.ball("forearm", Vector3(-13, 2, 2), Vector3(9, 11, 10), DARK, 6)
	m.ball("forearm", Vector3(6, 12, 4), Vector3(16, 22, 16), DARK, 6)
	m.cone("forearm", Vector3(0, 0, 0), Vector3(2, 48, 0), 21, 18, DARK, 8)
	m.fur = 11.0
	m.ball("forearm", Vector3(-12, 26, 0), Vector3(9, 22, 11), DARK, 6)
	m.fur = 3.5
	m.ball("forearm", Vector3(6, 62, 0), Vector3(21, 12, 20), DARK, 6)
	m.fur = 9.0
	m.ball("thigh", Vector3(0, 4, -2), Vector3(34, 38, 25), FUR, 11)
	m.ball("thigh", Vector3(14, 22, 5), Vector3(17, 29, 16), DARK, 6)
	m.ball("thigh", Vector3(-16, 26, 2), Vector3(14, 27, 14), DARK, 6)
	m.cone("thigh", Vector3(0, 12, 0), Vector3(0, 52, 0), 25, 18, DARK, 8)
	m.fur = 6.0
	m.ball("shin", Vector3(-8, 10, 2), Vector3(13, 18, 13), DARK, 6)
	m.cone("shin", Vector3(0, 0, 0), Vector3(0, 46, 0), 18.5, 14, DARK, 8)
	m.ball("shin", Vector3(-10, 49, 0), Vector3(9, 9, 9), DARK, 5)
	m.fur = 3.0
	m.ball("shin", Vector3(12, 53, 0), Vector3(29, 10.5, 15.5), DARK, 6)
	# Knuckled toes, each driving a long curved claw
	for i in 5:
		var z := (i - 2) * 8.0
		var back := absf(i - 2.0) * 2.2
		m.fur = 2.0
		m.ball("forearm", Vector3(24 - back, 60, z), Vector3(10, 9, 4.8), DARK, 1.6, 12)
		m.ball("shin", Vector3(36 - back, 52, z * 0.76), Vector3(8, 7, 3.8), DARK, 1.6, 10)
		m.fur = 0.0
		m.spike("forearm", Vector3(31 - back, 58, z), Vector3(52 - back * 1.4, 74, z * 1.12), 3.3, HORN, Vector3(5, -5.5, 0))
		m.spike("shin", Vector3(42 - back, 52, z * 0.78), Vector3(54 - back, 62, z * 0.82), 2.4, HORN, Vector3(2.5, -3, 0))


static func _head(m: Sculpt) -> void:
	# Skull: long flat crown, heavy cheekbones, a ruff as wide as the shoulders
	m.fur = 7.0
	m.ball("head", Vector3(12, -12, 0), Vector3(35, 28, 32), FUR, 8)
	m.fur = 15.0
	m.ball("head", Vector3(-2, 10, 23), Vector3(24, 27, 19), DARK, 9)
	m.fur = 4.0
	m.cone("head", Vector3(16, -4, 28), Vector3(46, 0, 17), 11, 7, FUR, 6)
	m.ball("head", Vector3(26, -30, 0), Vector3(20, 9, 15), FUR, 7, 8)
	m.groove("head", [Vector3(14, -43, 0), Vector3(40, -34, 0), Vector3(50, -27, 0)], 2.4, 6)
	# Ears: set wide and low, thick-rimmed
	m.fur = 5.0
	m.ball("head", Vector3(-8, -31, 26), Vector3(6, 11, 11), DARK, 7, -14, 30, 34)
	m.dent("head", Vector3(-2, -34, 30), Vector3(4, 6.5, 6.5), 3, SOCKET, -14, 30, 34)
	# Muzzle: a boxy ram, skin bunched up in a snarl
	m.fur = 2.4
	m.cone("head", Vector3(36, -4, 0), Vector3(80, -3, 0), 20, 14.5, MUZZLE, 8)
	m.cone("head", Vector3(42, -17, 0), Vector3(84, -13, 0), 9, 7.5, FUR, 5)
	m.ball("head", Vector3(66, 2, 10), Vector3(25, 10, 8), MUZZLE, 5)
	m.fur = 0.0
	for i in 4:
		var x := 52.0 + i * 8.0
		m.crease("head", [Vector3(x - 2, -25, 0.5), Vector3(x + 3, -18, 9), Vector3(x + 1, -6, 18)], 1.7, 2.4)
	m.strip("head", [Vector3(32, 19, 19), Vector3(48, 10, 19), Vector3(66, 8, 17.5), Vector3(81, 7, 13), Vector3(90, 4, 4)], 3.4, 2.4, LIP, 2.0)
	# Broad stippled nose, nostrils flared
	m.ball("head", Vector3(89, -11, 0), Vector3(7.5, 7.5, 9.5), NOSE, 3.5)
	m.ball("head", Vector3(91, -11.5, 6.6), Vector3(5.5, 5, 4.2), NOSE, 2)
	m.dent("head", Vector3(97.5, -11, 5.0), Vector3(6, 3.4, 2.7), 1.2, THROAT, 0, 14, 28)
	m.groove("head", [Vector3(97.5, -10, 0), Vector3(95, 2, 0)], 1.2, 1.5, THROAT)
	# Eyes: small, close, buried under a brow that never lifts
	m.fur = 3.0
	m.ball("head", Vector3(41, -25, 12.5), Vector3(12, 5.2, 9), FUR, 6, 8, 24, -26)
	m.fur = 0.0
	m.lids(Vector3(43.4, -17.0, 14.6), 4.0, Vector3(1, 0.05, 0.42), Color("2a1d15"), SOCKET, 22, 0.48)
	m.eye(Vector3(43.4, -17.0, 14.6), 4.0, Vector3(1, 0.05, 0.42), Color("6b2c0c"))
	m.stain("head", Vector3(46, -17, 18), Vector3(8, 6, 7), Color(SOCKET, 0.85), 5)
	m.crease("head", [Vector3(52, -20, 8), Vector3(47, -10, 17), Vector3(36, -9, 25)], 1.2, 2.2)
	m.crease("head", [Vector3(55, -16, 10), Vector3(50, -5, 18), Vector3(38, -3, 26)], 1.0, 2.0)
	# Mouth: hollowed right back into the cheeks
	m.fur = 5.0
	m.ball("head", Vector3(28, 15, 17), Vector3(13, 13, 7), DARK, 6)
	m.ball("jaw", Vector3(2, 4, 16), Vector3(14, 11, 7), DARK, 6)
	m.fur = 0.0
	m.dent("head", Vector3(56, 14, 0), Vector3(34, 11, 12.5), 2, MOUTH)
	m.dent("head", Vector3(30, 18, 0), Vector3(22, 13, 13), 3, THROAT)
	m.dent("jaw", Vector3(24, -4, 0), Vector3(27, 9, 10.5), 2, MOUTH)
	m.fur = 4.0
	m.cone("jaw", Vector3(0, 8, 0), Vector3(44, 9, 0), 14, 10.5, FUR, 6)
	m.ball("jaw", Vector3(46, 8, 0), Vector3(9, 8.5, 10), MUZZLE, 5)
	m.fur = 14.0
	m.ball("jaw", Vector3(0, 16, 0), Vector3(18, 9, 14), DARK, 7)
	m.fur = 0.0
	m.strip("jaw", [Vector3(2, -4, 18), Vector3(14, 0, 14.5), Vector3(32, 1, 11.5), Vector3(48, 1, 9), Vector3(55, 2, 2)], 3.2, 2.6, LIP, 2.0)
	m.late = true
	m.strip("head", [Vector3(42, 9, 14), Vector3(62, 8, 13), Vector3(80, 7, 9.5), Vector3(88, 5, 2)], 3.0, 2.6, GUM, 1.5)
	m.strip("jaw", [Vector3(10, 0, 11), Vector3(30, 0, 9), Vector3(46, 0, 7), Vector3(51, 0, 1)], 2.8, 2.6, GUM, 1.5)
	m.ball("jaw", Vector3(20, -1, 0), Vector3(22, 4.5, 7.5), TONGUE, 3, 4)
	m.ball("jaw", Vector3(37, -4, 0), Vector3(9, 3.2, 6.2), TONGUE, 3, 16)
	m.late = false
	# Teeth: ragged, crowded, no two alike
	m.spike("head", Vector3(81, 8, 9.5), Vector3(83.5, 23.5, 10.5), 3.5, TOOTH, Vector3(2.4, 0, 0.8))
	m.spike("jaw", Vector3(46, 0, 7.6), Vector3(49, -17.5, 8.6), 3.2, TOOTH, Vector3(2.2, 0, 0.8))
	var top := [8.0, 6.5, 10.0, 7.0, 8.5]
	var low := [9.0, 7.0, 10.5, 8.0, 6.0]
	for i in 5:
		m.spike("head", Vector3(74 - i * 7.2, 8.5 + i * 0.5, 11.5 + i * 0.7), Vector3(75 - i * 7.0, 8.5 + top[i], 11.7 + i * 0.7), 2.7, TOOTH, Vector3.ZERO, 0.12)
		m.spike("jaw", Vector3(39 - i * 6.6, 0, 8.2 + i * 0.6), Vector3(40.5 - i * 6.6, -low[i], 8.6 + i * 0.6), 2.4, TOOTH, Vector3.ZERO, 0.1)
	for i in 3:
		m.spike("head", Vector3(88.5 - i * 1.4, 6, 1.6 + i * 2.7), Vector3(89.5 - i * 1.4, 13.5 - i * 0.8, 1.7 + i * 2.8), 1.7, TOOTH, Vector3.ZERO, 0.35)
		m.spike("jaw", Vector3(51.5 - i * 1.2, -0.5, 1.4 + i * 2.3), Vector3(53 - i * 1.2, -9.5 + i * 1.4, 1.5 + i * 2.4), 1.5, TOOTH, Vector3.ZERO, 0.2)
