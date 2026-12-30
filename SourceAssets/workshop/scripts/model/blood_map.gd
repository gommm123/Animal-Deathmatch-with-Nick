class_name BloodMap
extends RefCounted
## Where an animal is bloody and bruised, as a coarse 3D picture of its body in
## the pose it was modelled in. Skin and hair read it, so blood soaks in, runs
## down with gravity, spreads with every new wound and stays for the fight.

const CELL := 0.036
const FULL := 0.92

var size := Vector3i.ONE
var lo := Vector3.ZERO
var cell := CELL
var texture: ImageTexture3D

var _soak := PackedByteArray() ## Four bytes a cell: blood, bruise, torn, swollen.
var _swelling: Array[Dictionary] = []
var _slices: Array[Image] = []
var _dirty := false
var _wait := 0.0
var _poses := {}
var _runs: Array[Dictionary] = []
var _feed := {}
var _rng := RandomNumberGenerator.new()


func _init(spec: AnimalSpec, sculpt: Sculpt) -> void:
	_rng.seed = 9
	var box := AABB()
	for p in spec.parts:
		_poses[p.id] = sculpt.bind_pose(p.id)
		for s in p.shapes:
			for q: Vector2 in [s.a, s.b]:
				var at: Vector3 = (_poses[p.id] as Transform3D) * PartSpec.to_local(q)
				var r := float(s.r) * PartSpec.M + 0.28
				var one := AABB(at - Vector3.ONE * r, Vector3.ONE * r * 2.0)
				box = one if box.size == Vector3.ZERO else box.merge(one)
	cell = maxf(CELL, box.size[box.size.max_axis_index()] / 112.0)
	lo = box.position
	size = Vector3i((box.size / cell).ceil()) + Vector3i.ONE
	_soak.resize(size.x * size.y * size.z * 4)
	_slices.resize(size.z)
	for z in size.z:
		_slices[z] = _slice(z)
	texture = ImageTexture3D.new()
	texture.create(Image.FORMAT_RGBA8, size.x, size.y, size.z, false, _slices)


func extent() -> Vector3:
	return Vector3(size) * cell


func _slice(z: int) -> Image:
	var n := size.x * size.y * 4
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, _soak.slice(z * n, (z + 1) * n))


## A point on a live body part, back in the modelling pose.
func to_bind(p: BodyPart, world: Vector3) -> Vector3:
	return (_poses[p.spec.id] as Transform3D) * p.to_local(world)


## How bloody (0), bruised (1), torn (2) or swollen (3) a place is, 0..1.
func read(at: Vector3, channel := 0) -> float:
	var c := Vector3i(((at - lo) / cell).floor())
	if c != c.clamp(Vector3i.ZERO, size - Vector3i.ONE):
		return 0.0
	return _soak[(c.x + (c.y + c.z * size.y) * size.x) * 4 + channel] / 255.0


func stamp(at: Vector3, radius: float, amount: float, channel := 0) -> void:
	var c := (at - lo) / cell - Vector3.ONE * 0.5
	var r := radius / cell
	var a := Vector3i((c - Vector3.ONE * r).ceil()).clamp(Vector3i.ZERO, size - Vector3i.ONE)
	var b := Vector3i((c + Vector3.ONE * r).floor()).clamp(Vector3i.ZERO, size - Vector3i.ONE)
	for z in range(a.z, b.z + 1):
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var d := Vector3(x, y, z).distance_to(c) / maxf(r, 0.01)
				if d >= 1.0:
					continue
				var i := (x + (y + z * size.y) * size.x) * 4 + channel
				var add := amount * (1.0 - d * d) * 255.0
				_soak[i] = int(minf(maxf(_soak[i], minf(_soak[i] + add, FULL * 255.0)), 255.0))
	_dirty = true


## Swelling comes up over a few seconds, the way it does.
func swell(at: Vector3, radius: float, amount: float) -> void:
	_swelling.append({"at": at, "r": radius, "left": amount})


## Several overlapping stamps from one place to another.
func smear(from: Vector3, to: Vector3, radius: float, amount: float) -> void:
	var n := maxi(1, ceili(from.distance_to(to) / (radius * 0.7)))
	for i in n + 1:
		stamp(from.lerp(to, float(i) / n), radius * lerpf(1.0, 0.7, float(i) / n), amount)


## Lets blood run from a wound: it follows gravity over that part of the body.
func run_from(p: BodyPart, local: Vector3, reach: float, width: float) -> void:
	var s: Dictionary = p.spec.shapes[0]
	_runs.append({"part": p, "at": local, "a": PartSpec.to_local(s.a), "b": PartSpec.to_local(s.b), "left": reach, "wide": width, "since": 0.0, "pace": _rng.randf_range(0.10, 0.22), "sway": _rng.randf() * TAU})
	if _runs.size() > 40:
		_runs.pop_front()


func step(dt: float, animal: Animal) -> void:
	for p in animal.part_list:
		if p.injury.bleeding < 0.12 or p.injury.wounds.is_empty():
			continue
		_feed[p] = float(_feed.get(p, 0.0)) + dt * clampf(p.injury.bleeding * 1.1, 0.25, 2.2)
		if _feed[p] >= 1.0:
			_feed[p] = 0.0
			var open := p.injury.wounds.filter(func(w: Dictionary) -> bool: return w.kind != &"bruise")
			if not open.is_empty():
				var w: Dictionary = open[_rng.randi() % open.size()]
				run_from(p, w.pos, _rng.randf_range(0.2, 0.6) + minf(p.injury.bleeding, 2.0) * 0.14, 0.056)
				stamp((_poses[p.spec.id] as Transform3D) * (w.pos as Vector3), 0.10, 0.10)
	for i in range(_swelling.size() - 1, -1, -1):
		var s := _swelling[i]
		s.wait = float(s.get("wait", 0.0)) - dt
		if s.wait <= 0.0:
			s.wait = 0.25
			var add := minf(0.09, s.left)
			stamp(s.at, s.r, add, 3)
			s.left -= add
			if s.left <= 0.0:
				_swelling.remove_at(i)
	for i in range(_runs.size() - 1, -1, -1):
		if not _flow(_runs[i], dt):
			_runs.remove_at(i)
	_wait -= dt
	if _dirty and _wait <= 0.0:
		_wait = 0.1
		_dirty = false
		for z in size.z:
			_slices[z] = _slice(z)
		texture.update(_slices)


func _flow(r: Dictionary, dt: float) -> bool:
	var p: BodyPart = r.part
	if not is_instance_valid(p):
		return false
	var down := p.global_basis.inverse() * Vector3.DOWN
	var core := Geometry3D.get_closest_point_to_segment(r.at, r.a, r.b)
	var out: Vector3 = (r.at as Vector3) - core
	var radius := maxf(out.length(), 0.03)
	# A wound can sit almost on the bone line, where "outward" means nothing.
	var n := out.normalized() if out.length() > 0.001 else p.global_basis.inverse() * Vector3.BACK
	var slide := down.slide(n)
	if slide.length() < 0.25: # Nowhere further down to go: it drips off here.
		return false
	r.sway += dt * 5.0
	var go := (slide.normalized() + n.cross(slide).normalized() * sin(r.sway) * 0.3) * float(r.pace) * dt
	r.at = (r.at as Vector3) + go
	core = Geometry3D.get_closest_point_to_segment(r.at, r.a, r.b)
	var now: Vector3 = (r.at as Vector3) - core
	r.at = core + (now.normalized() if now.length() > 0.001 else n) * radius
	r.left = float(r.left) - go.length()
	r.since = float(r.since) + go.length()
	if r.since > 0.022:
		r.since = 0.0
		stamp((_poses[p.spec.id] as Transform3D) * (r.at as Vector3), r.wide, 0.80)
	return r.left > 0.0
