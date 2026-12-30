extends RefCounted
## A small binary glTF 2.0 writer: static or skinned meshes, several materials,
## one skeleton with a real hierarchy. Everything goes in facing +Z, Y up, metres.

const F32 := 5126
const U16 := 5123
const U32 := 5125

var doc := {"asset": {"version": "2.0", "generator": "Animal Deathmatch UE5 migration export"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "buffers": []}
var blob := PackedByteArray()


## Game space looks down -Z; glTF's front is +Z. Half a turn, never a mirror.
static func turn(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, -v.z)


static func turned(t: Transform3D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * t


func _view(bytes: PackedByteArray, target := 0) -> int:
	while blob.size() % 4:
		blob.append(0)
	var v := {"buffer": 0, "byteOffset": blob.size(), "byteLength": bytes.size()}
	if target:
		v["target"] = target
	blob.append_array(bytes)
	doc.bufferViews.append(v)
	return doc.bufferViews.size() - 1


func _accessor(bytes: PackedByteArray, comp: int, count: int, type: String, target := 34962, extra := {}) -> int:
	var a := {"bufferView": _view(bytes, target), "componentType": comp, "count": count, "type": type}
	a.merge(extra)
	doc.accessors.append(a)
	return doc.accessors.size() - 1


func material(name: String, color: Color, rough: float, two_sided := false) -> int:
	var c := color.srgb_to_linear()
	doc.materials.append({"name": name, "doubleSided": two_sided, "pbrMetallicRoughness": {"baseColorFactor": [c.r, c.g, c.b, 1.0], "metallicFactor": 0.0, "roughnessFactor": rough}})
	return doc.materials.size() - 1


## g: {v, n, c?, uv?, uv2?, joints? (PackedInt32), weights?, idx}. Only the points the
## triangles use are written, so parts can be cut out of one big vertex list.
func primitive(g: Dictionary, mat: int) -> Dictionary:
	var remap := {}
	var order := PackedInt32Array()
	var idx := PackedInt32Array()
	var src := PackedInt32Array()
	for t in range(0, g.idx.size(), 3): # Slivers with no area only upset importers.
		var a: Vector3 = g.v[g.idx[t]]
		if (g.v[g.idx[t + 1]] - a).cross(g.v[g.idx[t + 2]] - a).length_squared() > 1.0e-20:
			src.append_array([g.idx[t], g.idx[t + 1], g.idx[t + 2]])
	idx.resize(src.size())
	for i in src.size():
		var s := src[i]
		if not remap.has(s):
			remap[s] = order.size()
			order.append(s)
		idx[i] = remap[s]
	# Godot winds clockwise, glTF counter-clockwise.
	for i in range(0, idx.size(), 3):
		var keep := idx[i + 1]
		idx[i + 1] = idx[i + 2]
		idx[i + 2] = keep
	var n := order.size()
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	pos.resize(n)
	nor.resize(n)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for i in n:
		pos[i] = turn(g.v[order[i]])
		nor[i] = turn((g.n[order[i]] as Vector3).normalized())
		lo = lo.min(pos[i])
		hi = hi.max(pos[i])
	var att := {
		"POSITION": _accessor(pos.to_byte_array(), F32, n, "VEC3", 34962, {"min": [lo.x, lo.y, lo.z], "max": [hi.x, hi.y, hi.z]}),
		"NORMAL": _accessor(nor.to_byte_array(), F32, n, "VEC3"),
	}
	for pair: Array in [["uv", "TEXCOORD_0"], ["uv2", "TEXCOORD_1"]]:
		if g.has(pair[0]):
			var uv := PackedVector2Array()
			uv.resize(n)
			for i in n:
				uv[i] = g[pair[0]][order[i]]
			att[pair[1]] = _accessor(uv.to_byte_array(), F32, n, "VEC2")
	if g.has("c"):
		var col := PackedFloat32Array()
		col.resize(n * 4)
		for i in n:
			var c: Color = g.c[order[i]]
			var l := c.srgb_to_linear()
			col[i * 4] = l.r
			col[i * 4 + 1] = l.g
			col[i * 4 + 2] = l.b
			col[i * 4 + 3] = clampf(c.a, 0.0, 1.0)
		att["COLOR_0"] = _accessor(col.to_byte_array(), F32, n, "VEC4")
	if g.has("joints"):
		var jb := PackedByteArray()
		jb.resize(n * 8)
		var w := PackedFloat32Array()
		w.resize(n * 4)
		for i in n:
			var sum := 0.0
			for k in 4:
				sum += g.weights[order[i] * 4 + k]
			for k in 4:
				var wk: float = g.weights[order[i] * 4 + k] / sum
				w[i * 4 + k] = wk
				# Unused slots must point at joint 0.
				jb.encode_u16(i * 8 + k * 2, int(g.joints[order[i] * 4 + k]) if wk > 0.0 else 0)
		att["JOINTS_0"] = _accessor(jb, U16, n, "VEC4")
		att["WEIGHTS_0"] = _accessor(w.to_byte_array(), F32, n, "VEC4")
	return {"attributes": att, "indices": _accessor(idx.to_byte_array(), U32, idx.size(), "SCALAR", 34963), "material": mat, "mode": 4}


func mesh(name: String, primitives: Array) -> int:
	doc.meshes.append({"name": name, "primitives": primitives})
	return doc.meshes.size() - 1


## bones: [{name, parent (index or -1), world: Transform3D in game space}]
func skeleton(bones: Array) -> int:
	var first: int = doc.nodes.size()
	var inverse := PackedFloat32Array()
	for b: Dictionary in bones:
		var world := turned(b.world)
		var local := world if b.parent < 0 else turned(bones[b.parent].world).affine_inverse() * world
		var q := local.basis.orthonormalized().get_rotation_quaternion()
		doc.nodes.append({"name": b.name, "translation": [local.origin.x, local.origin.y, local.origin.z], "rotation": [q.x, q.y, q.z, q.w]})
		if b.parent >= 0:
			(doc.nodes[first + b.parent].get_or_add("children", []) as Array).append(first + bones.find(b))
		var inv := world.affine_inverse()
		for col: Vector3 in [inv.basis.x, inv.basis.y, inv.basis.z]:
			inverse.append_array([col.x, col.y, col.z, 0.0])
		inverse.append_array([inv.origin.x, inv.origin.y, inv.origin.z, 1.0])
	var joints := range(first, first + bones.size())
	doc["skins"] = [{"name": "Skeleton", "joints": joints, "skeleton": first, "inverseBindMatrices": _accessor(inverse.to_byte_array(), F32, bones.size(), "MAT4", 0)}]
	doc.scenes[0].nodes.append(first)
	return 0


func place(name: String, mesh_index: int, skin := -1) -> void:
	var n := {"name": name, "mesh": mesh_index}
	if skin >= 0:
		n["skin"] = skin
	doc.nodes.append(n)
	doc.scenes[0].nodes.append(doc.nodes.size() - 1)


func save(path: String) -> int:
	while blob.size() % 4:
		blob.append(0)
	doc.buffers = [{"byteLength": blob.size()}]
	if doc.materials.is_empty():
		doc.erase("materials")
	var js := JSON.stringify(doc).to_utf8_buffer()
	while js.size() % 4:
		js.append(0x20)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	for v: int in [0x46546C67, 2, 12 + 8 + js.size() + 8 + blob.size(), js.size(), 0x4E4F534A]:
		f.store_32(v)
	f.store_buffer(js)
	f.store_32(blob.size())
	f.store_32(0x004E4942)
	f.store_buffer(blob)
	return OK
