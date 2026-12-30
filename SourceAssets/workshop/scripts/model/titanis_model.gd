class_name TitanisModel
extends RefCounted
## Titanis walleri, a terror bird: two scaled pillars, a shaggy barrel of a body
## with a butcher's hook for a face. The beak is deeper than the skull is wide.
## Plumage is laid as flat plumes that belong to the skin, so the outline is
## ragged without hair; the long loose feathers are combed over them.

const UMBER := Color("61513f")
const ASH := Color("776750")
const DRAB := Color("574636")
const DARK := Color("33271e")
const SOOT := Color("1c1612")
const STRAW := Color("ab977a")
const CREAM := Color("d2c3a4")
const HORN := Color("bfa984")
const HORN_DARK := Color("8d7654")
const TIP := Color("231c17")
const LEG := Color("958a74")
const LEG_DARK := Color("5a4c3b")
const ROSE := Color("8a3a30")
const GAPE := Color("3c2820")
const MOUTH := Color("76201b")
const THROAT := Color("2a0605")
const TONGUE := Color("a0403a")
const LORE := Color("4a3a30")
const SOCKET := Color("0d0907")
const CLAW := Color("4a3c30")
const IRIS := Color("d08a1c")
const EYE := Vector3(17.5, -9.0, 12.2)
const LOOK := Vector3(0.62, 0.05, 0.78)

## Loose barbs on the grown feathers of the wing, cm.
const VANE := 4.6


class Bird extends Sculpt:
	## The wings are cut by themselves, so the flank under them is whole when they lift.
	func bake(cell := 0.0147, head_cell := 0.0074) -> BakedModel:
		links()
		var arm := func(p: Dictionary) -> bool: return _group[p.part] == &"arm"
		var all := prims
		prims = all.filter(func(p: Dictionary) -> bool: return not arm.call(p))
		var out := super.bake(cell, head_cell)
		prims = all.filter(arm)
		var wings := _bake_volume(cell * 1.05, false)
		_unpick(wings)
		prims = all
		var base := out.vertices.size()
		out.vertices.append_array(wings.vertices)
		out.normals.append_array(wings.normals)
		out.colors.append_array(wings.colors)
		out.uvs.append_array(wings.uvs)
		out.uv2s.append_array(wings.uv2s)
		out.custom0.append_array(wings.custom0)
		out.custom1.append_array(wings.custom1)
		out.bone_ids.append_array(wings.bone_ids)
		out.weights.append_array(wings.weights)
		for i in wings.indices:
			out.indices.append(base + i)
		return out

	func bake_coat(skin: BakedModel, _limit := 26000) -> BakedModel:
		var coat := super.bake_coat(skin, 19500)
		# Crest and tail once more by themselves: by area alone long feathers get only a few.
		var all := skin.custom1
		var long := all.duplicate()
		for i in range(3, long.size(), 4):
			if long[i] < 12.5:
				long[i] = 0.0
		skin.custom1 = long
		var crest := super.bake_coat(skin, 6500)
		skin.custom1 = all
		var base := coat.vertices.size()
		coat.vertices.append_array(crest.vertices)
		coat.normals.append_array(crest.normals)
		coat.tangents.append_array(crest.tangents)
		coat.colors.append_array(crest.colors)
		coat.uvs.append_array(crest.uvs)
		coat.uv2s.append_array(crest.uv2s)
		coat.custom0.append_array(crest.custom0)
		coat.custom1.append_array(crest.custom1)
		coat.bone_ids.append_array(crest.bone_ids)
		coat.weights.append_array(crest.weights)
		for i in crest.indices:
			coat.indices.append(base + i)
		return coat

	## Wings stay clear of the neck, or a turned head would drag them along.
	func _build_neighbours() -> void:
		super._build_neighbours()
		for arm: StringName in [&"upper_arm_r", &"upper_arm_l"]:
			_near[arm].erase(&"neck")
			_near[&"neck"].erase(arm)

	func _comb(id: StringName, x: Vector3) -> Vector3:
		var way := super._comb(id, x)
		var local: Vector3 = (_inv[id] as Transform3D) * x * 100.0
		match _group[id]:
			&"arm":
				return Vector3(0, -0.5, 0.86)
			&"neck": # The nape stands up and back; the throat lies flat.
				var nape := smoothstep(2.0, 12.0, local.y)
				return (way + Vector3(0, 0.12, 0.75) * nape).normalized()
			&"jaw":
				if local.z < -8.0: # Horn is scored lengthwise.
					return (_pose[id] as Transform3D).basis.z
			&"head":
				if local.z < -26.0:
					return (_pose[id] as Transform3D).basis.z
				if local.z > 0.0 and local.y > 4.0:
					return (way + Vector3(0, -0.05, 0.5)).normalized()
		return way


	## Grown feathers: barbs run out from the shaft, and the edge is worn pale.
	func _dress_point(out: BakedModel, x: Vector3, all: Array, bone_of: Dictionary, half: int) -> void:
		super._dress_point(out, x, all, bone_of, half)
		var i := out.colors.size() - 1
		if _group[owner_of(bone_of.find_key(out.bone_ids[i * 4]))] != &"arm":
			return
		var best := INF
		var on := {}
		for k: int in all:
			if prims[k].has("vane"):
				var d := _dist(prims[k], x)
				if d < best:
					best = d
					on = prims[k]
		if best > 0.01:
			return
		var size: Vector3 = on.r
		var q: Vector3 = (on.inv * (x - on.c)) / size
		var back: Basis = (on.inv as Basis).inverse()
		var flow := (-back.z + back.x * signf(q.x) * 0.22).slide(out.normals[i]).normalized()
		out.custom1[i * 4] = flow.x
		out.custom1[i * 4 + 1] = flow.y
		out.custom1[i * 4 + 2] = flow.z
		out.custom1[i * 4 + 3] = TitanisModel.VANE
		var rim := Vector2(q.x, q.z).length()
		var tone: Color = on.color
		tone = tone.lerp(TitanisModel.SOOT, smoothstep(0.35, 0.85, rim) * 0.55)
		tone = tone.lerp(TitanisModel.STRAW, smoothstep(0.86, 0.98, rim) * 0.65 * smoothstep(0.35, -0.4, q.z))
		out.colors[i] = Color(tone, out.colors[i].a)


static func sculpt(spec: AnimalSpec) -> Sculpt:
	var m := Bird.new(spec, 26.0)
	m.nose = Vector3(46, -4, 0)
	_trunk(m)
	_neck(m)
	_legs(m)
	_feet(m)
	_head(m)
	_beak(m)
	_mouth(m)
	_eyes(m)
	var skin := m.prims.size()
	_wings(m)
	_plumage(m, skin)
	m.fur = 0.0
	return m


static func _trunk(m: Sculpt) -> void:
	m.fur = 9.0
	m.ball("pelvis", Vector3(12, 2, 0), Vector3(48, 35, 29), UMBER, 12)
	m.ball("pelvis", Vector3(-16, 0, 0), Vector3(35, 28, 25), UMBER, 12)
	m.cone("pelvis", Vector3(-20, -16, 0), Vector3(44, -21, 0), 11, 14, DRAB, 12)
	m.ball("pelvis", Vector3(30, 20, 0), Vector3(34, 17, 20), STRAW, 10)
	# Flanks thrown out over the thighs
	m.ball("pelvis", Vector3(22, 0, 16), Vector3(32, 27, 13.5), UMBER, 9)
	m.ball("chest", Vector3(14, 4, 0), Vector3(37, 37, 30.5), UMBER, 12)
	m.ball("chest", Vector3(32, 10, 0), Vector3(28, 32, 29), STRAW, 10)
	m.cone("chest", Vector3(0, -20, 0), Vector3(36, -18, 0), 14, 15, DRAB, 12)
	m.fur = 7.0
	m.ball("chest", Vector3(35, 25, 0), Vector3(26, 23, 21), CREAM, 9)
	m.fur = 16.0
	m.cone("tail_1", Vector3(12, 1, 0), Vector3(-26, 3, 0), 15, 9, DRAB, 8)
	m.cone("tail_1", Vector3(-20, 3, 0), Vector3(-40, 7, 0), 9, 4, DARK, 5)


static func _neck(m: Sculpt) -> void:
	# x runs up the neck, +y is the throat, -y the nape
	m.fur = 7.0
	m.cone("neck", Vector3(-10, 6, 0), Vector3(20, 3, 0), 27, 19.5, STRAW, 12)
	m.cone("neck", Vector3(18, 3, 0), Vector3(48, -1.5, 0), 19.5, 14.5, ASH, 8)
	m.cone("neck", Vector3(46, -1.5, 0), Vector3(76, 0, 0), 14.5, 14.0, ASH, 8)
	m.fur = 5.0
	m.cone("neck", Vector3(2, 18, 0), Vector3(40, 7.5, 0), 12, 8.5, CREAM, 8)
	m.cone("neck", Vector3(40, 7.5, 0), Vector3(74, 9, 0), 8.5, 9, CREAM, 7)
	m.fur = 14.0
	m.cone("neck", Vector3(0, -15, 0), Vector3(44, -10, 0), 10, 8.5, DARK, 8)
	m.cone("neck", Vector3(44, -10, 0), Vector3(78, -9, 0), 8.5, 9, SOOT, 7)


static func _legs(m: Sculpt) -> void:
	# Drumstick: feathered like trousers to two thirds, then bare scale and sinew
	m.fur = 9.0
	m.ball("thigh", Vector3(0, 6, -3), Vector3(27, 28, 16), UMBER, 9)
	m.ball("thigh", Vector3(-3, 25, -1), Vector3(22, 34, 15.5), UMBER, 8)
	m.ball("thigh", Vector3(7, 26, 1), Vector3(13, 27, 11.5), ASH, 5)
	m.cone("thigh", Vector3(-2, 30, 0), Vector3(-1, 58, 0), 18, 12.0, ASH, 7)
	m.fur = 0.0
	m.cone("thigh", Vector3(-1, 54, 0), Vector3(0, 82, 0), 10.0, 7.6, LEG, 5)
	m.ball("thigh", Vector3(-3.5, 62, 0), Vector3(6.5, 14, 6.5), LEG, 4)
	m.cone("thigh", Vector3(-7.5, 58, 0), Vector3(-9.0, 82, 0), 3.2, 3.0, LEG, 3) # The great tendon
	# Hock: a knot of bone
	m.ball("thigh", Vector3(0.5, 83, 0), Vector3(9.8, 8.4, 8.8), LEG, 4)
	m.ball("shin", Vector3(-1, 1, 0), Vector3(9.6, 9.0, 9.0), LEG, 4)
	m.ball("shin", Vector3(-6.5, 1, 0), Vector3(6.0, 8.0, 6.4), LEG_DARK, 4)
	# Foot bone: thick, flat at the sides, sinews behind
	m.cone("shin", Vector3(0.5, 6, 0), Vector3(0, 44, 0), 9.4, 8.2, LEG, 5)
	m.cone("shin", Vector3(0, 44, 0), Vector3(0, 86, 0), 8.2, 9.0, LEG, 5)
	m.cone("shin", Vector3(-5.5, 8, 0), Vector3(-5.0, 80, 0), 4.6, 4.6, LEG_DARK, 3)
	m.ball("shin", Vector3(1.0, 86, 0), Vector3(10.0, 9.4, 11.2), LEG, 5)
	for i in 3:
		m.ball("shin", Vector3(1.5, 88, (i - 1) * 6.5), Vector3(7.4, 7.0, 4.6), LEG, 2.5)
	m.groove("shin", [Vector3(-3.6, 10, 9.6), Vector3(-3.4, 45, 8.6), Vector3(-3.4, 78, 9.4)], 1.3, 3.0)
	m.groove("shin", [Vector3(-3.6, 10, -9.6), Vector3(-3.4, 45, -8.6), Vector3(-3.4, 78, -9.4)], 1.3, 3.0)
	# Broad plates down the front
	for i in 11:
		var y := 9.0 + i * 7.0
		m.crease("shin", [Vector3(4.6, y - 1.6, -7.6), Vector3(10.2, y + 0.9, 0.05), Vector3(4.6, y - 1.6, 7.6)], 0.95, 1.5)
	for i in 3:
		m.crease("thigh", [Vector3(5, 72 + i * 5, -6), Vector3(9.5, 73 + i * 5, 0.05), Vector3(5, 72 + i * 5, 6)], 0.9, 1.4)


## A point beside the foot: `u` cm along the floor from the ankle, `h` above it.
static func _floor(u: float, h: float, z: float) -> Vector3:
	return Vector3(-4.0 + u * 0.956 + h * 0.292, 98.9 + u * 0.292 - h * 0.956, z)


static func _feet(m: Sculpt) -> void:
	m.fur = 0.0
	# yaw, length, thickness, claw length, claw root, claw lift
	for toe: Array in [[0.0, 43.0, 1.04, 15.0, 3.3, 0.0], [-31.0, 31.0, 0.98, 18.5, 3.8, 4.5], [32.0, 35.0, 0.93, 13.5, 3.0, 0.0]]:
		var way := Vector2(cos(deg_to_rad(toe[0])), sin(deg_to_rad(toe[0])))
		var root := 5.4 * signf(toe[0])
		var at := func(d: float, h: float) -> Vector3: return _floor(3.0 + way.x * d, h, root + way.y * d)
		var t: float = toe[2]
		var n: float = toe[1]
		var up: float = toe[5]
		m.cone("shin", at.call(-2, 11.5), at.call(n * 0.34, 7.2), 7.2 * t, 5.9 * t, LEG, 3)
		m.cone("shin", at.call(n * 0.34, 7.0), at.call(n * 0.68, 6.0 + up * 0.5), 5.4 * t, 4.7 * t, LEG, 1.6)
		m.cone("shin", at.call(n * 0.68, 6.0 + up * 0.5), at.call(n - 3.0, 4.8 + up), 4.6 * t, 3.6 * t, LEG, 1.6)
		for k in 3: # Pads below, knuckles above
			var d := n * (0.18 + k * 0.33)
			m.ball("shin", at.call(d, 3.4 + (up * 0.6 if k == 2 else 0.0)), Vector3(5.6 - k * 0.5, 3.4, 5.0 - k * 0.5) * t, LEG_DARK, 1.8, 17)
			m.ball("shin", at.call(d + 3.4, 9.0 - k * 1.4 + (up * 0.7 if k == 2 else 0.0)), Vector3(4.2 - k * 0.5, 3.0 - k * 0.5, 4.2 - k * 0.6) * t, LEG, 2.2, 17)
		for k in 6: # Rings of plate over the top
			var d2 := n * (0.16 + k * 0.135)
			var h := 13.0 - k * 1.1
			m.crease("shin", [at.call(d2, h - 4.0) + Vector3(0, 0, -5 * t), at.call(d2 + 1.2, h), at.call(d2, h - 4.0) + Vector3(0, 0, 5 * t)], 0.8, 1.2)
		m.stain("shin", at.call(n - 1.0, 5.0 + up), Vector3(4, 5, 5), Color(LEG_DARK, 0.8), 3.0, 0.0)
		m.spike("shin", at.call(n - 4.5, 5.6 + up), at.call(n - 4.0 + float(toe[3]), 0.8), toe[4], CLAW, Vector3(1.6, -4.0 - up * 0.4, 0))
	# The fourth toe never touches the ground
	m.cone("shin", _floor(-5, 17, -5), _floor(-13, 11.5, -6.5), 4.0, 3.0, LEG, 2.5)
	m.spike("shin", _floor(-12, 11.8, -6.4), _floor(-18.5, 6.6, -7.0), 2.1, CLAW, Vector3(-0.6, -1.4, 0))


static func _head(m: Sculpt) -> void:
	# Skull: low, flat on top, barely wider than the neck. Everything goes into the beak.
	m.fur = 4.0
	m.ball("head", Vector3(3, -7, 0), Vector3(20, 15.5, 13.8), ASH, 7)
	m.ball("head", Vector3(17, -7, 0), Vector3(16, 14.5, 12.2), ASH, 7)
	m.ball("head", Vector3(8, 3, 7), Vector3(15, 10, 6.6), STRAW, 6)
	m.fur = 3.0
	m.cone("head", Vector3(10, -14, 0), Vector3(30, -13, 0), 8.6, 9.0, UMBER, 6)
	m.fur = 13.0
	m.ball("head", Vector3(-3, -15, 0), Vector3(14, 8, 9), SOOT, 6)
	m.fur = 6.0
	m.cone("jaw", Vector3(-6, 5, 0), Vector3(10, 5.5, 0), 11.0, 7.4, CREAM, 6)


## Runs flattened volumes along a curve: [x, y, half depth, half width, pitch].
static func _loft(m: Sculpt, part: String, st: Array, n: int, color: Color, k: float, long := 1.7) -> void:
	for i in n + 1:
		var t := i / float(n) * (st.size() - 1)
		var j := mini(int(t), st.size() - 2)
		var f := t - j
		var a: Array = st[j]
		var b: Array = st[j + 1]
		var gap := Vector2(b[0] - a[0], b[1] - a[1]).length() * (st.size() - 1) / n
		m.ball(part, Vector3(lerpf(a[0], b[0], f), lerpf(a[1], b[1], f), 0), Vector3(maxf(gap * long, 3.0), lerpf(a[2], b[2], f), lerpf(a[3], b[3], f)), color, k, lerpf(a[4], b[4], f))


static func _beak(m: Sculpt) -> void:
	m.fur = 0.0
	# Upper: a hatchet of horn, deep right to the hook
	_loft(m, "head", [[24, -7.6, 14.4, 11, 0], [40, -7.8, 14.8, 10.8, 1], [54, -6.4, 14.6, 9.8, 6], [66, -3.2, 13.2, 8.6, 16], [75, 1.8, 10.8, 7.0, 34], [81.5, 9.6, 8.0, 5.4, 58], [84.8, 17.6, 5.4, 3.9, 76]], 36, HORN, 5, 2.2)
	m.strip("head", [Vector3(83.4, 13.5, 0), Vector3(85.4, 20, 0), Vector3(85.2, 27, 0), Vector3(82.6, 34.5, 0)], 5.4, 0.9, HORN, 5)
	# Ridge of the culmen, and the cutting edge below
	m.strip("head", [Vector3(22, -18.6, 0), Vector3(36, -19.4, 0), Vector3(48, -18.4, 0), Vector3(59, -15.6, 0), Vector3(69, -10.2, 0), Vector3(77, -2.6, 0), Vector3(82.6, 6.0, 0), Vector3(85.8, 14.5, 0)], 4.0, 2.4, HORN, 6)
	m.cone("head", Vector3(17, 6.2, 10.0), Vector3(57, 6.2, 8.2), 2.0, 1.8, HORN, 5)
	m.cone("head", Vector3(57, 6.2, 8.2), Vector3(79.6, 16.4, 2.2), 1.8, 1.6, HORN, 1.2)
	m.stain("head", Vector3(87, 27, 0), Vector3(12, 17, 9), Color(TIP, 1.0), 9, 0.0)
	m.stain("head", Vector3(73, -11, 0), Vector3(20, 8, 9), Color(HORN_DARK, 0.55), 10, 0.0, 38)
	m.stain("head", Vector3(27, -6, 10), Vector3(5, 18, 7), Color(HORN_DARK, 0.75), 5, 0.0)
	# Where horn leaves the skin; the nostril; the long furrow in front of it
	m.crease("head", [Vector3(27, -21.5, 2), Vector3(24, -14, 9), Vector3(25.5, -5, 11), Vector3(22, 3, 11)], 1.5, 2.4)
	m.dent("head", Vector3(37, -12.6, 10.6), Vector3(3.8, 1.25, 2.6), 1.0, SOCKET, -10)
	m.crease("head", [Vector3(41, -12.4, 10.6), Vector3(50, -11.4, 10), Vector3(60, -8.4, 9)], 0.6, 3.0)
	# Lower: a stout trough that shuts inside the upper
	_loft(m, "jaw", [[4, 3.6, 6.2, 9.4, 0], [18, 4.0, 6.4, 9.0, 0], [33, 3.6, 6.0, 7.8, -2], [48, 2.0, 4.8, 5.8, -8], [58, -0.4, 2.8, 3.2, -14]], 18, HORN, 5, 2.4)
	m.strip("jaw", [Vector3(5, -1.0, 8.8), Vector3(38, -1.6, 6.6), Vector3(59.4, -2.9, 1.2)], 1.8, 1.3, HORN, 5)
	m.stain("jaw", Vector3(60, 0, 0), Vector3(9, 7, 6), Color(TIP, 0.85), 6, 0.0)
	m.stain("jaw", Vector3(20, 9, 0), Vector3(26, 4, 9), Color(HORN_DARK, 0.6), 4, 0.0)


static func _mouth(m: Sculpt) -> void:
	m.fur = 0.0
	m.dent("head", Vector3(48, 8.6, 0), Vector3(28, 6.8, 7.4), 1.6, MOUTH)
	m.dent("head", Vector3(24, 11, 0), Vector3(16, 8.0, 7.8), 2.4, THROAT)
	m.dent("jaw", Vector3(27, -3.2, 0), Vector3(29, 6.2, 6.8), 1.6, MOUTH)
	m.stain("head", Vector3(19, 8, 8), Vector3(7, 3, 6), Color(GAPE, 0.9), 2.5, 0.0)
	m.stain("jaw", Vector3(6, -2, 9), Vector3(7, 3, 6), Color(GAPE, 0.9), 2.5, 0.0)
	m.late = true
	m.cone("jaw", Vector3(6, 1.0, 0), Vector3(24, 0.4, 0), 3.8, 3.2, TONGUE, 2)
	m.cone("jaw", Vector3(24, 0.4, 0), Vector3(42, -1.4, 0), 3.4, 1.2, TONGUE, 2)
	m.cone("head", Vector3(30, 2.6, 0), Vector3(58, 4.4, 0), 1.4, 1.0, ROSE, 1.4)
	m.late = false


static func _eyes(m: Sculpt) -> void:
	m.fur = 0.0
	m.stain("head", Vector3(20, -7.5, 12), Vector3(9, 6, 6), Color(LORE, 0.9), 3.5, 0.0)
	m.eye(EYE, 3.3, LOOK, IRIS, 0.0)
	m.lids(EYE, 3.3, LOOK, Color("2c211a"), SOCKET, 16, 0.5)
	# The brow: a shelf of bone that comes down hard toward the beak
	m.fur = 2.0
	m.strip("head", [Vector3(2, -16.0, 9.8), Vector3(11, -16.4, 12.4), Vector3(20, -14.4, 12.7), Vector3(29, -10.6, 10.8)], 2.6, 2.3, UMBER, 2.6)
	m.stain("head", Vector3(18, -12.6, 15), Vector3(12, 1.6, 4), Color(SOCKET, 0.7), 1.6, 0.0, 14)


# --- Plumage -----------------------------------------------------------------

## One flat plume in a part's own space, its root at `at` and lying along `flow`.
static func _plume(m: Sculpt, part: String, at: Vector3, flow: Vector3, out: Vector3, long: float, wide: float, thick: float, tone: Color, k := 1.2) -> void:
	var f := flow.normalized()
	var c := at + f * long * 0.46
	for side: Array in m._sides(part, true):
		var s: float = side[1]
		var turn: Basis = (m._pose[StringName(side[0])] as Transform3D).basis
		var along := turn * Vector3(f.z * s, -f.y, -f.x)
		var up := (turn * Vector3(out.z * s, -out.y, -out.x)).slide(along).normalized()
		m.prims.append({"part": StringName(side[0]), "kind": 1, "op": Sculpt.SOLID, "c": m._world(side[0], c, s), "r": Vector3(wide * 0.5, thick, long * 0.54) * 0.01, "inv": Basis(along.cross(up), up, -along).inverse(), "color": tone, "k": k * 0.01, "fur": m.fur})


## Plumes over a stretch of the finished skin, lying the way the feathers lie.
static func _cover(m: Sculpt, base: int, wing: Array, rng: RandomNumberGenerator, part: String, c: Vector3, r: Vector3, way: Vector3, cap: float, n: int, long: float, wide: float, tones: Array, hair: float, lift := 0.16) -> void:
	var probe := StringName(m._sides(part, false)[0][0])
	var near := DirewolfModel._around(m, probe, base)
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
		if done.any(func(q: Vector3) -> bool: return q.distance_to(at) < wide * 0.9):
			continue
		var hit := DirewolfModel._settle(m, probe, at, near)
		if hit.is_empty():
			continue
		done.append(at)
		var x: Vector3 = hit[0]
		if wing.any(func(p: Dictionary) -> bool: return Sculpt._dist(p, x) < 0.035):
			continue
		var whose := m._nearest_parts(x, near)
		if whose.keys().any(func(id: StringName) -> bool: return id != probe and whose[id] < whose[probe] - 0.004):
			continue
		var nrm: Vector3 = hit[1]
		var flow := m._comb(probe, x)
		flow = (flow.slide(nrm).normalized() + nrm * lift * rng.randf_range(0.6, 1.5) + nrm.cross(flow) * rng.randfn(0.0, 0.14)).normalized()
		var size := rng.randf_range(0.75, 1.25)
		var pose: Basis = (m._inv[probe] as Transform3D).basis
		var f := pose * flow
		var o := pose * nrm
		m.fur = hair
		_plume(m, part, DirewolfModel._back(m, probe, x - nrm * 0.008), Vector3(-f.z, -f.y, f.x), Vector3(-o.z, -o.y, o.x), long * size, wide * size, 1.3, tones[rng.randi() % tones.size()])


static func _plumage(m: Sculpt, base: int) -> void:
	m.links()
	var wing := m.prims.slice(base)
	# Under a folded wing the down is short and dark
	for s: Array in [["chest", Vector3(4, 12, 32), Vector3(38, 20, 12)], ["pelvis", Vector3(38, 6, 32), Vector3(34, 18, 12)]]:
		m.stain(s[0], s[1], s[2], Color(DARK, 0.8), 5.0, 2.0, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	# part, centre, radii, way out, how wide a cap, count, length, width, tones, hair, lift
	_cover(m, base, wing, rng, "pelvis", Vector3(12, 0, 0), Vector3(48, 34, 30), Vector3(-0.2, -0.7, 0.7), 0.05, 60, 23.520000000000003, 7.2, [UMBER, DRAB, ASH, DARK], 9.0, 0.09)
	_cover(m, base, wing, rng, "pelvis", Vector3(-14, 4, 0), Vector3(32, 26, 22), Vector3(-0.8, 0.5, 0.4), 0.3, 30, 24.0, 5.0, [DRAB, DARK, UMBER], 12.0, 0.14)
	_cover(m, base, wing, rng, "chest", Vector3(14, 2, 0), Vector3(36, 36, 31), Vector3(-0.1, -0.8, 0.6), 0.15, 37, 22.400000000000002, 7.2, [UMBER, DRAB, ASH], 9.0, 0.09)
	_cover(m, base, wing, rng, "chest", Vector3(32, 14, 0), Vector3(30, 32, 27), Vector3(0.7, 0.6, 0.4), 0.3, 34, 17.92, 6.2, [STRAW, CREAM, STRAW, ASH], 8.0, 0.09)
	_cover(m, base, wing, rng, "neck", Vector3(16, 4, 0), Vector3(30, 26, 24), Vector3(0, 0.25, 1), 0.2, 26, 16.8, 5.4, [ASH, STRAW, UMBER], 7.0, 0.09)
	_cover(m, base, wing, rng, "neck", Vector3(30, -4, 0), Vector3(50, 24, 18), Vector3(0, -1, 0.25), 0.35, 44, 21.0, 5.0, [SOOT, DARK, SOOT], 15.0, 0.42)
	_cover(m, base, wing, rng, "head", Vector3(-2, -10, 0), Vector3(18, 15, 13), Vector3(-0.6, -1, 0.12), 0.5, 28, 19.0, 3.8, [SOOT, DARK], 13.0, 0.24)
	_cover(m, base, wing, rng, "thigh", Vector3(0, 18, 0), Vector3(24, 38, 16), Vector3(-0.2, 0.1, 1), 0.0, 39, 20.160000000000004, 6.8, [UMBER, ASH, STRAW, DRAB], 9.0, 0.09)
	_cover(m, base, wing, rng, "thigh", Vector3(0, 44, 0), Vector3(16, 16, 14), Vector3(-0.4, 0.6, 0.2), -0.4, 23, 17.92, 5.4, [ASH, STRAW, UMBER], 9.0, 0.2)
	_cover(m, base, wing, rng, "tail_1", Vector3(-10, 3, 0), Vector3(30, 14, 14), Vector3(-0.4, 0.1, 0.4), -0.6, 40, 30.0, 4.0, [DARK, DRAB, SOOT, UMBER], 16.0, 0.16)
	m.fur = 0.0


## Folded wings: three rows of grown feathers laid like slates over a stub of an
## arm. `deg` is how the arm hangs, so the rows can be set out as they are seen.
static func _wings(m: Sculpt) -> void:
	m.fur = VANE
	m.ball("upper_arm", Vector3(2, 3, 3), Vector3(9, 11, 9.5), UMBER, 5)
	m.cone("upper_arm", Vector3(0, 4, 3), Vector3(0, 24, 5), 8, 6, DRAB, 5)
	m.cone("forearm", Vector3(0, 0, 5), Vector3(0, 20, 4), 6, 4.6, DRAB, 4)
	_row(m, "upper_arm", 38.0, Vector2(-6, 4), Vector2(-10, 25), 7, Vector2(14, 54), Vector2(66, 44), 11.5, 8.5, [DARK, DRAB])
	_row(m, "upper_arm", 38.0, Vector2(-2, -3), Vector2(-7, 21), 7, Vector2(14, 52), Vector2(43, 31), 10.5, 11.5, [DRAB, UMBER])
	_row(m, "upper_arm", 38.0, Vector2(5, -6), Vector2(1, 17), 6, Vector2(10, 50), Vector2(27, 20), 9.0, 14.2, [UMBER, ASH])
	_row(m, "upper_arm", 38.0, Vector2(11, -3), Vector2(9, 11), 4, Vector2(14, 44), Vector2(17, 14), 8.0, 15.4, [ASH, UMBER])
	_row(m, "forearm", -46.0, Vector2(2, 2), Vector2(14, 13), 4, Vector2(46, 66), Vector2(33, 20), 9.0, 9.5, [DRAB, DARK])
	_row(m, "forearm", -46.0, Vector2(4, 0), Vector2(16, 9), 4, Vector2(42, 60), Vector2(19, 13), 7.6, 12.0, [UMBER, DRAB])
	m.fur = 0.0
	m.cone("forearm", Vector3(0, 19, 4), Vector3(3, 27, 4), 3.6, 2.6, LEG, 2)
	m.spike("forearm", Vector3(2.4, 26, 4), Vector3(8, 33, 4), 1.6, CLAW, Vector3(0.4, 1.6, 0))


static func _row(m: Sculpt, part: String, deg: float, from: Vector2, to: Vector2, n: int, fall: Vector2, long: Vector2, wide: float, z: float, tones: Array) -> void:
	for i in range(n - 1, -1, -1):
		var t := i / float(n - 1)
		var a := deg_to_rad(lerpf(fall.x, fall.y, t))
		var at := from.lerp(to, t).rotated(-deg_to_rad(deg))
		var way := Vector2(-cos(a), sin(a)).rotated(-deg_to_rad(deg))
		var off := z - t * 1.4
		# Each lies with its lower edge standing over the next, like slates.
		_plume(m, part, Vector3(at.x, at.y, off), Vector3(way.x, way.y, 0.05), Vector3(-way.y * -0.42, way.x * -0.42, 1), lerpf(long.x, long.y, t), wide, 1.5, tones[i % tones.size()], 0.3)
		m.prims[-1]["vane"] = true
		m.prims[-2]["vane"] = true


# --- Bones -------------------------------------------------------------------

## The shared builder lays out spine and ribs. A bird's limbs are its own: one
## long shank instead of two bones, three toes, and next to nothing for an arm.
static func skull(m: Sculpt) -> void:
	var B := SkeletonModel.BONE
	var H := SkeletonModel.HOLLOW
	m.prims = m.prims.filter(func(p: Dictionary) -> bool: return not (m._group[p.part] in [&"arm", &"leg"]))
	# Braincase, low and hard up against the beak
	m.ball("head", Vector3(1, -7.5, 0), Vector3(14.5, 11, 10.4), B, 3)
	m.ball("head", Vector3(-10, -6, 0), Vector3(5, 9, 9.4), B, 2.5)
	m.cone("head", Vector3(10, -13, 0), Vector3(27, -13.5, 0), 6.0, 6.6, B, 4)
	# Shelf over the eye, bar under it, and the pillar the jaw hangs from
	m.strip("head", [Vector3(1, -13.0, 8.4), Vector3(11, -14.0, 10.6), Vector3(21, -12.4, 10.8), Vector3(28, -9.2, 9.0)], 1.8, 1.9, B, 2)
	m.strip("head", [Vector3(7, 4.6, 8.8), Vector3(17, 5.0, 8.8), Vector3(28, 4.0, 7.6)], 1.7, 2.2, B, 1.4)
	m.cone("head", Vector3(4, -4, 8.2), Vector3(9, 6.2, 8.4), 2.6, 2.2, B, 1.6)
	m.cone("head", Vector3(24, -9, 8.4), Vector3(25.5, 4, 8.0), 2.1, 1.9, B, 1.6)
	m.dent("head", Vector3(16, -5.5, 12), Vector3(7.4, 6.8, 9.5), 1.4, H)
	m.dent("head", Vector3(33, -3.6, 11.5), Vector3(5.4, 4.8, 6.5), 1.2, H, 16)
	# The beak: the same hatchet a finger thinner
	_loft(m, "head", [[31, -7.4, 12.6, 8.6, 0], [42, -7.6, 13.0, 8.8, 1], [54, -6.2, 12.8, 8.0, 6], [66, -3.0, 11.4, 6.8, 16], [75, 2.4, 9.0, 5.4, 36]], 20, B, 4, 2.4)
	m.strip("head", [Vector3(74, 2, 0), Vector3(80.6, 9.5, 0), Vector3(84.0, 17, 0), Vector3(84.9, 24, 0), Vector3(83.4, 29.5, 0)], 6.0, 0.8, B, 3)
	m.dent("head", Vector3(33, -3.6, 11.0), Vector3(5.0, 4.4, 5.5), 1.0, H, 16)
	m.dent("head", Vector3(41, -12.2, 9.4), Vector3(5.2, 1.9, 4.2), 1.0, H, 4)
	m.dent("head", Vector3(46, 8.8, 0), Vector3(26, 6.4, 6.2), 1.4, H)
	m.groove("head", [Vector3(48, -11, 8.6), Vector3(62, -7.4, 7.6), Vector3(74, 2, 5.6)], 0.6, 1.2)
	# Lower jaw: two deep planks that meet at the tip, a window in each
	m.strip("jaw", [Vector3(-2, 0.0, 7.6), Vector3(5, 2.0, 7.2), Vector3(18, 2.8, 6.4), Vector3(33, 2.6, 5.0), Vector3(46, 1.4, 3.0), Vector3(55, 0.0, 1.0)], 2.6, 1.8, B, 1.6)
	m.strip("jaw", [Vector3(5, 5.0, 6.4), Vector3(18, 6.0, 5.4), Vector3(33, 5.4, 4.0), Vector3(46, 3.2, 2.2)], 2.0, 1.6, B, 2.6)
	m.dent("jaw", Vector3(12, 3.8, 8), Vector3(4.4, 1.6, 4), 0.8, H)
	# Hips: long blades along the back, the thigh bone held level inside the body
	m.ball("pelvis", Vector3(8, -8, 8), Vector3(32, 8, 2.4), B, 1.6, 4, 6)
	m.cone("pelvis", Vector3(6, -3, 9), Vector3(-32, 9, 6), 2.8, 1.6, B, 2.5)
	for i in 6:
		SkeletonModel._vertebra(m, "pelvis", -3.0 - i * 5.6, -11.0 + i * 1.0, 0.75 - i * 0.03, 0.5)
	m.cone("pelvis", Vector3(20, 0, 11), Vector3(42, 10, 17), 3.8, 3.4, B, 1.5)
	m.ball("pelvis", Vector3(42, 11, 18), Vector3(5, 4.6, 4.6), B, 1.5)
	# Drumstick bone with its splint, then the shank and its three pulleys
	m.ball("thigh", Vector3(1, 3, 0), Vector3(6.4, 4.6, 6.2), B, 2)
	m.cone("thigh", Vector3(5, 2, 0), Vector3(3, 20, 0), 3.4, 2.6, B, 2)
	m.cone("thigh", Vector3(1, 4, 0), Vector3(-0.5, 44, 0), 4.6, 3.6, B, 2)
	m.cone("thigh", Vector3(-0.5, 44, 0), Vector3(0, 80, 0), 3.6, 4.0, B, 2)
	m.cone("thigh", Vector3(-2.5, 4, 5.4), Vector3(-1.5, 52, 3.4), 1.7, 0.9, B, 0.8)
	m.ball("thigh", Vector3(0.5, 81, 0), Vector3(5.8, 4.2, 6.0), B, 2)
	m.groove("thigh", [Vector3(5, 86, 0), Vector3(6.4, 79, 0)], 1.2, 1.4)
	m.ball("shin", Vector3(0, 4, 0), Vector3(5.6, 3.4, 6.2), B, 2)
	m.cone("shin", Vector3(-4.6, 3, 0), Vector3(-3.6, 20, 0), 3.0, 1.8, B, 2)
	m.cone("shin", Vector3(0, 4, 0), Vector3(0, 44, 0), 4.6, 3.8, B, 2)
	m.cone("shin", Vector3(0, 44, 0), Vector3(0.5, 82, 0), 3.8, 4.4, B, 2)
	m.groove("shin", [Vector3(5.2, 12, 0), Vector3(4.4, 44, 0), Vector3(5, 78, 0)], 0.9, 1.6)
	for toe: Array in [[0.0, 43.0, 1.04, 0.0], [-31.0, 31.0, 0.98, 4.5], [32.0, 35.0, 0.93, 0.0]]:
		var way := Vector2(cos(deg_to_rad(toe[0])), sin(deg_to_rad(toe[0])))
		var root := 5.4 * signf(toe[0])
		m.ball("shin", Vector3(2.5, 87, root), Vector3(4.2, 4.6, 2.9), B, 1.4)
		var at := func(d: float, h: float) -> Vector3: return _floor(3.0 + way.x * d, h, root + way.y * d)
		var n: float = toe[1]
		var up: float = toe[3]
		var hs := [9.0, 7.0, 6.0 + up * 0.5, 5.2 + up]
		var ds := [2.0, n * 0.34, n * 0.66, n - 4.0]
		for k in 3:
			m.cone("shin", at.call(ds[k] + 0.8, hs[k]), at.call(ds[k + 1] - 0.8, hs[k + 1]), 2.3 - k * 0.2, 1.7 - k * 0.15, B, 0.5)
			m.ball("shin", at.call(ds[k + 1], hs[k + 1]), Vector3(2.5, 2.3, 2.5) * (1.0 - k * 0.1), B, 0.6)
	m.cone("shin", _floor(-3, 17, -4), _floor(-12, 11.8, -6.4), 1.8, 1.4, B, 0.8)
	# Wing: a twig of an arm with a hook on it
	m.cone("upper_arm", Vector3(0, 2, 3), Vector3(0, 23, 4.5), 2.5, 1.9, B, 1.2)
	m.ball("upper_arm", Vector3(0, 1.5, 3), Vector3(3.6, 2.8, 3.2), B, 1.4)
	m.cone("forearm", Vector3(-1.8, 1, 5), Vector3(-1.0, 18, 4), 1.7, 1.4, B, 0.8)
	m.cone("forearm", Vector3(1.8, 1, 5), Vector3(1.0, 18, 4), 1.2, 1.1, B, 0.8)
	m.cone("forearm", Vector3(0, 19, 4), Vector3(2.4, 26, 4), 1.9, 1.3, B, 0.8)
