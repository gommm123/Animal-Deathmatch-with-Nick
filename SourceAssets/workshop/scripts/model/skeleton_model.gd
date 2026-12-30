class_name SkeletonModel
extends RefCounted
## The bones inside each animal. Spine, ribs and limbs are laid out from the
## spec, so they always sit inside the body that physics moves; skulls are
## modelled one by one, because that is where the species shows.

const CELL := 0.0095
## Big bones need no finer clay than small ones.
static func cell_for(spec: AnimalSpec) -> float:
	return CELL * (1.6 if spec.id == &"hippo" else 0.75 if spec.id == &"eagle" else 1.0)


const BONE := Color("d8d2c0")
const HOLLOW := Color("14181a")
## How far each mouth hangs open while modelled; must match the skins.
const GAPE := {&"bear": 26.0, &"gorilla": 26.0, &"tiger": 28.0, &"crocodile": 24.0, &"kangaroo": 16.0, &"direwolf": 30.0, &"lion": 32.0, &"hippo": 46.0, &"titanis": 26.0, &"eagle": 24.0}


static func sculpt(full: AnimalSpec) -> Sculpt:
	var spec: AnimalSpec = HippoSpec.new(1.0) if full.id == &"hippo" else full
	var m := Sculpt.new(spec, GAPE[spec.id])
	m.rigid = true
	_spine(m, spec)
	_limb(m, spec, "upper_arm", "forearm", 5 if spec.id != &"crocodile" else 4)
	_limb(m, spec, "thigh", "shin", 5 if spec.id == &"gorilla" or spec.id == &"bear" else 4)
	match spec.id:
		&"bear":
			_bear_skull(m)
		&"gorilla":
			_gorilla_skull(m)
		&"tiger":
			_tiger_skull(m)
		&"kangaroo":
			KangarooModel.skull(m)
		&"direwolf":
			DirewolfModel.skull(m)
		&"lion":
			LionModel.skull(m)
		&"hippo":
			HippoModel.skull(m)
			HippoModel.enlarge(m, full)
		&"titanis":
			TitanisModel.skull(m)
		&"eagle":
			EagleModel.skull(m)
		_:
			_crocodile_skull(m)
	return m


## Where the next segment is attached: the length of this one.
static func _length(spec: AnimalSpec, id: StringName) -> float:
	for p in spec.parts:
		if p.parent == id and p.group in [&"torso", &"neck", &"head", &"tail"]:
			return absf(p.attach.x)
	return 60.0


static func _vertebra(m: Sculpt, id: String, x: float, y: float, s: float, spine := 1.0, back := 1.0) -> void:
	m.cone(id, Vector3(x - 2.6 * s, y, 0), Vector3(x + 2.6 * s, y, 0), 3.5 * s, 3.5 * s, BONE, 1.0)
	m.cone(id, Vector3(x, y - 2.0 * s, 0), Vector3(x - 4.5 * s * back, y - (4.0 + 7.5 * spine) * s, 0), 1.9 * s, 1.2 * s, BONE, 1.5)
	m.cone(id, Vector3(x, y - 0.5 * s, 2.0 * s), Vector3(x - 1.5 * s, y - 1.0 * s, 7.0 * s), 1.6 * s, 1.0 * s, BONE, 1.2)


static func _spine(m: Sculpt, spec: AnimalSpec) -> void:
	var croc := spec.id == &"crocodile"
	for p in spec.parts:
		if not p.group in [&"torso", &"neck", &"tail"]:
			continue
		var id := String(p.id)
		var r := float(p.shapes[0].r)
		if p.group == &"tail":
			var long := float(maxf(absf((p.shapes[0].a as Vector2).x), absf((p.shapes[0].b as Vector2).x)))
			var s := clampf(r / 17.0, 0.42, 1.15)
			var x := -2.0
			while x > -long:
				_vertebra(m, id, x, 0.0, s * lerpf(1.0, 0.75, -x / long), 1.0 if croc else 0.3)
				x -= 9.0 * maxf(s, 0.6)
			continue
		var length := _length(spec, p.id)
		var y := -r * (0.42 if p.group == &"torso" else 0.15)
		var s := clampf(r / 38.0, 0.72, 1.2)
		var tall := 1.7 if p.id == &"chest" and spec.id != &"gorilla" and not croc else 1.0
		var x := 1.0
		while x < length - 1.0:
			_vertebra(m, id, x, y, s, tall)
			x += 8.4 * s
		if p.group == &"torso":
			_ribs(m, spec, p, r, y, length)


static func _ribs(m: Sculpt, spec: AnimalSpec, p: PartSpec, r: float, y: float, length: float) -> void:
	var id := String(p.id)
	var croc := spec.id == &"crocodile"
	var chest := p.id == &"chest"
	var wide := r * (0.98 if croc else 0.74)
	var deep := r * (0.62 if croc else 0.74)
	var from := 2.0
	var to := length - 6.0
	if p.id == &"pelvis":
		_hips(m, spec, r, y)
		if croc:
			return
		from = length * 0.52 # The last ribs hang over the belly.
	var step := 7.6 if chest else 8.6
	var x := from
	var i := 0
	while x <= to:
		var short := 1.0 if chest else 0.80
		var lean := 7.0 if not croc else 3.0
		var thick := 1.75 if not croc else 1.6
		var pts := [Vector3(x, y + 1, 3), Vector3(x - 2, y + 0.5, wide * 0.55), Vector3(x - lean * 0.6, y + deep * 0.42, wide * 0.94), Vector3(x - lean, deep * 0.30, wide * short), Vector3(x - lean * 0.6, deep * 0.80 * short, wide * 0.74 * short)]
		if chest or croc:
			pts.append(Vector3(x + 2, deep, 4))
		m.strip(id, pts, thick, thick * 0.78, BONE, 0.8)
		x += step
		i += 1
	if chest:
		m.cone(id, Vector3(from, deep, 0), Vector3(to + 4, deep * 0.94, 0), 2.6, 3.2, BONE, 1.0)
		var arm := spec.find_part(&"upper_arm_r")
		var at := arm.attach
		var out := wide + 3.0
		# Shoulder blade: a flat plate with a ridge, lying over the ribs
		m.ball(id, Vector3(at.x - 5, (at.y + y) * 0.5 - 2, out), Vector3(9, absf(at.y - y) * 0.52, 2.2), BONE, 1.0, -8, 6)
		m.cone(id, Vector3(at.x - 8, y + 2, out + 1), Vector3(at.x, at.y - 3, out + 4), 1.8, 2.4, BONE, 1.2)
		m.ball(id, Vector3(at.x, at.y - 1, out + 4), Vector3(4.4, 4, 3.4), BONE, 1.5)


static func _hips(m: Sculpt, spec: AnimalSpec, r: float, y: float) -> void:
	var leg := spec.find_part(&"thigh_r")
	var at := leg.attach
	var z := absf(leg.lateral) * 0.72
	m.ball("pelvis", Vector3(at.x + 9, y + 6, z * 0.78), Vector3(15, 9, 2.8), BONE, 1.5, -26, 14)
	m.cone("pelvis", Vector3(at.x + 6, y + 8, z * 0.8), Vector3(at.x, at.y - 2, z), 3.6, 5.0, BONE, 2.0)
	m.cone("pelvis", Vector3(at.x, at.y - 1, z), Vector3(at.x - 14, at.y + 5, z * 0.7), 3.4, 2.6, BONE, 1.5)
	m.cone("pelvis", Vector3(at.x + 1, at.y + 3, z * 0.9), Vector3(at.x + 4, at.y + 12, 1.5), 2.8, 2.6, BONE, 1.5)
	m.cone("pelvis", Vector3(-2, y, 0), Vector3(-r * 0.6, y + 5, 0), 4.6, 2.4, BONE, 1.5)


static func _limb(m: Sculpt, spec: AnimalSpec, upper: String, lower: String, toes: int) -> void:
	var u := spec.find_part(StringName(upper + "_r"))
	var l := spec.find_part(StringName(lower + "_r"))
	var croc := spec.id == &"crocodile"
	var long := l.attach.y
	var z := 4.0 if croc else 0.0
	var t := clampf(float(u.shapes[0].r) * 0.165, 2.0, 4.0)
	var fore := upper == "upper_arm"
	# One long bone, flared at both ends
	m.cone(upper, Vector3(0, 3, z * 0.4), Vector3(1.5, long * 0.5, z), t * 1.05, t * 0.86, BONE, 1.5)
	m.cone(upper, Vector3(1.5, long * 0.5, z), Vector3(0, long - 3, z), t * 0.86, t * 1.0, BONE, 1.5)
	m.ball(upper, Vector3(0, 1, z * 0.4), Vector3(t * 1.85, t * 1.6, t * 1.8), BONE, 2.5)
	m.ball(upper, Vector3(0, long - 2.5, z), Vector3(t * 1.5, t * 1.25, t * 2.1), BONE, 2.5)
	# Two thinner bones below it
	var foot: Dictionary = l.shapes[1]
	var end: float = minf((foot.a as Vector2).y, (foot.b as Vector2).y) - float(foot.r) * 0.35
	var zf := float(foot.get("z", 0.0))
	var q := t * 0.72
	var behind := -1.0 if fore else 1.0
	m.cone(lower, Vector3(2, 3, z), Vector3(2.4, end, lerpf(z, zf, 0.9)), q * 1.15, q * 1.0, BONE, 1.0)
	m.cone(lower, Vector3(-4.2, -3.5 if fore else 4.0, z + 1.5 * behind), Vector3(-2.6, end - 1, lerpf(z, zf, 0.9) + 2.6 * behind), q * 1.05, q * 0.72, BONE, 1.0)
	m.ball(lower, Vector3(0.5, 3, z), Vector3(q * 2.2, q * 1.2, q * 2.4), BONE, 2.0)
	m.ball(lower, Vector3(1, end + 1, zf), Vector3(q * 2.1, q * 1.4, q * 2.9), BONE, 2.0)
	if not fore: # Heel
		m.cone(lower, Vector3(0, end + 3, zf), Vector3(-9, end + 4, zf), q * 1.3, q * 1.1, BONE, 1.5)
	# Hand or foot: a fan of digits, each in three pieces
	var tip: Vector2 = foot.b
	var fist := spec.id == &"gorilla" and fore
	var reach := 22.0 if fist else maxf(tip.x + float(foot.r) * 0.75, 18.0)
	var spread := float(foot.r) * (0.46 if not croc else 1.05)
	for i in toes:
		if fist and i == 4:
			break
		var lane := (i - ((4 if fist else toes) - 1) * 0.5) * spread
		var y0 := end + 4.0
		var knuckle := Vector3(reach * 0.55, lerpf(y0, tip.y, 0.55) - 2.0, zf + lane)
		var mid := Vector3(reach * 0.82, tip.y - 1.0, zf + lane * 1.08)
		var last := Vector3(reach, tip.y + 3.0, zf + lane * 1.12)
		if fist: # Fingers curl back under the knuckles.
			knuckle = Vector3(18, 81, lane)
			mid = Vector3(23, 94, lane)
			last = Vector3(11, 99, lane)
			y0 = 74.0
		m.cone(lower, Vector3(3, y0, zf + lane * 0.6), knuckle, 1.7, 1.5, BONE, 0.6)
		m.cone(lower, knuckle, mid, 1.9, 1.3, BONE, 0.5)
		m.cone(lower, mid, last, 1.6, 1.1, BONE, 0.5)
		m.ball(lower, knuckle, Vector3(2.3, 2.2, 2.2), BONE, 0.8)
	if fist:
		m.strip(lower, [Vector3(5, 76, -14), Vector3(14, 86, -20), Vector3(26, 96, -16)], 1.9, 1.4, BONE, 0.8)


## The parts every meat-eater's skull shares: a long braincase with a blade of
## bone along the top, cheek arches standing clear of it, a tapering snout and
## heavy roots over the fangs. `k` scales it, `n` is how far the snout runs.
static func _hunter_skull(m: Sculpt, k: float, n: float) -> void:
	var v := func(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z) * k
	m.ball("head", v.call(4, -14, 0), v.call(21, 15, 14), BONE, 3)
	m.ball("head", v.call(26, -17, 0), v.call(18, 10.5, 12), BONE, 5, 10)
	m.ball("head", v.call(-14, -12, 0), v.call(5, 12, 14), BONE, 2.5)
	m.cone("head", v.call(36, -10, 0), Vector3(n - 6, -5 * k, 0), 10.5 * k, 7.2 * k, BONE, 5)
	m.cone("head", v.call(33, -19, 0), Vector3(n - 7, -11 * k, 0), 5.0 * k, 3.6 * k, BONE, 4)
	m.strip("head", [v.call(38, 5, 12), Vector3(lerpf(38 * k, n, 0.5), 5 * k, 11.5 * k), Vector3(n - 8, 4 * k, 8.8 * k), Vector3(n - 2, 2 * k, 2.5 * k)], 4.4 * k, 4.0 * k, BONE, 3)
	m.cone("head", Vector3(n - 10, -7 * k, 7.5 * k), Vector3(n - 7, 6 * k, 9.4 * k), 3.0 * k, 3.7 * k, BONE, 2.5)
	m.strip("head", [v.call(30, -27, 0), v.call(14, -31.5, 0), v.call(-3, -31.5, 0), v.call(-16, -22, 0)], 1.5, 2.1, BONE, 2.4)
	m.strip("head", [v.call(-4, -4, 13), v.call(4, -1, 21), v.call(18, 0, 25), v.call(32, -2, 22), v.call(42, -3, 14)], 2.5 * k, 2.9 * k, BONE, 1.2)
	m.cone("head", v.call(30, -25, 7), v.call(27, -19.5, 15.5), 2.6 * k, 1.3, BONE, 2.5)
	m.cone("head", v.call(31, -4, 22), v.call(29, -12, 19.5), 2.3 * k, 1.3, BONE, 1.5)
	m.dent("head", v.call(12, -11, 20), v.call(15, 11, 6.6), 2.2)
	m.dent("head", v.call(39, -13.5, 15), v.call(9.2, 8.2, 8), 1.3, HOLLOW, 0, 28)
	m.dent("head", v.call(47, -5, 14), v.call(5, 2.4, 3), 1.2, HOLLOW)
	m.dent("head", Vector3(n + 1, -9 * k, 0), v.call(11, 5.6, 5), 1.0, HOLLOW)
	m.dent("head", Vector3(n * 0.62, 10 * k, 0), Vector3(n * 0.42, 6.5 * k, 8 * k), 1.4, HOLLOW)
	m.groove("head", [v.call(28, -27, 1.5), v.call(30, -24, 9)], 0.6, 0.8)
	m.groove("head", [Vector3(n - 12, -14 * k, 1.8), v.call(36, -24, 2.2)], 0.5, 0.8)


static func _bear_skull(m: Sculpt) -> void:
	_hunter_skull(m, 1.0, 86.0)
	m.strip("jaw", [Vector3(-3, -3, 15), Vector3(4, 6, 14.5), Vector3(24, 8, 10.5), Vector3(42, 5.5, 6)], 3.8, 4.0, BONE, 1.5)
	m.ball("jaw", Vector3(6, -2, 15), Vector3(9, 11, 2.0), BONE, 2.0, -12)
	m.ball("jaw", Vector3(45, 5, 0), Vector3(7, 4.8, 7), BONE, 2.5)


static func _tiger_skull(m: Sculpt) -> void:
	_hunter_skull(m, 0.86, 63.0)
	m.strip("jaw", [Vector3(-3, -2.5, 12.8), Vector3(3, 4.5, 12.5), Vector3(18, 6, 8.8), Vector3(31, 4.5, 5)], 3.2, 3.6, BONE, 1.4)
	m.ball("jaw", Vector3(4.5, -2, 12.8), Vector3(7.5, 9.5, 1.8), BONE, 1.8, -12)
	m.ball("jaw", Vector3(33, 4, 0), Vector3(5.5, 4.6, 5.8), BONE, 2.2)


static func _gorilla_skull(m: Sculpt) -> void:
	m.ball("head", Vector3(0, -21, 0), Vector3(21, 17, 16), BONE, 3)
	m.ball("head", Vector3(29, -12, 0), Vector3(9, 19, 15), BONE, 4)
	m.cone("head", Vector3(28, -3, 0), Vector3(50, 6, 0), 11, 9.5, BONE, 5)
	m.ball("head", Vector3(45, 8, 0), Vector3(17, 9, 14.5), BONE, 6)
	m.cone("head", Vector3(51, -2, 10.5), Vector3(57, 13, 12.8), 3.0, 3.8, BONE, 2.5)
	m.strip("head", [Vector3(37, -26, 0), Vector3(38, -28.5, 8), Vector3(34, -30, 16), Vector3(26, -25, 20.5)], 4.4, 3.2, BONE, 2.4)
	m.ball("head", Vector3(-3, -35, 0), Vector3(20, 10, 1.9), BONE, 3, -8)
	m.strip("head", [Vector3(26, -34, 0), Vector3(11, -42, 0), Vector3(-7, -45, 0), Vector3(-20, -37, 0), Vector3(-24, -23, 0)], 1.5, 2.3, BONE, 2)
	m.ball("head", Vector3(-19, -19, 0), Vector3(5, 14, 16), BONE, 2.5)
	m.strip("head", [Vector3(-3, -10, 16), Vector3(6, -8, 23), Vector3(18, -9, 25.5), Vector3(29, -12, 20.5), Vector3(32, -18, 18)], 2.6, 3.2, BONE, 1.4)
	m.ball("head", Vector3(19, -15, 0), Vector3(15, 15, 13.5), BONE, 4)
	m.strip("head", [Vector3(26, -26, 20), Vector3(29, -21, 20), Vector3(30, -13, 20.5)], 2.6, 2.6, BONE, 1.6)
	m.dent("head", Vector3(8, -22, 21.5), Vector3(12, 9, 5), 2.2)
	m.dent("head", Vector3(42, -19.5, 9.6), Vector3(9, 6.4, 5.9), 1.2, HOLLOW)
	m.dent("head", Vector3(48, -5, 0), Vector3(11, 7.8, 5.2), 1.3, HOLLOW)
	m.dent("head", Vector3(41, 17, 0), Vector3(23, 7.6, 11), 1.4, HOLLOW)
	m.groove("head", [Vector3(40, -12, 3), Vector3(56, 1, 4)], 0.5, 0.8)
	m.strip("jaw", [Vector3(-3, -6, 19), Vector3(3, 7, 19), Vector3(20, 9, 15), Vector3(34, 7, 9), Vector3(39, 7, 0)], 4.2, 5.0, BONE, 2)
	m.ball("jaw", Vector3(5, -3, 19.5), Vector3(9, 13, 2.2), BONE, 2.2, -8)


static func _crocodile_skull(m: Sculpt) -> void:
	m.ball("head", Vector3(8, -13, 0), Vector3(20, 5, 19), BONE, 2.5)
	m.ball("head", Vector3(6, -5, 0), Vector3(20, 9, 13), BONE, 3)
	m.ball("head", Vector3(-2, 1, 19), Vector3(13, 8, 6.5), BONE, 2.5)
	m.cone("head", Vector3(28, -4, 0), Vector3(98, -1, 0), 11, 7, BONE, 4)
	m.ball("head", Vector3(56, 1, 10), Vector3(36, 5.5, 9), BONE, 3, 0, -5)
	m.strip("head", [Vector3(4, 0, 22), Vector3(22, 1, 22), Vector3(42, 2, 19)], 4.0, 3.6, BONE, 2)
	m.ball("head", Vector3(116, 0, 0), Vector3(17, 6.5, 13.5), BONE, 3)
	for i in 9: # Pitted bone, the way a crocodile's really is
		m.dent("head", Vector3(42 + i * 8.0, -11 + i * 0.55, 2.5 + (i % 3) * 3.0), Vector3(2.4, 1.6, 1.5), 0.8)
	m.groove("head", [Vector3(34, -14, 1.5), Vector3(118, -7, 1.0)], 0.5, 0.8)
	m.dent("head", Vector3(28, -17, 13.5), Vector3(9, 9, 6.5), 1.3, HOLLOW)
	m.dent("head", Vector3(8, -18, 9), Vector3(6, 7, 4.5), 1.2, HOLLOW)
	m.dent("head", Vector3(20, -7, 23), Vector3(9, 5, 6), 1.4, HOLLOW)
	m.dent("head", Vector3(126, -8, 0), Vector3(6, 5, 6), 1.0, HOLLOW)
	m.dent("head", Vector3(74, 9, 0), Vector3(56, 6, 11), 1.5, HOLLOW)
	m.strip("jaw", [Vector3(-8, 1, 19), Vector3(14, 4, 18), Vector3(44, 4, 13.5), Vector3(78, 3.5, 10), Vector3(108, 3.5, 8)], 5.0, 4.0, BONE, 1.5)
	m.ball("jaw", Vector3(108, 4, 0), Vector3(12, 4.4, 10), BONE, 2)
	m.dent("jaw", Vector3(20, 3, 20), Vector3(9, 3, 5), 1.0, HOLLOW)
