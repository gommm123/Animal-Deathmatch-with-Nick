class_name Sculpt
extends RefCounted
## Clay. An animal is described as soft volumes hung on its body parts, in the
## same side-view centimetres as its spec: x forward, y down, z to its right.
## Volumes can be added, carved away or only painted. bake() melts them into a
## single watertight skin and works out how each point follows the skeleton;
## bake_coat() then combs hair out of that skin, stroke by stroke.
##
## On trunk and head parts anything off the midline is mirrored by itself; on
## limbs +z is always outward.

const CELL := 0.016
## Faces carry the detail, so the head is cut from a much finer grid.
const HEAD_CELL := 0.0085
const BLOCK := 4
const KEEP := Color(0, 0, 0, 0)
const HEAD_PARTS := [&"head", &"jaw"]
const BLEND := 0.09

enum { SOLID, CARVE, LATE, STAIN }
enum { WHOLE, BODY, HEAD }

## {part, kind, op, a, b, ra, rb | c, r, inv, color, k, fur}
var prims: Array[Dictionary] = []
## Teeth, claws, horn: [{part, a, m, b, r, color, blunt}]
var spikes: Array[Dictionary] = []
## [{at, r, look, iris, slit, side}]
var eyes: Array[Dictionary] = []

## Hair length in cm given to the volumes that follow; 0 is bare skin.
var fur := 0.0
## Late volumes are added after the carving: tongues and gums inside a mouth.
var late := false
## Bones: every part keeps to itself and moves stiffly with its body.
var rigid := false
## Hair on the head is combed away from this point (head-local cm).
var nose := Vector3(80, 0, 0)

## How far head and trunk overlap where they meet, in metres. More than a cell, or the
## join shows gaps.
var overlap := 0.022

var _folds: Array = []
var _spec: AnimalSpec
var _pose := {}
var _near := {}
var _group := {}
var _inv := {}


## `gape` is how far the mouth hangs open while it is being modelled, so cheeks
## and lips are sculpted stretched instead of being two planks on a hinge.
func _init(spec: AnimalSpec, gape := 0.0) -> void:
	_spec = spec
	_pose = spec.rest_pose_3d()
	var jaw: Transform3D = _pose[&"jaw"]
	jaw.basis = jaw.basis * Basis(Vector3.RIGHT, -deg_to_rad(gape))
	_pose[&"jaw"] = jaw
	for p in spec.parts:
		_group[p.id] = p.group
		_inv[p.id] = (_pose[p.id] as Transform3D).affine_inverse()


## Where each bone was while the skin was modelled.
func bind_pose(id: StringName) -> Transform3D:
	if _pose.has(id):
		return _pose[id]
	var p := _spec.find_part(owner_of(id))
	return (_pose[p.id] as Transform3D) * Transform3D(Basis.IDENTITY, p.ankle())


## Bones a skin may use: every body part, then the hands and feet that are part
## of a limb until something breaks them.
func bone_names() -> Array[StringName]:
	var out: Array[StringName] = []
	for p in _spec.parts:
		out.append(p.id)
	for p in _spec.parts:
		if p.end_id() != &"":
			out.append(p.end_id())
	return out


## The body part a bone belongs to.
func owner_of(bone: StringName) -> StringName:
	for p in _spec.parts:
		if p.id == bone or p.end_id() == bone:
			return p.id
	return bone


## Tapered capsule. `k` is how softly it melts into its neighbours (cm).
func cone(part: String, a: Vector3, b: Vector3, ra: float, rb: float, color: Color, k := 5.0) -> void:
	_cone(LATE if late else SOLID, part, a, b, ra, rb, color, k)


## Ellipsoid: radii are (forward, up, sideways), then nose-down pitch and
## outward yaw/roll in degrees.
func ball(part: String, c: Vector3, r: Vector3, color: Color, k := 5.0, pitch := 0.0, yaw := 0.0, roll := 0.0) -> void:
	_ball(LATE if late else SOLID, part, c, r, color, k, pitch, yaw, roll)


## A run of cones through several points: lips, folds, tendons.
func strip(part: String, pts: Array, ra: float, rb: float, color: Color, k := 2.0) -> void:
	var n := pts.size() - 1
	for i in n:
		cone(part, pts[i], pts[i + 1], lerpf(ra, rb, float(i) / n), lerpf(ra, rb, (i + 1.0) / n), color, k)


## Carve a hollow. Leave the colour out to keep what is there.
func dent(part: String, c: Vector3, r: Vector3, k := 3.0, color := KEEP, pitch := 0.0, yaw := 0.0, roll := 0.0) -> void:
	_ball(CARVE, part, c, r, color, k, pitch, yaw, roll)


## Carve a groove through several points: wrinkles, muscle partings.
func groove(part: String, pts: Array, r: float, k := 3.0, color := KEEP) -> void:
	for i in pts.size() - 1:
		_cone(CARVE, part, pts[i], pts[i + 1], r, r, color, k)


## Paint only. Alpha is strength, `soft` the feathered edge (cm), and
## `hair` replaces the hair length there unless negative.
func stain(part: String, c: Vector3, r: Vector3, color: Color, soft := 8.0, hair := -1.0, pitch := 0.0) -> void:
	var keep := fur
	fur = hair
	_ball(STAIN, part, c, r, color, soft, pitch, 0.0, 0.0)
	fur = keep


## Hard and not melted in: teeth, claws. `blunt` 0 is a point, 1 a chisel.
func spike(part: String, base: Vector3, tip: Vector3, r: float, color: Color, bend := Vector3.ZERO, blunt := 0.0) -> void:
	for side in _sides(part, absf(base.z) > 0.01):
		var m: float = side[1]
		spikes.append({"part": StringName(side[0]), "a": _world(side[0], base, m), "m": _world(side[0], base.lerp(tip, 0.5) + bend, m), "b": _world(side[0], tip, m), "r": r * 0.01, "color": color, "blunt": blunt})


## Wrinkles: a sharp crease, or a raised fold, laid along the finished surface
## near these points, so nobody has to guess where the skin ended up.
func crease(part: String, pts: Array, r := 0.8, k := 1.4) -> void:
	_folds.append([part, pts, r, k, KEEP, true])


func fold(part: String, pts: Array, r: float, color: Color, k := 1.6) -> void:
	_folds.append([part, pts, r, k, color, false])


func _lay_folds() -> void:
	for f: Array in _folds:
		var part: String = f[0]
		var pts: Array = f[1]
		var probe := StringName(_sides(part, false)[0][0])
		var on := []
		var near := []
		for i in prims.size():
			if prims[i].part == probe or _near[probe].has(prims[i].part):
				near.append(i)
		for i in pts.size() - 1:
			for s in 4 if i == pts.size() - 2 else 3:
				var x := _world(probe, (pts[i] as Vector3).lerp(pts[i + 1], s / 3.0), 1.0)
				var n := Vector3.UP
				for step in 5:
					n = _slope(x, near)
					x -= n * clampf(_field(x, near), -0.03, 0.03)
				x += n * float(f[2]) * 0.01 * (0.25 if f[5] else -0.35)
				var back: Vector3 = _inv[probe] * x * 100.0
				on.append(Vector3(-back.z, -back.y, back.x))
		for i in on.size() - 1:
			# Thin at both ends, like a pen line.
			var a := sin(PI * (0.12 + 0.76 * i / (on.size() - 1.0)))
			var b := sin(PI * (0.12 + 0.76 * (i + 1.0) / (on.size() - 1.0)))
			_cone(CARVE if f[5] else SOLID, part, on[i], on[i + 1], float(f[2]) * a, float(f[2]) * b, f[4], f[3])


func _slope(x: Vector3, list: Array, half := WHOLE) -> Vector3:
	const E := 0.005
	var n := Vector3.ZERO
	for t: Vector3 in [Vector3(1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, 1, 1)]:
		n += t * _field(x + t * E, list, half)
	return n.normalized()


func eye(at: Vector3, r: float, look: Vector3, iris: Color, slit := 0.0) -> void:
	for m: float in [1.0, -1.0]:
		eyes.append({"at": Vector3(at.z * m, -at.y, -at.x) * 0.01, "r": r * 0.01, "look": Vector3(look.z * m, -look.y, -look.x).normalized(), "iris": iris, "slit": slit, "side": m})


## Lids: a hood of skin closed over the eyeball, slit open along a slant that
## bears down toward the nose. `open` is the gap as a share of the eye.
func lids(at: Vector3, r: float, look: Vector3, color: Color, rim: Color, tilt := 18.0, open := 0.52) -> void:
	var d := look.normalized()
	var yaw := rad_to_deg(atan2(d.z, d.x))
	ball("head", at + d * r * 0.10, Vector3.ONE * r * 1.24, color, 2.2)
	dent("head", at + d * r * 1.05, Vector3(r * 1.15, r * open, r * 1.02), 0.9, rim, 0.0, yaw, -tilt)


func _cone(op: int, part: String, a: Vector3, b: Vector3, ra: float, rb: float, color: Color, k: float) -> void:
	for side in _sides(part, absf(a.z) > 0.01 or absf(b.z) > 0.01):
		prims.append({"part": StringName(side[0]), "kind": 0, "op": op, "a": _world(side[0], a, side[1]), "b": _world(side[0], b, side[1]), "ra": ra * 0.01, "rb": rb * 0.01, "color": color, "k": k * 0.01, "fur": fur})


func _ball(op: int, part: String, c: Vector3, r: Vector3, color: Color, k: float, pitch: float, yaw: float, roll: float) -> void:
	for side in _sides(part, absf(c.z) > 0.01):
		var m: float = side[1]
		var basis: Basis = (_pose[StringName(side[0])] as Transform3D).basis * Basis(Vector3.UP, -deg_to_rad(yaw) * m) * Basis(Vector3.RIGHT, -deg_to_rad(pitch)) * Basis(Vector3.BACK, -deg_to_rad(roll) * m)
		prims.append({"part": StringName(side[0]), "kind": 1, "op": op, "c": _world(side[0], c, m), "r": Vector3(r.z, r.y, r.x) * 0.01, "inv": basis.inverse(), "color": color, "k": k * 0.01, "fur": fur})


func _sides(part: String, off_centre: bool) -> Array:
	if _pose.has(StringName(part)):
		return [[part, 1.0], [part, -1.0]] if off_centre else [[part, 1.0]]
	return [[part + "_r", 1.0], [part + "_l", -1.0]]


func _world(part: String, p: Vector3, m: float) -> Vector3:
	return (_pose[StringName(part)] as Transform3D) * (Vector3(p.z * m, -p.y, -p.x) * 0.01)


# --- Distance field ----------------------------------------------------------

static func _dist(p: Dictionary, x: Vector3) -> float:
	if p.kind == 0:
		var ab: Vector3 = p.b - p.a
		var t := clampf((x - p.a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		return x.distance_to(p.a + ab * t) - lerpf(p.ra, p.rb, t)
	var q: Vector3 = p.inv * (x - p.c)
	var r: Vector3 = p.r
	var k0 := (q / r).length()
	if k0 < 0.001:
		return -minf(r.x, minf(r.y, r.z))
	return k0 * (k0 - 1.0) / (q / (r * r)).length()


static func _smin(a: float, b: float, k: float) -> float:
	if k <= 0.0005:
		return minf(a, b)
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


func _link(a: StringName, b: StringName, k: float) -> void:
	_near[a][b] = k
	_near[b][a] = k


func _build_neighbours() -> void:
	for p in _spec.parts:
		_near[p.id] = {p.id: 0.0}
	if rigid:
		return
	for p in _spec.parts:
		if p.parent != &"":
			_link(p.id, p.parent, 0.045 if p.id == &"jaw" else BLEND)
	# Shoulder muscles run into the neck, and throat skin into the chin.
	for p in _spec.parts:
		if p.group == &"arm" and p.parent == &"chest":
			_link(p.id, &"neck", BLEND)
	_link(&"jaw", &"neck", 0.07)


## Which parts share skin: part -> {neighbour: blend}.
func links() -> Dictionary:
	if _near.is_empty():
		_build_neighbours()
	return _near


## Solid volume at a point: soft between connected parts, hard between others,
## so legs never web together. Then whatever was carved, then late additions.
## Asked for BODY or HEAD it answers for that half alone, as if the other were
## only there to blend into: a chin resting on a chest leaves both intact.
func _field(x: Vector3, list: Array, half := WHOLE) -> float:
	var by_part := {}
	var cut := []
	var extra := INF
	for i: int in list:
		var p := prims[i]
		var op: int = p.op
		if op == STAIN or (op != SOLID and _foreign(p.part, half)):
			continue
		var d := _dist(p, x)
		if op == SOLID:
			by_part[p.part] = _smin(by_part[p.part], d, p.k) if by_part.has(p.part) else d
		elif op == CARVE:
			if d < 0.12:
				cut.append(d)
				cut.append(p.k)
		else:
			extra = _smin(extra, d, p.k) if extra != INF else d
	var best := INF
	for a: StringName in by_part:
		if _foreign(a, half):
			continue
		var d: float = by_part[a]
		var links: Dictionary = _near[a]
		for b: StringName in by_part:
			if a != b and links.has(b):
				d = _smin(d, by_part[b], links[b])
		best = minf(best, d)
	if best == INF:
		return 1.0
	for i in range(0, cut.size(), 2):
		best = -_smin(-best, cut[i], cut[i + 1])
	return _smin(best, extra, 0.008) if extra != INF else best


static func _foreign(part: StringName, half: int) -> bool:
	return half != WHOLE and HEAD_PARTS.has(part) != (half == HEAD)


# --- Baking ------------------------------------------------------------------

## Head and trunk are cut from the same solid at two resolutions and overlap by
## a finger's width, so the join does not show.
func bake(cell := CELL, head_cell := HEAD_CELL) -> BakedModel:
	_build_neighbours()
	fur = 0.0
	_lay_folds()
	var out := _bake_volume(cell, false)
	var head := _bake_volume(head_cell, true)
	var base := out.vertices.size()
	out.vertices.append_array(head.vertices)
	out.normals.append_array(head.normals)
	out.colors.append_array(head.colors)
	out.uvs.append_array(head.uvs)
	out.uv2s.append_array(head.uv2s)
	out.custom0.append_array(head.custom0)
	out.custom1.append_array(head.custom1)
	out.bone_ids.append_array(head.bone_ids)
	out.weights.append_array(head.weights)
	for i in head.indices:
		out.indices.append(base + i)
	_unpick(out)
	return out


## Cuts skin that joined two limbs merely because they touched while modelled.
func _unpick(out: BakedModel) -> void:
	var keep := PackedInt32Array()
	for t in range(0, out.indices.size(), 3):
		var a := owner_of(out.bones[out.bone_ids[out.indices[t] * 4]])
		var b := owner_of(out.bones[out.bone_ids[out.indices[t + 1] * 4]])
		var c := owner_of(out.bones[out.bone_ids[out.indices[t + 2] * 4]])
		if _near[a].has(b) and _near[b].has(c) and _near[c].has(a):
			keep.append_array([out.indices[t], out.indices[t + 1], out.indices[t + 2]])
	out.indices = keep


## Runs work(i) for i in 0..n-1 on a couple of threads.
static func _spread(work: Callable, n: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, n, 3))


func _bake_volume(cell: float, head: bool) -> BakedModel:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in prims:
		if p.op == STAIN or p.op == CARVE or (HEAD_PARTS.has(p.part) != head):
			continue
		var reach: float = maxf(p.ra, p.rb) if p.kind == 0 else (p.r as Vector3)[(p.r as Vector3).max_axis_index()]
		for c: Vector3 in ([p.a, p.b] if p.kind == 0 else [p.c]):
			lo = lo.min(c - Vector3.ONE * (reach + 0.08))
			hi = hi.max(c + Vector3.ONE * (reach + 0.08))
	var n := Vector3i(((hi - lo) / (cell * BLOCK)).ceil())
	var size := n * BLOCK + Vector3i.ONE
	var field := PackedFloat32Array()
	field.resize(size.x * size.y * size.z)
	field.fill(1.0)
	var sx := size.x
	var sxy := size.x * size.y
	var half := cell * BLOCK * 0.5
	var radius := half * 1.75
	var layers := []
	layers.resize(n.z)
	var half_of := HEAD if head else BODY
	_spread(func(bz: int) -> void:
		var found := []
		for by in n.y:
			# Only volumes that reach this row of blocks are worth asking about.
			var row := lo + (Vector3(0, by, bz) * 2.0 + Vector3.ONE) * half
			var close: Array[int] = []
			for i in prims.size():
				var p := prims[i]
				var c: Vector3 = (p.a + p.b) * 0.5 if p.kind == 0 else p.c
				var reach: float = maxf(p.ra, p.rb) + p.a.distance_to(p.b) * 0.5 if p.kind == 0 else (p.r as Vector3)[(p.r as Vector3).max_axis_index()]
				if Vector2(c.y - row.y, c.z - row.z).length() < reach + radius + 0.13:
					close.append(i)
			if close.is_empty():
				continue
			for bx in n.x:
				var mid := lo + (Vector3(bx, by, bz) * 2.0 + Vector3.ONE) * half
				var list: Array = []
				var mine := false
				for i in close:
					if _dist(prims[i], mid) < radius + 0.13:
						list.append(i)
						mine = mine or HEAD_PARTS.has(prims[i].part) == head
				if not mine:
					continue
				var d := _field(mid, list, half_of)
				if d > radius * 1.25:
					continue
				var values := PackedFloat32Array()
				if d > -radius * 1.6:
					for z in BLOCK + 1:
						for y in BLOCK + 1:
							for x in BLOCK + 1:
								values.append(_field(lo + Vector3(bx * BLOCK + x, by * BLOCK + y, bz * BLOCK + z) * cell, list, half_of))
				found.append([Vector3i(bx, by, bz), list, values])
		layers[bz] = found
	, n.z)
	var active: Array = []
	for found: Array in layers:
		for blk: Array in found:
			var o: Vector3i = blk[0] * BLOCK
			var values: PackedFloat32Array = blk[2]
			var i := 0
			for z in BLOCK + 1:
				for y in BLOCK + 1:
					for x in BLOCK + 1:
						field[(o.x + x) + (o.y + y) * sx + (o.z + z) * sxy] = values[i] if not values.is_empty() else -1.0
						i += 1
			if not values.is_empty():
				active.append(blk)
	return _surface(field, size, lo, active, cell, head)


func _belongs(x: Vector3, list: Array, head: bool) -> bool:
	var near := _nearest_parts(x, list)
	var ours := INF
	var main: StringName = &""
	for id: StringName in near:
		if HEAD_PARTS.has(id) == head and near[id] < ours:
			ours = near[id]
			main = id
	# Only parts that share skin with this one can claim the point from it.
	for id: StringName in near:
		if HEAD_PARTS.has(id) != head and _near[main].has(id) and near[id] < ours - overlap:
			return false
	return true


func _nearest_parts(x: Vector3, list: Array) -> Dictionary:
	var per := {}
	for i: int in list:
		var p := prims[i]
		if p.op == SOLID or p.op == LATE:
			per[p.part] = minf(per.get(p.part, INF), _dist(p, x))
	return per


## Surface nets: one vertex per crossed cell, placed where the skin passes.
func _surface(field: PackedFloat32Array, size: Vector3i, lo: Vector3, active: Array, cell: float, head: bool) -> BakedModel:
	var out := BakedModel.new()
	out.bones = bone_names()
	var sx := size.x
	var sxy := size.x * size.y
	var index := {}
	var corner: Array[int] = [0, 1, sx, sx + 1, sxy, sxy + 1, sxy + sx, sxy + sx + 1]
	var offs: Array[Vector3] = [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
	var edges: Array = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	var verts := PackedVector3Array()
	var lists: Array = []
	for blk: Array in active:
		var o: Vector3i = blk[0] * BLOCK
		for z in BLOCK:
			for y in BLOCK:
				for x in BLOCK:
					var c := o + Vector3i(x, y, z)
					var id := c.x + c.y * sx + c.z * sxy
					var mask := 0
					for k in 8:
						if field[id + corner[k]] < 0.0:
							mask |= 1 << k
					if mask == 0 or mask == 255:
						continue
					var sum := Vector3.ZERO
					var cnt := 0
					for e: Array in edges:
						var a := field[id + corner[e[0]]]
						var b := field[id + corner[e[1]]]
						if (a < 0.0) != (b < 0.0):
							sum += offs[e[0]].lerp(offs[e[1]], a / (a - b))
							cnt += 1
					var at := lo + (Vector3(c) + sum / cnt) * cell
					if not _belongs(at, blk[1], head):
						continue
					index[id] = verts.size()
					verts.append(at)
					lists.append(blk[1])
	var tris := PackedInt32Array()
	for id: int in index:
		for axis in 3:
			var step: int = [1, sx, sxy][axis]
			var u: int = [sx, sxy, 1][axis]
			var v: int = [sxy, 1, sx][axis]
			var a := field[id] < 0.0
			var b := field[id + step] < 0.0
			if a == b or not (index.has(id - u) and index.has(id - v) and index.has(id - u - v)):
				continue
			var q0: int = index[id]
			var q1: int = index[id - u]
			var q2: int = index[id - u - v]
			var q3: int = index[id - v]
			if a:
				tris.append_array([q0, q2, q1, q0, q3, q2])
			else:
				tris.append_array([q0, q1, q2, q0, q2, q3])
	out.indices = tris
	out.vertices = verts
	_dress(out, lists, HEAD if head else BODY)
	return out


func _dress(out: BakedModel, lists: Array, half: int) -> void:
	const CHUNK := 500
	var n := ceili(float(out.vertices.size()) / CHUNK)
	var done := []
	done.resize(n)
	var bone_of := {}
	for i in out.bones.size():
		bone_of[out.bones[i]] = i
	var verts := out.vertices
	_spread(func(c: int) -> void:
		var part := BakedModel.new()
		for i in range(c * CHUNK, mini((c + 1) * CHUNK, verts.size())):
			_dress_point(part, verts[i], lists[i], bone_of, half)
		done[c] = part
	, n)
	for part: BakedModel in done:
		out.normals.append_array(part.normals)
		out.colors.append_array(part.colors)
		out.uvs.append_array(part.uvs)
		out.uv2s.append_array(part.uv2s)
		out.custom0.append_array(part.custom0)
		out.custom1.append_array(part.custom1)
		out.bone_ids.append_array(part.bone_ids)
		out.weights.append_array(part.weights)


func _dress_point(out: BakedModel, x: Vector3, all: Array, bone_of: Dictionary, half: int) -> void:
	var per := _nearest_parts(x, all)
	var main: StringName = &""
	for id: StringName in per:
		if not _foreign(id, half) and (main == &"" or per[id] < per[main]):
			main = id
	# Colour, hair and bones come only from parts this skin really belongs to.
	var list := all.filter(func(i: int) -> bool: return _near[main].has(prims[i].part))
	var nrm := _slope(x, all, half)
	# How boxed in is this point? Folds, sockets and partings fill with ink.
	var cavity := 0.0
	for s: Array in [[0.012, 0.5], [0.035, 0.6], [0.09, 0.45]]:
		cavity += clampf(1.0 - _field(x + nrm * float(s[0]), all, half) / float(s[0]), 0.0, 1.0) * float(s[1])
	var tone := Color(0, 0, 0, 0)
	var hair := 0.0
	var total := 0.0
	var nearest := INF
	var on_late := false
	for k: int in list:
		on_late = on_late or (prims[k].op == LATE and _dist(prims[k], x) < 0.005)
	for k: int in list:
		var p := prims[k]
		if p.op == LATE or (p.op == SOLID and not on_late):
			nearest = minf(nearest, _dist(p, x))
	for k: int in list:
		var p := prims[k]
		if p.op != SOLID and p.op != LATE:
			continue
		var d := _dist(p, x)
		if on_late and p.op == SOLID:
			continue
		var w := exp(-(d - nearest) * 130.0)
		tone += p.color * w
		hair += float(p.fur) * w
		total += w
	tone /= total
	hair /= total
	for k: int in list:
		var p := prims[k]
		if p.op == CARVE and p.color.a > 0.0:
			var w := smoothstep(0.016, 0.003, _dist(p, x))
			# Late volumes sit inside the hollow and keep their own colour.
			for j: int in list:
				if prims[j].op == LATE:
					w *= smoothstep(0.0, 0.006, _dist(prims[j], x))
			tone = tone.lerp(Color(p.color, 1.0), w * p.color.a)
			hair *= 1.0 - w
		elif p.op == STAIN:
			var w := smoothstep(p.k, -p.k, _dist(p, x))
			tone = tone.lerp(Color(p.color, 1.0), w * p.color.a)
			if p.fur >= 0.0:
				hair = lerpf(hair, p.fur, w)
	var picks: Array = []
	for id: StringName in per:
		if _near[main].has(id):
			picks.append([exp(-(per[id] - per[main]) * 26.0), bone_of[id], id])
	for k: Array in picks.duplicate(): # Past the wrist or ankle, the hand or foot takes over.
		var ps := _spec.find_part(k[2])
		if ps.end_id() == &"":
			continue
		var low := ps.past_ankle((_inv[k[2]] as Transform3D) * x)
		var share := smoothstep(-0.035, 0.035, low) if not rigid else float(low > 0.0)
		picks.append([k[0] * share, bone_of[ps.end_id()], k[2]])
		k[0] *= 1.0 - share
	picks.sort_custom(func(l: Array, r: Array) -> bool: return l[0] > r[0])
	var ws := 0.0
	for j in mini(4, picks.size()):
		ws += picks[j][0]
	var flow := Vector3.ZERO
	for j in 4:
		out.bone_ids.append(picks[j][1] if j < picks.size() else 0)
		out.weights.append(picks[j][0] / ws if j < picks.size() else 0.0)
		if j < picks.size():
			flow += _comb(picks[j][2], x) * (picks[j][0] / ws)
	flow += Vector3(sin(x.y * 9.0 + x.z * 5.0), sin(x.z * 8.0 + x.x * 4.0), sin(x.x * 9.0 + x.y * 6.0)) * 0.22
	flow = flow.slide(nrm)
	flow = flow.normalized() if flow.length() > 0.02 else nrm.cross(Vector3.RIGHT).normalized()
	out.normals.append(nrm)
	# Alpha fades painted markings out where one part hands over to the next.
	var second := INF
	for id: StringName in per:
		if id != main and _near[main].has(id):
			second = minf(second, per[id])
	tone.a = smoothstep(0.0, 0.05, second - per[main])
	out.colors.append(tone)
	var local: Vector3 = (_inv[main] as Transform3D) * x
	var kind := 0.0
	var along := -x.z
	match _group[main]:
		&"arm", &"leg":
			kind = 1.0
			along = -local.y
		&"head", &"jaw":
			kind = 2.0
			along = -local.z
		&"tail":
			kind = 3.0
	out.uvs.append(Vector2(along, nrm.y))
	out.uv2s.append(Vector2(kind, absf(nrm.x)))
	out.custom0.append_array([x.x, x.y, x.z, clampf(cavity, 0.0, 1.0)])
	out.custom1.append_array([flow.x, flow.y, flow.z, float(bone_of[main]) if rigid else hair])


## Which way the hair lies on a body part.
func _comb(id: StringName, x: Vector3) -> Vector3:
	var b: Basis = (_pose[id] as Transform3D).basis
	match _group[id]:
		&"arm", &"leg":
			return (-b.y + b.z * 0.35).normalized()
		&"head":
			return (x - (_pose[&"head"] as Transform3D) * (Vector3(nose.z, -nose.y, -nose.x) * 0.01)).normalized()
		&"jaw":
			return (b.z + Vector3.DOWN * 0.5).normalized()
		&"neck":
			return (b.z + Vector3.DOWN * 0.7).normalized()
	return (b.z + Vector3.DOWN * 0.45).normalized()


## Hair: camera-facing strokes that taper to a point. Every stroke stores its
## centre line; the shader gives it width. Order is random, so drawing only the
## first part of the list thins the coat evenly.
func bake_coat(skin: BakedModel, limit := 26000) -> BakedModel:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := BakedModel.new()
	out.bones = skin.bones
	var sums := PackedFloat32Array()
	var want := 0.0
	for t in skin.indices.size() / 3:
		var a := skin.indices[t * 3]
		var hair := skin.custom1[a * 4 + 3]
		if hair > 1.2:
			var p := skin.vertices[a]
			var area := (skin.vertices[skin.indices[t * 3 + 1]] - p).cross(skin.vertices[skin.indices[t * 3 + 2]] - p).length() * 0.5
			want += area / (_stroke_width(hair) * hair * 0.01 * 0.42)
		sums.append(want)
	if want <= 1.0:
		return out
	for s in mini(int(want), limit):
		var t := sums.bsearch(rng.randf() * want)
		t = mini(t, sums.size() - 1)
		var a := skin.indices[t * 3]
		var u := rng.randf()
		var v := rng.randf() * (1.0 - u)
		var root := skin.vertices[a] * (1.0 - u - v) + skin.vertices[skin.indices[t * 3 + 1]] * u + skin.vertices[skin.indices[t * 3 + 2]] * v
		var n := skin.normals[a]
		var flow := Vector3(skin.custom1[a * 4], skin.custom1[a * 4 + 1], skin.custom1[a * 4 + 2])
		flow = (flow + n.cross(flow) * rng.randfn(0.0, 0.24)).normalized()
		var hair := skin.custom1[a * 4 + 3] * 0.01 * rng.randf_range(0.65, 1.3)
		var lift := rng.randf_range(0.22, 0.62)
		var d0 := (flow + n * lift).normalized()
		var d1 := (flow + n * lift * 0.35 + Vector3.DOWN * 0.22).normalized()
		var d2 := (flow - n * 0.08 + Vector3.DOWN * 0.5).normalized()
		var pts := [root - n * 0.006, root + d0 * hair * 0.38, root + d0 * hair * 0.38 + d1 * hair * 0.34, root + d0 * hair * 0.38 + d1 * hair * 0.34 + d2 * hair * 0.30]
		var dirs := [d0, d0, d1, d2]
		var width := _stroke_width(hair * 100.0)
		var seed_value := rng.randf()
		var first := out.vertices.size()
		for ring in 4:
			for side: float in ([-1.0, 1.0] if ring < 3 else [0.0]):
				out.vertices.append(pts[ring])
				out.normals.append(n)
				out.tangents.append_array([dirs[ring].x, dirs[ring].y, dirs[ring].z, 1.0])
				out.colors.append(skin.colors[a])
				out.uvs.append(Vector2(side, ring / 3.0))
				out.uv2s.append(Vector2(width * [1.0, 0.9, 0.55, 0.0][ring], seed_value))
				out.custom0.append_array([skin.uvs[a].x, skin.uvs[a].y, skin.uv2s[a].x, skin.uv2s[a].y])
				out.custom1.append_array([skin.custom0[a * 4 + 3], root.x, root.y, root.z])
				for j in 4:
					out.bone_ids.append(skin.bone_ids[a * 4 + j])
					out.weights.append(skin.weights[a * 4 + j])
		for ring in 2:
			var i := first + ring * 2
			out.indices.append_array([i, i + 2, i + 1, i + 1, i + 2, i + 3])
		out.indices.append_array([first + 4, first + 6, first + 5])
	return out


static func _stroke_width(hair: float) -> float:
	return clampf(hair * 0.060, 0.20, 0.80) * 0.01


## Teeth and claws as one hard-edged mesh, each tied to a single bone.
func bake_spikes() -> BakedModel:
	var out := BakedModel.new()
	out.bones = bone_names()
	const SEG := 8
	const RINGS := 7
	for s in spikes:
		var bone := out.bones.find(s.part)
		var holder := _spec.find_part(s.part)
		if holder.end_id() != &"" and holder.past_ankle((_inv[s.part] as Transform3D) * (s.a as Vector3)) > 0.0:
			bone = out.bones.find(holder.end_id())
		var a: Vector3 = s.a
		var b: Vector3 = s.b
		var m: Vector3 = (s.m as Vector3) * 2.0 - (a + b) * 0.5
		var axis := (b - a).normalized()
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := axis.cross(u)
		var first := out.vertices.size()
		for ring in RINGS:
			var t := ring / float(RINGS)
			var at := a.lerp(m, t).lerp(m.lerp(b, t), t) - axis * float(s.r) * (0.6 if ring == 0 else 0.0)
			var thick := lerpf(sqrt(1.0 - t) * (1.0 - t * 0.25), 1.0 - pow(t, 5.0) * 0.4, s.blunt)
			# Stained and dark where it leaves the gum, worn pale at the point.
			var tone: Color = (s.color as Color).darkened(0.62 * (1.0 - smoothstep(0.0, 0.5, t)))
			for k in SEG:
				var dir := u * cos(TAU * k / SEG) + v * sin(TAU * k / SEG)
				_push(out, at + dir * float(s.r) * thick, dir, tone, bone, axis)
		_push(out, b, axis, (s.color as Color).lightened(0.12), bone, axis)
		for ring in RINGS - 1:
			for k in SEG:
				var i0 := first + ring * SEG + k
				var i1 := first + ring * SEG + (k + 1) % SEG
				out.indices.append_array([i0, i0 + SEG, i1, i1, i0 + SEG, i1 + SEG])
		var top := first + RINGS * SEG
		for k in SEG:
			out.indices.append_array([top - SEG + k, top, top - SEG + (k + 1) % SEG])
	return out


static func _push(out: BakedModel, p: Vector3, n: Vector3, c: Color, bone: int, axis: Vector3) -> void:
	out.vertices.append(p)
	out.normals.append(n)
	out.colors.append(c)
	out.uvs.append(Vector2.ZERO)
	out.uv2s.append(Vector2(9, 0))
	out.custom0.append_array([p.x, p.y, p.z, 0.0])
	out.custom1.append_array([axis.x, axis.y, axis.z, 0.0])
	out.bone_ids.append_array([bone, 0, 0, 0])
	out.weights.append_array([1.0, 0.0, 0.0, 0.0])
