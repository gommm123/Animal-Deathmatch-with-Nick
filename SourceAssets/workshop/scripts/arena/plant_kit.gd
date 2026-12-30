class_name PlantKit
extends RefCounted
## Builds the jungle's meshes once: blades, clumps, trunks, crowns, boulders.
## Vertex red = height up the leaf, UV = (across, along); everything else is
## painted by the shaders.


static func add_blade(st: SurfaceTool, at: Transform3D, length: float, width: float, arch: float, segments: int) -> void:
	var prev: Array = []
	for i in segments + 1:
		var t := float(i) / segments
		var w := width * sin(PI * (0.12 + 0.88 * t)) * (1.0 - t * 0.35)
		var c := Vector3(0, length * (t - arch * t * t * 0.55), -length * arch * t * t)
		var row := [[at * (c + Vector3(-w, w * 0.35, 0)), -1.0, t], [at * c, 0.0, t], [at * (c + Vector3(w, w * 0.35, 0)), 1.0, t]]
		if i > 0:
			for k in 2:
				for v: Array in [prev[k], row[k], prev[k + 1], prev[k + 1], row[k], row[k + 1]]:
					st.set_color(Color(v[2], 0, 0))
					st.set_uv(Vector2(v[1], v[2]))
					st.add_vertex(v[0])
		prev = row


static func clump(leaves: int, length: float, width: float, arch: float, segments := 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in leaves:
		var k := 0.75 + 0.4 * fposmod(i * 0.618, 1.0)
		add_blade(st, Transform3D(Basis(Vector3.UP, TAU * i / leaves + (i % 2) * 0.2), Vector3.ZERO), length * k, width, arch * (0.7 + 0.45 * fposmod(i * 0.382, 1.0)), segments)
	st.index()
	st.generate_normals()
	return st.commit()


## Feathered fern: a curved stem with paired leaflets.
static func fern(fronds: int, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in fronds:
		var turn := Basis(Vector3.UP, TAU * f / fronds + (f % 2) * 0.25)
		var size := length * (0.8 + 0.35 * fposmod(f * 0.618, 1.0))
		add_blade(st, Transform3D(turn, Vector3.ZERO), size, 0.022, 0.85, 4)
		for i in range(2, 11):
			var t := i / 10.5
			var stem := turn * Vector3(0, size * (t - 0.85 * t * t * 0.55), -size * 0.85 * t * t)
			for s: float in [-1.0, 1.0]:
				var out := turn * Basis(Vector3.UP, s * 1.25) * Basis(Vector3.RIGHT, -1.25 + t * 0.2)
				add_blade(st, Transform3D(out, stem), size * 0.34 * sin(PI * (0.15 + 0.8 * t)), size * 0.055, 0.5, 2)
	st.index()
	st.generate_normals()
	return st.commit()


## Trunk with a flared, rooted base. Same silhouette as before.
static func trunk(height: float, r: float, roots: int, lean: float, seed_value: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 20
	const RINGS := 13
	var rings: Array = []
	for i in RINGS:
		var t := i / (RINGS - 1.0)
		var y := height * pow(t, 1.8)
		var flare := 1.0 + 1.5 * exp(-y * 1.6 / r)
		var ring: Array[Vector3] = []
		for k in SIDES:
			var a := TAU * k / SIDES
			var knob := 1.0 + 0.55 * exp(-y * 1.3 / r) * pow(absf(cos(a * roots * 0.5 + seed_value)), 3.0) + 0.05 * sin(a * 5.0 + y * 1.4 + seed_value)
			ring.append(Vector3(cos(a), 0, sin(a)) * r * flare * knob * (1.0 - 0.3 * t) + Vector3(lean * y * 0.09, y, sin(y * 0.4 + seed_value) * 0.2))
		rings.append(ring)
	for i in RINGS - 1:
		for k in SIDES:
			var n := (k + 1) % SIDES
			for v: Vector3 in [rings[i][k], rings[i][n], rings[i + 1][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()


## The dark heart of a crown; the leaves are instanced over it.
static func crown(size: float, seed_value: int) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var lobes: Array = []
	for i in 7:
		var rad := size * r.randf_range(0.42, 0.68)
		var a := TAU * i / 6.0
		var c := Vector3(cos(a), r.randf_range(-0.12, 0.16), sin(a)) * size * (0.62 if i < 6 else 0.0) + Vector3(0, 0.25 * size if i == 6 else 0.0, 0)
		lobes.append([c, rad])
		var s := SphereMesh.new()
		s.radius = rad * 0.93
		s.height = s.radius * 1.5
		s.radial_segments = 12
		s.rings = 6
		st.append_from(s, 0, Transform3D(Basis.IDENTITY, c))
	var arr := st.commit().surface_get_arrays(0)
	var cols := PackedColorArray()
	for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
		cols.append(Color(clampf(0.25 + v.y / size * 0.4, 0.05, 0.6), 0, 0))
	arr[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# Leaf seats over the lobes, pointing outward.
	var seats: Array[Transform3D] = []
	while seats.size() < 420:
		var l: Array = lobes[r.randi() % lobes.size()]
		var dir := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var at: Vector3 = l[0] + Vector3(dir.x, dir.y * 0.75, dir.z) * float(l[1]) * 0.95
		var buried := false
		for o: Array in lobes:
			if o != l and ((at - o[0]) * Vector3(1, 1.33, 1)).length() < float(o[1]) * 0.86:
				buried = true
		if buried:
			continue
		var tilt := Quaternion(Vector3.UP, (dir + Vector3(0, -0.35, 0)).normalized()) if dir.y > -0.98 else Quaternion.IDENTITY
		seats.append(Transform3D(Basis(tilt) * Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.3) * size * 0.25), at))
	return {"mesh": mesh, "seats": seats}


static func boulder(seed_value: int, detail := 24) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = detail
	s.rings = detail / 2
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.55
	n.fractal_octaves = 4
	var arr := s.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var chip := absf(n.get_noise_3dv(v * 1.7)) * 0.5
		verts[i] = v * (0.86 + n.get_noise_3dv(v) * 0.42 - chip * 0.35) * Vector3(1.0, 0.74, 1.0)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(raw, 0)
	st.generate_normals()
	return st.commit()


static func mushroom() -> ArrayMesh:
	var st := SurfaceTool.new()
	var stem := CylinderMesh.new()
	stem.top_radius = 0.018
	stem.bottom_radius = 0.028
	stem.height = 0.16
	stem.radial_segments = 7
	var cap := SphereMesh.new()
	cap.radius = 0.075
	cap.height = 0.08
	cap.is_hemisphere = true
	cap.radial_segments = 12
	cap.rings = 5
	st.append_from(stem, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.08, 0)))
	st.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.145, 0)))
	return st.commit()


## Drops many copies of one mesh as GPU instances, cut into wedges round the
## ring so whatever is behind the camera costs nothing.
static func scatter(parent: Node3D, mesh: Mesh, mat: Material, seats: Array[Transform3D], layer: int, far := 0.0, wedges := 8, shadows := false) -> void:
	var groups := {}
	for s in seats:
		var key := int(fposmod(atan2(s.origin.z, s.origin.x), TAU) / TAU * wedges) % wedges
		(groups.get_or_add(key, []) as Array).append(s)
	for key: int in groups:
		var list: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.layers = layer
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if far > 0.0:
			mi.visibility_range_end = far
			mi.visibility_range_end_margin = 3.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mi)
