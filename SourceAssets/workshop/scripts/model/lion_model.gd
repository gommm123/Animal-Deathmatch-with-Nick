class_name LionModel
extends RefCounted
## Panthera leo, an old male: shoulders like a bull, a long straight nose, scars,
## and a mane that starts gold round the face and ends black on the chest. The
## mane hangs in ropes that belong to the skin, so its outline is ragged without
## hair, and the long hair is combed over them.

const TAN := Color("8e7048")
const DUN := Color("6a5031")
const PALE := Color("a48c64")
const SAND := Color("967a50")
const CREAM := Color("bba987")
const GOLD := Color("a87034")
const RUST := Color("6b4022")
const DARK := Color("2e1c10")
const SOOT := Color("15100d")
const NOSE := Color("33201d")
const LIP := Color("130c0b")
const GUM := Color("6b2a2b")
const MOUTH := Color("310b0b")
const THROAT := Color("070202")
const TONGUE := Color("96484a")
const SOCKET := Color("0c0806")
const PAD := Color("201613")
const SCAR := Color("5a3a30")
const CLAW := Color("b09a72")
const TOOTH := Color("bfae8c")
const IRIS := Color("a8741a")
const EYE := Vector3(36.6, -14.6, 14.0)
const LOOK := Vector3(1, 0.05, 0.42)
const EAR := Vector3(-3, -34, 31)


## A mane needs more hair than a coat does, and one sweep of colour from gold at
## the face to black at the chest and withers, whatever volume the hair grows from.
class Clay extends Sculpt:
	func bake(cell := CELL, head_cell := HEAD_CELL) -> BakedModel:
		return super.bake(cell * 1.06, head_cell * 1.08)

	func bake_coat(skin: BakedModel, _limit := 26000) -> BakedModel:
		var coat := super.bake_coat(skin, 31000)
		# The long hair once more by itself: by area alone it gets only a small share.
		var all := skin.custom1
		var long := all.duplicate()
		for i in range(3, long.size(), 4):
			if long[i] < 8.5:
				long[i] = 0.0
		skin.custom1 = long
		var mane := super.bake_coat(skin, 7000)
		skin.custom1 = all
		var base := coat.vertices.size()
		coat.vertices.append_array(mane.vertices)
		coat.normals.append_array(mane.normals)
		coat.tangents.append_array(mane.tangents)
		coat.colors.append_array(mane.colors)
		coat.uvs.append_array(mane.uvs)
		coat.uv2s.append_array(mane.uv2s)
		coat.custom0.append_array(mane.custom0)
		coat.custom1.append_array(mane.custom1)
		coat.bone_ids.append_array(mane.bone_ids)
		coat.weights.append_array(mane.weights)
		for i in mane.indices:
			coat.indices.append(base + i)
		return coat

	func _dress_point(out: BakedModel, x: Vector3, all: Array, bone_of: Dictionary, half: int) -> void:
		super._dress_point(out, x, all, bone_of, half)
		var i := out.colors.size() - 1
		var long := smoothstep(9.0, 12.5, out.custom1[i * 4 + 3])
		if long <= 0.0:
			return
		var face: Vector3 = (_pose[&"head"] as Transform3D) * Vector3(0, 0.02, 0.02)
		var back := x.z - face.z
		if back > 1.1: # The tail has a tuft of its own.
			return
		# How far from the face, counting down the throat as further than along the neck.
		var far := maxf(back, 0.0) * 1.35 + maxf(face.y - x.y - 0.16, 0.0) * 1.0 + maxf(x.y - face.y - 0.26, 0.0) * 0.9
		far += sin(x.y * 19.0 + x.z * 23.0) * 0.035 + sin(x.x * 31.0 - x.y * 13.0) * 0.03
		var tone := LionModel.GOLD
		tone = tone.lerp(LionModel.RUST, smoothstep(0.10, 0.34, far))
		tone = tone.lerp(LionModel.DARK, smoothstep(0.30, 0.56, far))
		tone = tone.lerp(LionModel.SOOT, smoothstep(0.55, 0.85, far))
		var was: Color = out.colors[i]
		out.colors[i] = Color(was.lerp(tone, long * 0.82), was.a)


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Clay.new(spec, 32.0)
	m.nose = Vector3(74, -4, 0)
	_trunk(m)
	_limbs(m)
	_tail(m)
	_mane(m)
	_head(m)
	_face(m)
	_mouth(m)
	_ropes(m)
	_ears(m) # After the ropes, or they grow locks like horns.
	_history(m)
	return m


static func _trunk(m: Sculpt) -> void:
	# Lean behind, all muscle in front: it narrows from the ribs to the hips
	m.fur = 2.8
	m.ball("pelvis", Vector3(2, -4, 0), Vector3(39, 32, 27), TAN, 12)
	m.ball("pelvis", Vector3(-6, 0, 16), Vector3(28, 34, 17), TAN, 7)
	m.ball("pelvis", Vector3(-15, -19, 12), Vector3(12, 11, 8), TAN, 6)
	m.ball("pelvis", Vector3(42, -1, 0), Vector3(42, 31, 27), TAN, 14)
	m.cone("pelvis", Vector3(-6, -23, 7), Vector3(62, -24, 9), 8.5, 10, TAN, 8)
	m.fur = 4.5
	m.ball("pelvis", Vector3(42, 23, 0), Vector3(42, 13, 17), PALE, 9)
	m.fur = 3.2
	m.ball("pelvis", Vector3(16, 13, 19), Vector3(17, 13, 6), TAN, 7, 24)
	m.fur = 2.8
	# Ribcage like a barrel, last ribs standing out behind the shoulder
	m.ball("chest", Vector3(26, 1, 0), Vector3(46, 40, 34), TAN, 14)
	m.ball("chest", Vector3(62, 0, 0), Vector3(38, 44, 39), TAN, 12)
	m.ball("chest", Vector3(16, 5, 25), Vector3(30, 24, 11), TAN, 6)
	for i in 2: # Only a hint of ribs, or they read as gills
		m.crease("chest", [Vector3(9 + i * 13, -12 + i * 5, 29), Vector3(3 + i * 13, 7, 34), Vector3(6 + i * 13, 23, 26)], 2.0, 9.0)
	# Shoulder blades: slabs that ride above the back
	m.ball("chest", Vector3(54, -25, 18), Vector3(22, 27, 12), TAN, 10, 0, 0, 12)
	m.crease("pelvis", [Vector3(14, -18, 21), Vector3(21, 2, 25), Vector3(12, 20, 21)], 2.4, 8.0)
	m.stain("chest", Vector3(30, -46, 0), Vector3(64, 22, 20), Color(DUN, 0.75), 11)
	m.stain("pelvis", Vector3(24, -42, 0), Vector3(66, 22, 20), Color(DUN, 0.75), 11)
	m.stain("chest", Vector3(24, 38, 0), Vector3(50, 16, 24), Color(PALE, 0.7), 10)
	m.stain("pelvis", Vector3(-2, 14, 28), Vector3(16, 26, 12), Color(DUN, 0.35), 9)


static func _limbs(m: Sculpt) -> void:
	# Forelimbs are the weapon: deltoid, triceps and a forearm as thick as a thigh
	m.fur = 3.0
	m.ball("upper_arm", Vector3(2, -5, -3), Vector3(29, 34, 20), TAN, 9)
	m.ball("upper_arm", Vector3(9, 4, 5), Vector3(17, 25, 15), TAN, 5, -8)
	m.ball("upper_arm", Vector3(-13, 22, 2), Vector3(15, 28, 14), TAN, 4, 8)
	m.ball("upper_arm", Vector3(10, 27, 3), Vector3(13, 24, 13), TAN, 4)
	m.cone("upper_arm", Vector3(0, 8, 0), Vector3(0, 57, 0), 20, 16, TAN, 7)
	m.ball("forearm", Vector3(-11, 0, 0), Vector3(8, 11, 9), TAN, 5)
	m.ball("forearm", Vector3(7, 13, 4), Vector3(14, 24, 13), TAN, 5)
	m.ball("forearm", Vector3(-6, 18, -1), Vector3(9, 21, 10), TAN, 4)
	m.cone("forearm", Vector3(0, 0, 0), Vector3(1, 52, 0), 16.5, 13.0, TAN, 7)
	m.fur = 2.4
	m.ball("forearm", Vector3(3, 55, 0), Vector3(14, 11, 14.5), TAN, 5)
	m.ball("forearm", Vector3(7, 63, 0), Vector3(19, 12, 18), SAND, 5)
	m.crease("upper_arm", [Vector3(17, -12, 12), Vector3(4, 8, 19), Vector3(-1, 30, 16), Vector3(0, 46, 13)], 2.4, 7.0)
	m.crease("upper_arm", [Vector3(-17, -6, 14), Vector3(-23, 16, 10), Vector3(-17, 40, 7)], 2.2, 7.0)
	m.crease("forearm", [Vector3(-1, 2, 15), Vector3(0, 20, 14), Vector3(0, 40, 11)], 2.0, 6.0)
	m.fur = 7.0
	m.ball("forearm", Vector3(-15, 4, 0), Vector3(6, 10, 7), DARK, 4) # Elbow tufts
	m.fur = 3.0
	# Hind legs: longer, leaner
	m.ball("thigh", Vector3(0, 6, -2), Vector3(29, 36, 19), TAN, 10)
	m.ball("thigh", Vector3(12, 25, 4), Vector3(14, 29, 13), TAN, 4)
	m.ball("thigh", Vector3(-14, 27, 2), Vector3(11, 28, 11), TAN, 4)
	m.cone("thigh", Vector3(0, 12, 0), Vector3(0, 56, 0), 20, 13.5, TAN, 8)
	m.crease("thigh", [Vector3(-3, -8, 15), Vector3(-2, 16, 16), Vector3(-1, 40, 12)], 2.4, 7.5)
	m.ball("shin", Vector3(-7, 10, 1), Vector3(10.5, 18, 9.5), TAN, 4)
	m.cone("shin", Vector3(0, 0, 0), Vector3(-2, 51, 0), 13, 8.6, TAN, 7)
	m.ball("shin", Vector3(-9.5, 51, 0), Vector3(6.8, 9.5, 5.8), TAN, 4)
	m.fur = 2.4
	m.ball("shin", Vector3(9, 60, 0), Vector3(21, 9.5, 13), SAND, 5)
	m.stain("upper_arm", Vector3(12, -22, 8), Vector3(20, 20, 16), Color(DARK, 0.8), 9, 9.0)
	m.stain("forearm", Vector3(0, 26, -15), Vector3(18, 34, 11), Color(PALE, 0.7), 7)
	m.stain("upper_arm", Vector3(2, 30, -18), Vector3(22, 30, 11), Color(PALE, 0.6), 7)
	m.stain("thigh", Vector3(0, 30, -17), Vector3(22, 30, 11), Color(PALE, 0.6), 7)
	for i in 4:
		var z := (i - 1.5) * 9.4
		var back := absf(i - 1.5) * 2.8
		m.fur = 1.8
		m.ball("forearm", Vector3(23 - back, 59.5, z), Vector3(13.5, 10, 6.0), SAND, 1.6, 12)
		m.ball("forearm", Vector3(29.5 - back, 63.5, z * 1.03), Vector3(8.4, 8.2, 5.7), PALE, 1.6, 10)
		m.ball("shin", Vector3(28 - back, 59, z * 0.72), Vector3(9, 7.4, 4.3), SAND, 1.6, 12)
		m.fur = 0.0
		m.ball("forearm", Vector3(24 - back, 72, z), Vector3(7, 3.4, 4.2), PAD, 1.2)
		# Sheaths, and the hooks that come out of them
		m.dent("forearm", Vector3(37.5 - back, 63.5, z * 1.05), Vector3(3.0, 3.2, 2.2), 1.0, SOCKET)
		m.spike("forearm", Vector3(27 - back, 60.5, z * 1.02), Vector3(47 - back * 1.2, 75, z * 1.14), 2.9, CLAW, Vector3(4.4, -3.4, 0))
		m.spike("shin", Vector3(32.5 - back, 59, z * 0.76), Vector3(41 - back, 67, z * 0.8), 1.9, CLAW, Vector3(1.8, -2, 0))
	m.ball("forearm", Vector3(6, 74, 0), Vector3(12, 3.4, 12), PAD, 1.6)


static func _tail(m: Sculpt) -> void:
	m.fur = 2.6
	m.cone("tail_1", Vector3(14, 0, 0), Vector3(-54, 0, 0), 9.5, 6.2, TAN, 6)
	m.cone("tail_2", Vector3(4, 0, 0), Vector3(-52, 0, 0), 6.2, 5.0, TAN, 4)
	m.cone("tail_3", Vector3(4, 0, 0), Vector3(-20, 0, 0), 5.0, 4.6, DUN, 4)
	m.fur = 13.0
	m.cone("tail_3", Vector3(-16, 0, 0), Vector3(-34, 0, 0), 5.5, 9.0, DARK, 4)
	m.cone("tail_3", Vector3(-34, 0, 0), Vector3(-52, 1, 0), 9.0, 2.6, SOOT, 4)


## Three masses: a gold ruff framing the face, a rusty cape over neck and
## shoulders, and a black apron down the throat and between the forelegs.
static func _mane(m: Sculpt) -> void:
	m.fur = 17.0
	m.cone("neck", Vector3(-12, 1, 0), Vector3(20, 0, 0), 46, 44, RUST, 9)
	m.cone("neck", Vector3(16, 0, 0), Vector3(40, -2, 0), 44, 38, GOLD, 9)
	m.ball("neck", Vector3(8, -30, 0), Vector3(36, 17, 22), DARK, 9)
	m.ball("neck", Vector3(28, -26, 0), Vector3(22, 17, 25), RUST, 8)
	m.ball("neck", Vector3(14, 30, 0), Vector3(32, 24, 25), DARK, 9)
	m.ball("neck", Vector3(18, 4, 30), Vector3(26, 28, 14), RUST, 8)
	m.fur = 15.0
	m.ball("chest", Vector3(70, -28, 0), Vector3(28, 26, 32), DARK, 9)
	m.ball("chest", Vector3(74, -8, 27), Vector3(22, 32, 15), RUST, 8)
	m.ball("chest", Vector3(84, 20, 0), Vector3(20, 36, 30), DARK, 9)
	m.fur = 12.0
	m.ball("chest", Vector3(58, 42, 0), Vector3(36, 14, 18), SOOT, 8)
	m.ball("chest", Vector3(22, 40, 0), Vector3(30, 8, 11), DARK, 7)
	# The seam where the cape ends: dark tips over the tan shoulder
	m.stain("chest", Vector3(52, -34, 0), Vector3(16, 30, 40), Color(SOOT, 0.55), 9)
	m.stain("neck", Vector3(6, 44, 0), Vector3(40, 16, 26), Color(SOOT, 0.75), 9)
	m.stain("neck", Vector3(4, -42, 0), Vector3(40, 12, 16), Color(SOOT, 0.7), 8)


static func _head(m: Sculpt) -> void:
	# Skull: long and level; the brow barely breaks the line from nose to crown
	m.fur = 3.0
	m.ball("head", Vector3(11, -10, 0), Vector3(29, 24, 26), TAN, 7)
	m.ball("head", Vector3(15, 0, 20), Vector3(21, 18, 11), TAN, 6, 0, 12)
	m.ball("head", Vector3(26, -22, 0), Vector3(20, 9, 16), TAN, 6, 8)
	m.groove("head", [Vector3(14, -35, 0), Vector3(32, -31, 0), Vector3(42, -24, 0)], 1.5, 5)
	# Ruff
	m.fur = 14.0
	m.ball("head", Vector3(-9, -29, 0), Vector3(20, 21, 26), GOLD, 8)
	m.ball("head", Vector3(-9, 0, 28), Vector3(16, 29, 14), GOLD, 7, 0, 14)
	m.ball("head", Vector3(-6, 21, 21), Vector3(16, 20, 14), GOLD, 7, 0, 14)
	m.fur = 9.0
	m.ball("head", Vector3(9, 15, 19), Vector3(12, 12, 8), PALE, 6)
	# Muzzle: broad plank of a nose, deep square flews, white chin
	m.fur = 1.8
	m.cone("head", Vector3(28, -8, 0), Vector3(62, -5, 0), 17.5, 13, TAN, 6)
	m.cone("head", Vector3(28, -18, 0), Vector3(66, -12.5, 0), 10.0, 8.6, TAN, 4)
	m.ball("head", Vector3(60, 1, 9.5), Vector3(13, 10.5, 9.0), CREAM, 4)
	m.ball("head", Vector3(48, 3.5, 14.5), Vector3(13, 9, 7.0), PALE, 4)
	m.fur = 2.4
	m.cone("jaw", Vector3(0, 7, 0), Vector3(36, 8.6, 0), 13.0, 10.2, CREAM, 5)
	m.fur = 6.0
	m.ball("jaw", Vector3(38, 10.5, 0), Vector3(8.5, 9.5, 9.5), CREAM, 4)
	m.fur = 13.0
	m.ball("jaw", Vector3(2, 17, 0), Vector3(20, 12, 15), GOLD, 6)
	m.ball("jaw", Vector3(2, 6, 15), Vector3(12, 11, 7), GOLD, 5)


static func _face(m: Sculpt) -> void:
	m.fur = 0.0
	# Snarl: the bridge rucks up in bands, the flews fold back
	for i in 4:
		var x := 41.0 + i * 5.8
		m.crease("head", [Vector3(x, -27 + i * 1.5, 0.5), Vector3(x + 2, -16 + i, 11.0), Vector3(x + 1, -5, 18.5)], 1.35, 2.0)
	m.crease("head", [Vector3(70, -3, 6.5), Vector3(58, -8, 15.5), Vector3(42, -4, 23)], 1.3, 2.4)
	for i in 3: # Rows the whiskers grow from
		m.crease("head", [Vector3(68 - i * 1.0, 0.5 + i * 2.9, 13.5), Vector3(52, 0.5 + i * 3.1, 21.5)], 0.6, 1.0)
	m.crease("head", [Vector3(46, -11, 13), Vector3(38, -6, 21), Vector3(26, -5, 29)], 1.0, 2.0)
	m.strip("head", [Vector3(24, 17, 18), Vector3(38, 11, 19), Vector3(52, 9.5, 17.8), Vector3(64, 9, 14), Vector3(71.5, 5.5, 3)], 3.0, 2.1, LIP, 1.8)
	# Nose leather: wide, flat, brick pink going black at the rims
	m.ball("head", Vector3(72.0, -9.4, 0), Vector3(5.6, 4.8, 8.8), NOSE, 2.2)
	m.ball("head", Vector3(73.4, -4.4, 0), Vector3(4.4, 5.0, 4.4), NOSE, 2.2)
	m.stain("head", Vector3(75, -8.6, 0), Vector3(5.4, 6.2, 9.4), NOSE, 1.6, 0.0)
	m.dent("head", Vector3(77.2, -7.6, 5.2), Vector3(4, 1.9, 3.0), 1.1, THROAT, 0, 14, 30)
	m.groove("head", [Vector3(78.4, -3, 0), Vector3(74.5, 5, 0)], 0.9, 1.2, THROAT)
	# Eyes: small, amber, set wide under a straight heavy brow
	m.fur = 2.2
	m.strip("head", [Vector3(46, -17.5, 7), Vector3(41, -21.5, 13.5), Vector3(31, -24, 20)], 4.6, 3.6, TAN, 6)
	m.fur = 0.0
	m.stain("head", Vector3(40, -14, 16.5), Vector3(7, 5, 6), Color(SOCKET, 0.9), 3.5)
	m.eye(EYE, 4.1, LOOK, IRIS, 0.0)
	m.groove("head", [Vector3(45, -14, 11.5), Vector3(53, -8, 10.5)], 1.2, 2.0, SOCKET)
	m.lids(EYE, 4.1, LOOK, Color("20140d"), SOCKET, 22, 0.47)
	m.fur = 1.8
	m.stain("head", Vector3(38, -5.5, 20), Vector3(9, 4.4, 6), Color(CREAM, 0.95), 3)
	m.stain("head", Vector3(36, -26, 12), Vector3(8, 3.4, 5), Color(CREAM, 0.6), 3)
	m.stain("head", Vector3(56, -20, 0), Vector3(20, 6, 7), Color(DUN, 0.55), 5)


static func _mouth(m: Sculpt) -> void:
	m.fur = 0.0
	m.dent("head", Vector3(45, 13, 0), Vector3(27, 10, 12.0), 2, MOUTH)
	m.dent("head", Vector3(22, 17, 0), Vector3(18, 12, 12), 3, THROAT)
	m.dent("jaw", Vector3(20, -4, 0), Vector3(23, 9, 10.2), 2, MOUTH)
	m.strip("jaw", [Vector3(2, -3, 17), Vector3(13, 0, 14), Vector3(28, 1, 11), Vector3(39, 1, 8), Vector3(45, 1.5, 1.5)], 2.9, 2.2, LIP, 1.8)
	m.late = true
	m.strip("head", [Vector3(34, 10, 13.4), Vector3(50, 9, 12.4), Vector3(63, 7.6, 9.2), Vector3(68.5, 5.6, 2)], 2.8, 2.3, GUM, 1.4)
	m.strip("jaw", [Vector3(8, 0, 10.8), Vector3(26, 0, 8.8), Vector3(38, 0, 6.8), Vector3(42, 0, 1)], 2.5, 2.2, GUM, 1.4)
	for i in 4:
		m.cone("head", Vector3(38 + i * 6.5, 4.6 - i * 0.2, 0), Vector3(36 + i * 6.5, 5.8 - i * 0.2, 7.4), 1.3, 1.1, Color("55242a"), 1.2)
	m.ball("jaw", Vector3(17, -1, 0), Vector3(19, 4.2, 7.2), TONGUE, 3, 4)
	m.ball("jaw", Vector3(31, -3.6, 0), Vector3(8, 2.8, 6.0), TONGUE, 3, 16)
	m.late = false
	# Teeth: the longest fangs of any cat alive, shears behind them
	m.spike("head", Vector3(63, 8, 9.8), Vector3(64.5, 23.5, 11.0), 3.5, TOOTH, Vector3(2.9, 0, 0.7))
	m.spike("jaw", Vector3(38.0, 0, 7.6), Vector3(40.0, -16.0, 8.8), 3.2, TOOTH, Vector3(2.3, 0, 0.7))
	var top := [5.5, 9.5, 7.2]
	for i in 3:
		m.spike("head", Vector3(53 - i * 7.2, 9 + i * 0.6, 12.0 + i * 0.8), Vector3(52.5 - i * 7.2, 9 + top[i], 12.2 + i * 0.8), 2.8, TOOTH, Vector3.ZERO, 0.08)
		m.spike("jaw", Vector3(27.5 - i * 6.2, 0, 8.8 + i * 0.7), Vector3(27 - i * 6.2, -5 - i * 1.5, 9.1 + i * 0.7), 2.4, TOOTH, Vector3.ZERO, 0.08)
		m.spike("head", Vector3(69.4 - i * 1.3, 6.2, 1.2 + i * 2.4), Vector3(70 - i * 1.3, 11.6, 1.2 + i * 2.4), 1.35, TOOTH, Vector3.ZERO, 0.4)
		m.spike("jaw", Vector3(42.4 - i * 1.0, 0, 1.1 + i * 1.95), Vector3(43.2 - i * 1.0, -5.4, 1.1 + i * 1.95), 1.2, TOOTH, Vector3.ZERO, 0.4)


## The mane's ropes: long matted locks rooted in the finished skin.
static func _ropes(m: Sculpt) -> void:
	m.links()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var base := m.prims.size()
	var lock := DirewolfModel._scatter
	# part, centre, radii, way out (local), how wide a cap, count, length, root thickness, tones, hair
	lock.call(m, base, rng, "head", Vector3(-8, -16, 0), Vector3(20, 34, 32), Vector3(-0.4, -1, 0.5), 0.1, 34, 17.0, 3.4, [GOLD, GOLD, RUST], 16.0)
	lock.call(m, base, rng, "head", Vector3(-8, 6, 0), Vector3(18, 34, 34), Vector3(-0.3, 0.25, 1), 0.2, 40, 26.0, 3.4, [GOLD, GOLD, RUST, GOLD], 16.0)
	lock.call(m, base, rng, "jaw", Vector3(0, 14, 0), Vector3(20, 15, 18), Vector3(-0.2, 1, 0.3), 0.3, 14, 20.0, 3.2, [GOLD, RUST], 13.0)
	lock.call(m, base, rng, "neck", Vector3(16, -6, 0), Vector3(34, 42, 40), Vector3(0, -1, 0.5), 0.1, 42, 30.0, 4.4, [DARK, RUST, DARK], 18.0)
	lock.call(m, base, rng, "neck", Vector3(16, 2, 0), Vector3(34, 40, 42), Vector3(0, 0.1, 1), 0.2, 42, 32.0, 4.4, [RUST, GOLD, RUST, DARK], 18.0)
	lock.call(m, base, rng, "neck", Vector3(12, 14, 0), Vector3(34, 42, 30), Vector3(0, 1, 0.2), 0.25, 34, 32.0, 4.4, [DARK, SOOT, RUST], 18.0)
	lock.call(m, base, rng, "chest", Vector3(70, -16, 0), Vector3(30, 40, 42), Vector3(-0.3, -0.6, 1), 0.25, 38, 28.0, 4.2, [DARK, RUST, SOOT], 16.0)
	lock.call(m, base, rng, "chest", Vector3(78, 10, 0), Vector3(28, 42, 38), Vector3(0.7, 0.4, 0.7), 0.3, 32, 28.0, 4.2, [DARK, RUST, SOOT], 16.0)
	lock.call(m, base, rng, "chest", Vector3(56, 24, 0), Vector3(40, 34, 24), Vector3(0.1, 1, 0.2), 0.5, 28, 23.0, 4.0, [SOOT, SOOT, DARK], 14.0)
	lock.call(m, base, rng, "chest", Vector3(16, 26, 0), Vector3(34, 24, 18), Vector3(0, 1, 0.1), 0.7, 9, 13.0, 3.6, [DARK, DUN], 10.0)
	lock.call(m, base, rng, "tail_3", Vector3(-34, 0, 0), Vector3(20, 9, 9), Vector3(0, 0.3, 0.3), -0.8, 12, 13.0, 3.4, [SOOT, DARK], 13.0)
	for i in range(m.prims.size() - 1, base - 1, -1): # Nothing grows through an ear.
		var p := m.prims[i]
		if p.part == &"head":
			for side: float in [-1.0, 1.0]:
				var ear := m._world("head", EAR, side)
				if ear.distance_to(Geometry3D.get_closest_point_to_segment(ear, p.a, p.b)) < 0.115:
					m.prims.remove_at(i)
					break
	m.fur = 0.0


## Round cups standing out of the mane sideways, black behind, pale hair across the opening.
static func _ears(m: Sculpt) -> void:
	m.fur = 3.0
	m.cone("head", EAR + Vector3(-4, 11, -9), EAR + Vector3(-2, 4, -3), 8.5, 7.6, DUN, 5)
	m.ball("head", EAR, Vector3(5.0, 11.0, 10.4), DUN, 4, -8, 38, 24)
	m.stain("head", EAR + Vector3(-6, -3, -2), Vector3(5, 12, 12), Color(SOOT, 0.85), 3)
	m.fur = 0.0
	m.dent("head", EAR + Vector3(4.2, -0.6, 3.4), Vector3(4.4, 8.0, 7.3), 2.0, Color("4a3322"), -8, 38, 24)
	m.late = true
	m.fur = 7.0
	m.strip("head", [EAR + Vector3(5.0, 8, -4), EAR + Vector3(3.4, 2, -1), EAR + Vector3(0.6, -4, 1)], 2.6, 1.2, PALE, 1.4)
	m.strip("head", [EAR + Vector3(2.6, 9, 2), EAR + Vector3(1.0, 4, 5), EAR + Vector3(-0.6, -1, 6)], 2.2, 1.0, PALE, 1.4)
	m.late = false
	m.fur = 0.0


## An old fighter: a torn ear, a split flew, rakes across the nose and shoulder.
static func _history(m: Sculpt) -> void:
	m.fur = 0.0
	var base := m.prims.size()
	var scar := DirewolfModel._scar
	scar.call(m, base, "head", 1, [Vector3(60, -13, 5), Vector3(52, -9, 13), Vector3(44, -3, 20)], 1.0)
	scar.call(m, base, "head", 1, [Vector3(54, -16, 4), Vector3(46, -11, 13)], 0.8)
	scar.call(m, base, "head", -1, [Vector3(44, -20, 9), Vector3(37, -9, 19), Vector3(33, 0, 23)], 1.05)
	for i in 3:
		scar.call(m, base, "thigh_r", 1, [Vector3(14 - i * 7, -2 + i * 3, 16), Vector3(6 - i * 7, 14 + i * 3, 17), Vector3(-2 - i * 6, 26 + i * 2, 13)], 1.25)
	scar.call(m, base, "pelvis", -1, [Vector3(44, -14, 25), Vector3(28, -2, 28), Vector3(18, 8, 26)], 1.6)
	DirewolfModel._one(m, -1, func() -> void: m.dent("head", EAR + Vector3(0, -9.5, 7), Vector3(9, 4.2, 3.4), 0.8, SOCKET))
	for i in range(base, m.prims.size()): # Pink-brown on a tan hide, not the wolf's grey
		if m.prims[i].color == DirewolfModel.SCAR:
			m.prims[i].color = SCAR


# --- Bones -------------------------------------------------------------------

static func skull(m: Sculpt) -> void:
	SkeletonModel._hunter_skull(m, 0.93, 68.0)
	var B := SkeletonModel.BONE
	m.strip("jaw", [Vector3(-3, -2.5, 14), Vector3(3, 5, 13.6), Vector3(20, 7, 10), Vector3(35, 5.4, 6)], 3.6, 4.0, B, 1.4)
	m.ball("jaw", Vector3(5, -2, 14), Vector3(8.2, 10.5, 1.9), B, 1.8, -12)
	m.ball("jaw", Vector3(37, 5, 0), Vector3(6, 5.4, 6.6), B, 2.2)
