extends Node
## Step 1. One animal's skin, teeth, claws, eyes, skeleton and hair, read from the
## game and written as clean copies. args: <animal> <folder for working files>
## Reads res://models and the specs; writes only inside ue5_migration/.

const OUT := "res://ue5_migration/assets/characters/"
const Glb := preload("res://ue5_migration/tools/glb_writer.gd")


## A single root on the ground, then the animal's own tree. The game keeps its
## bones flat because rigid bodies place each one; Unreal needs parents.
static func bones_for(spec: AnimalSpec, sculpt: Sculpt) -> Array:
	var out := [{"name": "root", "parent": -1, "world": Transform3D.IDENTITY}]
	var at := {}
	for id in sculpt.bone_names():
		var ps := spec.find_part(id)
		var parent: int = at[sculpt.owner_of(id)] if ps == null else (0 if ps.parent == &"" else at[ps.parent])
		at[id] = out.size()
		out.append({"name": String(id), "parent": parent, "world": sculpt.bind_pose(id)})
	return out


static func shifted(ids: PackedInt32Array) -> PackedInt32Array:
	var out := ids.duplicate()
	for i in out.size():
		out[i] += 1 # Joint 0 is the new root.
	return out


func run(args: PackedStringArray) -> void:
	var id := args[0]
	var work := args[1]
	var spec := AnimalRegistry.get_spec(StringName(id))
	var sculpt := ModelLibrary.sculpt_for(spec)
	var skin := ModelLibrary.skin_for(spec)
	var hard := sculpt.bake_spikes()
	var dir := OUT + id + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var name := id.capitalize()

	# Skin first, then teeth and claws, in one list so they share one unwrap.
	var base := skin.vertices.size()
	var v := skin.vertices.duplicate()
	v.append_array(hard.vertices)
	var n := skin.normals.duplicate()
	n.append_array(hard.normals)
	var c := skin.colors.duplicate()
	c.append_array(hard.colors)
	var uv := skin.uvs.duplicate()
	uv.append_array(hard.uvs)
	var uv2 := skin.uv2s.duplicate()
	uv2.append_array(hard.uv2s)
	var c0 := skin.custom0.duplicate()
	c0.append_array(hard.custom0)
	var c1 := skin.custom1.duplicate()
	c1.append_array(hard.custom1)
	var j := skin.bone_ids.duplicate()
	j.append_array(hard.bone_ids)
	var w := skin.weights.duplicate()
	w.append_array(hard.weights)
	var idx := skin.indices.duplicate()
	for i in hard.indices:
		idx.append(base + i)

	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	var tag := PackedVector2Array()
	for i in v.size():
		tag.append(Vector2(i, 0)) # Remembers which point each new one came from.
	a[Mesh.ARRAY_TEX_UV] = tag
	a[Mesh.ARRAY_INDEX] = idx
	var flat := ArrayMesh.new()
	flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var err := flat.lightmap_unwrap(Transform3D.IDENTITY, 0.0040)
	var r := flat.surface_get_arrays(0)
	var from: PackedVector2Array = r[Mesh.ARRAY_TEX_UV]
	var count := from.size()
	var g := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": r[Mesh.ARRAY_TEX_UV2], "uv2": PackedVector2Array(), "joints": PackedInt32Array(), "weights": PackedFloat32Array()}
	var k0 := PackedFloat32Array()
	var k1 := PackedFloat32Array()
	var kind := PackedVector2Array()
	for i in count:
		var s := int(from[i].x + 0.5)
		g.v.append(v[s])
		g.n.append(n[s])
		g.c.append(c[s])
		g.uv2.append(uv[s])
		kind.append(uv2[s])
		for k in 4:
			g.joints.append(j[s * 4 + k] + 1)
			g.weights.append(w[s * 4 + k])
			k0.append(c0[s * 4 + k])
			k1.append(c1[s * 4 + k])
	# For step 2, which paints the textures.
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = g.v
	b[Mesh.ARRAY_NORMAL] = g.n
	b[Mesh.ARRAY_COLOR] = g.c
	b[Mesh.ARRAY_TEX_UV] = g.uv
	b[Mesh.ARRAY_TEX_UV2] = kind
	b[Mesh.ARRAY_CUSTOM0] = k0
	b[Mesh.ARRAY_CUSTOM1] = k1
	var c2 := PackedFloat32Array()
	for i in count:
		c2.append_array([g.uv2[i].x, g.uv2[i].y, 0.0, 0.0])
	b[Mesh.ARRAY_CUSTOM2] = c2
	b[Mesh.ARRAY_INDEX] = r[Mesh.ARRAY_INDEX]
	var paint := ArrayMesh.new()
	paint.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, BakedModel.FLAGS | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
	err = maxi(err, ResourceSaver.save(paint, work.path_join(id + "_unwrapped.res")))

	var soft := PackedInt32Array()
	var horn := PackedInt32Array()
	var tri: PackedInt32Array = r[Mesh.ARRAY_INDEX]
	for t in range(0, tri.size(), 3):
		(horn if kind[tri[t]].x > 8.5 else soft).append_array([tri[t], tri[t + 1], tri[t + 2]])

	var out := Glb.new()
	var sk := out.skeleton(bones_for(spec, sculpt))
	var parts := []
	for pair: Array in [[soft, "M_%s_Skin" % name, 0.75], [horn, "M_%s_TeethClaws" % name, 0.42]]:
		var piece := g.duplicate()
		piece["idx"] = pair[0]
		parts.append(out.primitive(piece, out.material(pair[1], Color.WHITE, pair[2])))
	parts.append(out.primitive(_eyes(sculpt), out.material("M_%s_Eye" % name, sculpt.eyes[0].iris, 0.08)))
	out.place("SK_" + name, out.mesh("SK_" + name, parts), sk)
	err = maxi(err, out.save(dir + "SK_%s.glb" % name))

	# The anatomical skeleton, on the same rig, for the X-ray.
	var bone := ModelLibrary.bones_for(spec)
	var inside := Glb.new()
	sk = inside.skeleton(bones_for(spec, sculpt))
	inside.place("SK_%s_Bones" % name, inside.mesh("SK_%s_Bones" % name, [inside.primitive({"v": bone.vertices, "n": bone.normals, "c": bone.colors, "joints": shifted(bone.bone_ids), "weights": bone.weights, "idx": bone.indices}, inside.material("M_%s_Bone" % name, Color.WHITE, 0.6))]), sk)
	err = maxi(err, inside.save(dir + "SK_%s_Bones.glb" % name))
	var hairs := _hair(spec, dir + "Hair_%s_strands.obj" % name)
	print("%s: skin %d tris, teeth and claws %d tris, bones %d tris, %d joints, %d strands, %s" % [id, soft.size() / 3, horn.size() / 3, bone.indices.size() / 3, bones_for(spec, sculpt).size(), hairs, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _eyes(sculpt: Sculpt) -> Dictionary:
	var g := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "joints": PackedInt32Array(), "weights": PackedFloat32Array(), "idx": PackedInt32Array()}
	var head := sculpt.bind_pose(&"head")
	var joint := sculpt.bone_names().find(&"head") + 1
	for e in sculpt.eyes:
		var ball := SphereMesh.new()
		ball.radius = e.r
		ball.height = e.r * 2.0
		ball.radial_segments = 24
		ball.rings = 12
		var at := head * Transform3D(Basis.looking_at(e.look, Vector3.UP), e.at)
		var a := ball.get_mesh_arrays()
		var first: int = g.v.size()
		for i in a[Mesh.ARRAY_VERTEX].size():
			g.v.append(at * (a[Mesh.ARRAY_VERTEX][i] as Vector3))
			g.n.append(at.basis * (a[Mesh.ARRAY_NORMAL][i] as Vector3))
			g.uv.append(a[Mesh.ARRAY_TEX_UV][i])
			g.joints.append_array([joint, 0, 0, 0])
			g.weights.append_array([1.0, 0.0, 0.0, 0.0])
		for i: int in a[Mesh.ARRAY_INDEX]:
			g.idx.append(first + i)
	return g


## Hair as plain curves, root to tip, four points each. Unreal grooms come from
## Alembic, so this goes through Blender or similar on the way.
func _hair(spec: AnimalSpec, path: String) -> int:
	var coat := ModelLibrary.coat_for(spec)
	var strands := coat.indices.size() / 15
	if strands == 0:
		return 0
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("# %d strands, 4 points each, root first. Metres, Y up, facing +Z.\no Hair_%s\n" % [strands, String(spec.id).capitalize()])
	var text := PackedStringArray()
	for s in strands:
		for p in [0, 2, 4, 6]:
			var q := Glb.turn(coat.vertices[s * 7 + p])
			text.append("v %.4f %.4f %.4f" % [q.x, q.y, q.z])
	for s in strands:
		text.append("l %d %d %d %d" % [s * 4 + 1, s * 4 + 2, s * 4 + 3, s * 4 + 4])
	f.store_string("\n".join(text) + "\n")
	return strands
