class_name DirewolfModel
extends RefCounted
## Aenocyon dirus: a head too wide for a wolf on a neck too thick for one. Deep
## keel, high withers, a ruff that hides the throat, haunches in breeches of
## hair, and short hard legs on big blunt-clawed feet. The coat hangs in locks
## that are part of the skin itself, so the outline stays ragged without hair.

const FUR := Color("574d45")
const SOOT := Color("201d1c")
const ASH := Color("857d73")
const UMBER := Color("54443a")
const CREAM := Color("a69881")
const PALE := Color("71675a")
const NOSE := Color("1c1a1b")
const LIP := Color("100d0d")
const GUM := Color("2e1a1c")
const MOUTH := Color("260809")
const THROAT := Color("070202")
const TONGUE := Color("4a2a2e")
const SOCKET := Color("0b0908")
const PAD := Color("171413")
const SCAR := Color("77645e")
const CLAW := Color("574c40")
const TOOTH := Color("b9ab8c")
const IRIS := Color("8f6a1c")
const EYE := Vector3(33.0, -12.8, 12.6)
const LOOK := Vector3(1, 0.02, 0.50)

## Where the ground is, seen from the wrist and from the hock.
const WRIST := Vector3(-5, 0, 45)
const HOCK := Vector3(38.5, 0, 41)


## Ordinary clay, except that on the feet the hair lies along the pastern and out
## over the toes instead of keeping the slant of the shank above it.
class Clay extends Sculpt:
	func _comb(id: StringName, x: Vector3) -> Vector3:
		var lie := super._comb(id, x)
		var p := _spec.find_part(id)
		if p.end_id() == &"":
			return lie
		var low := p.past_ankle((_inv[id] as Transform3D) * x)
		var along := Vector3(0, -1, -0.45).lerp(Vector3(0, -0.45, -1), smoothstep(0.09, 0.20, low) if p.group == &"arm" else smoothstep(0.18, 0.30, low))
		return lie.lerp(along.normalized(), smoothstep(-0.05, 0.05, low)).normalized()


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Clay.new(spec, 30.0)
	m.nose = Vector3(74, 0, 0)
	_trunk(m)
	_forelegs(m)
	_hindlegs(m)
	_tail(m)
	_head(m)
	_face(m)
	_mouth(m)
	_teeth(m)
	_locks(m)
	_old_wounds(m)
	return m


## Feet are easier to model level with the ground than along a slanted shank:
## `f` forward and `d` down from the joint, in the resting stance.
static func _level(joint: Vector3, f: float, d: float, z := 0.0) -> Vector3:
	var v := Vector2(f, d).rotated(-deg_to_rad(joint.x)) + Vector2(joint.y, joint.z)
	return Vector3(v.x, v.y, z)


static func _trunk(m: Sculpt) -> void:
	# Hips: a sloping croup, points of the pelvis under the hair
	m.fur = 6.0
	m.ball("pelvis", Vector3(-1, -5, 0), Vector3(31, 26, 26), FUR, 10)
	m.ball("pelvis", Vector3(-8, 0, 14), Vector3(22, 26, 16), FUR, 7)
	m.ball("pelvis", Vector3(8, -18, 11), Vector3(9, 8, 6), FUR, 6)
	m.ball("pelvis", Vector3(-23, -10, 0), Vector3(12, 11, 9), FUR, 7)
	# Loins, with the back muscles running along both sides of the spine
	m.ball("pelvis", Vector3(36, -3, 0), Vector3(38, 25, 24), FUR, 12)
	m.cone("pelvis", Vector3(-4, -19, 7), Vector3(56, -19, 8), 7.5, 9, FUR, 7)
	# Belly: tucked up at the flank, but muscle, not a greyhound's
	m.ball("pelvis", Vector3(42, 13, 0), Vector3(30, 15, 17), ASH, 9)
	m.fur = 8.0
	m.ball("pelvis", Vector3(26, 18, 0), Vector3(30, 9, 12), CREAM, 7)
	m.ball("pelvis", Vector3(14, 12, 18), Vector3(15, 13, 5.5), ASH, 7, 24)
	# Ribcage: narrow keel, long barrel, last ribs showing
	m.fur = 6.0
	m.ball("chest", Vector3(18, 1, 0), Vector3(42, 34, 30), FUR, 12)
	m.ball("chest", Vector3(46, 1, 0), Vector3(36, 37, 34), FUR, 12)
	m.ball("chest", Vector3(10, 4, 20), Vector3(26, 22, 10), ASH, 6)
	m.ball("chest", Vector3(38, 28, 0), Vector3(36, 13, 15), ASH, 8)
	# Shoulder blades above the spine, muscle draped from them
	m.fur = 8.0
	m.ball("chest", Vector3(44, -20, 17), Vector3(17, 21, 11), FUR, 8, 0, 0, 12)
	m.ball("chest", Vector3(40, -29, 0), Vector3(23, 12, 14), SOOT, 9)
	m.ball("chest", Vector3(62, -20, 0), Vector3(22, 17, 18), FUR, 10)
	m.ball("chest", Vector3(24, -10, 20), Vector3(17, 14, 7), FUR, 6, 18)
	# Forechest: the breastbone juts between the shoulders
	m.fur = 10.0
	m.ball("chest", Vector3(68, 14, 0), Vector3(18, 22, 22), ASH, 9)
	m.ball("chest", Vector3(56, 27, 0), Vector3(24, 12, 14), CREAM, 8)
	# Neck: a column as thick as the skull, sunk deep into the chest
	m.fur = 11.0
	m.cone("neck", Vector3(-16, 4, 0), Vector3(16, 0, 0), 26, 25, FUR, 9)
	m.cone("neck", Vector3(12, 0, 0), Vector3(42, -2, 0), 25, 21.5, FUR, 9)
	m.ball("neck", Vector3(8, -15, 0), Vector3(30, 13, 16), SOOT, 8)
	m.ball("neck", Vector3(18, 2, 17), Vector3(24, 18, 13), FUR, 7, -6)
	m.ball("neck", Vector3(12, 17, 0), Vector3(26, 13, 16), CREAM, 7)
	m.ball("neck", Vector3(32, 13, 0), Vector3(16, 12, 14), CREAM, 7)
	# Saddle and cape
	m.stain("chest", Vector3(20, -33, 0), Vector3(60, 24, 25), Color(SOOT, 0.96), 7)
	m.stain("pelvis", Vector3(10, -29, 0), Vector3(62, 21, 21), Color(SOOT, 0.94), 7)
	m.stain("chest", Vector3(60, -16, 29), Vector3(8, 28, 12), Color(SOOT, 0.7), 6)
	m.stain("chest", Vector3(18, 8, 32), Vector3(36, 15, 14), Color(ASH, 0.75), 9)
	m.stain("pelvis", Vector3(-4, -2, 28), Vector3(20, 18, 12), Color(ASH, 0.4), 10)
	m.stain("neck", Vector3(20, -24, 0), Vector3(40, 15, 15), Color(SOOT, 0.8), 9)
	m.stain("neck", Vector3(14, 26, 0), Vector3(40, 14, 17), Color(CREAM, 0.6), 9)
	# Partings
	m.crease("pelvis", [Vector3(14, -16, 20), Vector3(20, 2, 24), Vector3(12, 18, 20)], 2.0, 4.5)


static func _forelegs(m: Sculpt) -> void:
	# Shoulder: runs well up into the chest so the joint never opens
	m.fur = 5.0
	m.ball("upper_arm", Vector3(3, -8, -5), Vector3(17, 22, 14), FUR, 9)
	m.ball("upper_arm", Vector3(6, 2, 3), Vector3(13, 17, 12), FUR, 5, -10)
	m.ball("upper_arm", Vector3(-9, 14, 2), Vector3(12, 22, 11), FUR, 4, 14)
	m.ball("upper_arm", Vector3(-11, 28, 0), Vector3(7, 14, 7.5), FUR, 4, 8)
	m.ball("upper_arm", Vector3(6, 25, 1.5), Vector3(8, 18, 8.5), FUR, 4)
	m.cone("upper_arm", Vector3(0, 6, -1), Vector3(0, 46, 0), 13.5, 11, FUR, 6)
	# Forearm: cords in front, a hard elbow behind
	m.fur = 3.6
	m.ball("forearm", Vector3(-8, -2, 0), Vector3(5.5, 7.5, 5.5), FUR, 4)
	m.ball("forearm", Vector3(4.5, 11, 2.5), Vector3(8, 16, 8), FUR, 3.5)
	m.ball("forearm", Vector3(-4, 14, -1), Vector3(6.5, 17, 6.5), ASH, 3.5)
	m.cone("forearm", Vector3(0, -2, 0), Vector3(0, 43, 0), 10.5, 7.6, FUR, 6)
	m.fur = 2.4
	m.ball("forearm", Vector3(1.5, 44, 0), Vector3(8.4, 7.5, 8.2), ASH, 4)
	m.ball("forearm", _level(WRIST, -6.8, 2.0), Vector3(3.6, 4.6, 3.6), ASH, 3)
	# Pastern
	m.cone("forearm", _level(WRIST, 0.5, 1), _level(WRIST, 5, 14), 7.2, 7.6, PALE, 4)
	m.ball("forearm", _level(WRIST, 7.5, 14.4), Vector3(10.5, 6.8, 9.6), PALE, 4, 5)
	_toes(m, "forearm", WRIST, 22.4, Vector2(13.5, 14.0), 5.5, 1.0)
	m.fur = 0.0
	m.ball("forearm", _level(WRIST, -8.8, 5.6), Vector3(2.4, 2.8, 2.6), PAD, 1.4)
	# Dew claw, high on the inside
	m.spike("forearm", _level(WRIST, 2.5, 8, -7.4), _level(WRIST, 6.5, 13.5, -9.4), 1.5, CLAW, Vector3(0.8, -0.8, 0), 0.25)
	m.crease("upper_arm", [Vector3(15, -14, 8), Vector3(3, 6, 14), Vector3(-1, 26, 11), Vector3(0, 40, 9)], 2.0, 3.6)
	m.crease("upper_arm", [Vector3(-14, -6, 10), Vector3(-19, 14, 7), Vector3(-15, 34, 5)], 1.9, 3.4)
	m.crease("forearm", [Vector3(0, 2, 10), Vector3(0.5, 18, 9), Vector3(0, 36, 7)], 1.5, 2.6)
	m.stain("forearm", Vector3(8, 24, 5), Vector3(7, 26, 7), Color(SOOT, 0.55), 6)
	m.stain("forearm", Vector3(-3, 22, -9), Vector3(12, 30, 8), Color(CREAM, 0.6), 6)
	m.stain("upper_arm", Vector3(2, 26, -13), Vector3(18, 26, 9), Color(CREAM, 0.6), 7)


static func _hindlegs(m: Sculpt) -> void:
	# Thigh: a slab of muscle reaching up under the croup
	m.fur = 6.0
	m.ball("thigh", Vector3(0, -2, -4), Vector3(22, 25, 16), FUR, 9)
	m.ball("thigh", Vector3(9, 14, 2), Vector3(13, 25, 13), FUR, 5, 4)
	m.fur = 9.0
	m.ball("thigh", Vector3(-12, 13, 2), Vector3(13, 25, 12), FUR, 4.5, 6)
	m.ball("thigh", Vector3(-10, 32, 0), Vector3(9.5, 15, 9), ASH, 5)
	m.fur = 5.0
	m.cone("thigh", Vector3(0, 6, 0), Vector3(1, 46, 0), 17, 12, FUR, 6)
	m.ball("thigh", Vector3(6, 44, 0), Vector3(7.5, 8, 7.5), FUR, 4)
	# Second thigh: calf high up, tendon standing clear below it
	m.fur = 4.0
	m.cone("shin", Vector3(0, -2, 0), Vector3(1, 39, 0), 11, 6.2, FUR, 5)
	m.ball("shin", Vector3(-5.5, 9, 0.5), Vector3(8.5, 15, 8.5), FUR, 4, 4)
	m.ball("shin", Vector3(5, 13, 1.5), Vector3(5.5, 15, 6), FUR, 3.5)
	m.fur = 2.6
	m.strip("shin", [Vector3(-9, 14, 0), Vector3(-9, 28, 0), _level(HOCK, -7.5, -3)], 3.8, 3.0, FUR, 2.2)
	# Hock: the heel bone, far off the ground
	m.ball("shin", _level(HOCK, -6.5, -2.2), Vector3(4.2, 5.8, 4.2), ASH, 3, -30)
	m.ball("shin", _level(HOCK, 0.5, 0.5), Vector3(6.6, 7.2, 6.4), ASH, 3.5)
	# Metatarsus: long and upright
	m.cone("shin", _level(HOCK, -3.0, 0), _level(HOCK, 6.0, 21.6), 5.0, 4.8, PALE, 3.5)
	m.cone("shin", _level(HOCK, 1.5, 2), _level(HOCK, 9.0, 22.6), 4.8, 5.4, PALE, 3.5)
	m.ball("shin", _level(HOCK, 11.5, 26.2), Vector3(9.0, 6.4, 9.0), PALE, 4, -36)
	_toes(m, "shin", HOCK, 34.6, Vector2(16.5, 26.2), 5.2, 0.96)
	m.crease("thigh", [Vector3(-3, -14, 12), Vector3(-1, 10, 14), Vector3(-1, 34, 11)], 2.2, 4.0)
	m.crease("thigh", [Vector3(-19, 0, 6), Vector3(-15, 22, 9), Vector3(-9, 40, 7)], 1.7, 3.0)
	m.crease("shin", [Vector3(0, 2, 10), Vector3(0, 16, 8.6), Vector3(-2, 30, 6)], 1.5, 2.6)
	m.crease("shin", [Vector3(-6, 22, 4.5), Vector3(-5.6, 30, 4.4), Vector3(-5, 38, 4.4)], 1.5, 2.4)
	m.stain("shin", Vector3(6, 20, 4), Vector3(6, 24, 8), Color(SOOT, 0.45), 6)
	m.stain("thigh", Vector3(0, 28, -14), Vector3(18, 28, 9), Color(CREAM, 0.6), 7)
	m.stain("shin", Vector3(0, 18, -9), Vector3(12, 24, 7), Color(CREAM, 0.5), 6)


## Four long toes with arched knuckles, the middle pair leading, each on its own
## pad and ending in a thick blunt claw that never draws back.
static func _toes(m: Sculpt, part: String, joint: Vector3, ground: float, knuckle: Vector2, gap: float, s: float) -> void:
	for i in 4:
		var z := (i - 1.5) * gap
		var back := 3.6 * s if i == 0 or i == 3 else 0.0
		var f := knuckle.x - back
		m.fur = 2.0
		m.ball(part, _level(joint, f, knuckle.y, z), Vector3(6.6, 5.4, 3.0) * s, PALE, 1.5, joint.x * -1.0 + 24)
		m.ball(part, _level(joint, f + 4.8 * s, ground - 5.6 * s, z * 1.06), Vector3(5.0, 4.4, 2.9) * s, PALE, 1.3, joint.x * -1.0 + 10)
		m.fur = 0.0
		m.ball(part, _level(joint, f + 3.4 * s, ground - 2.0 * s, z * 1.06), Vector3(4.6, 2.2, 2.5) * s, PAD, 1.0, -joint.x)
		m.spike(part, _level(joint, f + 8.4 * s, ground - 6.4 * s, z * 1.08), _level(joint, f + 13.8 * s, ground - 1.4, z * 1.14), 2.0 * s, CLAW, Vector3(1.4, -1.6, 0) if joint.x < 0.0 else Vector3(2.2, 0.2, 0), 0.42)
	m.ball(part, _level(joint, knuckle.x - 7.0 * s, ground - 2.2 * s), Vector3(6.0, 2.4, 7.0) * s, PAD, 1.6, -joint.x)


static func _tail(m: Sculpt) -> void:
	m.fur = 9.0
	m.cone("tail_1", Vector3(16, 1, 0), Vector3(-10, 0, 0), 9.5, 8.0, FUR, 6)
	m.cone("tail_1", Vector3(-8, 0, 0), Vector3(-38, 0, 0), 8.0, 9.6, FUR, 6)
	m.fur = 11.0
	m.cone("tail_2", Vector3(4, 0, 0), Vector3(-18, 0.5, 0), 9.4, 10.6, FUR, 5)
	m.cone("tail_2", Vector3(-16, 0.5, 0), Vector3(-34, 0, 0), 10.6, 9.6, FUR, 5)
	m.cone("tail_3", Vector3(4, 0, 0), Vector3(-16, 0, 0), 9.4, 7.8, SOOT, 5)
	m.cone("tail_3", Vector3(-14, 0, 0), Vector3(-33, 1, 0), 7.6, 2.2, SOOT, 4)
	m.stain("tail_1", Vector3(-14, -9, 0), Vector3(22, 6, 8), Color(SOOT, 0.8), 6)
	m.stain("tail_2", Vector3(-14, -10, 0), Vector3(24, 7, 9), Color(SOOT, 0.8), 6)
	m.stain("tail_1", Vector3(-10, 9, 0), Vector3(26, 6, 9), Color(ASH, 0.7), 6)
	m.stain("tail_3", Vector3(-10, 0, 0), Vector3(30, 18, 18), Color(SOOT, 0.92), 9)


static func _head(m: Sculpt) -> void:
	# Skull: broad between the ears, flat on top, a ridge for the jaw muscles
	m.fur = 4.0
	m.ball("head", Vector3(4, -9, 0), Vector3(24, 18, 21), FUR, 7)
	m.ball("head", Vector3(-10, -7, 0), Vector3(16, 17, 20), FUR, 7)
	m.ball("head", Vector3(5, -19.5, 8), Vector3(17, 7.5, 11), FUR, 5, 6)
	m.ball("head", Vector3(22, -16.6, 0), Vector3(16, 8, 17), FUR, 6, 16)
	m.groove("head", [Vector3(2, -30.5, 0), Vector3(20, -27, 0), Vector3(34, -18.5, 0)], 1.6, 4)
	# Cheek arches flaring wide, the great jaw muscle under them
	m.fur = 3.4
	m.strip("head", [Vector3(30, -5.5, 14.5), Vector3(18, -4.5, 21.5), Vector3(3, -5, 23)], 4.2, 4.6, FUR, 4)
	m.ball("head", Vector3(9, 4.5, 17), Vector3(15, 14, 9), ASH, 5, -10, 10)
	m.ball("jaw", Vector3(-3, 2, 15.5), Vector3(12, 11, 7.5), ASH, 5)
	m.fur = 9.0
	m.ball("head", Vector3(-8, 5, 18), Vector3(12, 18, 10), ASH, 7, 0, 16)
	m.ball("head", Vector3(-10, 14, 8), Vector3(12, 10, 12), CREAM, 7)
	# Ears: short, thick, laid half back
	m.fur = 4.5
	m.ball("head", Vector3(-5, -19.5, 15), Vector3(9, 8, 7), FUR, 4, -20, 20)
	m.cone("head", Vector3(-6, -22, 16), Vector3(-13, -30.5, 20.5), 7.2, 5.2, SOOT, 3)
	m.cone("head", Vector3(-13, -30.5, 20.5), Vector3(-20.5, -39.5, 25), 5.2, 1.0, SOOT, 2)
	m.dent("head", Vector3(-7.4, -31.5, 21.8), Vector3(10.5, 3.6, 4.4), 1.6, Color("29231f"), 50, 22)
	# Muzzle: deep, square, short for a wolf
	m.fur = 2.2
	m.cone("head", Vector3(24, -4, 0), Vector3(58, -0.6, 0), 15.5, 10.2, FUR, 5)
	m.cone("head", Vector3(26, -12.8, 0), Vector3(62, -7.4, 0), 8.0, 5.8, FUR, 4)
	m.ball("head", Vector3(38, 1, 10.4), Vector3(14, 9, 6.6), CREAM, 4, 2, -8)
	m.ball("head", Vector3(55, 1.8, 7.4), Vector3(10.5, 8, 6.0), CREAM, 3.5)
	m.ball("head", Vector3(55.5, -2.5, 8.0), Vector3(5.5, 7, 4.0), FUR, 3)
	# Lower jaw: deep from throat to chin
	m.fur = 3.0
	m.cone("jaw", Vector3(-2, 5, 0), Vector3(24, 6.5, 0), 11, 8.8, CREAM, 5)
	m.cone("jaw", Vector3(22, 6.5, 0), Vector3(41, 6, 0), 8.8, 6.6, PALE, 4)
	m.ball("jaw", Vector3(42, 6.4, 0), Vector3(6, 5.6, 6.2), CREAM, 3)
	m.fur = 9.0
	m.ball("jaw", Vector3(-3, 12, 0), Vector3(15, 8, 13), CREAM, 6)


static func _face(m: Sculpt) -> void:
	m.fur = 0.0
	# Snarl: skin dragged up and back off the teeth, bunched over the bridge
	for i in 5:
		var x := 36.0 + i * 5.0
		m.crease("head", [Vector3(x, -20 + i * 2.2, 0.5), Vector3(x + 2.4, -12 + i * 1.6, 7.5), Vector3(x + 1.0, -4.5 + i * 0.8, 12.5)], 1.15, 1.7)
		m.fold("head", [Vector3(x + 2.4, -19 + i * 2.2, 0.8), Vector3(x + 4.6, -11.5 + i * 1.6, 7.4), Vector3(x + 3.4, -5 + i * 0.8, 12)], 0.9, UMBER, 1.6)
	m.crease("head", [Vector3(62, -1, 6.4), Vector3(52, -5, 11.5), Vector3(40, -4, 15.5), Vector3(31, 0, 18)], 1.25, 2.0)
	for i in 3:
		m.crease("head", [Vector3(60 - i * 1.0, 0.5 + i * 2.0, 9.5), Vector3(48 - i, 0.5 + i * 2.2, 13.5), Vector3(37, 2 + i * 2.4, 16)], 0.55, 0.9)
	m.crease("head", [Vector3(42, -9, 10), Vector3(35, -5, 15), Vector3(24, -2, 20)], 0.95, 1.8)
	m.crease("head", [Vector3(26, 8, 17), Vector3(20, 2, 20), Vector3(12, -1, 22)], 1.0, 2.0)
	m.crease("head", [Vector3(27, 13, 15), Vector3(20, 9, 19), Vector3(11, 8, 21)], 0.9, 1.8)
	# Lips
	m.strip("head", [Vector3(18, 14, 14.6), Vector3(28, 10, 15.4), Vector3(39, 7.0, 14.6), Vector3(50, 5.8, 12.6), Vector3(59, 6.4, 10.2), Vector3(65.5, 4.2, 3.0)], 2.4, 1.8, LIP, 1.5)
	m.strip("jaw", [Vector3(1, -3, 14.4), Vector3(12, -0.4, 12.4), Vector3(26, 0.4, 10.0), Vector3(38, 0.4, 7.4), Vector3(46, 1.0, 1.8)], 2.3, 1.8, LIP, 1.5)
	# Nose: broad wet leather
	m.ball("head", Vector3(65, -6.6, 0), Vector3(5.2, 4.7, 6.2), NOSE, 2.2)
	m.ball("head", Vector3(66.2, -6.0, 3.8), Vector3(4.2, 4.0, 3.3), NOSE, 1.4)
	m.ball("head", Vector3(65.6, -2.2, 0), Vector3(3.6, 4.2, 3.2), NOSE, 1.6)
	m.dent("head", Vector3(70.0, -5.8, 3.7), Vector3(3.6, 2.0, 2.1), 0.9, THROAT, 0, 16, 26)
	m.groove("head", [Vector3(68.0, -5.2, 6.4), Vector3(64.0, -3.8, 8.4)], 0.65, 0.9, THROAT)
	m.groove("head", [Vector3(71, -3.4, 0), Vector3(69.4, 0, 0), Vector3(67.4, 4, 0)], 0.75, 1.0, THROAT)
	# Eyes: slanted, deep under a shelf of bone, black rims running to the nose
	m.fur = 2.6
	m.strip("head", [Vector3(41, -13.0, 5.4), Vector3(36, -16.6, 11), Vector3(27, -18, 17.4)], 3.0, 3.0, FUR, 4.5)
	m.ball("head", Vector3(31, -6.4, 15.6), Vector3(8, 4.2, 4.6), ASH, 3.5, 10, -18)
	m.fur = 0.0
	m.stain("head", Vector3(35, -12, 14.2), Vector3(5.4, 3.8, 5), Color(SOCKET, 0.9), 3)
	m.eye(EYE, 3.5, LOOK, IRIS, 0.0)
	m.groove("head", [Vector3(39, -11.8, 10.4), Vector3(45, -8.0, 9.8)], 0.9, 1.6, SOCKET)
	m.lids(EYE, 3.5, LOOK, Color("1f1916"), SOCKET, 22, 0.46)
	# Markings: dark crown and bridge, pale brow spots, cheeks and muzzle sides
	m.stain("head", Vector3(6, -27, 0), Vector3(26, 8, 15), Color(SOOT, 0.75), 6)
	m.stain("head", Vector3(46, -14, 0), Vector3(22, 6, 6), Color(SOOT, 0.6), 4)
	m.stain("head", Vector3(29.5, -22.5, 10), Vector3(4, 3, 3.6), Color(CREAM, 0.7), 2.5)
	m.stain("head", Vector3(27, 0, 21), Vector3(11, 5, 6), Color(CREAM, 0.75), 4)
	m.stain("head", Vector3(10, -9, 23), Vector3(14, 4, 6), Color(SOOT, 0.5), 5)
	m.stain("head", Vector3(-2, 8, 26), Vector3(10, 12, 8), Color(CREAM, 0.55), 6)


static func _mouth(m: Sculpt) -> void:
	m.fur = 0.0
	m.dent("head", Vector3(41, 10.4, 0), Vector3(24, 7.6, 9.8), 1.8, MOUTH)
	m.dent("head", Vector3(20, 13, 0), Vector3(16, 9.4, 10.4), 2.6, THROAT)
	m.dent("jaw", Vector3(20, -4, 0), Vector3(23, 7.2, 8.2), 1.8, MOUTH)
	m.late = true
	m.strip("head", [Vector3(24, 9.8, 12.0), Vector3(38, 7.2, 11.6), Vector3(52, 6.4, 9.6), Vector3(60, 5.8, 6.6), Vector3(63.5, 5.0, 1.4)], 2.4, 2.0, GUM, 1.3)
	m.strip("jaw", [Vector3(6, -0.4, 9.8), Vector3(22, 0.2, 8.2), Vector3(36, 0, 6.2), Vector3(43, 0.2, 1.2)], 2.2, 1.9, GUM, 1.3)
	# Ridged black palate, long tongue slung between the teeth
	for i in 4:
		m.cone("head", Vector3(32 + i * 6.5, 4.0 - i * 0.2, 0), Vector3(30 + i * 6.5, 5.0 - i * 0.2, 6.4), 1.2, 1.0, GUM, 1.2)
	m.ball("jaw", Vector3(15, -0.6, 0), Vector3(17, 3.4, 5.6), TONGUE, 2.6, 3)
	m.ball("jaw", Vector3(30, -2.8, 0), Vector3(9, 2.2, 4.8), TONGUE, 2.6, 10)
	m.ball("jaw", Vector3(38, -2.4, 0), Vector3(4, 1.8, 3.8), TONGUE, 2.0, -14)
	m.late = false


static func _teeth(m: Sculpt) -> void:
	# Fangs: stout and curved, meant to hold a struggling horse
	m.spike("head", Vector3(56.5, 5.8, 8.8), Vector3(55.6, 20.0, 10.0), 2.9, TOOTH, Vector3(2.6, 0, 0.5))
	m.spike("jaw", Vector3(42.0, 0.6, 6.2), Vector3(42.0, -12.6, 8.0), 2.6, TOOTH, Vector3(2.6, 0, 0.5))
	# Incisors: the corner ones nearly fangs themselves
	var cut := [4.6, 5.0, 6.8]
	for i in 3:
		m.spike("head", Vector3(64.4 - i * 1.1, 5.0, 1.2 + i * 2.3), Vector3(65.2 - i * 1.0, 5.2 + cut[i], 1.3 + i * 2.45), 1.15 + i * 0.16, TOOTH, Vector3(0.5, 0, 0), 0.34 - i * 0.12)
		m.spike("jaw", Vector3(46.0 - i * 0.8, 0.4, 1.0 + i * 1.75), Vector3(47.0 - i * 0.8, -4.2 - i * 0.3, 1.1 + i * 1.85), 1.05, TOOTH, Vector3(0.4, 0, 0), 0.36)
	# Premolars, spaced
	for i in 3:
		m.spike("head", Vector3(51.4 - i * 4.4, 6.4 + i * 0.3, 10.0 + i * 0.7), Vector3(51.0 - i * 4.4, 10.4 + i * 1.4, 10.2 + i * 0.7), 1.9 + i * 0.2, TOOTH, Vector3.ZERO, 0.1)
		m.spike("jaw", Vector3(37.0 - i * 4.2, 0.2, 6.8 + i * 0.5), Vector3(36.8 - i * 4.2, -3.8 - i * 0.9, 7.1 + i * 0.5), 1.7 + i * 0.2, TOOTH, Vector3.ZERO, 0.1)
	# Carnassials: the bone-breakers, a tall front blade and a long heel
	m.spike("head", Vector3(36.6, 7.4, 12.0), Vector3(36.0, 16.2, 12.2), 3.4, TOOTH, Vector3.ZERO, 0.22)
	m.spike("head", Vector3(32.0, 8.2, 12.3), Vector3(32.0, 13.8, 12.3), 2.9, TOOTH, Vector3.ZERO, 0.36)
	m.spike("jaw", Vector3(23.6, 0.2, 8.5), Vector3(24.0, -7.8, 8.7), 3.0, TOOTH, Vector3.ZERO, 0.2)
	m.spike("jaw", Vector3(19.2, 0.0, 9.0), Vector3(19.2, -5.4, 9.2), 2.6, TOOTH, Vector3.ZERO, 0.4)
	# Crushing molars behind them
	m.spike("head", Vector3(27.4, 9.4, 12.2), Vector3(27.4, 13.6, 12.2), 2.9, TOOTH, Vector3.ZERO, 0.75)
	m.spike("jaw", Vector3(14.6, -0.4, 9.4), Vector3(14.6, -4.0, 9.4), 2.4, TOOTH, Vector3.ZERO, 0.75)


# --- Coat --------------------------------------------------------------------

## Locks of hair as part of the skin: scattered over the hairy places, rooted in
## the finished surface and swept the way the coat lies.
static func _locks(m: Sculpt) -> void:
	m.links()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1031
	var base := m.prims.size()
	var S := SOOT
	# part, centre, radii, way out (local), how wide a cap, count, length, root
	_scatter(m, base, rng, "neck", Vector3(18, -4, 0), Vector3(26, 26, 26), Vector3(0, -0.8, 0.5), -0.1, 26, 16.0, 3.9, [S, S, FUR], 11.0)
	_scatter(m, base, rng, "neck", Vector3(20, 6, 0), Vector3(26, 26, 26), Vector3(0, 0.35, 1), 0.1, 24, 17.0, 4.0, [FUR, ASH, ASH, FUR], 11.0)
	_scatter(m, base, rng, "neck", Vector3(16, 10, 0), Vector3(26, 24, 20), Vector3(0, 1, 0.15), 0.2, 20, 17.0, 4.0, [CREAM, CREAM, ASH], 11.0)
	_scatter(m, base, rng, "chest", Vector3(50, 0, 0), Vector3(36, 40, 30), Vector3(0.1, -0.9, 0.35), 0.35, 20, 13.0, 3.6, [S, S, FUR], 9.0)
	_scatter(m, base, rng, "chest", Vector3(62, 12, 0), Vector3(24, 32, 26), Vector3(0.7, 0.2, 0.7), 0.35, 18, 13.0, 3.8, [FUR, ASH, FUR], 10.0)
	_scatter(m, base, rng, "chest", Vector3(62, 16, 0), Vector3(24, 32, 22), Vector3(0.8, 0.7, 0.0), 0.72, 12, 13.0, 3.6, [CREAM, CREAM, ASH], 10.0)
	_scatter(m, base, rng, "chest", Vector3(20, 0, 0), Vector3(44, 34, 28), Vector3(-0.1, -0.05, 1), 0.25, 22, 11.0, 3.2, [FUR, ASH, ASH, UMBER], 7.0)
	_scatter(m, base, rng, "chest", Vector3(34, 16, 0), Vector3(38, 24, 16), Vector3(0, 1, 0.3), 0.5, 12, 11.0, 3.4, [CREAM, ASH], 9.0)
	_scatter(m, base, rng, "pelvis", Vector3(28, 6, 0), Vector3(40, 24, 18), Vector3(0, 1, 0.3), 0.5, 12, 10.0, 3.2, [CREAM, ASH], 8.0)
	_scatter(m, base, rng, "pelvis", Vector3(14, -2, 0), Vector3(42, 26, 24), Vector3(0, -0.6, 0.8), 0.2, 22, 10.0, 3.2, [FUR, S, ASH], 7.0)
	_scatter(m, base, rng, "thigh", Vector3(-6, 14, 0), Vector3(18, 28, 14), Vector3(-1, 0.1, 0.2), 0.2, 20, 15.0, 3.7, [FUR, ASH, UMBER], 9.0)
	_scatter(m, base, rng, "thigh", Vector3(2, 10, 0), Vector3(20, 28, 14), Vector3(0.1, 0, 1), 0.3, 12, 9.0, 3.0, [FUR, ASH, S], 6.0)
	_scatter(m, base, rng, "upper_arm", Vector3(-4, 16, 0), Vector3(16, 26, 13), Vector3(-1, 0.2, 0.3), 0.35, 11, 10.0, 3.0, [FUR, ASH], 6.0)
	_scatter(m, base, rng, "tail_1", Vector3(-16, 0, 0), Vector3(24, 9, 9), Vector3(0, 0.3, 0.3), -0.8, 15, 13.0, 3.2, [FUR, ASH, UMBER], 9.0)
	_scatter(m, base, rng, "tail_2", Vector3(-14, 0, 0), Vector3(20, 10, 10), Vector3(0, 0.3, 0.3), -0.8, 17, 15.0, 3.4, [FUR, S, FUR, ASH], 11.0)
	_scatter(m, base, rng, "tail_3", Vector3(-10, 0, 0), Vector3(20, 9, 9), Vector3(0, 0.3, 0.3), -0.8, 14, 13.0, 3.2, [S], 10.0)
	_scatter(m, base, rng, "head", Vector3(-6, 6, 8), Vector3(14, 20, 18), Vector3(-0.2, 0.3, 1), 0.2, 16, 12.0, 2.8, [ASH, ASH, CREAM, FUR], 8.0)
	_scatter(m, base, rng, "jaw", Vector3(-1, 9, 0), Vector3(16, 11, 13), Vector3(-0.1, 1, 0.3), 0.3, 9, 9.0, 2.6, [CREAM, ASH], 8.0)
	m.fur = 0.0


static func _scatter(m: Sculpt, base: int, rng: RandomNumberGenerator, part: String, c: Vector3, r: Vector3, way: Vector3, cap: float, n: int, long: float, thick: float, tones: Array, hair: float) -> void:
	var probe := StringName(m._sides(part, false)[0][0])
	var near := _around(m, probe, base)
	var limb := m._sides(part, false).size() > 1
	var aim := way.normalized()
	var done: Array[Vector3] = []
	var tries := 0
	while done.size() < n and tries < n * 40:
		tries += 1
		var u := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if not limb:
			u.z = absf(u.z)
		if u.dot(aim) < cap:
			continue
		var at := c + u * r
		if done.any(func(q: Vector3) -> bool: return q.distance_to(at) < thick * 1.5):
			continue
		var hit := _settle(m, probe, at, near)
		if hit.is_empty():
			continue
		done.append(at)
		var x: Vector3 = hit[0]
		# A lock grows only where the skin is this part's own, or it would be
		# torn off sideways when the neighbour moves.
		var whose := m._nearest_parts(x, near)
		if whose.keys().any(func(id: StringName) -> bool: return id != probe and whose[id] < whose[probe] - 0.004):
			continue
		var nrm: Vector3 = hit[1]
		var flow := m._comb(probe, x)
		flow = (flow.slide(nrm).normalized() * 0.95 + nrm * rng.randf_range(0.17, 0.36) + nrm.cross(flow) * rng.randfn(0.0, 0.18)).normalized()
		var size := rng.randf_range(0.75, 1.2)
		var from := x - nrm * thick * 0.0055 * size
		var mid := from + flow * long * 0.0055 * size
		var tip := mid + (flow - nrm * 0.16 + Vector3.DOWN * 0.22).normalized() * long * 0.0050 * size
		m.fur = hair
		var tone: Color = tones[rng.randi() % tones.size()]
		m.cone(part, _back(m, probe, from), _back(m, probe, mid), thick * size, thick * 0.72 * size, tone, 1.6)
		m.cone(part, _back(m, probe, mid), _back(m, probe, tip), thick * 0.72 * size, 1.0, tone, 1.2)


static func _around(m: Sculpt, probe: StringName, count: int) -> Array:
	var near := []
	for i in count:
		if m.prims[i].part == probe or m.links()[probe].has(m.prims[i].part):
			near.append(i)
	return near


## The nearest spot on the finished skin, and which way is out. Empty if that
## spot is buried in another part.
static func _settle(m: Sculpt, probe: StringName, at: Vector3, near: Array) -> Array:
	var x := m._world(String(probe), at, 1.0)
	var n := Vector3.UP
	for i in 8:
		n = m._slope(x, near)
		x -= n * clampf(m._field(x, near), -0.03, 0.03)
	var home := m._world(String(probe), at, 1.0)
	return [x, n] if x.distance_to(home) < 0.12 and absf(m._field(x, near)) < 0.01 else []


static func _back(m: Sculpt, probe: StringName, x: Vector3) -> Vector3:
	var q: Vector3 = m._inv[probe] * x * 100.0
	return Vector3(-q.z, -q.y, q.x)


# --- History -----------------------------------------------------------------

## Scars sit on one side only: `side` 1 is its right, -1 its left.
static func _old_wounds(m: Sculpt) -> void:
	m.fur = 0.0
	var base := m.prims.size()
	_scar(m, base, "head", 1, [Vector3(40, -14, 9), Vector3(36, -8, 15), Vector3(29, -1, 19)], 1.0)
	_scar(m, base, "head", -1, [Vector3(56, -7, 6), Vector3(50, -2, 11), Vector3(46, 3, 13)], 0.95)
	_scar(m, base, "head", -1, [Vector3(51, -9, 5), Vector3(45, -4, 12)], 0.85)
	_scar(m, base, "head", 1, [Vector3(18, -24, 7), Vector3(8, -22, 15)], 0.9)
	for i in 2:
		_scar(m, base, "upper_arm_r", 1, [Vector3(12 - i * 7, 0 + i * 2, 12), Vector3(5 - i * 7, 14 + i * 2, 12), Vector3(1 - i * 6, 26, 11)], 1.3)
	_scar(m, base, "thigh_l", -1, [Vector3(12, 2, 12), Vector3(2, 16, 14), Vector3(-10, 24, 10)], 1.6)
	_scar(m, base, "pelvis", -1, [Vector3(34, -10, 22), Vector3(22, 2, 24)], 1.6)
	# A bite out of the left ear, a nick in the right
	_one(m, -1, func() -> void: m.dent("head", Vector3(-20.0, -32.2, 24), Vector3(4.3, 2.4, 8), 0.7, SOCKET, -40))
	_one(m, 1, func() -> void: m.dent("head", Vector3(-12.5, -37.0, 23), Vector3(2.4, 1.8, 7), 0.6, SOCKET, -40))


static func _scar(m: Sculpt, base: int, part: String, side: int, pts: Array, r: float) -> void:
	var probe := StringName(part)
	var near := _around(m, probe, base)
	var on: Array[Vector3] = []
	for i in pts.size() - 1:
		for s in 4 if i == pts.size() - 2 else 3:
			var hit := _settle(m, probe, _mirror((pts[i] as Vector3).lerp(pts[i + 1], s / 3.0), side), near)
			if not hit.is_empty():
				on.append(hit[0] + hit[1] * r * 0.0035)
	for i in on.size() - 1:
		var t := sin(PI * (0.15 + 0.7 * (i + 0.5) / (on.size() - 1.0)))
		m.prims.append({"part": probe, "kind": 0, "op": Sculpt.CARVE, "a": on[i], "b": on[i + 1], "ra": r * t * 0.01, "rb": r * t * 0.01, "color": SCAR, "k": r * 0.016, "fur": 0.0})


static func _mirror(p: Vector3, side: int) -> Vector3:
	return Vector3(p.x, p.y, p.z * side)


## Runs a sculpting step and keeps only what it did on one side.
static func _one(m: Sculpt, side: int, work: Callable) -> void:
	var from := m.prims.size()
	work.call()
	var kept := m.prims.slice(0, from)
	for i in range(from, m.prims.size()):
		if (i - from) % 2 == (0 if side > 0 else 1):
			kept.append(m.prims[i])
	m.prims = kept


# --- Bones -------------------------------------------------------------------

## Aenocyon's own skull: wide flat palate, arches thrown out like handles, a
## tall blade of bone running back past the neck joint, jaw deep as a plank.
static func skull(m: Sculpt) -> void:
	var B := SkeletonModel.BONE
	var H := SkeletonModel.HOLLOW
	# Braincase, small for such a head
	m.ball("head", Vector3(-1, -9.5, 0), Vector3(17, 10, 11.0), B, 3)
	m.ball("head", Vector3(20, -12.5, 0), Vector3(15, 7.2, 9.0), B, 5, 12)
	m.ball("head", Vector3(26, -13.6, 5.5), Vector3(8, 4.4, 5.5), B, 4, 14)
	m.ball("head", Vector3(-14, -10, 0), Vector3(4.5, 10, 11.5), B, 2.5)
	m.ball("head", Vector3(-15, -2, 3.4), Vector3(4, 3, 3), B, 1.5)
	# Sagittal crest, overhanging at the back
	m.strip("head", [Vector3(23, -19, 0), Vector3(14, -21.6, 0), Vector3(2, -23.4, 0), Vector3(-10, -23.4, 0), Vector3(-19, -20.5, 0), Vector3(-23.5, -16, 0)], 1.1, 1.9, B, 3.0)
	m.ball("head", Vector3(-4, -17.5, 0), Vector3(19, 6.2, 1.5), B, 2.6, -2)
	m.strip("head", [Vector3(-22, -17, 0), Vector3(-17, -12, 7.5), Vector3(-13, -4, 11.5)], 1.8, 1.7, B, 1.8)
	m.strip("head", [Vector3(20, -19.4, 1), Vector3(24, -17.6, 7), Vector3(25, -14.2, 11.8)], 1.2, 1.5, B, 3)
	# Cheek arches: wide, deep, bowed
	m.strip("head", [Vector3(-3, -5, 12), Vector3(1, -4, 18), Vector3(12, -2.5, 20.5), Vector3(23, -2, 18.5), Vector3(32, -1.5, 12.5)], 2.3, 3.0, B, 1.2)
	m.ball("head", Vector3(16, -2, 19.8), Vector3(9, 3.6, 1.8), B, 1.6, 0, 6)
	m.cone("head", Vector3(24, -4, 18), Vector3(23, -9, 16.8), 1.9, 1.0, B, 1.4)
	# Muzzle: broad, stepped down from the brow
	m.cone("head", Vector3(28, -6, 0), Vector3(57, -2.6, 0), 9.4, 7.4, B, 4)
	m.cone("head", Vector3(28, -12, 0), Vector3(57, -7.6, 0), 4.8, 3.8, B, 3.5)
	m.strip("head", [Vector3(24, 6.6, 9.6), Vector3(36, 4.6, 9.8), Vector3(50, 3.2, 7.6), Vector3(60, 2.6, 4.6), Vector3(63, 2.2, 1)], 3.2, 2.8, B, 2.6)
	m.cone("head", Vector3(52, -4.5, 6.0), Vector3(56.4, 4.6, 7.4), 2.3, 3.0, B, 2.2)
	for i in 4: # Root swellings over the cheek teeth
		m.cone("head", Vector3(33 + i * 4.8, -2.5, 8.6 - i * 0.5), Vector3(33 + i * 4.8, 4.6, 9.9 - i * 0.6), 1.5, 2.2 - i * 0.2, B, 1.4)
	m.ball("head", Vector3(-2, 1, 8), Vector3(5, 4, 3.6), B, 1.5)
	# Openings
	m.dent("head", Vector3(10, -9, 16.0), Vector3(13.5, 8.4, 5.4), 2.0)
	m.dent("head", Vector3(31, -8.6, 13.2), Vector3(7.6, 6.4, 6.6), 1.2, H, 0, 30)
	m.dent("head", Vector3(41, -3.5, 10.4), Vector3(3.4, 1.8, 2.2), 1.0, H)
	m.dent("head", Vector3(62, -6, 0), Vector3(8, 4.0, 4.0), 1.0, H)
	m.dent("head", Vector3(40, 7.6, 0), Vector3(21, 4.4, 6.2), 1.2, H)
	m.dent("head", Vector3(14, 3, 9), Vector3(9, 5.5, 5), 1.4, H)
	m.groove("head", [Vector3(56, -11.0, 1.0), Vector3(40, -14.6, 1.4), Vector3(27, -18.2, 1.0)], 0.45, 0.8)
	m.groove("head", [Vector3(20, -19.6, 2), Vector3(24, -16, 9)], 0.5, 0.8)
	m.groove("head", [Vector3(46, -9, 3.6), Vector3(48, -2, 7.8), Vector3(47, 4, 9.6)], 0.4, 0.7)
	# Mandible: deep body, tall blade for the bite muscle, hooked corner
	m.strip("jaw", [Vector3(-3, -2.4, 11.6), Vector3(3, 4.6, 11.2), Vector3(16, 5.6, 8.4), Vector3(30, 4.4, 6.0), Vector3(41, 3.4, 3.4)], 3.3, 3.2, B, 1.4)
	m.strip("jaw", [Vector3(8, 2.6, 9.6), Vector3(22, 2.4, 7.4), Vector3(38, 1.8, 5.0)], 2.6, 2.2, B, 1.4)
	m.ball("jaw", Vector3(4.5, -4.6, 11.4), Vector3(6.4, 9.6, 1.7), B, 1.8, -16)
	m.cone("jaw", Vector3(-1, 5.4, 11.4), Vector3(-6.4, 6.6, 11.4), 2.4, 1.4, B, 1.5)
	m.ball("jaw", Vector3(-3.4, -2.8, 11.6), Vector3(2.4, 2.4, 4.0), B, 1.2)
	m.ball("jaw", Vector3(42, 3.4, 0), Vector3(5.2, 4.0, 5.0), B, 2.0)
	m.dent("jaw", Vector3(5, -2.4, 14), Vector3(4.6, 5, 1.8), 1.0)
	m.dent("jaw", Vector3(33, 3.2, 8.2), Vector3(1.3, 1.0, 1.4), 0.6, H)
	_toe_bones(m, "forearm", WRIST, 22.4, Vector2(13.5, 14.0), 5.5, 1.0)
	_toe_bones(m, "shin", HOCK, 34.6, Vector2(16.5, 26.2), 5.2, 0.96)


## The last joints of every toe, carried on into the claw that covers them.
static func _toe_bones(m: Sculpt, part: String, joint: Vector3, ground: float, knuckle: Vector2, gap: float, s: float) -> void:
	for i in 4:
		var z := (i - 1.5) * gap
		var f := knuckle.x - (3.6 * s if i == 0 or i == 3 else 0.0)
		var a := _level(joint, f - 7.0, knuckle.y - 0.6, z * 0.8)
		var b := _level(joint, f + 1.0, knuckle.y + 0.2, z)
		var c := _level(joint, f + 6.4 * s, ground - 5.6 * s, z * 1.06)
		var d := _level(joint, f + 11.0 * s, ground - 4.0 * s, z * 1.1)
		m.cone(part, a, b, 1.5, 1.6, SkeletonModel.BONE, 0.8)
		m.cone(part, b, c, 1.7, 1.3, SkeletonModel.BONE, 0.5)
		m.cone(part, c, d, 1.4, 0.9, SkeletonModel.BONE, 0.5)
