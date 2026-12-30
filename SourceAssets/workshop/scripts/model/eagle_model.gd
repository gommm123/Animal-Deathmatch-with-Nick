class_name EagleModel
extends RefCounted
## Haast's eagle: a flat fierce skull behind a beak like a pair of shears, flight
## muscle as deep as a keel, drumsticks in ragged trousers and feet that kill. The
## body carries only its plumage; the quills of wings and tail are a mesh of their
## own (Tools/make_feathers.py), rooted along the arms and the last bone of the tail.

const UMBER := Color("402a1c")
const DARK := Color("2c1d14")
const BROWN := Color("4e3423")
const RUFOUS := Color("553723")
const TAWNY := Color("724b28")
const BUFF := Color("75593c")
const SOOT := Color("1b1310")
const SKIN := Color("3a2f27")
const YELLOW := Color("b98a1f")
const OCHRE := Color("8d6418")
const HORN := Color("121113")
const SLATE := Color("4a4745")
const LIP := Color("5d4413")
const MOUTH := Color("4a1514")
const THROAT := Color("0a0303")
const TONGUE := Color("8a4a48")
const SOCKET := Color("0c0806")
const CLAW := Color("4c4844")
const IRIS := Color("d9a93c")
const EYE := Vector3(10.6, -4.7, 6.2)
const LOOK := Vector3(0.45, 0.03, 1)


## Smaller than the others and finer in its parts: beak, lids and toes need small clay.
## Its coat is feathers: they lie flat, tile over each other and never droop.
## As it stands its wings pass through its thighs' plumage, and skin that touches gets
## cut. So it is modelled with the wings held out, and the finished skin is swung back:
## halfway between standing and flying, which spares the shoulder both ways.
class Clay extends Sculpt:
	const OUT := 52.0
	var _stand := {}

	func _init(p_spec: AnimalSpec, gape := 0.0) -> void:
		super._init(p_spec, gape)
		_stand = _pose.duplicate()
		for side: String in ["r", "l"]:
			for limb: Array in [["upper_arm_", "forearm_", OUT, 24.0], ["thigh_", "shin_", 9.0, 0.0]]:
				var top: Vector3 = (_pose[StringName(limb[0] + side)] as Transform3D).origin
				var way := 1.0 if side == "r" else -1.0
				var swing := Transform3D(Basis(Vector3.UP, deg_to_rad(float(limb[3]) * way)) * Basis(Vector3.BACK, deg_to_rad(float(limb[2]) * way)), Vector3.ZERO)
				swing.origin = top - swing.basis * top
				for k in 2:
					var part := StringName(limb[k] + side)
					_pose[part] = swing * (_pose[part] as Transform3D)
					_inv[part] = (_pose[part] as Transform3D).affine_inverse()

	func _build_neighbours() -> void:
		super._build_neighbours()
		for side: String in ["r", "l"]: # The drumstick lies against the breast.
			_link(StringName("thigh_" + side), &"chest", 0.05)

	func bind_pose(id: StringName) -> Transform3D:
		if _stand.has(id):
			return _stand[id]
		return (_stand[owner_of(id)] as Transform3D) * Transform3D(Basis.IDENTITY, _spec.find_part(owner_of(id)).ankle())

	## From where a part was modelled to where it hangs when the animal stands.
	func back_to_stand(id: StringName) -> Transform3D:
		return (_stand[id] as Transform3D) * (_inv[id] as Transform3D)

	func bake(cell := 0.0098, head_cell := 0.0050) -> BakedModel:
		var out := super.bake(cell, head_cell)
		var home: Array[Transform3D] = []
		for b in out.bones:
			home.append(back_to_stand(owner_of(b)))
		for i in out.vertices.size():
			var x := Vector3.ZERO
			var n := Vector3.ZERO
			var f := Vector3.ZERO
			var flow := Vector3(out.custom1[i * 4], out.custom1[i * 4 + 1], out.custom1[i * 4 + 2])
			for j in 4:
				var w := out.weights[i * 4 + j]
				if w > 0.0:
					var t := home[out.bone_ids[i * 4 + j]]
					x += t * out.vertices[i] * w
					n += t.basis * out.normals[i] * w
					f += t.basis * flow * w
			out.vertices[i] = x
			out.normals[i] = n.normalized()
			f = f.normalized()
			for k in 3:
				out.custom0[i * 4 + k] = x[k]
				out.custom1[i * 4 + k] = f[k]
		return out

	func _comb(id: StringName, x: Vector3) -> Vector3:
		var b: Basis = (_pose[id] as Transform3D).basis
		if _group[id] == &"arm": # Coverts trail behind the arm, as the quills under them do.
			return (b.z - b.y * 0.55).normalized()
		if _group[id] == &"tail" or _group[id] == &"torso":
			return (b.z + Vector3.DOWN * 0.22).normalized()
		if _group[id] == &"leg":
			return (-b.y + b.z * 0.42).normalized()
		return super._comb(id, x)

	## Where bare yellow scale meets feather there is an edge, not a yellow feather.
	func _dress_point(out: BakedModel, x: Vector3, all: Array, bone_of: Dictionary, half: int) -> void:
		super._dress_point(out, x, all, bone_of, half)
		var i := out.colors.size() - 1
		var c: Color = out.colors[i]
		var gold := smoothstep(0.17, 0.30, c.g - c.b)
		if gold <= 0.0 or out.custom1[i * 4 + 3] <= 0.0:
			return
		if gold > 0.45:
			out.custom1[i * 4 + 3] = 0.0
		else:
			out.colors[i] = Color(c.lerp(EagleModel.UMBER, gold / 0.45), c.a)

	func bake_coat(skin: BakedModel, _limit := 0) -> BakedModel:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var out := BakedModel.new()
		out.bones = skin.bones
		var sums := PackedFloat32Array()
		var want := 0.0
		for t in skin.indices.size() / 3:
			var a := skin.indices[t * 3]
			var hair := skin.custom1[a * 4 + 3]
			if hair > 0.55:
				var p := skin.vertices[a]
				var area := (skin.vertices[skin.indices[t * 3 + 1]] - p).cross(skin.vertices[skin.indices[t * 3 + 2]] - p).length() * 0.5
				want += area / pow(hair * 0.01, 1.35)
			sums.append(want)
		for s in 19500:
			var t := mini(sums.bsearch(rng.randf() * want), sums.size() - 1)
			var a := skin.indices[t * 3]
			var u := rng.randf()
			var v := rng.randf() * (1.0 - u)
			var root := skin.vertices[a] * (1.0 - u - v) + skin.vertices[skin.indices[t * 3 + 1]] * u + skin.vertices[skin.indices[t * 3 + 2]] * v
			var n := skin.normals[a]
			var flow := Vector3(skin.custom1[a * 4], skin.custom1[a * 4 + 1], skin.custom1[a * 4 + 2])
			flow = (flow + n.cross(flow) * rng.randfn(0.0, 0.10)).normalized()
			var long := skin.custom1[a * 4 + 3] * 0.01 * rng.randf_range(0.8, 1.2)
			var lift := rng.randf_range(0.10, 0.26)
			var pts := [root - n * 0.002, root + (flow * 0.46 + n * lift * 0.42) * long, root + (flow * 0.86 + n * lift * 0.56) * long, root + (flow + n * lift * 0.50) * long]
			for ring in 4:
				for side: float in ([-1.0, 1.0] if ring < 3 else [0.0]):
					out.vertices.append(pts[ring])
					out.normals.append(n)
					out.tangents.append_array([flow.x, flow.y, flow.z, 1.0])
					out.colors.append(skin.colors[a])
					out.uvs.append(Vector2(side, ring / 3.0))
					out.uv2s.append(Vector2(minf(long * 0.17, 0.011) * [1.0, 0.95, 0.75, 0.0][ring], rng.randf() if ring + side < 0.0 else out.uv2s[-1].y))
					out.custom0.append_array([skin.uvs[a].x, skin.uvs[a].y, skin.uv2s[a].x, skin.uv2s[a].y])
					out.custom1.append_array([skin.custom0[a * 4 + 3], root.x, root.y, root.z])
					for j in 4:
						out.bone_ids.append(skin.bone_ids[a * 4 + j])
						out.weights.append(skin.weights[a * 4 + j])
			var i := s * 7
			out.indices.append_array([i, i + 2, i + 1, i + 1, i + 2, i + 3, i + 2, i + 4, i + 3, i + 3, i + 4, i + 5, i + 4, i + 6, i + 5])
		return out


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Clay.new(spec, 24.0)
	m.nose = Vector3(34, 2, 0)
	_trunk(m)
	_wings(m)
	_legs(m)
	_feet(m)
	_head(m)
	_beak(m)
	for s in m.spikes:
		var home := m.back_to_stand(s.part)
		for k: String in ["a", "m", "b"]:
			s[k] = home * (s[k] as Vector3)
	return m


static func _trunk(m: Sculpt) -> void:
	# Rump and belly, narrowing into the tail
	m.fur = 5.0
	m.ball("pelvis", Vector3(10, 0, 0), Vector3(28, 16.5, 16.5), UMBER, 10)
	m.ball("pelvis", Vector3(-9, 0, 0), Vector3(17, 12.5, 13), UMBER, 8)
	m.ball("pelvis", Vector3(26, 2, 0), Vector3(24, 18.5, 18), BROWN, 12)
	m.ball("pelvis", Vector3(12, 8, 0), Vector3(22, 11.5, 13), BROWN, 7)
	m.fur = 6.0
	m.cone("pelvis", Vector3(-6, 7, 0), Vector3(-24, 5, 0), 9.5, 6, BUFF, 7)
	# Breast: two slabs of flight muscle hung on a keel
	m.fur = 5.0
	m.ball("chest", Vector3(12, 1, 0), Vector3(28, 20, 19), UMBER, 12)
	m.ball("chest", Vector3(28, 0, 0), Vector3(21, 20.5, 19.5), UMBER, 10)
	m.ball("chest", Vector3(22, 11, 9), Vector3(23, 14.5, 12), BROWN, 4.5, -4, 0, -8)
	m.ball("chest", Vector3(38, 6, 7), Vector3(12, 14, 10), BROWN, 5)
	m.crease("chest", [Vector3(48, 14, 0), Vector3(34, 24, 0), Vector3(14, 25, 0), Vector3(-2, 21, 0)], 1.6, 5)
	m.crease("chest", [Vector3(44, -2, 14), Vector3(30, 6, 20), Vector3(12, 8, 20)], 1.3, 5)
	# Shoulder blades and the mantle over them
	m.ball("chest", Vector3(18, -13, 10), Vector3(21, 8.5, 9), DARK, 6, 0, 0, 14)
	m.ball("chest", Vector3(29, -7, 14), Vector3(12, 12, 8), UMBER, 6)
	m.crease("chest", [Vector3(44, -21, 0), Vector3(24, -23, 0), Vector3(-2, -19, 0)], 1.6, 5)
	# Neck: thick to the skull, cloaked in hackles
	m.fur = 6.0
	m.cone("neck", Vector3(-10, 3, 0), Vector3(15, 0, 0), 17, 13.4, UMBER, 8)
	m.cone("neck", Vector3(12, 0, 0), Vector3(33, -1, 0), 13.2, 10.8, BROWN, 6)
	m.fur = 8.0
	m.ball("neck", Vector3(12, -7.5, 0), Vector3(22, 9, 11.5), RUFOUS, 6)
	m.ball("neck", Vector3(4, -4, 9.5), Vector3(17, 11, 7.5), RUFOUS, 5, -6)
	m.fur = 5.0
	m.ball("neck", Vector3(16, 7.5, 0), Vector3(17, 7.5, 9), UMBER, 5)
	m.crease("neck", [Vector3(27, 2, 11), Vector3(14, 4, 13.5), Vector3(-2, 8, 16)], 1.0, 3.5)
	m.crease("neck", [Vector3(25, -6, 10), Vector3(12, -8, 13), Vector3(-4, -6, 17)], 0.9, 3.5)
	# Tail root under its coverts
	m.fur = 6.0
	m.cone("tail_1", Vector3(5, 0, 0), Vector3(-26, 0, 0), 9.6, 6.6, UMBER, 7)
	m.ball("tail_1", Vector3(-12, 2, 0), Vector3(20, 6.5, 8.5), BUFF, 5)
	m.ball("tail_2", Vector3(-6, 0, 0), Vector3(15, 4.6, 7.4), UMBER, 5)
	m.cone("tail_2", Vector3(-10, 0, 0), Vector3(-22, 0, 0), 3.4, 1.8, UMBER, 4)
	# Paint: near black on the back, warm down the breast, streaked
	m.stain("chest", Vector3(20, -22, 0), Vector3(36, 9, 17), Color(DARK, 0.8), 8)
	m.stain("pelvis", Vector3(10, -18, 0), Vector3(36, 8, 14), Color(DARK, 0.75), 8)
	m.stain("chest", Vector3(36, 20, 0), Vector3(20, 9, 10), Color(RUFOUS, 0.55), 8)
	m.stain("pelvis", Vector3(14, 20, 0), Vector3(24, 6, 12), Color(BUFF, 0.35), 7)
	m.stain("neck", Vector3(18, -14, 0), Vector3(20, 8, 12), Color(TAWNY, 0.85), 7)


static func _wings(m: Sculpt) -> void:
	# The arm of a wing: broad from front to back, thin through
	m.fur = 5.0
	m.ball("upper_arm", Vector3(-1, 3, -2), Vector3(12.5, 14, 9), DARK, 8)
	m.ball("upper_arm", Vector3(-1, 20, 0), Vector3(10.5, 22, 6.0), DARK, 5)
	m.cone("upper_arm", Vector3(0, 6, 0), Vector3(0, 46, 0), 6.4, 5.2, DARK, 5)
	m.ball("upper_arm", Vector3(5.5, 16, 1), Vector3(5.5, 17, 5.6), UMBER, 3)
	m.ball("upper_arm", Vector3(-2, 47, 0), Vector3(6.6, 6.6, 5.6), DARK, 4)
	m.fur = 4.2
	m.cone("forearm", Vector3(0, 0, 0), Vector3(0.6, 50, 0), 5.4, 4.2, DARK, 5)
	m.ball("forearm", Vector3(-1.5, 16, 0), Vector3(8, 20, 4.8), DARK, 4)
	m.ball("forearm", Vector3(3.6, 11, 1), Vector3(5, 14, 4.8), UMBER, 3)
	m.fur = 2.6
	m.ball("forearm", Vector3(1, 52, 0), Vector3(6.2, 6, 5.2), DARK, 4)
	# The wrist it walks on: feathers worn off, hide like a knuckle pad, one claw left on the thumb
	m.fur = 0.0
	m.ball("forearm", Vector3(2.4, 58, 0), Vector3(6.4, 5.4, 5.4), SKIN, 3)
	for i in 2:
		m.ball("forearm", Vector3(6.4, 59.4, -2.4 + i * 4.6), Vector3(3.1, 3.3, 2.6), SKIN, 1.4)
	for i in 3:
		m.crease("forearm", [Vector3(8.4 - i * 3.0, 58 + i * 0.6, -6), Vector3(8.0 - i * 3.0, 62.6 + i * 0.4, 0.1), Vector3(8.4 - i * 3.0, 58 + i * 0.6, 6)], 0.6, 1.0)
	m.cone("forearm", Vector3(5, 52, 2.4), Vector3(10.4, 55.6, 3.6), 2.2, 1.7, SKIN, 2)
	m.spike("forearm", Vector3(10, 55.4, 3.5), Vector3(15.4, 60.8, 4.2), 1.35, CLAW, Vector3(1.4, -1.0, 0))
	# Rusty lesser coverts along the leading edge
	m.stain("upper_arm", Vector3(11, 20, 2), Vector3(6, 26, 8), Color(RUFOUS, 0.7), 5)
	m.stain("forearm", Vector3(8, 24, 2), Vector3(5, 28, 7), Color(RUFOUS, 0.6), 4)
	m.stain("upper_arm", Vector3(0, 24, -9), Vector3(12, 26, 4), Color(BROWN, 0.8), 4)
	m.stain("forearm", Vector3(0, 24, -7), Vector3(9, 28, 3), Color(BROWN, 0.8), 4)


static func _legs(m: Sculpt) -> void:
	# Drumstick in trousers: muscle above, loose feathers hanging off the back
	m.fur = 6.0
	m.ball("thigh", Vector3(-1, 2.5, 1), Vector3(16, 15.5, 11.5), UMBER, 8)
	m.ball("thigh", Vector3(2, 14, 1.4), Vector3(13, 17, 10.4), BROWN, 5)
	m.cone("thigh", Vector3(0, 12, 0), Vector3(0.6, 32, 0), 10.4, 6.6, BROWN, 5)
	m.fur = 7.5
	m.ball("thigh", Vector3(-6.4, 20, 0), Vector3(8, 15, 7.4), BROWN, 4, 10)
	m.ball("thigh", Vector3(-3, 31, 0), Vector3(7, 7.6, 6.4), RUFOUS, 4)
	m.crease("thigh", [Vector3(-3, 0, 12), Vector3(-4, 14, 11.6), Vector3(-3, 28, 8)], 1.2, 4)
	m.fur = 4.6
	m.ball("shin", Vector3(0.4, 2, 0), Vector3(6.4, 7.4, 6.0), RUFOUS, 3)


## The foot stands level while the shank leans: `u` forward along the ground from
## under the heel joint, `h` above the ground, `z` outward.
static func _g(u: float, h: float, z := 0.0) -> Vector3:
	var v := 36.2 - h
	return Vector3(u * 0.9613 - v * 0.2756, u * 0.2756 + v * 0.9613, z)


## One toe: knuckles from the ball of the foot out, heights and thickness. Inner, middle, outer, hind.
static func _toe(i: int) -> Array:
	var yaw: float = deg_to_rad([-27.0, 1.0, 29.0, 186.0][i])
	var reach: float = [18.0, 23.0, 18.5, 13.5][i]
	var thick: float = [1.12, 1.0, 0.92, 1.18][i]
	var from := Vector2(9.6, [-2.6, 0.2, 2.8, 0.0][i]) if i < 3 else Vector2(5.4, -0.6)
	var out: Array = []
	for k: Array in [[0.0, 5.4, 3.2], [0.34, 6.4, 2.75], [0.68, 5.0, 2.5], [1.0, 3.7, 2.15]]:
		var d := float(k[0]) * reach
		out.append([_g(from.x + cos(yaw) * d, float(k[1]) * (1.0 if i < 3 else 0.86), from.y + sin(yaw) * d), float(k[2]) * thick])
	out.append([_g(from.x + cos(yaw) * (reach + [11.4, 10.6, 9.0, 13.2][i]), -0.4, from.y + sin(yaw) * (reach + [11.4, 10.6, 9.0, 13.2][i])), thick])
	return out


static func _feet(m: Sculpt) -> void:
	# Shank: bare, plated down the front, a cord as thick as a finger behind
	m.fur = 0.0
	m.cone("shin", Vector3(0.4, 4, 0), Vector3(0.2, 29, 0), 4.3, 3.7, YELLOW, 3)
	m.cone("shin", Vector3(-3.3, 8, 0), Vector3(-2.8, 28, 0), 2.1, 2.0, OCHRE, 1.8)
	m.crease("shin", [Vector3(-1.4, 8, 4.4), Vector3(-1.4, 18, 4.2), Vector3(-1.2, 27, 4)], 0.7, 1.2)
	m.crease("shin", [Vector3(-1.4, 8, -4.4), Vector3(-1.4, 18, -4.2), Vector3(-1.2, 27, -4)], 0.7, 1.2)
	for i in 8:
		m.crease("shin", [Vector3(1.8, 9.2 + i * 2.5, -4), Vector3(4.6, 10.2 + i * 2.5, 0.1), Vector3(1.8, 9.2 + i * 2.5, 4)], 0.55, 0.8)
	m.ball("shin", _g(8.2, 6.2), Vector3(5.0, 4.4, 5.0), YELLOW, 2.6)
	for i in 4:
		var t := _toe(i)
		for k in 3:
			m.cone("shin", t[k][0], t[k + 1][0], t[k][1], float(t[k + 1][1]) * 0.94, YELLOW, 1.6)
		for k in 3:
			# Swollen joints above, gripping pads below
			m.ball("shin", t[k + 1][0], Vector3.ONE * float(t[k + 1][1]) * 1.1, YELLOW, 0.8)
			var low: Vector3 = t[k + 1][0]
			m.ball("shin", low + _g(0, 0) - _g(0, 1.7), Vector3.ONE * float(t[k + 1][1]) * 0.94, OCHRE, 0.8)
		for k in 3: # Plates across the top
			for s in 3:
				var a: Vector3 = (t[k][0] as Vector3).lerp(t[k + 1][0], (s + 0.5) / 3.0)
				var along := ((t[k + 1][0] as Vector3) - (t[k][0] as Vector3)).normalized()
				var up := (_g(0, 1) - _g(0, 0)).normalized()
				var side := along.cross(up).normalized()
				var r := float(t[k][1])
				m.crease("shin", [a + side * r + up * 0.4, a + up * r * 1.1 + side * 0.05, a - side * r + up * 0.4], 0.5, 0.7)
		# The hooks: longer than a tiger's
		var root: Vector3 = t[3][0]
		var tip: Vector3 = t[4][0]
		var rise: Vector3 = (_g(0, 1) - _g(0, 0)) * float([4.2, 3.9, 3.4, 4.8][i])
		m.spike("shin", root + (_g(0, 0.7) - _g(0, 0)), tip, [2.3, 2.05, 1.8, 2.5][i], CLAW, rise + (tip - root) * 0.10)
	m.stain("shin", _g(12, 0.4), Vector3(30, 2.0, 20), Color(OCHRE, 0.5), 2, 0.0, -16)


static func _head(m: Sculpt) -> void:
	# Flat crown, deep behind the eye, no forehead at all
	m.fur = 2.2
	m.ball("head", Vector3(1, -2.6, 0), Vector3(13.5, 10.2, 9.8), RUFOUS, 5)
	m.ball("head", Vector3(5, -7.0, 0), Vector3(11.5, 4.2, 7.8), UMBER, 4, 5)
	m.fur = 5.0
	m.ball("head", Vector3(-7, -2, 0), Vector3(9, 9.8, 9.8), TAWNY, 5)
	m.fur = 1.7
	m.ball("head", Vector3(4, 3.4, 5.4), Vector3(9.4, 6.6, 4.9), BROWN, 3.4, 6, 6)
	m.fur = 0.9
	m.cone("head", Vector3(9, -2.6, 0), Vector3(17.5, -1.6, 0), 7.4, 5.0, UMBER, 4)
	# The brow: a shelf of bone that makes the scowl
	m.strip("head", [Vector3(17.6, -4.6, 4.4), Vector3(14.4, -6.9, 7.9), Vector3(9.0, -8.2, 9.8), Vector3(1.6, -7.2, 10.2)], 1.6, 2.1, UMBER, 1.6)
	# Hollow between eye and beak, and the shadow the eye sits in
	m.dent("head", Vector3(15.6, -2.6, 7.2), Vector3(3.6, 1.8, 1.6), 1.8)
	m.fur = 0.0
	m.stain("head", EYE + Vector3(1.0, 0.4, 1.0), Vector3(3.5, 2.8, 3.4), Color(SOCKET, 0.85), 1.2, 0.0)
	m.stain("head", Vector3(13.0, -3.2, 6), Vector3(2.8, 2.4, 3.4), Color(SOOT, 0.7), 1.4, 0.9)
	m.eye(EYE, 2.75, LOOK, IRIS)
	m.fur = 1.1
	m.lids(EYE, 2.75, LOOK, Color("2a1f16"), Color(SOCKET, 0.75), 17, 0.52)
	m.stain("head", Vector3(12.6, -8, 0), Vector3(5.6, 4.4, 7), Color(UMBER, 1.0), 1.0)
	m.fur = 0.9
	m.crease("head", [Vector3(13, -0.4, 8), Vector3(8, 0.8, 9.8), Vector3(2, -0.6, 10.6)], 0.6, 1.2)
	# Black behind the eye, tawny over the nape
	m.stain("head", Vector3(3, -3.4, 10), Vector3(7, 3, 4), Color(DARK, 0.75), 3)
	m.stain("head", Vector3(-7, -9, 0), Vector3(9, 6, 9), Color(TAWNY, 0.7), 5)
	m.stain("head", Vector3(4, 5.4, 9), Vector3(8.5, 4.4, 5), Color(UMBER, 0.9), 2.2, 1.7)
	m.stain("jaw", Vector3(-1, 5, 0), Vector3(9, 6, 9), Color(UMBER, 0.9), 2.4)
	m.stain("head", Vector3(2, 9.5, 0), Vector3(12, 4, 8), Color(UMBER, 0.6), 4)


static func _beak(m: Sculpt) -> void:
	# Deep at the root, flat-sided, the ridge running level over the cere and then falling away into the hook
	m.fur = 0.0
	m.ball("head", Vector3(19.0, -1.4, 0), Vector3(5.0, 5.9, 4.7), YELLOW, 1.6)
	m.cone("head", Vector3(19.2, -4.9, 0), Vector3(22.4, -4.9, 0), 2.5, 2.2, YELLOW, 1.6)
	m.ball("head", Vector3(24.4, -0.4, 0), Vector3(6.2, 5.0, 3.7), HORN, 1.2)
	m.strip("head", [Vector3(22.6, -4.4, 0), Vector3(27.6, -3.0, 0), Vector3(31.6, 0.2, 0), Vector3(34.2, 4.6, 0)], 2.3, 2.2, HORN, 1.4)
	m.cone("head", Vector3(34.0, 4.0, 0), Vector3(34.9, 8.6, 0), 2.15, 1.3, HORN, 1.0)
	m.cone("head", Vector3(34.9, 8.6, 0), Vector3(33.9, 12.4, 0), 1.3, 0.35, HORN, 0.8)
	m.cone("head", Vector3(25, 1.0, 0), Vector3(31.6, 3.6, 0), 3.7, 2.3, HORN, 1.2)
	# Cutting edge, with the notch that lets it shear
	m.strip("head", [Vector3(15.6, 3.4, 5.0), Vector3(21, 3.8, 3.9), Vector3(26.6, 4.5, 2.9), Vector3(31.4, 6.2, 1.5)], 0.95, 0.8, SLATE, 0.8)
	# Yellow gape running back under the eye
	m.strip("head", [Vector3(18.6, 3.0, 4.8), Vector3(14.0, 3.5, 6.4), Vector3(9.8, 3.3, 7.8)], 1.15, 0.8, YELLOW, 1.0)
	m.crease("head", [Vector3(22.4, -6, 1.2), Vector3(22.8, -2.6, 4.2), Vector3(21.6, 2.6, 4.4)], 0.5, 0.8)
	m.dent("head", Vector3(20.2, -2.7, 4.6), Vector3(1.4, 0.62, 1.4), 0.4, Color(THROAT, 0.5), 28)
	m.stain("head", Vector3(26.4, -1, 0), Vector3(3.2, 7, 6), Color(SLATE, 0.6), 2.4)
	for i in 2:
		m.crease("head", [Vector3(29 - i * 2.2, -2.4, 2), Vector3(29.6 - i * 2.4, 1.0, 3.4), Vector3(28.4 - i * 2.2, 3.6, 3)], 0.4, 0.8)
	# Inside
	m.dent("head", Vector3(23.6, 6.4, 0), Vector3(8.6, 2.9, 2.5), 0.9, MOUTH)
	m.dent("head", Vector3(13, 7.2, 0), Vector3(8, 3.6, 4.4), 1.4, THROAT)
	m.dent("jaw", Vector3(9.6, -1.2, 0), Vector3(9.6, 2.7, 2.7), 1.0, MOUTH)
	# Lower bill: short, straight, chisel ended, shut inside the upper
	m.fur = 1.8
	m.cone("jaw", Vector3(-3, 3.4, 0), Vector3(9, 2.8, 0), 6.8, 3.9, UMBER, 3)
	m.fur = 0.0
	m.cone("jaw", Vector3(9.4, 2.2, 0), Vector3(12.8, 1.9, 0), 3.5, 3.0, YELLOW, 1.4)
	m.cone("jaw", Vector3(12.4, 1.8, 0), Vector3(19.4, 1.3, 0), 2.9, 1.6, HORN, 1.2)
	m.strip("jaw", [Vector3(4.0, -0.5, 5.4), Vector3(7.4, -0.3, 4.4), Vector3(12.4, -0.2, 3.1)], 1.0, 0.85, YELLOW, 0.9)
	m.strip("jaw", [Vector3(12.4, -0.2, 3.0), Vector3(17, -0.3, 2.0), Vector3(20.2, -0.2, 0)], 0.85, 0.7, SLATE, 0.8)
	m.late = true
	m.ball("jaw", Vector3(8.6, -0.2, 0), Vector3(8.2, 1.2, 1.7), TONGUE, 0.9, -3)
	m.late = false


## Bird bones: keel, wishbone, a forearm of two with the knobs quills grow from,
## a shank fused into one, and a skull that is mostly eye and beak.
static func skull(m: Sculpt) -> void:
	const BONE := SkeletonModel.BONE
	const HOLLOW := SkeletonModel.HOLLOW
	m.ball("head", Vector3(0, -3.4, 0), Vector3(10.4, 7.4, 7.6), BONE, 2.4)
	m.cone("head", Vector3(2, -7.0, 0), Vector3(17, -4.8, 0), 3.6, 2.6, BONE, 2.4)
	m.strip("head", [Vector3(16.6, -5.8, 3.4), Vector3(12, -7.8, 6.2), Vector3(5, -7.8, 8.0)], 1.0, 0.9, BONE, 0.9)
	m.ball("head", Vector3(10, -0.6, 0), Vector3(8, 4.8, 2.0), BONE, 1.6)
	m.strip("head", [Vector3(18, 2.4, 3.6), Vector3(9, 3.4, 5.6), Vector3(-1, 2.6, 6.2)], 0.85, 0.85, BONE, 0.8)
	m.cone("head", Vector3(-1, 2.6, 6.0), Vector3(-3, -2, 6), 1.7, 1.3, BONE, 1.0)
	m.cone("head", Vector3(16, -1.6, 0), Vector3(24, -1.2, 0), 4.0, 3.9, BONE, 1.8)
	m.strip("head", [Vector3(22, -3.4, 0), Vector3(27, -2.0, 0), Vector3(31, 1.0, 0), Vector3(33.2, 5.0, 0)], 2.4, 1.8, BONE, 1.4)
	m.cone("head", Vector3(33.2, 5, 0), Vector3(33.6, 10.4, 0), 1.6, 0.5, BONE, 0.8)
	m.cone("head", Vector3(24, 0.6, 0), Vector3(31, 3.4, 0), 3.0, 1.9, BONE, 1.2)
	m.dent("head", Vector3(9.4, -3.6, 7.2), Vector3(5.2, 4.4, 4.6), 0.8, HOLLOW, 0, 20)
	m.dent("head", Vector3(17.6, -1.2, 4.6), Vector3(2.4, 1.8, 2.6), 0.6, HOLLOW)
	m.dent("head", Vector3(22, -2.2, 4.4), Vector3(1.8, 1.1, 2.0), 0.5, HOLLOW)
	m.dent("head", Vector3(24, 5.0, 0), Vector3(8, 2.2, 2.0), 0.7, HOLLOW)
	m.strip("jaw", [Vector3(-4, 0.4, 5.8), Vector3(2, 1.6, 5.4), Vector3(10, 1.5, 3.4), Vector3(18.6, 1.0, 0.4)], 1.3, 1.2, BONE, 0.9)
	m.cone("jaw", Vector3(-4, 0.6, 5.8), Vector3(-7, 2.0, 5.2), 1.2, 0.7, BONE, 0.8)
	for i in range(m.prims.size() - 1, -1, -1):
		for id: String in ["shin", "forearm", "upper_arm", "thigh", "neck", "tail"]:
			if String(m.prims[i].part).begins_with(id):
				m.prims.remove_at(i)
				break
	# A supple neck of saddle-shaped bones, and a tail that ends in one ploughshare
	for i in 8:
		var x := -1.0 + i * 4.3
		m.cone("neck", Vector3(x - 1.8, -1, 0), Vector3(x + 1.8, -1, 0), 2.6 - i * 0.08, 2.3 - i * 0.08, BONE, 0.8)
		m.cone("neck", Vector3(x, -2.4, 0), Vector3(x - 1.4, -5.0 + i * 0.15, 0), 1.1, 0.7, BONE, 0.9)
		m.cone("neck", Vector3(x, -0.4, 1.6), Vector3(x - 2.2, 0.4, 3.9), 1.0, 0.7, BONE, 0.8)
	for i in 6:
		var x := 1.0 - i * 4.4
		m.cone("tail_1", Vector3(x + 1.6, 0, 0), Vector3(x - 1.6, 0, 0), 2.1 - i * 0.1, 1.9 - i * 0.1, BONE, 0.7)
		m.cone("tail_1", Vector3(x, 0, 0.6), Vector3(x - 1.0, 0.4, 4.6 - i * 0.3), 1.0, 0.7, BONE, 0.7)
		m.cone("tail_1", Vector3(x, -0.6, 0), Vector3(x - 1.2, -3.4, 0), 0.9, 0.6, BONE, 0.7)
	m.cone("tail_2", Vector3(1, 0, 0), Vector3(-9, -0.6, 0), 1.7, 1.2, BONE, 0.8)
	m.ball("tail_2", Vector3(-7, -1.2, 0), Vector3(6.4, 3.2, 0.9), BONE, 1.0, -14)
	# Keel and wishbone
	m.ball("chest", Vector3(20, 15, 0), Vector3(21, 6.6, 1.1), BONE, 1.4, -4)
	m.ball("chest", Vector3(22, 12, 0), Vector3(18, 1.6, 8), BONE, 1.6, -3)
	m.strip("chest", [Vector3(30, -7, 11), Vector3(38, 2, 7.6), Vector3(39, 9, 2.4), Vector3(38, 11, 0)], 1.1, 1.0, BONE, 0.8)
	m.cone("chest", Vector3(28, -6, 13), Vector3(35, 9, 4), 1.9, 1.5, BONE, 1.0)
	# Wing
	m.strip("upper_arm", [Vector3(0, 1, 0), Vector3(-1.4, 14, 0.4), Vector3(-1.2, 32, 0.4), Vector3(0, 46, 0)], 2.3, 2.0, BONE, 1.4)
	m.ball("upper_arm", Vector3(0.6, 1.4, 0), Vector3(3.9, 3.4, 2.9), BONE, 2)
	m.ball("upper_arm", Vector3(0, 46, 0), Vector3(3.2, 2.4, 2.9), BONE, 1.6)
	m.strip("forearm", [Vector3(-2.4, 0, 0), Vector3(-4.0, 16, 0), Vector3(-3.4, 34, 0), Vector3(-0.8, 50, 0)], 1.9, 1.6, BONE, 1.2)
	m.strip("forearm", [Vector3(1.6, 1, 0.6), Vector3(2.0, 24, 0.8), Vector3(1.8, 50, 0.4)], 1.2, 1.1, BONE, 0.8)
	for i in 11:
		m.ball("forearm", Vector3(-5.0 - sin(i / 10.0 * PI) * 0.8, 5 + i * 4.2, 0), Vector3(1.2, 0.8, 0.9), BONE, 0.5)
	m.ball("forearm", Vector3(0.6, 52.4, 0), Vector3(3.2, 2.2, 2.6), BONE, 1.2)
	m.cone("forearm", Vector3(1, 54, -1.4), Vector3(4.0, 60, -1.6), 1.5, 1.4, BONE, 0.8)
	m.cone("forearm", Vector3(0, 54, 1.4), Vector3(2.6, 60, 1.6), 1.2, 1.2, BONE, 0.8)
	m.cone("forearm", Vector3(4.4, 52, 2.0), Vector3(10, 55.4, 3.4), 1.2, 0.8, BONE, 0.6)
	# Leg
	m.strip("thigh", [Vector3(0, 0, 0), Vector3(1.4, 14, 0), Vector3(0.2, 32, 0)], 2.7, 2.0, BONE, 1.4)
	m.cone("thigh", Vector3(-2.6, 2, 1.6), Vector3(-1.4, 20, 1.4), 1.2, 0.6, BONE, 0.8)
	m.ball("thigh", Vector3(0.4, 1, 0), Vector3(4.2, 3.2, 3.8), BONE, 2)
	m.ball("thigh", Vector3(0, 32.4, 0), Vector3(3.1, 2.4, 3.3), BONE, 1.4)
	m.cone("shin", Vector3(0, 1.4, 0), Vector3(0.4, 29, 0), 2.5, 2.2, BONE, 1.4)
	m.cone("shin", Vector3(-2.2, 2, 0), Vector3(-2.0, 7, 0), 1.6, 1.0, BONE, 1.2)
	for i in 4:
		var t := _toe(i)
		for k in 3:
			m.cone("shin", t[k][0], t[k + 1][0], 1.35, 1.05, BONE, 0.5)
			m.ball("shin", t[k + 1][0], Vector3.ONE * 1.6, BONE, 0.5)
		var root: Vector3 = t[3][0]
		m.cone("shin", root, root.lerp(t[4][0], 0.5) + (_g(0, 1.6) - _g(0, 0)), 1.35, 0.8, BONE, 0.4)
