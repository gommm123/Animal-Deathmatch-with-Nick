class_name JungleArena
extends Arena
## The clearing: a stone ring worn into the dirt, giant trees round it, the
## skull temple behind. Everything stands where it always stood; the surfaces,
## the light and the weather are new.

## Render layers. The floor is left out of its own reflection, small plants are
## not worth reflecting, and the canopy shades the air but not the fighters.
const FLOOR := 1 << 9
const SMALL := 1 << 10
const CANOPY := 1 << 11

var weather := Weather.new()
var mirror: PuddleMirror

var _rng := RandomNumberGenerator.new()
var _torches: Array[OmniLight3D] = []
var _time := 0.0
var _floor: ShaderMaterial
var _bark: ShaderMaterial
var _leaf: ShaderMaterial
var _eye: Camera3D
var _target := Vector3.ZERO
var _weather_setting := 0
var _probe := ReflectionProbe.new()
## Frames until the puddles may show the mirror. A new one is full of leftover
## memory until it has been drawn, and the probe must never photograph that.
var _mirror_wait := 0
const MIRROR_WARM_UP := 20


func _init() -> void:
	display_name = "JUNGLE"


func decorate() -> void:
	_rng.seed = 77
	add_child(weather)
	weather.setup(CANOPY)
	_bark = _surface("bark", {"tint": Color("6f5642")})
	_leaf = _plant(Color("2c6b38"), Color("6d9a3c"), 0.35)
	_ground()
	_temple(Vector3(-5, 0, -27))
	_waterfall(Vector3(17, 0, -25))
	_forest()
	_undergrowth()
	_ring_stones()
	_fireflies()
	_probe.size = Vector3(70, 30, 70)
	_probe.position = Vector3(0, 6, 0)
	_probe.origin_offset = Vector3(0, -4, 0)
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.cull_mask = 1 | FLOOR | CANOPY
	_probe.intensity = 0.8
	add_child(_probe)
	weather.begin(Settings.weather)
	weather.struck.connect(_on_struck)
	apply_quality()
	_weather_setting = Settings.weather
	Settings.changed.connect(_on_settings)


func _on_settings() -> void:
	apply_quality()
	if Settings.weather != _weather_setting:
		_weather_setting = Settings.weather
		weather.choose(_weather_setting)


func apply_quality() -> void:
	var q := Settings.quality
	weather.apply_quality(q)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	_probe.visible = q >= 1
	if q >= 2 and mirror == null:
		mirror = PuddleMirror.new()
		_mirror_wait = MIRROR_WARM_UP
		add_child(mirror)
		mirror.use_environment(weather.environment)
		_floor.set_shader_parameter("mirror", mirror.get_texture())
	elif q < 2 and mirror:
		mirror.queue_free()
		mirror = null
	if mirror:
		mirror.scale_factor = 0.75 if q == 3 else 0.5
	_floor.set_shader_parameter("mirror_on", 1.0 if mirror and _mirror_wait == 0 else 0.0)


## The world drops back into blue haze behind a big blow; the fighters, close
## to the lens, stay bright.
func set_drama(k: float) -> void:
	weather.set_drama(k)


func set_dark(k: float) -> void:
	weather.dark = k


func clear_view(eye: Vector3, target: Vector3, delta: float) -> void:
	super(eye, target, delta)
	_target = target
	RenderingServer.global_shader_parameter_set("lens", Vector4(eye.x, eye.y, eye.z, Vector2(eye.x - target.x, eye.z - target.z).length()))
	RenderingServer.global_shader_parameter_set("fight", Vector4(target.x, target.y, target.z, 0))


func _process(delta: float) -> void:
	if weather.environment == null:
		return # No screen, so no scenery was built.
	_time += delta
	_eye = get_viewport().get_camera_3d()
	weather.step(delta, _eye, _target)
	if mirror and _eye:
		mirror.follow(_eye)
		if _mirror_wait > 0:
			_mirror_wait -= 1
			if _mirror_wait == 0:
				_floor.set_shader_parameter("mirror_on", 1.0)
	if _eye is FightCamera:
		(_eye as FightCamera).set_lights(weather.now.fill * (1.0 - weather.dark * 0.80), weather.now.rim * (1.0 - weather.dark * 0.35), weather.now.ambient_color)
	for i in _torches.size():
		var gust: float = sin(_time * 11.0 + i * 2.1) * 0.12 + sin(_time * 23.0 + i) * 0.09 * weather.now.wind
		_torches[i].light_energy = weather.now.torch * (1.0 + gust) * (1.0 - weather.dark * 0.8)


func _on_struck(distance: float) -> void:
	# Light first, sound later: roughly right for a storm a street away.
	await get_tree().create_timer(distance / 90.0).timeout
	Sfx.play(&"thunder", 0.9, randf_range(0.8, 1.1))


func _surface(shader: String, values := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	NoiseBank.bind(m, ["rough", "rough_n", "cell", "cell_n", "broad"])
	for k: String in values:
		m.set_shader_parameter(k, values[k])
	return m


func _plant(a: Color, b: Color, sway: float, glow := 0.0, through := 0.55) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/leaf.gdshader")
	for pair: Array in [["tint", a], ["tint_b", b], ["sway", sway], ["glow", glow], ["through", through]]:
		m.set_shader_parameter(pair[0], pair[1])
	return m


func _place(mesh: Mesh, mat: Material, at: Transform3D, parent: Node = self, layer := 1, shadows := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = at
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _ground() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(120, 120)
	_floor = _surface("ground", {"ring": radius})
	_place(p, _floor, Transform3D.IDENTITY, self, FLOOR)


# --- Trees --------------------------------------------------------------------

func _forest() -> void:
	# A few shapes, many trees: every trunk and crown below is an instance.
	var trunks: Array[ArrayMesh] = []
	var crowns: Array[Dictionary] = []
	for i in 4:
		trunks.append(PlantKit.trunk(10.0, 0.75, 4 + i % 3, [-0.8, 0.4, 0.9, -0.2][i], i * 23 + 5))
		crowns.append(PlantKit.crown(3.7, 300 + i))
	var leaf := PlantKit.clump(6, 1.0, 0.24, 0.75, 2)
	for i in 15:
		var a := TAU * i / 15.0 + _rng.randf_range(-0.1, 0.1)
		_near_tree(Vector3(cos(a), 0, sin(a)) * _rng.randf_range(radius + 3.2, radius + 6.0), trunks[i % 4], crowns[(i * 3) % 4], leaf)
	var trunk_seats: Array = [[], [], [], []]
	var crown_seats: Array = [[], [], [], []]
	var leaf_seats: Array[Transform3D] = []
	for i in 34:
		var a := TAU * i / 34.0 + _rng.randf_range(-0.08, 0.08)
		var at := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(radius + 11.0, radius + 25.0)
		if at.distance_to(Vector3(-5, 0, -27)) < 8.0 or at.distance_to(Vector3(17, 0, -25)) < 5.0:
			continue
		var size := _rng.randf_range(1.1, 1.65)
		var base := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.95, 1.15), size)), at)
		trunk_seats[i % 4].append(base)
		for j in 2:
			var turn := _rng.randf() * TAU
			var c := base * Transform3D(Basis(Vector3.UP, turn), Vector3(cos(turn) * 1.6, 9.0 + j * 0.8, sin(turn) * 1.6))
			crown_seats[(i + j) % 4].append(c)
			for k in range(0, 420, 4):
				var s: Transform3D = crowns[(i + j) % 4].seats[k]
				leaf_seats.append(c * s.scaled_local(Vector3.ONE * 1.5))
	for v in 4:
		for pair: Array in [[trunk_seats[v], trunks[v], _bark], [crown_seats[v], crowns[v].mesh, _leaf]]:
			var seats: Array[Transform3D] = []
			seats.assign(pair[0])
			PlantKit.scatter(self, pair[1], pair[2], seats, CANOPY, 0.0, 3, true)
	PlantKit.scatter(self, leaf, _leaf, leaf_seats, CANOPY, 0.0, 10)


func _near_tree(at: Vector3, trunk: ArrayMesh, crown: Dictionary, leaf: ArrayMesh) -> void:
	var holder := Node3D.new()
	var size := _rng.randf_range(0.82, 1.18)
	holder.transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, _rng.randf_range(0.9, 1.12), size)), at)
	add_child(holder)
	var parts: Array[GeometryInstance3D] = [_place(trunk, _bark, Transform3D.IDENTITY, holder, CANOPY, true)]
	var seats: Array[Transform3D] = []
	for i in 3:
		var a := _rng.randf() * TAU
		var c := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 1.7, 9.0 + i * 0.8, sin(a) * 1.7))
		parts.append(_place(crown.mesh, _leaf, c, holder, CANOPY, true))
		for k in range(i, 420, 2):
			seats.append(c * (crown.seats[k] as Transform3D))
	for i in 5: # Vines, leafed all the way down
		var a := _rng.randf() * TAU
		var top := Vector3(cos(a) * 2.2, 8.7, sin(a) * 2.2)
		for k in int(_rng.randf_range(14, 28)):
			var p := top + Vector3(sin(k * 0.5 + i) * 0.06, -k * 0.19, cos(k * 0.4) * 0.06)
			seats.append(Transform3D(Basis(Vector3.UP, k * 2.4).rotated(Vector3.RIGHT, PI * 0.8).scaled(Vector3.ONE * 0.26), p))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = leaf
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform(i, seats[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _leaf
	mi.layers = CANOPY
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	parts.append(mi)
	occluders.append([holder, parts, 1.0])


# --- Undergrowth ---------------------------------------------------------------

func _seats(count: int, r0: float, r1: float, s0: float, s1: float, y := 0.0) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf_range(r0 * r0, r1 * r1))
		var s := _rng.randf_range(s0, s1)
		out.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.25), s)), Vector3(cos(a) * d, y, sin(a) * d)))
	return out


func _undergrowth() -> void:
	var tuft := PlantKit.clump(7, 0.34, 0.016, 0.5, 3)
	PlantKit.scatter(self, tuft, _plant(Color("4f8a35"), Color("8fae4a"), 1.7), _seats(4200, radius * 0.93, radius + 6.5, 0.7, 1.6), SMALL, 26.0, 12)
	PlantKit.scatter(self, tuft, _plant(Color("6d8038"), Color("a59a55"), 1.7), _seats(260, 4.0, radius * 0.95, 0.35, 0.75), SMALL, 24.0, 6)
	PlantKit.scatter(self, PlantKit.fern(9, 1.05), _plant(Color("2c7a3c"), Color("63a046"), 0.8), _seats(430, radius + 1.1, radius + 9.0, 0.85, 1.7), SMALL, 40.0, 10)
	PlantKit.scatter(self, PlantKit.clump(8, 1.7, 0.27, 0.72, 5), _plant(Color("235f3e"), Color("4c8a45"), 0.6), _seats(190, radius + 3.0, radius + 14.0, 0.8, 1.6), SMALL, 0.0, 8)
	_thicket()
	for c: Color in [Color("ff5d6c"), Color("ffb347"), Color("d86bff")]:
		PlantKit.scatter(self, PlantKit.clump(7, 0.3, 0.085, 0.8, 2), _plant(c, c.lightened(0.35), 0.8, 0.12), _seats(26, radius + 0.5, radius + 4.5, 0.7, 1.2), SMALL, 30.0, 6)
	# Fallen leaves and pebbles, down where the feet are.
	var litter := _seats(520, 2.0, radius + 4.0, 0.07, 0.15, 0.012)
	for i in litter.size():
		litter[i].basis = litter[i].basis * Basis(Vector3.RIGHT, -1.45 + _rng.randf_range(-0.12, 0.12))
	PlantKit.scatter(self, PlantKit.clump(1, 1.0, 0.36, 0.25, 2), _plant(Color("7a4a22"), Color("a8863a"), 0.0, 0.0, 0.1), litter, SMALL, 16.0, 8)
	PlantKit.scatter(self, PlantKit.boulder(9, 8), _surface("rock", {"tint": Color("8a8674"), "moss_amount": 0.1}), _seats(420, 1.0, radius + 3.0, 0.018, 0.06), SMALL, 14.0, 8)
	# Glowing fungus at the feet of the big trees: small, dim, blooming a little.
	var fungus := StandardMaterial3D.new()
	fungus.albedo_color = Color("2f7f86")
	fungus.emission_enabled = true
	fungus.emission = Color("4fe0d0")
	fungus.emission_energy_multiplier = 1.5
	fungus.roughness = 0.4
	var spots: Array[Transform3D] = []
	for i in 22:
		var a := _rng.randf() * TAU
		var hub := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(radius + 1.6, radius + 5.0)
		for k in _rng.randi_range(3, 7):
			spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.6)), hub + Vector3(_rng.randfn() * 0.22, 0, _rng.randfn() * 0.22)))
	PlantKit.scatter(self, PlantKit.mushroom(), fungus, spots, SMALL, 34.0, 6)


## A hedge of leafy mounds far back, so the forest never thins to bare horizon.
func _thicket() -> void:
	var mound := PlantKit.crown(3.2, 900)
	var leaf := PlantKit.clump(5, 1.5, 0.34, 0.7, 2)
	var mounds: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	for i in 76:
		var a := TAU * i / 76.0 + _rng.randf_range(-0.05, 0.05)
		var at := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(radius + 10.0, radius + 22.0)
		if at.distance_to(Vector3(-5, 0, -27)) < 11.0 or at.distance_to(Vector3(17, 0, -23)) < 6.5:
			continue
		var s := _rng.randf_range(0.7, 1.25)
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.2, s * 0.95, s * 1.2)), at)
		mounds.append(t)
		for k in range(i % 6, 420, 6):
			leaves.append(t * (mound.seats[k] as Transform3D))
	# A taller, softer row behind that closes the horizon.
	for i in 44:
		var a := TAU * i / 44.0 + _rng.randf_range(-0.04, 0.04)
		var at := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(radius + 26.0, radius + 31.0)
		var s := _rng.randf_range(1.5, 2.3)
		mounds.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s, s * 1.3)), at))
	var green := _plant(Color("2a6640"), Color("4f8f45"), 0.3)
	PlantKit.scatter(self, mound.mesh, green, mounds, 1, 0.0, 6)
	PlantKit.scatter(self, leaf, green, leaves, SMALL, 0.0, 10)


func _ring_stones() -> void:
	var stone := _surface("rock", {"tint": Color("8c958a"), "moss_amount": 0.75})
	var groups: Array = [[], [], []]
	for i in 22:
		var a := TAU * i / 22.0 + _rng.randf_range(-0.05, 0.05)
		var r := _rng.randf_range(0.35, 0.85)
		var at := Vector3(cos(a), 0, sin(a)) * (radius + 0.9 + r * 0.4)
		groups[i % 3].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(1.25, 1.15, 0.95) * r), at + Vector3(0, r * 0.25, 0)))
	for i in 3:
		var seats: Array[Transform3D] = []
		seats.assign(groups[i])
		PlantKit.scatter(self, PlantKit.boulder(40 + i, 28), stone, seats, 1, 0.0, 6, true)
	var wood := _surface("bark", {"tint": Color("6b4a30")})
	var flame := _plant(Color("ff9a2a"), Color("ffd24a"), 3.4, 9.0)
	var post := CylinderMesh.new()
	post.top_radius = 0.07
	post.bottom_radius = 0.1
	post.height = 2.3
	var tongue := PlantKit.clump(7, 0.42, 0.085, 0.2, 4)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var at := Vector3(cos(a), 0, sin(a)) * (radius + 0.55)
		_place(post, wood, Transform3D(Basis.IDENTITY, at + Vector3(0, 1.15, 0)), self, 1, true)
		_place(tongue, flame, Transform3D(Basis.IDENTITY, at + Vector3(0, 2.28, 0)))
		var l := OmniLight3D.new()
		l.position = at + Vector3(0, 2.6, 0)
		l.light_color = Color("ffa65c")
		l.omni_range = 7.5
		l.light_volumetric_fog_energy = 1.6
		l.distance_fade_enabled = true
		l.distance_fade_begin = 26.0
		add_child(l)
		_torches.append(l)


func _temple(at: Vector3) -> void:
	var stone := _surface("rock", {"tint": Color("8b9488"), "blocks": 0.63, "moss_amount": 0.85})
	var dark := _surface("rock", {"tint": Color("4a544d"), "moss_amount": 0.4})
	var bone := _surface("rock", {"tint": Color("ded9bd"), "moss_amount": 0.45})
	var holder := Node3D.new()
	holder.position = at
	add_child(holder)
	for i in 5:
		var w := 14.0 - i * 2.4
		_place(_box(Vector3(w, 1.9, w)), stone, Transform3D(Basis.IDENTITY, Vector3(0, 0.95 + i * 1.9, 0)), holder)
		_place(_box(Vector3(w + 0.3, 0.22, w + 0.3)), dark, Transform3D(Basis.IDENTITY, Vector3(0, 1.8 + i * 1.9, 0)), holder)
	_place(_box(Vector3(2.6, 3.4, 1.0)), dark, Transform3D(Basis.IDENTITY, Vector3(0, 1.7, 6.8)), holder)
	for i in 10:
		_place(_box(Vector3(3.6, 0.34, 0.9)), stone, Transform3D(Basis.IDENTITY, Vector3(0, 0.17 + i * 0.34, 10.6 - i * 0.4)), holder)
	# The skull that has watched every one of these fights.
	var head := Vector3(0, 11.6, 1.0)
	var dome := SphereMesh.new()
	dome.radius = 2.3
	dome.height = 4.2
	_place(dome, bone, Transform3D(Basis.IDENTITY, head), holder)
	_place(_box(Vector3(2.7, 1.9, 2.6)), bone, Transform3D(Basis.IDENTITY, head + Vector3(0, -1.7, 0.7)), holder)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ff7a2a")
	glow.emission_enabled = true
	glow.emission = Color("ff6a1a")
	glow.emission_energy_multiplier = 3.5
	for s: float in [-1.0, 1.0]:
		var socket := SphereMesh.new()
		socket.radius = 0.72
		socket.height = 1.44
		_place(socket, dark, Transform3D(Basis.IDENTITY, head + Vector3(s * 0.95, 0.0, 1.75)), holder)
		var coal := SphereMesh.new()
		coal.radius = 0.26
		coal.height = 0.52
		_place(coal, glow, Transform3D(Basis.IDENTITY, head + Vector3(s * 0.95, 0.0, 2.36)), holder)
		var fang := CylinderMesh.new()
		fang.top_radius = 0.34
		fang.bottom_radius = 0.02
		fang.height = 1.7
		_place(fang, bone, Transform3D(Basis.IDENTITY, head + Vector3(s * 0.85, -3.2, 1.75)), holder)


func _waterfall(at: Vector3) -> void:
	var rock := _surface("rock", {"tint": Color("6f7d74"), "moss_amount": 0.8})
	var seats: Array[Transform3D] = []
	for i in 7:
		var r := _rng.randf_range(2.6, 4.0)
		seats.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * r), at + Vector3(_rng.randf_range(-4, 4), i * 1.6, _rng.randf_range(-3, -1))))
	PlantKit.scatter(self, PlantKit.boulder(71, 30), rock, seats, 1, 0.0, 1)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(2.8, 11.5)
	sheet.orientation = PlaneMesh.FACE_Z
	var falls := ShaderMaterial.new()
	falls.shader = load("res://shaders/falls.gdshader")
	NoiseBank.bind(falls, ["rough"])
	_place(sheet, falls, Transform3D(Basis.IDENTITY, at + Vector3(0, 5.7, 2.0)))
	var pool := CylinderMesh.new()
	pool.top_radius = 4.2
	pool.bottom_radius = 4.2
	pool.height = 0.05
	var water := ShaderMaterial.new()
	water.shader = load("res://shaders/pool.gdshader")
	NoiseBank.bind(water, ["rough_n"])
	_place(pool, water, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 4.0)))


static func _soft_dot() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color.WHITE)
	g.gradient.set_color(1, Color(1, 1, 1, 0))
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	return g


func _fireflies() -> void:
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 7.0
	p.preprocess = 7.0
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(15, 2.2, 15)
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = 0.1
	m.initial_velocity_max = 0.45
	m.spread = 180.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.5
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.95, 0.5)
	mat.albedo_texture = _soft_dot()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 2.5
	mat.distance_fade_max_distance = 5.0
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.9, 0.4)
	mat.emission_energy_multiplier = 4.0
	q.material = mat
	p.draw_pass_1 = q
	p.position = Vector3(0, 2.4, 0)
	add_child(p)
