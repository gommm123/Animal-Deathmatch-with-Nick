class_name TigerModel
extends RefCounted
## Long, loose and loaded: shoulder blades higher than the spine, a slung belly,
## ears flat, and a snarl that folds the whole face back off the teeth.
## Stripes are inked by the shader, on skin and hair alike.

const FUR := Color("884e23")
const DARK := Color("5e3216")
const CREAM := Color("a8977a")
const PALE := Color("8f7a5e")
const NOSE := Color("3a2522")
const LIP := Color("1a0f0d")
const GUM := Color("6e2426")
const MOUTH := Color("2c0909")
const THROAT := Color("070202")
const TONGUE := Color("96484a")
const SOCKET := Color("0e0907")
const CLAW := Color("a8946c")
const TOOTH := Color("b8a98c")


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Sculpt.new(spec, 28.0)
	m.nose = Vector3(68, -4, 0)
	_trunk(m)
	_limbs(m)
	_head(m)
	return m


static func _trunk(m: Sculpt) -> void:
	m.fur = 4.5
	m.ball("pelvis", Vector3(2, -4, 0), Vector3(40, 33, 28), FUR, 12)
	m.ball("pelvis", Vector3(-6, 0, 16), Vector3(28, 34, 17), FUR, 7)
	m.ball("pelvis", Vector3(-14, -18, 13), Vector3(11, 12, 9), FUR, 6)
	m.ball("pelvis", Vector3(40, 0, 0), Vector3(40, 31, 26), FUR, 14)
	m.fur = 7.0
	m.ball("pelvis", Vector3(38, 22, 0), Vector3(40, 15, 17), CREAM, 9)
	m.fur = 4.5
	# Ribcage, lats, and shoulder blades that ride above the back
	m.ball("chest", Vector3(28, 0, 0), Vector3(44, 38, 32), FUR, 14)
	m.ball("chest", Vector3(60, -2, 0), Vector3(36, 40, 33), FUR, 12)
	m.ball("chest", Vector3(20, 4, 25), Vector3(32, 24, 11), FUR, 6)
	m.ball("chest", Vector3(50, -22, 15), Vector3(20, 25, 10), FUR, 10, 0, 0, 14)
	m.groove("chest", [Vector3(36, -46, 0), Vector3(66, -46, 0)], 3.6, 9)
	m.fur = 7.0
	m.ball("chest", Vector3(66, 26, 0), Vector3(32, 20, 21), CREAM, 9)
	m.fur = 7.5
	m.cone("neck", Vector3(-4, 0, 0), Vector3(34, 0, 0), 30, 27, FUR, 10)
	m.ball("neck", Vector3(18, 19, 0), Vector3(26, 15, 19), CREAM, 7)
	m.stain("chest", Vector3(34, -46, 0), Vector3(66, 24, 22), Color(DARK, 0.6), 12)
	m.stain("pelvis", Vector3(24, -42, 0), Vector3(66, 24, 22), Color(DARK, 0.6), 12)


static func _limbs(m: Sculpt) -> void:
	m.fur = 3.6
	m.ball("upper_arm", Vector3(2, -4, -2), Vector3(25, 30, 17), FUR, 9)
	m.ball("upper_arm", Vector3(-11, 22, 2), Vector3(12, 25, 12), FUR, 4)
	m.ball("upper_arm", Vector3(10, 24, 3), Vector3(11, 22, 11), FUR, 4)
	m.cone("upper_arm", Vector3(0, 8, 0), Vector3(0, 56, 0), 17, 13.5, FUR, 7)
	m.ball("forearm", Vector3(-10, 1, 0), Vector3(7, 9, 8), FUR, 5)
	m.ball("forearm", Vector3(5, 12, 3), Vector3(12, 21, 11), FUR, 5)
	m.cone("forearm", Vector3(0, 0, 0), Vector3(1, 52, 0), 14, 10.5, FUR, 7)
	m.ball("forearm", Vector3(5, 62, 0), Vector3(16, 10.5, 15), CREAM, 5)
	m.ball("thigh", Vector3(0, 6, -2), Vector3(29, 36, 19), FUR, 10)
	m.ball("thigh", Vector3(12, 24, 4), Vector3(14, 28, 13), FUR, 4)
	m.ball("thigh", Vector3(-14, 26, 2), Vector3(11, 27, 11), FUR, 4)
	m.cone("thigh", Vector3(0, 12, 0), Vector3(0, 54, 0), 20, 13, FUR, 8)
	m.ball("shin", Vector3(-7, 10, 1), Vector3(10, 17, 9), FUR, 4)
	m.cone("shin", Vector3(0, 0, 0), Vector3(-2, 50, 0), 12.5, 8, FUR, 7)
	m.ball("shin", Vector3(-9, 50, 0), Vector3(6.5, 9, 5.5), FUR, 4)
	m.ball("shin", Vector3(9, 58, 0), Vector3(20, 9, 12), CREAM, 5)
	m.cone("tail_1", Vector3(12, 0, 0), Vector3(-52, 0, 0), 10, 7, FUR, 6)
	m.cone("tail_2", Vector3(4, 0, 0), Vector3(-50, 0, 0), 7, 6.4, FUR, 4)
	m.cone("tail_3", Vector3(4, 0, 0), Vector3(-34, 0, 0), 6.4, 6, FUR, 4)
	m.ball("tail_3", Vector3(-42, 0, 0), Vector3(14, 7, 7), LIP, 4)
	for i in 4:
		var z := (i - 1.5) * 7.8
		var back := absf(i - 1.5) * 2.4
		m.fur = 2.4
		m.ball("forearm", Vector3(19 - back, 61, z), Vector3(10, 8.5, 4.9), CREAM, 1.6, 14)
		m.ball("shin", Vector3(27 - back, 57, z * 0.8), Vector3(8.5, 7, 3.9), CREAM, 1.6, 12)
		m.fur = 0.0
		m.spike("forearm", Vector3(25 - back, 59, z), Vector3(40 - back * 1.2, 72, z * 1.12), 2.5, CLAW, Vector3(4.5, -4.5, 0))
		m.spike("shin", Vector3(33 - back, 56, z * 0.8), Vector3(43 - back, 65, z * 0.84), 1.9, CLAW, Vector3(2.5, -3, 0))


static func _head(m: Sculpt) -> void:
	# Skull: broad, flat, all cheekbone and jaw muscle
	m.fur = 4.0
	m.ball("head", Vector3(10, -9, 0), Vector3(28, 24, 26), FUR, 7)
	m.ball("head", Vector3(12, 0, 19), Vector3(20, 17, 12), FUR, 6, 0, 14)
	m.fur = 10.0
	m.ball("head", Vector3(-6, 10, 21), Vector3(15, 22, 11), CREAM, 7, 0, 18)
	m.fur = 3.0
	m.ball("head", Vector3(22, -24, 0), Vector3(17, 7, 13), FUR, 6, 10)
	m.groove("head", [Vector3(8, -34, 0), Vector3(30, -28, 0), Vector3(38, -21, 0)], 1.8, 5)
	# Ears pinned back
	m.fur = 4.0
	m.cone("head", Vector3(-2, -23, 19), Vector3(-15, -31, 28), 9.0, 4.2, DARK, 5)
	m.dent("head", Vector3(-3, -30, 27), Vector3(11, 5, 4.4), 2.4, SOCKET, -30, -34, 40)
	# Muzzle: long heavy bridge, swollen flews dragged up off the fangs
	m.fur = 2.0
	m.cone("head", Vector3(28, -5, 0), Vector3(57, -3, 0), 16, 11, FUR, 6)
	m.cone("head", Vector3(28, -16, 0), Vector3(62, -10, 0), 8, 6.6, FUR, 4)
	m.ball("head", Vector3(54, 1, 8.5), Vector3(13, 9, 8), CREAM, 4)
	m.ball("head", Vector3(44, 3, 13), Vector3(12, 8, 6), CREAM, 4)
	m.fur = 0.0
	for i in 4:
		var x := 38.0 + i * 5.4
		m.crease("head", [Vector3(x, -24 + i * 1.6, 0.5), Vector3(x + 2, -14 + i, 9.5), Vector3(x + 1, -4, 17)], 1.4, 2.0)
	m.crease("head", [Vector3(66, -2, 6), Vector3(54, -7, 14), Vector3(38, -3, 21)], 1.3, 2.4)
	for i in 3:
		m.crease("head", [Vector3(62 - i * 1.0, 0.5 + i * 2.6, 12), Vector3(48, 0.5 + i * 2.8, 20)], 0.6, 1.0)
	m.crease("head", [Vector3(44, -10, 11), Vector3(36, -6, 19), Vector3(24, -6, 27)], 1.0, 2.0)
	m.strip("head", [Vector3(24, 16, 17), Vector3(36, 10, 17.5), Vector3(48, 8.5, 16), Vector3(59, 8, 12.5), Vector3(66, 5, 3)], 2.8, 2.0, LIP, 1.8)
	m.ball("head", Vector3(65, -7.5, 0), Vector3(5, 3.8, 6.6), NOSE, 2.6)
	m.ball("head", Vector3(66, -4, 0), Vector3(4, 4, 3.6), NOSE, 2.4)
	m.dent("head", Vector3(69.5, -6.4, 4.2), Vector3(4, 1.7, 2.6), 1.1, THROAT, 0, 14, 30)
	m.groove("head", [Vector3(71, -3, 0), Vector3(68, 4, 0)], 0.9, 1.2, THROAT)
	# Eyes: narrow, amber, kohl-black corners running to the nose
	m.fur = 2.4
	m.strip("head", [Vector3(43, -15.5, 6), Vector3(38, -20, 12), Vector3(29, -23, 18.5)], 4.4, 3.4, FUR, 6)
	m.fur = 0.0
	m.stain("head", Vector3(38, -13, 15), Vector3(7, 5, 6), Color(SOCKET, 0.85), 4)
	m.eye(Vector3(35.2, -13.4, 12.2), 4.0, Vector3(1, 0.04, 0.40), Color("8a6a16"), 0.35)
	m.groove("head", [Vector3(43, -13, 10), Vector3(50, -8, 9)], 1.1, 2.0, SOCKET)
	m.lids(Vector3(35.2, -13.4, 12.2), 4.0, Vector3(1, 0.04, 0.40), Color("2a1a10"), SOCKET, 24, 0.46)
	m.stain("head", Vector3(36, -5, 18), Vector3(8, 4, 6), Color(PALE, 0.9), 3)
	# Mouth
	m.fur = 3.0
	m.ball("head", Vector3(20, 12, 15), Vector3(11, 11, 6), FUR, 5)
	m.ball("jaw", Vector3(2, 3, 14), Vector3(11, 9, 6), CREAM, 5)
	m.fur = 0.0
	m.dent("head", Vector3(41, 12, 0), Vector3(25, 9, 10.5), 2, MOUTH)
	m.dent("head", Vector3(21, 15, 0), Vector3(17, 11, 11), 3, THROAT)
	m.dent("jaw", Vector3(18, -4, 0), Vector3(20, 8, 9), 2, MOUTH)
	m.fur = 3.0
	m.cone("jaw", Vector3(0, 6, 0), Vector3(33, 7, 0), 11.5, 8.6, CREAM, 5)
	m.fur = 5.0
	m.ball("jaw", Vector3(34, 8, 0), Vector3(7, 7, 8), CREAM, 4)
	m.fur = 9.0
	m.ball("jaw", Vector3(0, 12, 9), Vector3(12, 8, 8), CREAM, 5)
	m.fur = 0.0
	m.strip("jaw", [Vector3(2, -3, 15.5), Vector3(12, 0, 12.4), Vector3(26, 1, 9.6), Vector3(36, 1, 7), Vector3(41, 1.5, 1.5)], 2.7, 2.1, LIP, 1.8)
	m.late = true
	m.strip("head", [Vector3(32, 9, 12), Vector3(46, 8, 11), Vector3(58, 7, 8), Vector3(63, 5, 2)], 2.6, 2.2, GUM, 1.4)
	m.strip("jaw", [Vector3(8, 0, 9.4), Vector3(24, 0, 7.6), Vector3(35, 0, 5.8), Vector3(38, 0, 1)], 2.4, 2.1, GUM, 1.4)
	m.ball("jaw", Vector3(16, -1, 0), Vector3(17, 3.8, 6.4), TONGUE, 3, 4)
	m.ball("jaw", Vector3(28, -3.4, 0), Vector3(7, 2.6, 5.2), TONGUE, 3, 16)
	m.late = false
	# Teeth: four sabres, the rest shears
	m.spike("head", Vector3(58, 7, 8.6), Vector3(59.5, 21.5, 9.6), 3.2, TOOTH, Vector3(2.6, 0, 0.6))
	m.spike("jaw", Vector3(34.5, 0, 6.6), Vector3(36.6, -13.5, 7.6), 2.8, TOOTH, Vector3(2.0, 0, 0.6))
	var top := [5.0, 8.5, 6.5]
	for i in 3:
		m.spike("head", Vector3(49 - i * 6.6, 8 + i * 0.6, 10.6 + i * 0.7), Vector3(48.5 - i * 6.6, 8 + top[i], 10.8 + i * 0.7), 2.5, TOOTH, Vector3.ZERO, 0.08)
		m.spike("jaw", Vector3(25 - i * 5.6, 0, 7.6 + i * 0.6), Vector3(24.5 - i * 5.6, -4.5 - i * 1.3, 7.9 + i * 0.6), 2.2, TOOTH, Vector3.ZERO, 0.08)
		m.spike("head", Vector3(64 - i * 1.2, 5.5, 1.1 + i * 2.1), Vector3(64.6 - i * 1.2, 10.5, 1.1 + i * 2.1), 1.2, TOOTH, Vector3.ZERO, 0.4)
		m.spike("jaw", Vector3(38.6 - i * 0.9, 0, 1.0 + i * 1.7), Vector3(39.4 - i * 0.9, -4.8, 1.0 + i * 1.7), 1.05, TOOTH, Vector3.ZERO, 0.4)
