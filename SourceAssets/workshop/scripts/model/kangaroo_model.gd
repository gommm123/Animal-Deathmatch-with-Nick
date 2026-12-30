class_name KangarooModel
extends RefCounted
## An old red male who has fought all his life: pear of a body on two drumsticks,
## a tail as thick as a thigh, a boxer's chest and roped forearms, and a long
## scarred face with a bent nose, torn ears and the teeth already showing.

const FUR := Color("7a4d38")
const DARK := Color("452f27")
const RUST := Color("875338")
const CREAM := Color("a8957d")
const PALE := Color("8f7158")
const SKIN := Color("574139")
const PAW := Color("3d2f2a")
const VEIN := Color("8a5f4c")
const SCAR := Color("a07468")
const NOSE := Color("2b2120")
const LIP := Color("1d1312")
const GUM := Color("6a2a2a")
const MOUTH := Color("2a0b0a")
const THROAT := Color("070202")
const TONGUE := Color("8c4a47")
const SOCKET := Color("0d0807")
const CLAW := Color("5a4d40")
const TOOTH := Color("bdae8e")


## Smaller than the other fighters, with thinner fingers and toes, so its body
## is cut from a finer grid. It ends up with about as many points as they have.
class Fine extends Sculpt:
	## Scars: [side, part, points, radius, colour]. Old wounds are never
	## symmetrical, so each is laid along the skin like a crease on one side only.
	var cuts: Array = []

	func bake(cell := 0.0112, head_cell := 0.0072) -> BakedModel:
		return super.bake(cell, head_cell)

	func bake_coat(skin: BakedModel, limit := 36000) -> BakedModel:
		return super.bake_coat(skin, limit)

	func _lay_folds() -> void:
		super._lay_folds()
		for c: Array in cuts:
			var from := prims.size()
			_folds = [[c[1], c[2], c[3], float(c[3]) * 1.3, c[4], true]]
			super._lay_folds()
			for i in range(prims.size() - 1, from - 1, -1):
				if (i - from) % 2 != int(c[0]):
					prims.remove_at(i)
		_folds = []


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Fine.new(spec, 16.0)
	m.nose = Vector3(54, 0, 0)
	_trunk(m)
	_tail(m)
	_arms(m)
	_legs(m)
	_feet(m)
	_head(m)
	_ears(m)
	_mouth(m)
	_scars(m)
	return m


## Keeps only one side of what was just modelled in mirrored pairs since `from`:
## 0 its right, 1 its left. Old wounds are never symmetrical.
static func _one_side(m: Sculpt, from: int, side: int) -> void:
	for i in range(m.prims.size() - 1, from - 1, -1):
		if (i - from) % 2 != side:
			m.prims.remove_at(i)


static func _trunk(m: Sculpt) -> void:
	# Hips: the wide end of the pear, running straight into the tail
	m.fur = 2.6
	m.ball("pelvis", Vector3(6, 0, 0), Vector3(27, 25, 24), FUR, 10)
	m.ball("pelvis", Vector3(-5, 0, 13), Vector3(20, 22, 15), FUR, 7)
	m.cone("pelvis", Vector3(2, 0, 0), Vector3(-28, 9, 0), 23, 17, FUR, 9)
	m.ball("pelvis", Vector3(31, 1, 0), Vector3(25, 22, 19.5), FUR, 12)
	m.fur = 3.4
	m.ball("pelvis", Vector3(14, 14, 0), Vector3(24, 14, 17), CREAM, 8)
	m.ball("pelvis", Vector3(-1, 20, 0), Vector3(17, 11, 11), CREAM, 6)
	m.fur = 2.6
	m.ball("pelvis", Vector3(-16, 11, 9), Vector3(11, 10, 9), FUR, 6)
	m.fur = 2.4
	# Loin columns either side of the spine, and the crest of the hip
	m.cone("pelvis", Vector3(-6, -17, 7), Vector3(42, -16, 8), 7, 7.5, FUR, 5)
	m.crease("pelvis", [Vector3(-14, -23, 0), Vector3(14, -27, 0), Vector3(44, -25, 0)], 2.4, 6)
	m.crease("pelvis", [Vector3(20, -12, 24), Vector3(12, 2, 25), Vector3(10, 16, 21)], 2.2, 6)
	# Belly wall: a hard stomach under short pale hair
	m.fur = 2.0
	for i in 2:
		m.ball("pelvis", Vector3(41 - i * 11.5, 19.5 + i * 0.6, 6.2), Vector3(6.4, 5.4, 6.4), CREAM, 2.4)
	m.crease("pelvis", [Vector3(46, 26, 0), Vector3(20, 29, 0)], 1.2, 2.6)
	m.crease("pelvis", [Vector3(46, 20, 14), Vector3(28, 21, 14.5), Vector3(12, 22, 10)], 1.6, 4)

	# Ribcage opening into shoulders far too big for the hips' owner to need
	m.fur = 2.6
	m.ball("chest", Vector3(12, 0, 0), Vector3(29, 23, 20.5), FUR, 12)
	m.ball("chest", Vector3(36, -1, 0), Vector3(24, 23.5, 25.5), FUR, 10)
	m.ball("chest", Vector3(25, -3, 19.5), Vector3(22, 17, 8.5), FUR, 5, 0, -10, -8)
	m.ball("chest", Vector3(35, -15, 13), Vector3(14, 9, 10), FUR, 5, 0, 8)
	m.cone("chest", Vector3(42, -9, 19), Vector3(60, -6, 6), 8.5, 10, FUR, 6)
	m.crease("chest", [Vector3(-4, -24, 0), Vector3(24, -28, 0), Vector3(50, -25, 0)], 2.6, 6)
	m.crease("chest", [Vector3(48, -22, 9), Vector3(33, -24, 15), Vector3(20, -18, 18)], 1.6, 4)
	m.crease("chest", [Vector3(46, -9, 25), Vector3(30, -4, 28.5), Vector3(10, 3, 26)], 1.4, 4)
	# Breast: two slabs under thin hair, split down the bone
	m.fur = 1.6
	m.ball("chest", Vector3(37, 17.4, 11.4), Vector3(14.5, 11.6, 13), PALE, 3.4, 0, 0, -10)
	m.ball("chest", Vector3(46, 14, 9), Vector3(10, 9, 10), PALE, 4)
	m.crease("chest", [Vector3(58, 20, 0), Vector3(40, 29, 0), Vector3(22, 27, 0)], 1.5, 3.4)
	m.crease("chest", [Vector3(24, 26.5, 2), Vector3(23, 25, 11), Vector3(29, 17, 23)], 2.0, 3.4)
	m.fur = 2.0
	for i in 2:
		m.ball("chest", Vector3(14 - i * 11, 20 - i * 0.6, 6.2), Vector3(6.4, 5.4, 6.6), CREAM, 2.4)
	m.crease("chest", [Vector3(22, 26, 0), Vector3(-6, 26, 0)], 1.2, 2.6)
	# Saw teeth of muscle over the ribs, then the ribs themselves
	for i in 4:
		m.ball("chest", Vector3(23 - i * 6.6, 11 + i * 0.6, 20.5 - i * 0.6), Vector3(4.0, 6.4, 3.6), RUST, 2.0, -28)
	for i in 4:
		m.crease("chest", [Vector3(20 - i * 6.4, 15, 19), Vector3(16 - i * 6.4, 4, 24), Vector3(16 - i * 6.0, -8, 22)], 1.1, 2.4)

	# Neck: a column, thicker than the skull it carries
	m.fur = 2.8
	m.cone("neck", Vector3(-12, 0, 0), Vector3(30, -2, 0), 16, 10.8, FUR, 6)
	m.ball("neck", Vector3(36, -2, 0), Vector3(12, 11.6, 10.4), FUR, 6)
	m.fur = 4.2
	m.cone("neck", Vector3(-10, 9, 0), Vector3(26, 6, 0), 11, 8, CREAM, 6)
	m.fur = 2.4
	m.strip("neck", [Vector3(31, 0, 8.6), Vector3(14, 6, 10.4), Vector3(-6, 14, 5)], 3.2, 4.0, RUST, 3)
	m.strip("neck", [Vector3(32, -8, 5), Vector3(12, -10, 8), Vector3(-10, -10, 16)], 3.8, 5.6, FUR, 4)
	m.crease("neck", [Vector3(26, -3, 13.5), Vector3(10, -2, 16.5), Vector3(-4, 1, 19)], 1.3, 3.4)
	for i in 3:
		m.crease("neck", [Vector3(24 - i * 8, 17 + i, 0.3), Vector3(22 - i * 8, 13 + i, 8), Vector3(19 - i * 8, 5 + i, 14)], 0.9, 2.0)

	# Paint: dark along the spine, pale underneath, bare rubbed breastbone
	m.stain("pelvis", Vector3(14, -27, 0), Vector3(44, 9, 9), Color(DARK, 0.75), 9)
	m.stain("chest", Vector3(24, -28, 0), Vector3(44, 9, 9), Color(DARK, 0.75), 9)
	m.stain("neck", Vector3(14, -18, 0), Vector3(34, 8, 8), Color(DARK, 0.7), 8)
	m.stain("pelvis", Vector3(18, 24, 0), Vector3(40, 9, 13), Color(CREAM, 0.9), 7)
	m.stain("chest", Vector3(4, 24, 0), Vector3(24, 9, 12), Color(CREAM, 0.85), 6)
	m.stain("chest", Vector3(42, 25, 0), Vector3(13, 6, 4), Color(SKIN, 0.45), 5, 0.8)


static func _tail(m: Sculpt) -> void:
	# As thick as a thigh where it leaves the back; two ropes of muscle above,
	# one below, with the cords showing where it takes his weight
	m.fur = 2.5
	m.cone("tail_1", Vector3(3, -3, 0), Vector3(-46, 0, 0), 17, 12.4, FUR, 9)
	m.cone("tail_1", Vector3(4, -7, 6.4), Vector3(-44, -4, 4.5), 9.5, 7, FUR, 4)
	m.cone("tail_1", Vector3(-6, 6, 0), Vector3(-44, 5, 0), 9, 7, PALE, 5)
	m.crease("tail_1", [Vector3(8, 3, 19), Vector3(-20, 3, 17), Vector3(-44, 2.5, 13.5)], 1.7, 4.5)
	m.crease("tail_1", [Vector3(12, -21, 0), Vector3(-20, -17, 0), Vector3(-44, -13.5, 0)], 1.6, 4.5)
	m.cone("tail_2", Vector3(8, 0, 0), Vector3(-44, 0, 0), 12.8, 9.2, FUR, 7)
	m.cone("tail_2", Vector3(2, -4, 4.5), Vector3(-42, -2.5, 3), 6.6, 5.4, FUR, 3.4)
	m.crease("tail_2", [Vector3(2, 2.5, 13.5), Vector3(-42, 2, 10.5)], 1.3, 3.6)
	m.crease("tail_2", [Vector3(2, -13, 0), Vector3(-42, -10, 0)], 1.2, 3.6)
	m.cone("tail_3", Vector3(6, 0, 0), Vector3(-42, 0, 0), 9.3, 6.8, FUR, 5)
	m.crease("tail_3", [Vector3(2, 1.5, 9.6), Vector3(-40, 1.2, 7.4)], 1.0, 3)
	m.cone("tail_4", Vector3(5, 0, 0), Vector3(-33, 0, 0), 6.9, 4.2, DARK, 4)
	m.fur = 3.4
	m.cone("tail_4", Vector3(-24, 0, 0), Vector3(-37, 0.5, 0), 4.8, 2.8, DARK, 3)
	m.stain("tail_3", Vector3(-24, -6, 0), Vector3(30, 6, 9), Color(DARK, 0.8), 7)
	m.stain("tail_2", Vector3(-20, -12, 0), Vector3(30, 5, 6), Color(DARK, 0.7), 6)
	m.stain("tail_1", Vector3(-10, -18, 0), Vector3(40, 6, 7), Color(DARK, 0.7), 7)
	# Rubbed bare where it stands on the ground
	m.stain("tail_3", Vector3(-34, 8, 0), Vector3(16, 4, 5), Color(SKIN, 0.9), 3, 0.0)
	m.stain("tail_4", Vector3(-10, 7, 0), Vector3(24, 4, 4.5), Color(SKIN, 0.9), 3, 0.0)


static func _arms(m: Sculpt) -> void:
	# Shoulder: three heads, cut apart, lapping well over the chest
	m.fur = 2.2
	m.ball("upper_arm", Vector3(0, -3, -5), Vector3(14, 14.5, 12), FUR, 7)
	m.ball("upper_arm", Vector3(7.2, 2, 2.5), Vector3(7.2, 13, 7.4), RUST, 2.4, 0, 0, 6)
	m.ball("upper_arm", Vector3(-7.6, 1.5, 2), Vector3(7.2, 12.5, 7.4), FUR, 2.4, 0, 0, 6)
	m.ball("upper_arm", Vector3(-0.3, 2, 5.8), Vector3(6, 13.5, 6.4), FUR, 2.2)
	m.crease("upper_arm", [Vector3(4, -9, 9.5), Vector3(3.4, 4, 11.5), Vector3(1.4, 14, 9.5)], 1.0, 1.8)
	m.crease("upper_arm", [Vector3(-4, -9, 9), Vector3(-3.6, 4, 11.2), Vector3(-1.2, 14, 9.5)], 1.0, 1.8)
	# Biceps in front, the horseshoe behind
	m.ball("upper_arm", Vector3(6.2, 18, 0.5), Vector3(6.8, 11.5, 7), RUST, 2.4)
	m.ball("upper_arm", Vector3(-6.2, 16, 3), Vector3(6.6, 12.5, 6.4), FUR, 2.4)
	m.ball("upper_arm", Vector3(-6.5, 19, -3), Vector3(5.4, 11, 5), FUR, 2.4)
	m.cone("upper_arm", Vector3(0, 4, 0), Vector3(0, 33, 0), 8, 6.4, FUR, 5)
	m.crease("upper_arm", [Vector3(0.8, 12, 9), Vector3(0.4, 22, 8.6), Vector3(1, 29, 7)], 1.1, 1.8)
	m.crease("upper_arm", [Vector3(0.4, 10, -9), Vector3(0.4, 28, -7.4)], 1.1, 2)
	m.stain("upper_arm", Vector3(2, 18, -9), Vector3(8, 18, 5), Color(CREAM, 0.6), 5)
	# Forearm: heavy at the elbow, all cord at the wrist, the hair worn thin
	m.fur = 1.5
	m.ball("forearm", Vector3(-4.6, 0, 0), Vector3(4.6, 5.4, 4.8), FUR, 3)
	m.ball("forearm", Vector3(1, -1, 0), Vector3(6.4, 6.4, 6.4), FUR, 4)
	m.ball("forearm", Vector3(4.6, 9, 3), Vector3(6.4, 12, 6.2), RUST, 2.2)
	m.ball("forearm", Vector3(4.0, 9.5, -3), Vector3(6.0, 11, 5.6), RUST, 2.2)
	m.ball("forearm", Vector3(-4.2, 11.5, 2.4), Vector3(6.0, 12, 6), FUR, 2.2)
	m.ball("forearm", Vector3(-3.4, 10, -3), Vector3(5, 10.5, 5), PALE, 2.2)
	m.cone("forearm", Vector3(0, 0, 0), Vector3(0.4, 29, 0), 6.6, 4.9, FUR, 4)
	m.crease("forearm", [Vector3(0.4, 3, 9), Vector3(0.6, 14, 8.6), Vector3(0.6, 25, 5.8)], 1.0, 1.7)
	m.crease("forearm", [Vector3(9.4, 5, 0.2), Vector3(8.4, 14, 0), Vector3(5.8, 22, 0)], 0.9, 1.7)
	m.fur = 0.0
	for i in 3:
		m.strip("forearm", [Vector3(5.2, 17, (i - 1) * 2.8), Vector3(5.0, 25, (i - 1) * 2.6), Vector3(6.4, 32, (i - 1) * 4.2)], 1.0, 1.1, SKIN, 1.4)
	m.strip("forearm", [Vector3(-5.2, 18, 0), Vector3(-5, 27, 0)], 1.3, 1.2, SKIN, 1.6)
	# Veins you could trip over: one main cord down each segment, forking once
	m.fold("forearm", [Vector3(9, 2, 5), Vector3(8.6, 8, 7.4), Vector3(6.4, 14, 8.6), Vector3(6.8, 20, 6), Vector3(5, 27, 4.4)], 1.25, VEIN, 0.5)
	m.fold("forearm", [Vector3(6.4, 14, 8.6), Vector3(2.6, 18, 7.6), Vector3(2.4, 25, 6)], 1.0, VEIN, 0.5)
	m.fold("forearm", [Vector3(-6, 5, 6), Vector3(-7.6, 12, 4.6), Vector3(-6, 19, 4.6)], 1.0, VEIN, 0.5)
	m.fold("upper_arm", [Vector3(9, 6, 7), Vector3(11.6, 14, 4), Vector3(10.4, 22, 4.8), Vector3(7.6, 31, 5)], 1.25, VEIN, 0.5)
	m.fold("upper_arm", [Vector3(11, 16, 3), Vector3(11, 23, -0.6), Vector3(8, 30, -1)], 1.0, VEIN, 0.5)
	m.stain("forearm", Vector3(0, 31, 0), Vector3(12, 12, 13), Color(PAW, 0.95), 7, 0.6)
	# Fist: five black fingers rolled loosely shut, claws hanging out of it
	m.ball("forearm", Vector3(1.8, 31.6, 0.4), Vector3(4.6, 6.6, 7.0), PAW, 3)
	m.ball("forearm", Vector3(-3.4, 32, 1), Vector3(3.6, 5.4, 5.6), SKIN, 3)
	for i in 5:
		var f := _finger(i)
		m.cone("forearm", f[0], f[1], 1.9, 2.1, PAW, 1.6)
		m.ball("forearm", f[1], Vector3(2.7, 2.5, 2.2), SKIN, 0.8)
		m.cone("forearm", f[1], f[2], 2.05, 1.95, PAW, 0.5)
		m.ball("forearm", f[2], Vector3(2.3, 2.2, 2.05), SKIN, 0.5)
		m.cone("forearm", f[2], f[3], 1.9, 1.75, PAW, 0.5)
		m.cone("forearm", f[3], f[4], 1.8, 1.45, PAW, 0.5)
		var on := (f[4] - f[3]).normalized()
		m.spike("forearm", f[4] + on * 0.4, f[4] + on * 5.2 + Vector3(-3.4, 0, 0), 1.3, CLAW, Vector3(0.2, 1.3, 0))
	for i in 3:
		m.crease("forearm", [_finger(i + 1)[0] + Vector3(3.6, 1, 1.9), _finger(i + 1)[1] + Vector3(2.6, 0, 1.9)], 0.8, 0.9)


## One finger, thumb first: root, knuckle, two joints and the end the claw
## grows from. The skeleton's hand is built on the same points.
static func _finger(i: int) -> Array[Vector3]:
	var z: float = [-6.8, -4.3, -0.3, 3.7, 7.4][i]
	var y: float = [30.6, 36.0, 37.4, 36.6, 34.4][i]
	var x: float = [4.4, 6.0, 6.6, 6.0, 4.8][i]
	var long: float = [4.6, 5.8, 6.2, 5.9, 5.0][i]
	var out := z * 0.06
	var knuckle := Vector3(x, y, z)
	var mid := knuckle + Vector3(-1.8 + i * 0.25, long, out)
	var last := mid + Vector3(-long * 0.98, 0.5 - i * 0.35, out)
	return [Vector3(2.6, 29.4, z * 0.62), knuckle, mid, last, last + Vector3(-2.6, -2.0 + i * 0.3, 0)]


static func _legs(m: Sculpt) -> void:
	# Drumstick: hip buried in the flank, then a bag of muscle as wide as the chest
	m.fur = 2.6
	m.ball("thigh", Vector3(-2, 2, 2.5), Vector3(24, 21, 15.5), FUR, 8)
	m.ball("thigh", Vector3(10, 20, 4), Vector3(12, 23, 12.5), FUR, 4)
	m.ball("thigh", Vector3(10, 24, -4), Vector3(10.5, 21, 9.5), FUR, 3.4)
	m.ball("thigh", Vector3(-1, 21, 9.5), Vector3(10.5, 22, 10), RUST, 3.4)
	m.ball("thigh", Vector3(-12, 17, 2), Vector3(11, 23, 12.5), FUR, 4)
	m.ball("thigh", Vector3(-8, 20, -5), Vector3(10.5, 21, 8.5), PALE, 3.4)
	m.cone("thigh", Vector3(0, 6, 2.5), Vector3(0, 45, 0), 15.5, 10.5, FUR, 6)
	m.crease("thigh", [Vector3(5, 0, 18), Vector3(5.6, 18, 18.4), Vector3(6, 34, 14), Vector3(6, 42, 11)], 2.3, 3.4)
	m.crease("thigh", [Vector3(-8, 0, 17.4), Vector3(-7.4, 18, 17.6), Vector3(-6, 33, 13), Vector3(-5, 42, 10)], 2.3, 3.4)
	m.crease("thigh", [Vector3(12, 10, 16), Vector3(16, 24, 11), Vector3(14, 36, 8)], 1.6, 2.8)
	for i in 3:
		m.crease("thigh", [Vector3(1 - i * 2.6, 9 + i * 3, 19), Vector3(0.6 - i * 2, 22 + i * 2, 18), Vector3(0.4 - i * 1.2, 35 + i, 13)], 0.9, 2.0)
	m.fold("thigh", [Vector3(15, 14, 12), Vector3(12, 22, 16), Vector3(13, 31, 12), Vector3(9, 40, 10)], 1.4, FUR, 1.2)
	# Knee
	m.ball("thigh", Vector3(4, 46, 0), Vector3(9.4, 8.6, 9), FUR, 5)
	m.ball("shin", Vector3(7, 0, 0), Vector3(5, 6, 5.4), RUST, 3)
	m.crease("shin", [Vector3(10, 5, 5), Vector3(12, 6.4, 0.1), Vector3(10, 5, -5)], 1.0, 1.8)
	# Shin: long, calf bunched high, then bone and cable
	m.fur = 2.2
	m.cone("shin", Vector3(0, -2, 0), Vector3(-0.6, 52, 0), 9.6, 5.6, FUR, 6)
	m.ball("shin", Vector3(-5.6, 11, 4), Vector3(7, 15, 6.4), FUR, 2.8)
	m.ball("shin", Vector3(-6, 13, -3.6), Vector3(6.6, 15.5, 6), PALE, 2.8)
	m.ball("shin", Vector3(3.4, 14, 4.4), Vector3(5.4, 16, 5.4), RUST, 2.6)
	m.strip("shin", [Vector3(6.6, 4, -1.4), Vector3(5.4, 24, -1), Vector3(3.4, 46, 0)], 3.4, 2.6, RUST, 3)
	m.strip("shin", [Vector3(-6.6, 24, 0), Vector3(-8, 40, 0), Vector3(-7.6, 56, 0)], 3.4, 2.6, FUR, 2.4)
	m.crease("shin", [Vector3(-0.8, 6, 10.6), Vector3(-1.4, 22, 8.6), Vector3(-3.6, 38, 6), Vector3(-4.2, 50, 5.4)], 1.4, 2.4)
	m.crease("shin", [Vector3(-1, 8, -10), Vector3(-2.4, 26, -7.6), Vector3(-4, 48, -5.4)], 1.4, 2.6)
	m.fold("shin", [Vector3(4, 8, 9.6), Vector3(6, 20, 7), Vector3(3, 32, 7), Vector3(4, 46, 5)], 1.2, RUST, 1.0)
	m.stain("thigh", Vector3(-2, 20, -14), Vector3(20, 28, 8), Color(CREAM, 0.7), 8)
	m.stain("shin", Vector3(-2, 22, -9), Vector3(9, 24, 5), Color(CREAM, 0.55), 6)


## The foot runs level while the shin leans, so it is laid out along itself:
## `u` forward from the heel, `h` above the middle of the foot, `z` outward.
static func _f(u: float, h: float, z := 0.0) -> Vector3:
	return Vector3(-2.0 + u * 0.788 - h * 0.616, 59.0 - u * 0.616 - h * 0.788, z)


static func _feet(m: Sculpt) -> void:
	# Seen from above it is a ski: one great toe, one smaller outside it, and
	# the two inner ones shrunk to a grooming comb
	const LEVEL := -38.0
	m.fur = 1.4
	m.ball("shin", _f(1.5, 3, 0), Vector3(7, 7.4, 5.8), DARK, 4, LEVEL)
	m.ball("shin", _f(-3.4, 0.6, 0), Vector3(5, 5.6, 4.6), DARK, 3, LEVEL)
	m.fur = 0.0
	m.cone("shin", _f(-2, -2.2, 0), _f(24, -2.2, 0), 4.2, 4.3, SKIN, 3)
	m.fur = 1.4
	m.cone("shin", _f(4, 1.4, 0), _f(27, -0.6, 0.4), 5.6, 4.7, DARK, 4)
	m.fur = 0.0
	m.ball("shin", _f(27, -2, 0.6), Vector3(6, 4.4, 5.4), PAW, 2.6, LEVEL)
	# Cords fanning over the top of it
	m.strip("shin", [_f(6, 6.4, 0.2), _f(17, 4.8, 0.2), _f(29, 2.8, 0.2)], 1.3, 1.4, DARK, 1.6)
	m.strip("shin", [_f(7, 5.6, 2.2), _f(18, 3.2, 4), _f(26, 1.0, 5.6)], 1.0, 1.1, DARK, 1.4)
	m.crease("shin", [_f(12, 1, 6.6), _f(24, -0.6, 3.6), _f(31, -0.6, 4.2)], 0.9, 1.4)
	# The great toe
	m.cone("shin", _f(27, -1.2, 0), _f(39, -2.4, 0), 4.3, 3.7, PAW, 1.4)
	m.ball("shin", _f(33, 0.4, 0), Vector3(3.6, 3.4, 3.8), SKIN, 1.2, LEVEL)
	m.ball("shin", _f(40, -2.2, 0), Vector3(3.8, 3.5, 3.5), PAW, 1.2, LEVEL)
	m.crease("shin", [_f(35.6, 1.4, -3), _f(35.6, 2.4, 0.1), _f(35.6, 1.4, 3)], 0.8, 1.0)
	m.spike("shin", _f(41, -1.0, 0.02), _f(53.5, -5.2, 0.02), 2.7, CLAW, Vector3(-0.8, -1.2, 0))
	# The outer one
	m.cone("shin", _f(20, -1.8, 4.6), _f(33, -3.4, 7.2), 3.4, 2.7, PAW, 1.6)
	m.ball("shin", _f(29, -1.6, 6.6), Vector3(2.8, 2.7, 2.7), SKIN, 1.0, LEVEL)
	m.spike("shin", _f(34, -2.8, 7.4), _f(43, -5.6, 8.6), 1.8, CLAW, Vector3(-0.6, -0.9, 0))
	# The comb
	for i in 2:
		m.cone("shin", _f(17, -1.4, -4.2 - i * 1.9), _f(27.5 - i, -2.6, -5.0 - i * 2.1), 1.9, 1.6, SKIN, 0.9)
		m.spike("shin", _f(28 - i, -2.4, -5.1 - i * 2.1), _f(32.5 - i, -4.2, -5.4 - i * 2.2), 0.95, CLAW)
	# Sole and heel pad, cracked
	for i in 3:
		m.crease("shin", [_f(1 + i * 2.4, -1, 5.4), _f(0.4 + i * 2.4, 2.4, 6)], 0.6, 1.0)
	m.stain("shin", _f(14, -6, 0), Vector3(26, 3.4, 9), Color(SKIN, 0.9), 2, 0.0, LEVEL)
	m.stain("shin", _f(14, 2, 0), Vector3(30, 7, 11), Color(PAW, 0.7), 6, -1.0, LEVEL)


static func _head(m: Sculpt) -> void:
	# A deer's head built by someone angry: narrow skull, packed jaw muscle, and
	# one long straight line from brow to nose, spoiled where it was broken
	m.fur = 2.2
	m.ball("head", Vector3(1, -5.5, 0), Vector3(15, 12, 11.4), FUR, 6)
	m.ball("head", Vector3(-6, -1, 0), Vector3(10, 11, 10), FUR, 6)
	m.ball("head", Vector3(13, -8, 0), Vector3(13, 8, 9), FUR, 5, 12)
	m.ball("head", Vector3(9, 3.4, 8.4), Vector3(11, 10.5, 5.6), RUST, 4, 10, 6)
	m.fur = 1.6
	m.cone("head", Vector3(12, -3, 0), Vector3(44, 2, 0), 9.6, 6.2, FUR, 5)
	m.cone("head", Vector3(12, -10.4, 0), Vector3(46, -2.2, 0), 5.4, 3.7, FUR, 3.4)
	# The break: a step in the bone, slewed to one side
	m.ball("head", Vector3(29.5, -8.0, 0), Vector3(5.0, 3.6, 3.8), DARK, 2.0, 16, 18)
	m.dent("head", Vector3(36.6, -9.8, 0), Vector3(3.4, 2.0, 5), 2.2)
	# Square heavy end to it
	m.ball("head", Vector3(43.6, 2.2, 0), Vector3(8.8, 8.2, 6.9), Color("5a3b2e"), 3.4)
	m.ball("head", Vector3(41, 5.2, 4.0), Vector3(9, 5.4, 4.2), PALE, 2.6, 6)
	m.ball("head", Vector3(28, 5.2, 5.6), Vector3(9, 5.4, 4.2), CREAM, 3, 6)
	# Cheek arch, and the hollow under it
	m.strip("head", [Vector3(27, -2.6, 7.4), Vector3(19, -2.2, 11.0), Vector3(7, -3.4, 12.6)], 2.2, 2.4, RUST, 2.6)
	m.dent("head", Vector3(26, 1.4, 12), Vector3(7, 3, 4), 2.6)
	m.crease("head", [Vector3(21, 0.6, 13), Vector3(15, 6, 14), Vector3(11, 12, 13)], 0.9, 1.6)
	# Leather nose, small and dry
	m.fur = 0.0
	m.ball("head", Vector3(49.8, -1.2, 0), Vector3(2.4, 3.4, 4.2), NOSE, 1.6, 16)
	m.ball("head", Vector3(49.2, -1.0, 2.9), Vector3(2.3, 2.6, 2.2), NOSE, 1.2, 14, 28)
	m.dent("head", Vector3(51.6, -0.8, 2.9), Vector3(1.9, 0.62, 1.9), 0.4, THROAT, 0, 24, 46)
	m.crease("head", [Vector3(50.4, -0.6, 4.4), Vector3(47.6, -2.6, 6.2), Vector3(44, -3, 6.6)], 0.7, 0.9)
	m.groove("head", [Vector3(52.6, 1.0, 0), Vector3(51.6, 5.4, 0), Vector3(50, 9, 0)], 0.5, 0.9, LIP)
	# Brow: a ledge over each eye, dragged down and in
	m.fur = 1.6
	m.strip("head", [Vector3(26, -9.0, 3.8), Vector3(20.6, -12.8, 7.8), Vector3(12.4, -13.2, 11.0), Vector3(4, -9.4, 11.8)], 2.0, 2.3, DARK, 3.0)
	m.crease("head", [Vector3(27, -14.4, 0), Vector3(14, -18, 0), Vector3(0, -18, 0)], 1.4, 2.6)
	for i in 3:
		m.crease("head", [Vector3(29 - i * 3.0, -11.4 - i * 1.3, 0.3), Vector3(27 - i * 3.2, -13 - i * 1.3, 3), Vector3(20 - i * 3.6, -16 - i * 0.6, 7)], 0.7, 1.2)
	m.fur = 0.0
	m.stain("head", Vector3(19.4, -8.4, 10.4), Vector3(5.6, 4.0, 4.6), Color(SOCKET, 0.9), 2.4)
	m.eye(Vector3(17.0, -8.6, 9.5), 3.1, Vector3(1, 0.05, 0.72), Color("5a3413"))
	m.lids(Vector3(17.0, -8.6, 9.5), 3.1, Vector3(1, 0.05, 0.72), Color("2c1c14"), SOCKET, 20, 0.48)
	m.crease("head", [Vector3(21.4, -7.0, 9), Vector3(26.6, -4.6, 7.6), Vector3(31, -3.4, 6.8)], 1.0, 1.2)
	m.fold("head", [Vector3(23, -5.2, 9), Vector3(18, -3.8, 12), Vector3(12, -4.6, 13)], 0.9, SKIN, 1.0)
	m.crease("head", [Vector3(22, -3.2, 10), Vector3(17, -1.8, 12.6), Vector3(10, -2.6, 13.6)], 0.6, 1.0)
	# Snarl: folds hauled up the side of the snout
	for i in 5:
		m.crease("head", [Vector3(46 - i * 3.6, -4.6 - i * 0.7, 2.4), Vector3(45 - i * 3.6, -1.8 - i * 0.2, 6), Vector3(42.4 - i * 3.4, 2.6, 8.2)], 0.8, 1.2)
	m.crease("head", [Vector3(49, 1.0, 5), Vector3(42, 0.4, 8.4), Vector3(33, 2.0, 9.4), Vector3(25, 7, 10)], 0.9, 1.5)
	# Whisker roots
	for r in 2:
		for i in 4:
			m.dent("head", Vector3(46 - i * 2.8 - r * 1.4, 3.8 + r * 2.2, 7.0 + i * 0.35), Vector3(0.6, 0.6, 0.9), 0.4, Color(LIP, 0.7))
	# The veins that stand up when he is about to swing
	m.fold("head", [Vector3(38, -1.4, 6), Vector3(32, -0.6, 8), Vector3(26, 1.4, 9.4), Vector3(19, 4.4, 13)], 0.8, FUR, 0.8)
	m.fold("head", [Vector3(30, -1, 8), Vector3(25, -1.4, 9)], 0.6, FUR, 0.8)
	m.fold("head", [Vector3(10, -15.4, 8), Vector3(4, -15.4, 9), Vector3(-3, -12.4, 11)], 0.8, FUR, 0.8)
	# Marks of a red kangaroo: black whisker bar, white stripe to the cheek
	m.stain("head", Vector3(44, 1.6, 7), Vector3(6, 2.6, 4.4), Color(NOSE, 0.8), 2.2)
	m.stain("head", Vector3(26, 4.8, 10), Vector3(15, 2.4, 5), Color(CREAM, 0.95), 2.4, -1.0, -8)
	m.stain("head", Vector3(24, -13, 0), Vector3(20, 6, 5), Color(DARK, 0.7), 5)


static func _ears(m: Sculpt) -> void:
	# Tall blades, laid back a little and turned out; the rims chewed ragged
	const PITCH := -8.0
	const YAW := 30.0
	const ROLL := 24.0
	m.fur = 1.8
	m.cone("head", Vector3(1, -11, 6.4), Vector3(-4.4, -21, 10), 5.6, 4.8, FUR, 4)
	m.ball("head", Vector3(-7.7, -30.6, 12.8), Vector3(2.8, 14.5, 7.0), DARK, 2.4, PITCH, YAW, ROLL)
	m.ball("head", Vector3(-10.4, -38.4, 15.4), Vector3(2.3, 12.0, 4.4), DARK, 3.0, PITCH, YAW, ROLL)
	m.fur = 0.0
	var pink := Color("5f4439")
	m.dent("head", Vector3(-5.1, -30.3, 14.3), Vector3(2.3, 12.0, 5.2), 0.9, pink, PITCH, YAW, ROLL)
	m.dent("head", Vector3(-8.5, -38.2, 16.4), Vector3(1.9, 9.4, 2.9), 0.9, pink, PITCH, YAW, ROLL)
	m.dent("head", Vector3(-1.4, -20.6, 11.6), Vector3(2.4, 4.6, 2.6), 1.2, Color(SOCKET, 0.8), PITCH, YAW, ROLL)
	# Gristle ridges running up the inside
	m.fur = 0.0
	for i in 2:
		m.cone("head", Vector3(-3.4 - i * 0.8, -23, 11.2 + i * 2.6), Vector3(-8.4 - i * 0.4, -37, 14.6 + i * 1.8), 0.9, 0.6, pink, 0.8)


static func _mouth(m: Sculpt) -> void:
	m.fur = 0.0
	# Hollow first, then lips curled back off it
	m.dent("head", Vector3(38, 10.4, 0), Vector3(13, 4.6, 5.6), 1.4, MOUTH, 4)
	m.dent("head", Vector3(24, 11, 0), Vector3(12, 5.4, 5.4), 1.8, THROAT)
	m.strip("head", [Vector3(23, 11.4, 8.2), Vector3(32, 9.4, 7.6), Vector3(41, 8.6, 6.4), Vector3(47.4, 7.2, 4.0), Vector3(49.8, 6.4, 0)], 1.6, 1.5, LIP, 1.4)
	m.dent("jaw", Vector3(14, -1.4, 0), Vector3(15, 4.0, 5.0), 1.4, MOUTH)
	m.fur = 1.6
	m.ball("jaw", Vector3(-2, 0, 8.4), Vector3(8.6, 9.6, 4.6), RUST, 4, 14)
	m.cone("jaw", Vector3(-4, 5, 0), Vector3(24, 5, 0), 8.2, 4.8, CREAM, 4)
	m.fur = 3.4
	m.ball("jaw", Vector3(-3, 9, 0), Vector3(11, 6, 8), CREAM, 5)
	m.fur = 1.4
	m.ball("jaw", Vector3(26, 4.6, 0), Vector3(5.4, 4.4, 4.8), PALE, 2.4)
	m.fur = 0.0
	m.strip("jaw", [Vector3(5, 0.4, 8.6), Vector3(15, 1.6, 6.8), Vector3(24, 1.8, 5.0), Vector3(29.4, 2.0, 0)], 1.6, 1.5, LIP, 1.3)
	for i in 2:
		m.crease("jaw", [Vector3(28 - i * 5, 8.4, 0.3), Vector3(27 - i * 5, 6.4, 4.4), Vector3(22 - i * 5, 3.6, 7)], 0.6, 1.1)
	m.late = true
	m.strip("head", [Vector3(26, 8.6, 5.4), Vector3(38, 7.6, 5.2), Vector3(45, 6.8, 3.6), Vector3(47, 6.4, 0)], 1.8, 1.9, GUM, 1.0)
	m.strip("jaw", [Vector3(6, 1.6, 5.0), Vector3(18, 2.0, 4.0), Vector3(26, 2.0, 2.0), Vector3(27, 2.0, 0)], 1.7, 1.8, GUM, 1.0)
	m.ball("jaw", Vector3(11, 0.6, 0), Vector3(12, 2.4, 3.4), TONGUE, 1.5, 3)
	m.late = false
	# Six chisels above, two long blades below lying almost flat, grinders behind
	for i in 3:
		m.spike("head", Vector3(47.6 - i * 2.2, 6.6, 1.3 + i * 1.75), Vector3(48.6 - i * 2.2, 12.6 - i * 0.7, 1.35 + i * 1.8), 1.3, TOOTH, Vector3.ZERO, 0.85)
	m.spike("jaw", Vector3(24, 2.4, 1.5), Vector3(36.4, -2.6, 1.6), 1.5, TOOTH, Vector3(0.6, 1.0, 0), 0.55)
	for i in 3:
		m.spike("head", Vector3(33 - i * 4, 8.4, 5.4), Vector3(33 - i * 4, 12, 5.4), 1.9, TOOTH, Vector3.ZERO, 0.9)
		m.spike("jaw", Vector3(16 - i * 4, 2.0, 4.6), Vector3(16 - i * 4, -1.8, 4.6), 1.8, TOOTH, Vector3.ZERO, 0.9)


## A lifetime of claws. Every one is cut on one side only.
static func _cut(m: Fine, side: int, part: String, pts: Array, r: float) -> void:
	m.cuts.append([side, part, pts, r, Color(SCAR, 0.9)])


static func _scars(m: Fine) -> void:
	for i in 3: # Raked across the breast
		_cut(m, 0, "chest", [Vector3(48 - i * 5, 26.5 - i * 0.2, 5), Vector3(43 - i * 5, 27.4, 11), Vector3(37 - i * 5, 23.4, 19)], 0.9)
	_cut(m, 1, "chest", [Vector3(20, 14, 23.4), Vector3(6, 8, 24)], 1.1)
	_cut(m, 1, "pelvis", [Vector3(38, 25, 6), Vector3(26, 25.6, 12), Vector3(18, 22, 17)], 1.0)
	_cut(m, 1, "upper_arm", [Vector3(6, -2, 9.6), Vector3(4, 6, 11.4), Vector3(8, 13, 8.4)], 0.9)
	_cut(m, 0, "forearm", [Vector3(-3, 5, 8), Vector3(-6, 12, 7), Vector3(-5, 18, 5)], 0.8)
	for i in 2:
		_cut(m, 0, "thigh", [Vector3(8 - i * 5, 12, 17.4), Vector3(2 - i * 5, 22, 18.8), Vector3(-1 - i * 5, 30, 16)], 1.1)
	_cut(m, 1, "shin", [Vector3(6, 14, 8.4), Vector3(6.6, 26, 6)], 0.9)
	# Through the brow and down past one eye, and a split lip on the other side
	_cut(m, 0, "head", [Vector3(23, -17, 7.4), Vector3(27.4, -11.4, 9.4)], 0.7)
	_cut(m, 0, "head", [Vector3(27.6, -4.8, 10), Vector3(28, 1, 11)], 0.7)
	_cut(m, 1, "head", [Vector3(47, 1, 6.6), Vector3(45.6, 7.6, 7.6)], 0.7)
	# Ears: a bite out of one, a long tear in the other
	var from := m.prims.size()
	m.dent("head", Vector3(-11.6, -33, 19.4), Vector3(3.4, 2.8, 3.0), 0.5, Color(SCAR, 0.9))
	m.dent("head", Vector3(-12.0, -40, 18.6), Vector3(3, 1.4, 2.4), 0.4, Color(SCAR, 0.9))
	_one_side(m, from, 0)
	from = m.prims.size()
	m.dent("head", Vector3(-12.6, -46, 17.4), Vector3(5, 7, 1.0), 0.4, Color(SCAR, 0.9), 0, 0, 22)
	_one_side(m, from, 1)


## Long shallow snout, small braincase, a cheek arch you could hang him by, a
## deep jaw, and the bare gap between the biting teeth and the grinding ones.
static func skull(m: Sculpt) -> void:
	const BONE := SkeletonModel.BONE
	const HOLLOW := SkeletonModel.HOLLOW
	m.ball("head", Vector3(1, -7, 0), Vector3(12, 9, 8.4), BONE, 3)
	m.ball("head", Vector3(15, -9, 0), Vector3(10, 6, 6.4), BONE, 4, 12)
	m.ball("head", Vector3(-8, -5, 0), Vector3(3, 8.4, 9), BONE, 1.8)
	m.cone("head", Vector3(18, -7, 0), Vector3(43, 0, 0), 6.2, 3.8, BONE, 4)
	m.cone("head", Vector3(20, -11, 0), Vector3(44, -4, 0), 2.6, 1.9, BONE, 2.6)
	m.strip("head", [Vector3(20, 3, 5.4), Vector3(32, 4, 4.8), Vector3(42, 4, 3.4), Vector3(46, 3.6, 1.0)], 2.5, 2.2, BONE, 2)
	m.strip("head", [Vector3(14, -14.6, 0), Vector3(4, -16, 0), Vector3(-7, -13, 0)], 0.9, 1.3, BONE, 1.6)
	# Cheek arch with its spur hanging below the eye
	m.strip("head", [Vector3(28, -1, 5.6), Vector3(23, -0.6, 9.4), Vector3(12, -1, 11.6), Vector3(0, -3, 9.6), Vector3(-5, -3.6, 7.4)], 2.1, 1.7, BONE, 1.2)
	m.cone("head", Vector3(23, 0, 9.2), Vector3(22, 6.4, 8.8), 1.7, 0.9, BONE, 1.2)
	m.cone("head", Vector3(20, -13, 5), Vector3(16, -9.6, 10.4), 1.7, 0.9, BONE, 1.6)
	m.ball("head", Vector3(-4, 3, 5), Vector3(4, 3.4, 2.8), BONE, 1.4)
	m.cone("head", Vector3(-7, -1, 6), Vector3(-6, 6, 6), 1.8, 1.0, BONE, 1.2)
	m.dent("head", Vector3(22, -7.6, 8.4), Vector3(6, 5, 4.6), 1.0, HOLLOW, 0, 24)
	m.dent("head", Vector3(7, -8.4, 10.4), Vector3(8, 4.0, 2.6), 1.4)
	m.dent("head", Vector3(47, -3.6, 0), Vector3(7.4, 3.0, 2.8), 0.8, HOLLOW)
	m.dent("head", Vector3(33, -1, 7), Vector3(2.4, 1.2, 1.8), 0.7, HOLLOW)
	m.dent("head", Vector3(27, 6.6, 0), Vector3(15, 2.6, 3.6), 1.0, HOLLOW)
	m.groove("head", [Vector3(42, -6, 1.2), Vector3(20, -13.4, 1.4), Vector3(17, -14, 5)], 0.4, 0.6)
	m.groove("head", [Vector3(38, -3, 4.6), Vector3(35, 3, 6.4)], 0.4, 0.6)
	# Teeth: three a side in front, a gap a finger wide, then the molar row
	for i in 3:
		m.cone("head", Vector3(46.6 - i * 2.2, 5, 1.2 + i * 1.4), Vector3(47.6 - i * 2.2, 10.6 - i * 0.6, 1.25 + i * 1.5), 1.05, 0.8, TOOTH, 0.3)
	for i in 4:
		m.cone("head", Vector3(33 - i * 3.7, 5, 5.0), Vector3(33 - i * 3.7, 9.4, 5.1), 1.7, 1.55, TOOTH, 0.3)
		m.cone("jaw", Vector3(17.4 - i * 3.7, 3.4, 4.3), Vector3(17.4 - i * 3.7, -1.0, 4.4), 1.6, 1.45, TOOTH, 0.3)
	# Jaw: deep behind, a blade in front, the two long incisors lying along it
	m.strip("jaw", [Vector3(-3, -2, 7.4), Vector3(1, 5, 7), Vector3(12, 5.6, 4.8), Vector3(23, 3.6, 1.8)], 2.3, 2.3, BONE, 1.4)
	m.ball("jaw", Vector3(0, -1, 7.4), Vector3(5.4, 8, 1.4), BONE, 1.4, -12)
	m.ball("jaw", Vector3(-1, 6.4, 6.4), Vector3(5, 2.4, 2.2), BONE, 1.4)
	m.cone("jaw", Vector3(18, 3.8, 0), Vector3(25, 3.0, 0), 2.6, 2.2, BONE, 1.6)
	m.strip("jaw", [Vector3(23, 2.8, 1.4), Vector3(30, 0.6, 1.5), Vector3(36, -2.4, 1.4)], 1.35, 0.8, TOOTH, 0.4)
	m.cone("jaw", Vector3(-1, -4, 7.4), Vector3(-4, -9.4, 7.2), 1.5, 1.3, BONE, 1.4)
	_own_bones(m)


## Shins that end in a level ski and hands rolled into fists do not follow the
## plan the other skeletons share, so those bones are laid here instead.
static func _own_bones(m: Sculpt) -> void:
	const BONE := SkeletonModel.BONE
	for i in range(m.prims.size() - 1, -1, -1):
		if String(m.prims[i].part).begins_with("shin") or String(m.prims[i].part).begins_with("forearm"):
			m.prims.remove_at(i)
	# Backbone turning down into the tail
	var down := [Vector3(-2, -10, 0), Vector3(-9, -6.6, 0), Vector3(-15, -0.8, 0), Vector3(-19, 5.4, 0)]
	m.strip("pelvis", down, 2.6, 2.9, BONE, 1.0)
	for i in 4:
		m.ball("pelvis", down[i], Vector3(3.2, 3.4, 3.6), BONE, 0.8, 30)
		m.cone("pelvis", down[i], down[i] + Vector3(-5, -5.4 + i, 0), 1.6, 1.0, BONE, 1.2)
	# Keels hanging under the tail bones
	for t: Array in [["tail_1", 44, 4.6], ["tail_2", 42, 3.6], ["tail_3", 38, 2.6]]:
		var x := -6.0
		while x > -float(t[1]) + 2.0:
			m.cone(t[0], Vector3(x, 1.4, 0), Vector3(x - 2.4, 2.4 + t[2], 0), 1.0, 0.7, BONE, 0.8)
			x -= 7.0
	# Forearm
	m.cone("forearm", Vector3(1.6, 2, 0.8), Vector3(2.2, 27, 1.4), 1.7, 1.6, BONE, 1.0)
	m.cone("forearm", Vector3(-3.6, -4, -0.8), Vector3(-1.4, 27, -2.2), 1.9, 1.1, BONE, 1.0)
	m.ball("forearm", Vector3(0.4, 1.6, 0), Vector3(3.2, 1.8, 3.4), BONE, 1.6)
	for i in 2:
		for j in 3:
			m.ball("forearm", Vector3(1.8, 29.0 + i * 1.8, (j - 1) * 2.6), Vector3(1.7, 1.2, 1.5), BONE, 0.4)
	for i in 5:
		var f := _finger(i)
		m.cone("forearm", f[0], f[1], 1.05, 1.15, BONE, 0.5)
		m.cone("forearm", f[1], f[2], 1.25, 0.95, BONE, 0.4)
		m.cone("forearm", f[2], f[3], 1.05, 0.85, BONE, 0.4)
		m.cone("forearm", f[3], f[4], 0.95, 0.6, BONE, 0.4)
		m.ball("forearm", f[1], Vector3(1.45, 1.4, 1.4), BONE, 0.5)
	# Shin: one long blade, one splint
	m.cone("shin", Vector3(2.4, 3, 0), Vector3(0.6, 51, 0), 2.7, 2.0, BONE, 1.4)
	m.strip("shin", [Vector3(5.4, 5, 0), Vector3(4.6, 14, 0), Vector3(2.4, 26, 0)], 1.4, 1.0, BONE, 1.6)
	m.cone("shin", Vector3(-3.4, 5, 3), Vector3(-2.4, 50, 3), 1.3, 1.0, BONE, 1.0)
	m.ball("shin", Vector3(1, 2.4, 0), Vector3(4.6, 2.2, 5.0), BONE, 2.0)
	m.ball("shin", Vector3(-0.6, 52, 0), Vector3(3.2, 2.2, 4.0), BONE, 1.6)
	# Foot, along its own length
	m.cone("shin", _f(4, 1.6), _f(-5.4, 0.6), 2.6, 2.4, BONE, 1.4)
	m.ball("shin", _f(6, 0.8, 0.6), Vector3(3.6, 2.8, 3.6), BONE, 1.4, -38.0)
	m.cone("shin", _f(8, 0.6), _f(27, -1.0), 2.0, 1.9, BONE, 0.8)
	m.cone("shin", _f(8, 0, 3), _f(21, -1.4, 5), 1.3, 1.4, BONE, 0.8)
	for c: Array in [[_f(27, -1.0), 2.4], [_f(35, -1.6), 2.1], [_f(21, -1.4, 5), 1.8], [_f(28, -2.4, 6.4), 1.5]]:
		m.ball("shin", c[0], Vector3.ONE * float(c[1]), BONE, 0.6)
	m.cone("shin", _f(28, -1.0), _f(35, -1.6), 1.8, 1.6, BONE, 0.5)
	m.cone("shin", _f(35, -1.6), _f(41.4, -2.4), 1.7, 1.3, BONE, 0.5)
	m.cone("shin", _f(22, -1.4, 5.2), _f(28, -2.4, 6.4), 1.3, 1.2, BONE, 0.5)
	m.cone("shin", _f(28, -2.4, 6.4), _f(34, -3.4, 7.4), 1.2, 0.9, BONE, 0.5)
	for i in 2:
		m.cone("shin", _f(10, -0.4, -2.6 - i), _f(27.4 - i, -2.6, -5.0 - i * 2.1), 0.85, 0.7, BONE, 0.4)
