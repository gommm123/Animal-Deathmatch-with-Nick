class_name GorillaModel
extends RefCounted
## From reference/gorilla_body.jpg and gorilla_face.jpg: knuckles down, bare
## plated chest, shaggy forearms, a shelf of brow over a creased leather face
## that opens far too wide.

const FUR := Color("4b4641")
const DARK := Color("292624")
const SILVER := Color("8b8780")
const SKIN := Color("5d534f")
const SKIN_DARK := Color("3f3835")
const SKIN_LIGHT := Color("70645e")
const LIP := Color("231b1b")
const GUM := Color("452022")
const MOUTH := Color("2a0a0b")
const THROAT := Color("060202")
const TONGUE := Color("8a4a48")
const SOCKET := Color("0e0b0b")
const NAIL := Color("26201d")
const TOOTH := Color("b9ac92")


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Sculpt.new(spec, 26.0)
	m.nose = Vector3(66, -6, 0)
	_trunk(m)
	_arms(m)
	_legs(m)
	_head(m)
	return m


static func _trunk(m: Sculpt) -> void:
	m.fur = 7.0
	m.ball("pelvis", Vector3(4, 2, 0), Vector3(36, 36, 35), FUR, 12)
	m.ball("pelvis", Vector3(-10, 6, 18), Vector3(24, 30, 18), DARK, 8)
	m.ball("pelvis", Vector3(36, 6, 0), Vector3(40, 45, 42), FUR, 14)
	m.fur = 6.0
	m.ball("chest", Vector3(30, 4, 0), Vector3(48, 50, 52), FUR, 14)
	m.ball("chest", Vector3(70, -4, 0), Vector3(40, 46, 56), FUR, 14)
	# Lats, shoulder blades and the great cowl of trapezius
	m.ball("chest", Vector3(26, 0, 42), Vector3(40, 34, 17), FUR, 6, 0, 0, -8)
	m.ball("chest", Vector3(62, -36, 26), Vector3(26, 16, 20), FUR, 7, 0, 10)
	m.cone("chest", Vector3(74, -30, 44), Vector3(100, -14, 14), 19, 26, FUR, 9)
	m.groove("chest", [Vector3(0, -42, 0), Vector3(40, -46, 0), Vector3(84, -44, 0)], 3.5, 9)
	m.groove("chest", [Vector3(48, -36, 46), Vector3(44, -16, 60), Vector3(40, 10, 60)], 3.0, 7)
	# Chest: bare, slabbed, split down the breastbone
	m.fur = 0.0
	m.ball("chest", Vector3(72, 36, 22), Vector3(27, 20, 25), SKIN, 5, 0, 0, -14)
	m.ball("chest", Vector3(34, 46, 13), Vector3(20, 11, 13), SKIN_DARK, 5)
	m.groove("chest", [Vector3(98, 46, 0), Vector3(70, 58, 0), Vector3(40, 58, 0)], 3.0, 5)
	m.groove("chest", [Vector3(46, 55, 3), Vector3(46, 52, 20), Vector3(54, 40, 42)], 2.6, 4)
	m.groove("chest", [Vector3(28, 59, 0), Vector3(28, 56, 16)], 2.0, 4)
	# Fibres fanning across the breast, veins over the ribs
	for i in 5:
		m.crease("chest", [Vector3(90 - i * 9, 54, 4), Vector3(86 - i * 6, 52, 20), Vector3(82 - i * 3.5, 42, 40)], 1.5, 2.6)
	m.stain("pelvis", Vector3(52, 46, 0), Vector3(26, 16, 24), Color(SKIN_DARK, 1.0), 7, 0.0)
	# Silver saddle
	m.stain("pelvis", Vector3(24, -36, 0), Vector3(46, 26, 40), Color(SILVER, 0.85), 14)
	m.stain("chest", Vector3(10, -40, 0), Vector3(34, 24, 38), Color(SILVER, 0.6), 14)
	m.fur = 9.0
	m.cone("neck", Vector3(-8, -4, 0), Vector3(24, -4, 0), 37, 32, DARK, 12)


static func _arms(m: Sculpt) -> void:
	# Shoulder: three heads of muscle you could climb
	m.fur = 4.0
	m.ball("upper_arm", Vector3(-2, -4, -4), Vector3(36, 36, 28), FUR, 11)
	m.ball("upper_arm", Vector3(16, 4, 8), Vector3(17, 30, 19), FUR, 4, 0, 0, 8)
	m.ball("upper_arm", Vector3(-18, 4, 8), Vector3(17, 30, 18), FUR, 4, 0, 0, 8)
	m.ball("upper_arm", Vector3(-1, 4, 17), Vector3(14, 32, 14), FUR, 4)
	m.ball("upper_arm", Vector3(13, 42, 3), Vector3(15, 26, 16), FUR, 5)
	m.ball("upper_arm", Vector3(-13, 42, 4), Vector3(14, 30, 17), DARK, 5)
	m.cone("upper_arm", Vector3(0, 10, 0), Vector3(0, 76, 0), 23, 18, FUR, 8)
	m.stain("upper_arm", Vector3(2, 46, 20), Vector3(5, 30, 8), Color(DARK, 0.7), 5)
	# Forearm: hair hanging off it in ropes
	m.fur = 9.0
	m.ball("forearm", Vector3(-15, 0, 2), Vector3(10, 13, 11), DARK, 6)
	m.ball("forearm", Vector3(8, 20, 5), Vector3(19, 32, 19), FUR, 6)
	m.fur = 14.0
	m.ball("forearm", Vector3(-12, 28, 3), Vector3(16, 32, 17), DARK, 6)
	m.fur = 9.0
	m.cone("forearm", Vector3(0, 8, 0), Vector3(1, 72, 0), 22, 16, FUR, 8)
	# Fist: knuckles first
	m.fur = 0.0
	m.ball("forearm", Vector3(2, 87, 0), Vector3(20, 17, 21), SKIN_DARK, 6)
	for i in 4:
		var z := (i - 1.5) * 10.6
		var drop := absf(i - 1.5) * 1.8
		m.ball("forearm", Vector3(19, 82 + drop, z), Vector3(8, 7.5, 5.8), SKIN, 2.0)
		m.cone("forearm", Vector3(21, 83 + drop, z), Vector3(25, 95 + drop * 0.4, z), 5.6, 5.4, SKIN_DARK, 1.4)
		m.cone("forearm", Vector3(24, 97, z), Vector3(9, 101, z * 0.95), 5.3, 4.6, SKIN_DARK, 1.4)
		m.groove("forearm", [Vector3(30, 88 + drop, z - 5), Vector3(31, 88 + drop, z + 5)], 1.0, 1.4)
	m.cone("forearm", Vector3(6, 82, -20), Vector3(22, 92, -21), 6.5, 6.0, SKIN, 2.5)
	m.cone("forearm", Vector3(22, 92, -21), Vector3(30, 99, -15), 5.6, 4.6, SKIN_DARK, 1.5)


static func _legs(m: Sculpt) -> void:
	m.fur = 7.0
	m.ball("thigh", Vector3(0, 4, -2), Vector3(28, 31, 23), FUR, 10)
	m.ball("thigh", Vector3(12, 18, 5), Vector3(14, 24, 14), FUR, 5)
	m.ball("thigh", Vector3(-12, 20, 2), Vector3(12, 22, 13), DARK, 5)
	m.cone("thigh", Vector3(0, 10, 0), Vector3(0, 42, 0), 21, 15.5, FUR, 8)
	m.ball("shin", Vector3(-7, 10, 2), Vector3(12, 17, 12), DARK, 5)
	m.cone("shin", Vector3(0, 0, 0), Vector3(0, 36, 0), 15.5, 11, FUR, 7)
	m.fur = 0.0
	m.ball("shin", Vector3(-6, 42, 0), Vector3(10, 9, 9.5), SKIN_DARK, 4)
	m.ball("shin", Vector3(15, 44, 0), Vector3(25, 9, 14.5), SKIN_DARK, 5)
	for i in 4:
		m.cone("shin", Vector3(33 - i * 2.0, 45, (i - 0.6) * 6.8), Vector3(43 - i * 2.6, 48, (i - 0.6) * 7.4), 5.0, 4.0, SKIN, 1.4)
	m.cone("shin", Vector3(16, 45, -14), Vector3(33, 47, -20), 6.0, 5.0, SKIN, 2)


static func _head(m: Sculpt) -> void:
	# Skull: keeled crown, temples packed with jaw muscle, wild ruff
	m.fur = 6.0
	m.ball("head", Vector3(6, -20, 0), Vector3(31, 29, 28), DARK, 8)
	m.ball("head", Vector3(-4, -40, 0), Vector3(30, 20, 17), DARK, 16, -10)
	m.ball("head", Vector3(8, -14, 21), Vector3(20, 24, 12), DARK, 7)
	m.fur = 12.0
	m.ball("head", Vector3(-4, 8, 25), Vector3(20, 27, 15), DARK, 9)
	# Leather mask
	m.fur = 0.0
	m.ball("head", Vector3(31, -13, 0), Vector3(15, 25, 22), SKIN, 5)
	m.ball("head", Vector3(41, -6, 17), Vector3(11, 9, 9), SKIN, 5, 0, 20)
	m.ball("head", Vector3(43, 3, 0), Vector3(21, 15, 23), SKIN, 6)
	m.ball("head", Vector3(53, 7, 11), Vector3(14, 9.5, 12), SKIN_LIGHT, 5)
	# Brow: one stone shelf, driven down in the middle
	m.strip("head", [Vector3(43.5, -26, 0), Vector3(43.5, -29, 8), Vector3(38, -33.5, 17), Vector3(24, -28, 23)], 6.6, 5.6, SKIN_DARK, 6.0)
	m.ball("head", Vector3(47.5, -26, 4.2), Vector3(4.5, 6.5, 3.8), SKIN_DARK, 2.5, 0, 0, 16)
	for i in 3:
		m.crease("head", [Vector3(50, -28.5 - i * 3.6, 0.3), Vector3(49, -32 - i * 3.0, 9), Vector3(40, -35 - i * 2.4, 18), Vector3(28, -32 - i * 2.0, 25)], 0.9, 1.6)
	m.crease("head", [Vector3(51, -34, 2.4), Vector3(52, -27, 2.0), Vector3(52, -19, 3.2)], 1.3, 1.8)
	# Eyes: small, wide open, deep under the shelf
	m.stain("head", Vector3(46, -21, 13), Vector3(7, 5, 7), Color(SOCKET, 0.8), 4)
	m.eye(Vector3(42.4, -20.4, 12.2), 4.2, Vector3(1, 0.03, 0.22), Color("43200d"))
	m.lids(Vector3(42.4, -20.4, 12.2), 4.2, Vector3(1, 0.03, 0.22), Color("3a302d"), SOCKET, 22, 0.46)
	# Bags and snarl lines stacked under the eyes
	m.strip("head", [Vector3(48, -13.5, 7), Vector3(45, -12, 15), Vector3(37, -14, 21)], 2.4, 1.8, SKIN, 2.6)
	# Nose: flat, wide, two black holes; creases fan out from it
	m.cone("head", Vector3(44, -24, 0), Vector3(56, -4, 0), 5.5, 8, SKIN, 5)
	m.ball("head", Vector3(59, 1, 0), Vector3(8, 6.5, 13), SKIN_DARK, 4, 14)
	m.ball("head", Vector3(58.5, 1, 11), Vector3(6.5, 5.8, 7.5), SKIN_DARK, 3, 14, 22, 24)
	m.dent("head", Vector3(66, 2.2, 7.8), Vector3(5, 2.8, 5.4), 1.4, THROAT, 18, 18, 30)
	m.crease("head", [Vector3(66, -4, 0.3), Vector3(68, 2, 0.3), Vector3(68, 9, 0.3)], 0.9, 1.4)
	# The snarl: folds dragged from the nose out over the cheeks
	m.crease("head", [Vector3(54, -10, 9), Vector3(57, -2, 19), Vector3(52, 5, 25), Vector3(41, 12, 28)], 2.0, 2.6)
	m.crease("head", [Vector3(51, -14, 11), Vector3(52, -6, 21), Vector3(46, 4, 27), Vector3(34, 12, 29)], 1.5, 2.2)
	m.crease("head", [Vector3(47, -13, 14), Vector3(46, -7, 23), Vector3(38, 1, 28)], 1.2, 2.0)
	for i in 3:
		m.crease("head", [Vector3(47, -13 + i * 2.6, 6), Vector3(46, -11.5 + i * 2.8, 14), Vector3(38, -14 + i * 3.4, 23)], 0.75, 1.3)
	for i in 5:
		m.crease("head", [Vector3(65 - i * 1.0, 6 + i * 0.2, 6.0 + i * 3.2), Vector3(64 - i * 1.4, 11, 6.4 + i * 3.6)], 0.6, 1.2)
	for i in 3:
		m.crease("jaw", [Vector3(46, 8 + i * 3.0, 0.3), Vector3(41, 8 + i * 3.2, 11), Vector3(28, 9 + i * 3.4, 20)], 0.9, 1.5)
	for i in 3:
		m.strip("head", [Vector3(52 + i * 3.0, -20 + i * 4.0, 0), Vector3(50 + i * 3.0, -17.5 + i * 4.2, 6)], 2.3, 1.6, SKIN, 1.6)
	# Ears
	m.ball("head", Vector3(-2, -14, 32), Vector3(8, 11, 4.5), SKIN, 2.5, 0, 24)
	m.dent("head", Vector3(1, -14, 37), Vector3(5, 7.5, 3.5), 1.6, SOCKET, 0, 24)
	# Mouth
	m.ball("head", Vector3(24, 14, 19), Vector3(13, 13, 7), SKIN_DARK, 6)
	m.ball("jaw", Vector3(8, 0, 19), Vector3(13, 12, 7), SKIN_DARK, 6)
	m.dent("head", Vector3(44, 19, 0), Vector3(25, 11.5, 16), 2, MOUTH)
	m.dent("head", Vector3(20, 20, 0), Vector3(20, 13, 14), 3, THROAT)
	m.dent("jaw", Vector3(20, -5, 0), Vector3(23, 10, 14), 2, MOUTH)
	m.strip("head", [Vector3(26, 22, 24), Vector3(42, 13, 24), Vector3(55, 10, 19.5), Vector3(63, 10, 11), Vector3(65.5, 11, 0)], 3.2, 2.6, LIP, 2.2)
	m.fur = 0.0
	m.cone("jaw", Vector3(0, 8, 0), Vector3(32, 10, 0), 19, 14, SKIN_DARK, 6)
	m.ball("jaw", Vector3(30, 11, 0), Vector3(15, 11, 17), SKIN, 5)
	m.strip("jaw", [Vector3(6, -4, 21), Vector3(20, 0, 19.5), Vector3(34, 0, 15), Vector3(42, 0, 8), Vector3(44, 0, 0)], 3.2, 3.6, LIP, 2.2)
	m.fur = 10.0
	m.ball("jaw", Vector3(0, 14, 16), Vector3(14, 12, 10), DARK, 6)
	m.fur = 0.0
	m.late = true
	m.strip("head", [Vector3(34, 15, 17), Vector3(50, 13.5, 16.5), Vector3(61, 13, 11), Vector3(64.5, 13, 0)], 3.6, 3.6, GUM, 1.5)
	m.strip("jaw", [Vector3(12, -1, 15), Vector3(28, -1, 13), Vector3(38, -1, 8), Vector3(40, -1, 0)], 3.2, 3.2, GUM, 1.5)
	m.ball("jaw", Vector3(16, -2, 0), Vector3(20, 5.5, 9.5), TONGUE, 3, 6)
	m.late = false
	# Teeth: ape pegs and four real fangs
	m.spike("head", Vector3(58, 16, 13), Vector3(59.6, 31.5, 14), 3.8, TOOTH, Vector3(2.0, 0, 1.0))
	m.spike("jaw", Vector3(38, -1, 11), Vector3(39.6, -15.5, 12), 3.4, TOOTH, Vector3(1.8, 0, 1.0))
	for i in 2:
		m.spike("head", Vector3(65 - i * 2.0, 15, 3.0 + i * 5.4), Vector3(65.5 - i * 2.0, 23.5 - i, 3.0 + i * 5.4), 2.7, TOOTH, Vector3.ZERO, 0.9)
		m.spike("jaw", Vector3(41 - i * 1.4, -1, 2.5 + i * 4.4), Vector3(41.5 - i * 1.4, -9.5 + i, 2.5 + i * 4.4), 2.3, TOOTH, Vector3.ZERO, 0.9)
	for i in 3:
		m.spike("head", Vector3(49 - i * 6.2, 16.0, 15.6 + i * 0.4), Vector3(49 - i * 6.2, 22, 15.6 + i * 0.4), 3.2, TOOTH, Vector3.ZERO, 0.8)
		m.spike("jaw", Vector3(30.5 - i * 5.8, 1, 13 + i * 0.7), Vector3(30.5 - i * 5.8, -6, 13 + i * 0.7), 2.9, TOOTH, Vector3.ZERO, 0.8)
