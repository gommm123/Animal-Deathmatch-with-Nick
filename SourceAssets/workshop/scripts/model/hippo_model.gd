class_name HippoModel
extends RefCounted
## Hippopotamus amphibius: a barrel slung between four columns, a neck there is
## no telling from the shoulders, and a head that is mostly hinge. Bare hide the
## colour of river mud over raw pink, folded wherever it bends, cut all over by
## other bulls' tusks.

const HIDE := Color("615f61")
const DARK := Color("343437")
const MUD := Color("474340")
const PINK := Color("8c625c")
const FLUSH := Color("705b59")
const BELLY := Color("746464")
const LIP := Color("6e5653")
const GUM := Color("a2595a")
const MOUTH := Color("96504f")
const THROAT := Color("2c0a0c")
const TONGUE := Color("a4605e")
const SOCKET := Color("120b0b")
const NAIL := Color("6a5a48")
const SCAR := Color("a88078")
const TOOTH := Color("bba880")
const IRIS := Color("5a3616")
const EYE := Vector3(37.0, -37.0, 24.0)
const LOOK := Vector3(0.62, -0.04, 0.80)


## A body this size in the others' clay would have twice their triangles.
class Clay extends Sculpt:
	func bake(cell := CELL, head_cell := HEAD_CELL) -> BakedModel:
		return super.bake(cell * 1.55, head_cell * 1.5)


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Clay.new(HippoSpec.new(1.0), 46.0)
	m.nose = Vector3(110, 0, 0)
	m.fur = 0.0
	m.overlap = 0.055
	_trunk(m)
	_legs(m)
	_head(m)
	_jaw(m)
	_mouth(m)
	_teeth(m)
	_folds(m)
	_history(m)
	enlarge(m, spec)
	return m


## Everything above is written at size 1. The folds have to be laid first: they look
## for the finished surface.
static func enlarge(m: Sculpt, spec: AnimalSpec) -> void:
	m._build_neighbours()
	m._lay_folds()
	m._folds.clear()
	var k := HippoSpec.SIZE
	for p in m.prims:
		for key: String in ["a", "b", "c", "r", "ra", "rb", "k"]:
			if p.has(key):
				p[key] *= k
	for s in m.spikes:
		for key: String in ["a", "m", "b", "r"]:
			s[key] *= k
	for e in m.eyes:
		e.at *= k
		e.r *= k
	m._spec = spec
	for id: StringName in m._pose:
		var t: Transform3D = m._pose[id]
		t.origin *= k
		m._pose[id] = t
		m._inv[id] = t.affine_inverse()
	m.nose *= k


static func _trunk(m: Sculpt) -> void:
	# Rump: broad and sloping, with the points of the hips just showing
	m.ball("pelvis", Vector3(-6, -4, 0), Vector3(54, 57, 53), HIDE, 14)
	m.ball("pelvis", Vector3(-14, 2, 24), Vector3(40, 50, 29), HIDE, 10)
	m.ball("pelvis", Vector3(-34, -22, 0), Vector3(26, 28, 28), HIDE, 12)
	# The barrel: widest and lowest in the middle
	m.ball("pelvis", Vector3(44, 5, 0), Vector3(62, 63, 65), HIDE, 16)
	m.ball("pelvis", Vector3(58, 36, 0), Vector3(58, 39, 50), BELLY, 16)
	m.ball("chest", Vector3(14, 6, 0), Vector3(56, 63, 66), HIDE, 16)
	m.ball("chest", Vector3(22, 37, 0), Vector3(58, 35, 47), BELLY, 15)
	m.ball("chest", Vector3(62, -2, 0), Vector3(46, 61, 58), HIDE, 15)
	m.ball("chest", Vector3(80, 18, 0), Vector3(34, 46, 46), HIDE, 13)
	# A ridge of muscle along the spine, humped over the shoulders
	m.cone("chest", Vector3(4, -50, 0), Vector3(80, -46, 0), 15, 20, DARK, 14)
	m.cone("pelvis", Vector3(-20, -42, 0), Vector3(84, -48, 0), 12, 15, DARK, 14)
	m.ball("pelvis", Vector3(66, -34, 0), Vector3(56, 26, 32), DARK, 18) # No dip between the two
	m.ball("chest", Vector3(54, -12, 36), Vector3(38, 46, 19), HIDE, 18, 0, 0, 8)
	# Neck: three rolls thick
	m.ball("neck", Vector3(2, 0, 0), Vector3(34, 51, 50), HIDE, 13)
	m.ball("neck", Vector3(26, 0, 0), Vector3(30, 46, 46), HIDE, 12)
	m.ball("neck", Vector3(14, 28, 0), Vector3(34, 28, 34), FLUSH, 11)
	m.ball("neck", Vector3(12, -30, 0), Vector3(34, 20, 26), DARK, 12)
	m.cone("tail_1", Vector3(16, 0, 0), Vector3(-30, 0, 0), 13, 7.5, HIDE, 8)
	m.ball("tail_2", Vector3(-10, 0, 0), Vector3(19, 7, 4.6), HIDE, 5)
	m.ball("tail_2", Vector3(-24, 0, 0), Vector3(6, 6, 3.2), DARK, 3)
	# Colour: mud-dark above, flushed raw underneath and in the joints
	m.stain("pelvis", Vector3(26, -60, 0), Vector3(90, 34, 52), Color(DARK, 0.8), 18)
	m.stain("chest", Vector3(36, -60, 0), Vector3(80, 34, 50), Color(DARK, 0.8), 18)
	m.stain("pelvis", Vector3(52, 64, 0), Vector3(74, 22, 54), Color(PINK, 0.45), 15)
	m.stain("chest", Vector3(34, 62, 0), Vector3(66, 22, 48), Color(PINK, 0.45), 15)
	m.stain("chest", Vector3(94, 40, 0), Vector3(24, 30, 40), Color(PINK, 0.55), 13)
	m.stain("neck", Vector3(14, 50, 0), Vector3(40, 16, 34), Color(PINK, 0.7), 12)
	m.stain("pelvis", Vector3(-40, 20, 0), Vector3(14, 40, 20), Color(PINK, 0.5), 10)


static func _legs(m: Sculpt) -> void:
	m.ball("upper_arm", Vector3(2, -8, -4), Vector3(34, 40, 25), HIDE, 12)
	m.ball("upper_arm", Vector3(-6, 14, 2), Vector3(25, 27, 22), HIDE, 8)
	m.cone("upper_arm", Vector3(0, 0, 0), Vector3(0, 40, 0), 25, 20.5, HIDE, 9)
	m.ball("forearm", Vector3(1, 0, 0), Vector3(21, 18, 20), HIDE, 7)
	m.cone("forearm", Vector3(0, 0, 0), Vector3(1, 28, 0), 20, 18, HIDE, 7)
	m.ball("thigh", Vector3(0, -4, -4), Vector3(41, 44, 27), HIDE, 13)
	m.ball("thigh", Vector3(-4, 18, 1), Vector3(31, 31, 24), HIDE, 9)
	m.cone("thigh", Vector3(0, 6, 0), Vector3(0, 43, 0), 28, 21, HIDE, 9)
	m.ball("shin", Vector3(-3, 2, 0), Vector3(21, 18, 19.5), HIDE, 7)
	m.cone("shin", Vector3(0, 0, 0), Vector3(1, 28, 0), 19.5, 17.5, HIDE, 7)
	for leg: Array in [["forearm", 7.0, 38.0], ["shin", 9.0, 37.0]]:
		var part: String = leg[0]
		var x: float = leg[1]
		var y: float = leg[2]
		m.ball(part, Vector3(x - 2, y, 0), Vector3(21, 11.5, 20.5), MUD, 6)
		for i in 4: # Four blunt toes, spread by the weight on them
			var z := (i - 1.5) * 10.4
			var back := absf(i - 1.5) * 4.6
			m.ball(part, Vector3(x + 14 - back, y + 3.5, z), Vector3(10, 8.4, 6.0), MUD, 2.2)
			m.spike(part, Vector3(x + 18.0 - back, y + 2.6, z * 1.04), Vector3(x + 25.0 - back, y + 9.4, z * 1.08), 5.4, NAIL, Vector3(1.2, -1.0, 0), 0.97)
		m.stain(part, Vector3(x, y - 12, 0), Vector3(26, 5, 24), Color(PINK, 0.4), 5)
	m.stain("upper_arm", Vector3(-4, 24, -20), Vector3(28, 30, 12), Color(PINK, 0.6), 9)
	m.stain("thigh", Vector3(4, 24, -22), Vector3(30, 30, 12), Color(PINK, 0.6), 9)


static func _head(m: Sculpt) -> void:
	# Braincase: small, flat, everything sense-related pushed up on top
	m.ball("head", Vector3(8, -8, 0), Vector3(36, 33, 36), HIDE, 10)
	m.ball("head", Vector3(34, -11, 0), Vector3(34, 24, 27), HIDE, 10)
	m.ball("head", Vector3(14, 4, 27), Vector3(29, 29, 14), HIDE, 8, 0, 6) # The great cheek muscle
	m.ball("head", Vector3(20, -30, 0), Vector3(26, 10, 22), DARK, 8, 6)
	# The bridge narrows, then the muzzle spreads like an anvil
	m.cone("head", Vector3(40, -8, 0), Vector3(82, -4, 0), 25, 23, HIDE, 9)
	m.ball("head", Vector3(88, -3, 0), Vector3(25, 20, 30), HIDE, 9)
	m.ball("head", Vector3(91, 1, 19), Vector3(23, 19, 19), HIDE, 8)
	m.ball("head", Vector3(74, 6, 21), Vector3(27, 14, 13), LIP, 7)
	m.ball("head", Vector3(105, 5, 0), Vector3(9, 13, 22), LIP, 6)
	m.ball("head", Vector3(50, 6, 23), Vector3(24, 15, 10), HIDE, 8) # Closes the corner of the mouth
	# Nostrils: slits in raised rims, high on the front
	m.ball("head", Vector3(97, -20, 12), Vector3(11, 8.5, 8), HIDE, 5, 14, 20)
	m.dent("head", Vector3(100.5, -27, 13.5), Vector3(8, 5.0, 3.2), 1.6, THROAT, 26, 34, 10)
	m.crease("head", [Vector3(97, -22, 0), Vector3(106, -13, 0), Vector3(110, -4, 0)], 1.0, 4)
	# Eyes: turrets
	m.ball("head", Vector3(33, -30, 19), Vector3(13, 11, 9.5), HIDE, 5, 0, 20)
	m.strip("head", [Vector3(47, -31, 17), Vector3(40, -39, 21), Vector3(28, -40, 22), Vector3(20, -33, 25)], 4.6, 3.6, DARK, 4)
	m.stain("head", Vector3(38, -31, 27), Vector3(11, 10, 8), Color(PINK, 0.85), 4)
	m.stain("head", EYE, Vector3(6.5, 5, 6), Color(SOCKET, 0.85), 3)
	m.eye(EYE, 4.4, LOOK, IRIS, 0.0)
	m.lids(EYE, 4.4, LOOK, Color("3a2a2b"), SOCKET, 22, 0.42)
	for i in 2:
		m.crease("head", [Vector3(47 - i, -29 + i * 4, 25 + i), Vector3(38, -25 + i * 5, 31), Vector3(27, -27 + i * 5, 31)], 1.0, 2.0)
	# Ears: little scoops, pinned back in temper
	m.cone("head", Vector3(-4, -29, 24), Vector3(-9, -35, 29), 8.6, 6.4, HIDE, 5)
	m.ball("head", Vector3(-12, -39, 32), Vector3(9.5, 7.6, 5.0), HIDE, 3, 42, 26)
	m.dent("head", Vector3(-7.5, -40, 35), Vector3(7.4, 4.8, 4.0), 1.6, FLUSH, 42, 26)
	# Flush over the muzzle, cheeks and round every opening
	m.stain("head", Vector3(94, 9, 18), Vector3(30, 15, 24), Color(PINK, 0.8), 10)
	m.stain("head", Vector3(14, 22, 34), Vector3(26, 16, 14), Color(PINK, 0.7), 9)
	m.stain("head", Vector3(-8, -36, 32), Vector3(12, 10, 9), Color(PINK, 0.5), 5)
	m.stain("head", Vector3(60, -28, 0), Vector3(44, 12, 24), Color(DARK, 0.6), 10)
	for z: float in [6.0, 13.0, 20.0]: # Whisker pits
		for i in 3:
			m.dent("head", Vector3(107 - i * 6 - z * 0.25, 1 + i * 3.2 + z * 0.1, z), Vector3(2.2, 1.9, 1.9), 1.0, Color(DARK, 0.9))


## Lower jaw: a scoop as wide as the chest of a man, square across the front.
static func _jaw(m: Sculpt) -> void:
	m.ball("jaw", Vector3(2, 4, 25), Vector3(24, 24, 13), HIDE, 8)
	m.cone("jaw", Vector3(2, 10, 0), Vector3(56, 11, 0), 27, 23, FLUSH, 9)
	m.ball("jaw", Vector3(72, 9, 0), Vector3(25, 16, 30), HIDE, 8)
	m.ball("jaw", Vector3(74, 7, 17), Vector3(21, 14.5, 15), HIDE, 6)
	m.ball("jaw", Vector3(20, 26, 0), Vector3(38, 15, 26), PINK, 10)
	m.strip("jaw", [Vector3(12, -5, 27), Vector3(34, -2, 25), Vector3(56, -2, 26), Vector3(76, -3, 27), Vector3(91, -2, 16), Vector3(95, -1, 0)], 5.0, 5.4, LIP, 4)
	m.stain("jaw", Vector3(60, 22, 0), Vector3(46, 13, 30), Color(PINK, 0.65), 9)
	m.stain("jaw", Vector3(92, 8, 0), Vector3(12, 14, 28), Color(PINK, 0.45), 8)


static func _mouth(m: Sculpt) -> void:
	# Upper vault and lower basin, one pink cave to the back of the throat
	m.dent("head", Vector3(66, 22, 0), Vector3(40, 15, 21), 3, MOUTH)
	m.dent("head", Vector3(90, 18, 0), Vector3(16, 10, 23), 3, MOUTH)
	m.dent("head", Vector3(32, 28, 0), Vector3(26, 20, 21), 4, THROAT)
	m.dent("jaw", Vector3(48, -9, 0), Vector3(42, 17, 19), 3, MOUTH)
	m.dent("jaw", Vector3(76, -7, 0), Vector3(16, 11, 23), 3, MOUTH)
	m.strip("head", [Vector3(36, 20, 28), Vector3(56, 17, 27), Vector3(76, 17, 29), Vector3(97, 16, 21), Vector3(107, 14, 0)], 5.6, 6.0, LIP, 4)
	m.late = true
	m.strip("head", [Vector3(40, 17, 20.5), Vector3(60, 14, 19.5), Vector3(80, 13, 20.5), Vector3(95, 13, 13), Vector3(99, 12, 1)], 4.4, 4.6, GUM, 2.4)
	m.strip("jaw", [Vector3(16, -2, 19), Vector3(38, 0, 18), Vector3(60, 0, 19), Vector3(78, -1, 19), Vector3(87, 0, 9), Vector3(88, 0, 1)], 4.4, 4.8, GUM, 2.4)
	for i in 6: # Ridged palate
		m.strip("head", [Vector3(46 + i * 8, 7.4, 0), Vector3(43 + i * 8, 9.4, 9), Vector3(41 + i * 8, 12.6, 15)], 1.8, 1.4, Color("7e4142"), 1.8)
	m.ball("jaw", Vector3(38, 0, 0), Vector3(34, 7.5, 13.5), TONGUE, 4, 2)
	m.ball("jaw", Vector3(64, -1.5, 0), Vector3(16, 5.4, 12), TONGUE, 4, -4)
	m.late = false
	m.groove("jaw", [Vector3(16, -9, 0), Vector3(44, -8.4, 0), Vector3(70, -7.4, 0)], 1.0, 2.2, Color("6c3436"))


static func _teeth(m: Sculpt) -> void:
	# Lower canines: half a metre of curved ivory, honed on the uppers
	m.spike("jaw", Vector3(78, 2, 23.5), Vector3(76, -41, 33), 5.6, TOOTH, Vector3(9.5, 0, 3.6), 0.14)
	# Lower incisors: two spears lying forward, two pegs beside them
	m.spike("jaw", Vector3(82, 1, 5.4), Vector3(104, -14, 6.2), 3.9, TOOTH, Vector3(1.6, 1.4, 0), 0.24)
	m.spike("jaw", Vector3(83, 1, 13.8), Vector3(95, -10, 15.2), 2.9, TOOTH, Vector3(1.0, 1.0, 0), 0.34)
	# Upper canines: short and heavy; upper incisors point down
	m.spike("head", Vector3(88, 12, 23), Vector3(83, 30, 26), 5.0, TOOTH, Vector3(3.0, 0, 1.0), 0.36)
	m.spike("head", Vector3(98, 12, 14), Vector3(99, 25, 14.6), 3.3, TOOTH, Vector3(1.2, 0, 0), 0.36)
	m.spike("head", Vector3(101, 12, 4.8), Vector3(102.5, 24, 4.8), 3.0, TOOTH, Vector3(1.2, 0, 0), 0.4)
	for i in 7: # Grinders, shoulder to shoulder: one worn ridge
		m.spike("head", Vector3(74 - i * 5.4, 13, 19.8), Vector3(73.6 - i * 5.4, 18.0 + minf(i, 3) * 0.6, 19.8), 3.8 + minf(i, 3) * 0.25, TOOTH, Vector3.ZERO, 0.97)
		m.spike("jaw", Vector3(63 - i * 5.4, 1, 18.4), Vector3(62.6 - i * 5.4, -4.2 - minf(i, 3) * 0.6, 18.4), 3.7 + minf(i, 3) * 0.25, TOOTH, Vector3.ZERO, 0.97)


## Hide this thick folds instead of stretching.
static func _folds(m: Sculpt) -> void:
	# Rolls round the neck: deep below and at the sides, lost before they reach the crest, no two alike
	for f: Array in [[-7.0, -20.0, 48.0, 3.4], [8.0, -34.0, 44.0, 2.6], [23.0, -26.0, 50.0, 3.6]]:
		var x: float = f[0]
		m.crease("neck", [Vector3(x + 6, f[1], 34), Vector3(x + 1, -6, 46), Vector3(x, 14, 45), Vector3(x + 5, 32, 34), Vector3(x + 10, f[2], 6)], f[3], 8.0)
		m.fold("neck", [Vector3(x + 15, f[1], 34), Vector3(x + 9, -4, 46), Vector3(x + 8, 16, 45), Vector3(x + 13, 34, 33), Vector3(x + 18, f[2], 6)], float(f[3]) * 1.15, HIDE, 10.0)
	# Behind the elbow the hide hangs in two long swags
	m.crease("chest", [Vector3(30, -22, 62), Vector3(20, 2, 65), Vector3(20, 26, 60), Vector3(34, 48, 44)], 3.2, 8.0)
	m.crease("chest", [Vector3(10, 2, 65), Vector3(6, 26, 61), Vector3(16, 52, 42)], 2.4, 7.0)
	# The web of skin from the belly up to the stifle
	m.crease("pelvis", [Vector3(50, -2, 63), Vector3(38, 18, 60), Vector3(30, 38, 50), Vector3(34, 58, 34)], 3.0, 8.0)
	m.fold("pelvis", [Vector3(60, 14, 63), Vector3(48, 30, 58), Vector3(44, 48, 46)], 2.6, HIDE, 10.0)
	m.crease("chest", [Vector3(90, -26, 42), Vector3(96, 4, 47), Vector3(88, 40, 33)], 2.8, 7.0)
	m.crease("pelvis", [Vector3(-36, -26, 24), Vector3(-42, 4, 34), Vector3(-34, 32, 34)], 2.4, 5.0)
	for i in 2: # Ankles
		m.crease("forearm", [Vector3(19, 22 + i * 6, 6), Vector3(4, 21 + i * 6, 19), Vector3(-15, 20 + i * 6, 8)], 1.8, 3.4)
		m.crease("shin", [Vector3(19, 22 + i * 6, 6), Vector3(4, 21 + i * 6, 19), Vector3(-15, 20 + i * 6, 8)], 1.8, 3.4)
	m.crease("upper_arm", [Vector3(24, 14, 14), Vector3(4, 22, 24), Vector3(-20, 18, 14)], 2.4, 4.6)
	m.crease("thigh", [Vector3(28, 20, 16), Vector3(6, 28, 25), Vector3(-22, 24, 16)], 2.4, 4.6)
	# Cheek and corner of the mouth, where it all has to give
	m.crease("head", [Vector3(42, 26, 30), Vector3(35, 14, 37), Vector3(31, -4, 39), Vector3(24, -18, 34)], 2.2, 5.5)
	m.crease("head", [Vector3(26, 28, 31), Vector3(18, 14, 40), Vector3(15, 2, 40)], 1.6, 4.5)
	m.crease("head", [Vector3(60, -22, 14), Vector3(66, -8, 24), Vector3(62, 6, 30)], 1.6, 3.4)
	for i in 3:
		m.crease("head", [Vector3(74 + i * 7, -25 + i, 1), Vector3(75 + i * 7, -21 + i, 12), Vector3(72 + i * 7, -12, 22)], 1.2, 2.6)
	for i in 3:
		m.crease("jaw", [Vector3(26 + i * 15, 6, 27), Vector3(23 + i * 15, 20, 24), Vector3(25 + i * 15, 31, 8)], 1.5, 3.0)


static func _history(m: Sculpt) -> void:
	# Healed rakes from other bulls' tusks: pale lines in the hide, a few of them deep
	var rake := func(part: String, side: int, pts: Array, r: float, strong: float) -> void:
		var x := StringName(part)
		for i in pts.size() - 1:
			var a: Vector3 = m._world(part, pts[i], side)
			var b: Vector3 = m._world(part, pts[i + 1], side)
			m.prims.append({"part": x, "kind": 0, "op": Sculpt.STAIN, "a": a, "b": b, "ra": r * 0.01, "rb": r * 0.007, "color": Color(SCAR, strong), "k": 0.022, "fur": -1.0})
	for f: Array in [["pelvis", 1, 60, -34, 63, 0.75], ["pelvis", 1, 44, -22, 66, 0.6], ["pelvis", 1, 24, -32, 58, 0.7], ["pelvis", -1, 56, -20, 66, 0.7], ["pelvis", -1, 36, -34, 60, 0.6], ["chest", -1, 58, -26, 60, 0.75], ["chest", -1, 40, -12, 66, 0.6], ["chest", 1, 34, -30, 60, 0.65], ["chest", 1, 70, -34, 52, 0.7]]:
		var at := Vector3(f[2], f[3], f[4])
		var slant := 9.0 + fmod(at.x * 0.7, 8.0)
		rake.call(f[0], f[1], [at, at + Vector3(-14, slant, 2), at + Vector3(-30, slant * 2.3, 1)], 2.0, f[5])
		rake.call(f[0], f[1], [at + Vector3(-6, -6, 0), at + Vector3(-19, slant - 6, 1)], 1.5, float(f[5]) * 0.7)
	var base := m.prims.size()
	var scar := DirewolfModel._scar
	scar.call(m, base, "chest", 1, [Vector3(80, -30, 44), Vector3(68, -6, 58), Vector3(62, 16, 58)], 2.6)
	scar.call(m, base, "head", 1, [Vector3(80, -18, 14), Vector3(68, -8, 24), Vector3(56, 4, 28)], 1.7)
	scar.call(m, base, "head", -1, [Vector3(98, -8, 18), Vector3(84, -14, 22), Vector3(66, -16, 20)], 1.6)
	DirewolfModel._one(m, 1, func() -> void: m.dent("head", Vector3(-19, -44, 34), Vector3(5, 3.4, 7), 0.8, SOCKET, 30))
	for i in range(base, m.prims.size()):
		if m.prims[i].color == DirewolfModel.SCAR:
			m.prims[i].color = SCAR


# --- Bones -------------------------------------------------------------------

## Long and low: a braincase no bigger than a melon at the back, a bridge like a
## girder, then flaring sockets for the tusks.
static func skull(m: Sculpt) -> void:
	var B := SkeletonModel.BONE
	var H := SkeletonModel.HOLLOW
	m.ball("head", Vector3(2, -12, 0), Vector3(21, 14, 17), B, 4)
	m.ball("head", Vector3(-15, -13, 0), Vector3(6, 16, 22), B, 3)
	m.ball("head", Vector3(26, -17, 0), Vector3(20, 9, 15), B, 5)
	m.cone("head", Vector3(34, -12, 0), Vector3(82, -8, 0), 11.5, 11, B, 6)
	m.ball("head", Vector3(92, -3, 0), Vector3(13, 11, 21), B, 6)
	m.cone("head", Vector3(74, -4, 14), Vector3(90, 8, 22), 8, 7.5, B, 4)
	m.cone("head", Vector3(92, -4, 8), Vector3(99, 10, 10), 6.4, 5.6, B, 3)
	m.strip("head", [Vector3(26, 10, 18), Vector3(50, 8, 16), Vector3(74, 7, 18)], 5.6, 5.4, B, 4)
	# Orbits: goggles standing clear of the skull
	m.ball("head", Vector3(35, -29, 20), Vector3(10, 9.5, 6.5), B, 4, 0, 26)
	m.cone("head", Vector3(24, -17, 6), Vector3(33, -26, 16), 8.5, 8, B, 5)
	m.cone("head", Vector3(42, -14, 8), Vector3(38, -24, 17), 7.5, 5, B, 4)
	m.cone("head", Vector3(35, -8, 23), Vector3(34, -23, 22), 3.6, 3.2, B, 2.4)
	m.dent("head", Vector3(38, -30, 26), Vector3(7.4, 6.6, 7), 1.2, H, 0, 36)
	# Cheek arches: thick as a wrist
	m.strip("head", [Vector3(-10, -6, 20), Vector3(4, 0, 31), Vector3(20, 2, 32), Vector3(36, -5, 24), Vector3(48, -2, 15), Vector3(60, 2, 13)], 5.0, 5.6, B, 2.2)
	m.strip("head", [Vector3(14, -23, 0), Vector3(-2, -26, 0), Vector3(-18, -26, 0)], 2.4, 3.2, B, 3)
	m.dent("head", Vector3(8, -8, 23), Vector3(14, 10, 6), 2.2, H)
	m.dent("head", Vector3(103, -12, 0), Vector3(9, 6, 9), 1.4, H)
	m.dent("head", Vector3(58, 14, 0), Vector3(36, 7, 11), 2, H)
	m.dent("head", Vector3(60, -4, 17), Vector3(5, 3, 4), 1.2, H)
	m.groove("head", [Vector3(94, -14, 1.6), Vector3(60, -21, 1.8), Vector3(34, -26, 1.6)], 0.8, 1.2)
	# Mandible: a plank with a hanging flange at the angle and tusk sockets in front
	m.strip("jaw", [Vector3(-4, -2, 26), Vector3(6, 10, 26), Vector3(30, 11, 20), Vector3(56, 9, 18), Vector3(76, 7, 20)], 6.4, 7.6, B, 3)
	m.ball("jaw", Vector3(4, 18, 27), Vector3(16, 15, 3.6), B, 3, 10)
	m.ball("jaw", Vector3(8, -6, 25), Vector3(8, 13, 3), B, 2.4, -14)
	m.ball("jaw", Vector3(80, 7, 0), Vector3(12, 9, 25), B, 5)
	m.ball("jaw", Vector3(79, 5, 21), Vector3(9.5, 10, 8.5), B, 3)
	m.dent("jaw", Vector3(8, 2, 30), Vector3(8, 9, 3), 1.6)
