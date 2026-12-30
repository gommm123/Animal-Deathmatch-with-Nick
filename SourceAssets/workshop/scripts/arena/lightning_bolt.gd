class_name LightningBolt
extends MeshInstance3D
## One strike. The path is grown by midpoint displacement: split every segment,
## knock the middle sideways by less each time, and now and then let a split
## throw off a thinner branch that is grown the same way. No two are alike.

const LIFE := 0.42
## Return strokes: brightness over time. At most three pulses a strike.
const PULSES: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.05, 0.25), Vector2(0.10, 0.85), Vector2(0.16, 0.18), Vector2(0.24, 0.45), Vector2(0.42, 0.0)]

var age := 0.0
## Segments grown, for the curious and the tests.
var segments := 0
var branches := 0

var _mat := StandardMaterial3D.new()


static func strike(from: Vector3, to: Vector3, eye: Vector3, rng: RandomNumberGenerator) -> LightningBolt:
	var b := LightningBolt.new()
	var paths: Array = []
	b._grow(from, to, (from - to).length() * 0.17, 1.0, 0, paths, rng)
	var im := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array in paths:
		b._ribbon(st, path[0], path[1], eye)
	st.commit(im)
	b.mesh = im
	b._mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b._mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b._mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	b._mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	b._mat.vertex_color_use_as_albedo = true
	b._mat.disable_fog = true
	b.material_override = b._mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.custom_aabb = AABB(Vector3(-90, -5, -90), Vector3(180, 90, 180))
	b._show(1.0)
	return b


static func brightness(t: float) -> float:
	for i in range(1, PULSES.size()):
		if t <= PULSES[i].x:
			return lerpf(PULSES[i - 1].y, PULSES[i].y, (t - PULSES[i - 1].x) / (PULSES[i].x - PULSES[i - 1].x))
	return 0.0


func _grow(a: Vector3, b: Vector3, spread: float, width: float, depth: int, out: Array, rng: RandomNumberGenerator) -> void:
	var pts := PackedVector3Array([a, b])
	var kick := spread
	for level in (6 if depth == 0 else 5 - depth):
		var next := PackedVector3Array()
		for i in pts.size() - 1:
			var p := pts[i]
			var q := pts[i + 1]
			var along := (q - p).normalized()
			var side := along.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
			var mid := p.lerp(q, rng.randf_range(0.4, 0.6)) + side * kick * rng.randf_range(0.25, 1.0)
			next.append(p)
			next.append(mid)
			# Branches leave early, lean outward and die before the ground.
			if depth < 3 and level in [1, 2, 3] and rng.randf() < (0.5 if depth == 0 else 0.26):
				var reach := (b - mid).length() * rng.randf_range(0.25, 0.6)
				var way := (along + side * rng.randf_range(0.5, 1.1)).normalized()
				branches += 1
				_grow(mid, mid + way * reach, reach * 0.18, width * rng.randf_range(0.3, 0.5), depth + 1, out, rng)
		next.append(pts[-1])
		pts = next
		kick *= 0.52
	segments += pts.size() - 1
	out.append([pts, width])


func _ribbon(st: SurfaceTool, pts: PackedVector3Array, width: float, eye: Vector3) -> void:
	# A wide faint sheath with a hot thread inside; bloom does the rest.
	for layer: Array in [[0.62, Color(0.30, 0.42, 1.0, 0.10)], [0.13, Color(1.6, 1.9, 2.8, 1.0)]]:
		for i in pts.size() - 1:
			var t0 := float(i) / (pts.size() - 1)
			var t1 := float(i + 1) / (pts.size() - 1)
			var side := (pts[i + 1] - pts[i]).cross(eye - pts[i]).normalized()
			var w0: float = layer[0] * width * lerpf(1.0, 0.35, t0)
			var w1: float = layer[0] * width * lerpf(1.0, 0.35, t1)
			var c: Color = layer[1]
			for v: Array in [[pts[i] - side * w0], [pts[i] + side * w0], [pts[i + 1] - side * w1], [pts[i] + side * w0], [pts[i + 1] + side * w1], [pts[i + 1] - side * w1]]:
				st.set_color(c)
				st.add_vertex(v[0])


func _show(k: float) -> void:
	_mat.albedo_color = Color(k * 2.2, k * 2.2, k * 2.2, k)


func _process(delta: float) -> void:
	age += delta
	_show(brightness(age))
	if age >= LIFE:
		queue_free()
