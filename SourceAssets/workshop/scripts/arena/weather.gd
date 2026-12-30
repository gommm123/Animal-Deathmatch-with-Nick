class_name Weather
extends Node3D
## Sun, sky, haze, rain and storms. Each condition is a set of numbers; the
## weather is always blending from where it is to where it is going, and one
## sun direction drives the light, the sky, the shafts and the haze.

signal struck(distance: float)

enum Kind { CLEAR, MIST, RAIN, STORM }

const NAMES: Array[String] = ["CLEAR", "MIST", "RAIN", "STORM"]
const SUN := Vector3(-0.74, 0.60, 0.30)

const STATES := {
	Kind.CLEAR: {
		"sun": 2.15, "sun_color": Color("ffe2b4"), "ambient": 0.62, "ambient_color": Color("a9c6cf"),
		"zenith": Color("1f5f86"), "horizon": Color("9cc4b4"), "cover": 0.36, "cloud_lit": Color("fff3df"), "cloud_dark": Color("7f9ba3"), "disc": 1.0,
		"haze": Color("6fa79b"), "haze_depth": 62.0, "haze_amount": 0.74, "mist": 0.0035, "shaft": 7.0, "beam": 0.16,
		"wet": 0.16, "rain": 0.0, "wind": 0.8, "exposure": 0.92, "fill": 0.55, "rim": 1.1, "torch": 1.6, "saturation": 1.12,
	},
	Kind.MIST: {
		"sun": 1.9, "sun_color": Color("ffd79a"), "ambient": 0.62, "ambient_color": Color("8fb8bd"),
		"zenith": Color("24546a"), "horizon": Color("8fb09a"), "cover": 0.5, "cloud_lit": Color("f3e4c4"), "cloud_dark": Color("6d8a8c"), "disc": 0.85,
		"haze": Color("5f9a8c"), "haze_depth": 46.0, "haze_amount": 0.84, "mist": 0.0055, "shaft": 8.0, "beam": 0.30,
		"wet": 0.38, "rain": 0.0, "wind": 0.6, "exposure": 0.95, "fill": 0.62, "rim": 1.3, "torch": 2.6, "saturation": 1.12,
	},
	Kind.RAIN: {
		"sun": 0.85, "sun_color": Color("c4d6dc"), "ambient": 0.86, "ambient_color": Color("8ea9b8"),
		"zenith": Color("35505e"), "horizon": Color("7f9697"), "cover": 0.82, "cloud_lit": Color("a3b3b8"), "cloud_dark": Color("44565f"), "disc": 0.0,
		"haze": Color("56787c"), "haze_depth": 40.0, "haze_amount": 0.86, "mist": 0.005, "shaft": 2.5, "beam": 0.02,
		"wet": 0.92, "rain": 0.75, "wind": 1.5, "exposure": 1.02, "fill": 0.85, "rim": 1.5, "torch": 3.4, "saturation": 1.10,
	},
	Kind.STORM: {
		"sun": 0.45, "sun_color": Color("93a9c4"), "ambient": 0.72, "ambient_color": Color("6f86a6"),
		"zenith": Color("172638"), "horizon": Color("46586a"), "cover": 0.95, "cloud_lit": Color("66788a"), "cloud_dark": Color("222f3e"), "disc": 0.0,
		"haze": Color("33485c"), "haze_depth": 38.0, "haze_amount": 0.88, "mist": 0.005, "shaft": 0.8, "beam": 0.0,
		"wet": 1.0, "rain": 1.0, "wind": 2.6, "exposure": 1.10, "fill": 1.05, "rim": 1.9, "torch": 3.6, "saturation": 1.10,
	},
}

var kind := Kind.MIST
## What is showing right now, between two conditions.
var now := {}
## 0..1 of the current lightning flash.
var flash := 0.0
var environment: Environment
var strikes := 0

var _from := {}
var _to := {}
var _blend := 1.0
var _blend_time := 1.0
var _hold := 0.0
var _changing := false
var _next_strike := 6.0
var _flash_age := 9.0
var _flash_power := 1.0
var _drama := 0.0
var _sky: ShaderMaterial
var _sun := DirectionalLight3D.new()
var _shafts := DirectionalLight3D.new()
var _bolt := DirectionalLight3D.new()
var _rain := GPUParticles3D.new()
var _splash := GPUParticles3D.new()
var _beams := ShaderMaterial.new()
var _beams_on := true
var _rng := RandomNumberGenerator.new()
## 0..1: how far the lights are down for a look inside.
var dark := 0.0


func setup(canopy_layer: int) -> void:
	_rng.randomize()
	var dir := SUN.normalized()
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://shaders/jungle_sky.gdshader")
	_sky.set_shader_parameter("sun_dir", dir)
	NoiseBank.bind(_sky, ["rough"])
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	var e := Environment.new()
	environment = e
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_sky_contribution = 0.35
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# ACES gives highlights a shoulder to roll over instead of clipping.
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 7.0
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = 11.0
	e.fog_depth_curve = 0.8
	e.fog_sky_affect = 0.06
	e.volumetric_fog_length = 44.0
	e.volumetric_fog_anisotropy = 0.3
	e.volumetric_fog_detail_spread = 1.6
	e.volumetric_fog_ambient_inject = 0.0
	e.volumetric_fog_sky_affect = 0.85
	e.ssao_radius = 0.75
	e.ssao_intensity = 2.6
	e.ssao_power = 1.6
	e.ssao_light_affect = 0.12
	e.ssil_radius = 2.4
	e.ssil_intensity = 0.7
	e.glow_intensity = 0.42
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.35
	e.glow_hdr_scale = 1.6
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.0
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	# The sun that lights things: crisp near contact, soft further off.
	_aim(_sun, dir)
	_sun.shadow_enabled = true
	_sun.light_angular_distance = 1.3
	_sun.shadow_blur = 1.1
	_sun.shadow_normal_bias = 1.4
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 26.0
	_sun.directional_shadow_blend_splits = true
	_sun.light_volumetric_fog_energy = 0.0
	_sun.shadow_caster_mask = 0xFFFFF & ~canopy_layer # The canopy must not slice across the fighters...
	add_child(_sun)
	# ...so the light shafts through it come from a twin that only touches air.
	_aim(_shafts, dir)
	_shafts.shadow_enabled = true
	_shafts.light_cull_mask = 0
	_shafts.shadow_caster_mask = canopy_layer
	_shafts.light_energy = 1.0
	_shafts.light_specular = 0.0
	_shafts.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_shafts.directional_shadow_max_distance = 48.0
	_shafts.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_shafts)
	_bolt.light_color = Color("b9ccff")
	_bolt.shadow_enabled = true
	_bolt.light_energy = 0.0
	_bolt.light_specular = 0.15
	_bolt.visible = false
	_bolt.light_volumetric_fog_energy = 0.5
	_bolt.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_bolt.directional_shadow_max_distance = 26.0
	add_child(_bolt)
	_make_rain()
	_make_beams(dir)


func _aim(l: DirectionalLight3D, toward_light: Vector3) -> void:
	l.basis = Basis.looking_at(-toward_light, Vector3.UP if absf(toward_light.y) < 0.98 else Vector3.RIGHT)


## `quality` 0 low .. 3 ultra.
func apply_quality(quality: int) -> void:
	var e := environment
	e.ssao_enabled = quality >= 1
	e.ssil_enabled = quality >= 3
	e.volumetric_fog_enabled = quality >= 1
	e.glow_enabled = true
	_shafts.visible = quality >= 1
	_beams_on = quality >= 1
	_sun.light_angular_distance = 1.3 if quality >= 2 else 0.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality >= 1 else DirectionalLight3D.SHADOW_ORTHOGONAL
	_rain.amount_ratio = [0.35, 0.6, 1.0, 1.0][quality]
	if "shadow_contact_shadows_allow" in _sun:
		_sun.set("shadow_contact_shadows_allow", quality >= 2)


## `choice`: 0 = changing through the match, otherwise Kind + 1.
func begin(choice: int) -> void:
	_changing = choice <= 0
	kind = (choice - 1) as Kind if choice > 0 else [Kind.CLEAR, Kind.MIST, Kind.MIST, Kind.RAIN][_rng.randi() % 4]
	_from = STATES[kind].duplicate()
	_to = STATES[kind].duplicate()
	now = _from.duplicate()
	_blend = 1.0
	_hold = _rng.randf_range(22.0, 34.0)
	_next_strike = _rng.randf_range(3.5, 7.0)
	_write()


## Picked from the menu mid-match: drift there rather than snap.
func choose(choice: int) -> void:
	_changing = choice <= 0
	if choice > 0:
		go_to((choice - 1) as Kind, 3.0)


func go_to(next: Kind, seconds: float) -> void:
	kind = next
	_from = now.duplicate()
	_to = STATES[next]
	_blend = 0.0
	_blend_time = maxf(seconds, 0.01)


## 0..1: the world drops back behind a heavy blow.
func set_drama(k: float) -> void:
	_drama = k


func step(delta: float, eye: Camera3D, looking_at: Vector3) -> void:
	if _changing:
		_hold -= delta
		if _hold <= 0.0:
			# Weather moves one notch at a time, never sun straight to storm.
			var steps: Array = {Kind.CLEAR: [Kind.MIST], Kind.MIST: [Kind.CLEAR, Kind.RAIN], Kind.RAIN: [Kind.MIST, Kind.STORM], Kind.STORM: [Kind.RAIN]}[kind]
			go_to(steps[_rng.randi() % steps.size()], 9.0)
			_hold = _rng.randf_range(26.0, 40.0)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / _blend_time)
		var k := smoothstep(0.0, 1.0, _blend)
		for key: String in now:
			now[key] = (_from[key] as Color).lerp(_to[key], k) if now[key] is Color else lerpf(_from[key], _to[key], k)
	if kind == Kind.STORM and _blend > 0.6 and Settings.flashes:
		_next_strike -= delta
		if _next_strike <= 0.0:
			_next_strike = _rng.randf_range(9.0, 19.0)
			strike(eye, looking_at)
	_flash_age += delta
	flash = LightningBolt.brightness(_flash_age) * _flash_power if _flash_age < LightningBolt.LIFE else 0.0
	var focus := looking_at if eye == null else eye.global_position.lerp(looking_at, 0.6)
	_rain.global_position = Vector3(focus.x, 7.0, focus.z)
	_splash.global_position = Vector3(looking_at.x, 0.03, looking_at.z)
	_write()


## A bolt lands somewhere beyond the trees, in view but behind the fight.
func strike(eye: Camera3D, looking_at: Vector3) -> LightningBolt:
	strikes += 1
	var ahead := looking_at - (eye.global_position if eye else looking_at + Vector3(0, 0, 8))
	ahead.y = 0.0
	ahead = ahead.normalized().rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5))
	var distance := _rng.randf_range(42.0, 62.0)
	var foot := looking_at + ahead * distance
	var top := foot + Vector3(_rng.randf_range(-12, 12), _rng.randf_range(44, 56), _rng.randf_range(-12, 12))
	var from := eye.global_position if eye else Vector3(0, 1.4, 8)
	var b := LightningBolt.strike(top, foot, from, _rng)
	add_child(b)
	_flash_age = 0.0
	_flash_power = remap(distance, 42.0, 62.0, 1.0, 0.7)
	_aim(_bolt, (ahead * 0.72 + Vector3.UP * 0.7).normalized())
	_sky.set_shader_parameter("flash_dir", (ahead + Vector3.UP * 0.35).normalized())
	struck.emit(distance)
	return b


func _write() -> void:
	var e := environment
	var n := now
	var up := 1.0 - dark
	_sun.light_energy = n.sun * lerpf(1.0, 0.10, dark)
	_sun.light_color = n.sun_color
	_shafts.light_color = n.sun_color
	_shafts.light_volumetric_fog_energy = n.shaft * up
	_beams.set_shader_parameter("strength", n.beam * up if _beams_on else 0.0)
	_beams.set_shader_parameter("tint", n.sun_color)
	_bolt.visible = flash > 0.01
	_bolt.light_energy = flash * 3.4
	e.ambient_light_color = n.ambient_color
	e.ambient_light_energy = n.ambient * lerpf(1.0, 0.72, _drama) * lerpf(1.0, 0.13, dark) + flash * 0.35 * up
	e.tonemap_exposure = n.exposure
	e.adjustment_saturation = n.saturation
	e.fog_light_color = (n.haze as Color).lerp(Color("131b3d"), _drama).lerp(Color("03060a"), dark)
	e.fog_density = lerpf(lerpf(n.haze_amount, 0.97, _drama), 1.0, dark)
	e.fog_depth_begin = lerpf(lerpf(11.0, 6.5, _drama), 2.4, dark)
	e.fog_depth_end = lerpf(lerpf(n.haze_depth, 15.0, _drama), 7.0, dark)
	e.fog_sky_affect = lerpf(lerpf(0.06, 0.9, _drama), 1.0, dark)
	e.volumetric_fog_density = n.mist * up
	e.volumetric_fog_albedo = (n.haze as Color).lerp(Color.WHITE, 0.55)
	for pair: Array in [["zenith", "zenith"], ["horizon", "horizon"], ["cover", "cover"], ["cloud_lit", "cloud_lit"], ["cloud_dark", "cloud_dark"], ["sun_strength", "disc"], ["sun_tint", "sun_color"], ["haze", "haze"]]:
		_sky.set_shader_parameter(pair[0], n[pair[1]])
	RenderingServer.global_shader_parameter_set("wetness", n.wet)
	RenderingServer.global_shader_parameter_set("rainfall", n.rain)
	RenderingServer.global_shader_parameter_set("wind", n.wind)
	RenderingServer.global_shader_parameter_set("storm_flash", flash)
	var raining: bool = n.rain > 0.04
	_rain.emitting = raining
	_splash.emitting = raining
	_rain.visible = raining
	_splash.visible = raining


## Beams stand in a wide ring so there are always some behind the fight,
## whichever way the camera has swung.
func _make_beams(toward_sun: Vector3) -> void:
	_beams.shader = load("res://shaders/shaft.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = 30
	var tilt := Basis(Quaternion(Vector3.UP, toward_sun))
	for i in mm.instance_count:
		var a := TAU * i / mm.instance_count + r.randf_range(-0.1, 0.1)
		var foot := Vector3(cos(a), 0, sin(a)) * r.randf_range(6.0, 17.0)
		var tall := r.randf_range(15.0, 20.0)
		mm.set_instance_transform(i, Transform3D(tilt.scaled_local(Vector3(r.randf_range(1.0, 3.2), tall, 1.0)), foot + toward_sun * tall * 0.46))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _beams
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 << 10
	mi.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 40, 80))
	add_child(mi)


func _make_rain() -> void:
	_rain.amount = 1500
	_rain.lifetime = 0.75
	_rain.preprocess = 0.75
	_rain.local_coords = false
	_rain.layers = 1 << 10 # Not worth reflecting.
	_rain.visibility_aabb = AABB(Vector3(-16, -12, -16), Vector3(32, 24, 32))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(11, 1.5, 11)
	m.direction = Vector3(0.12, -1, 0.04)
	m.spread = 2.0
	m.initial_velocity_min = 11.0
	m.initial_velocity_max = 14.0
	m.gravity = Vector3(0, -4, 0)
	m.particle_flag_align_y = true
	_rain.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.55)
	q.material = _drop_material(Color(0.72, 0.84, 0.92, 0.30), BaseMaterial3D.BILLBOARD_FIXED_Y, 3.0, 6.0)
	_rain.draw_pass_1 = q
	add_child(_rain)
	_splash.amount = 220
	_splash.lifetime = 0.28
	_splash.layers = 1 << 10
	_splash.visibility_aabb = AABB(Vector3(-9, -1, -9), Vector3(18, 3, 18))
	var s := ParticleProcessMaterial.new()
	s.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	s.emission_box_extents = Vector3(7, 0.0, 7)
	s.direction = Vector3.UP
	s.spread = 40.0
	s.initial_velocity_min = 0.5
	s.initial_velocity_max = 1.2
	s.gravity = Vector3(0, -7, 0)
	s.scale_min = 0.5
	_splash.process_material = s
	var d := QuadMesh.new()
	d.size = Vector2(0.034, 0.034)
	d.material = _drop_material(Color(0.8, 0.9, 0.95, 0.45), BaseMaterial3D.BILLBOARD_ENABLED, 1.0, 2.0)
	d.material.albedo_texture = _round_dot()
	_splash.draw_pass_1 = d
	add_child(_splash)


static func _round_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t


func _drop_material(c: Color, mode: BaseMaterial3D.BillboardMode, near: float, clear: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = mode
	m.albedo_color = c
	# Drops close to the lens fade out so rain never hides the fight.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = near
	m.distance_fade_max_distance = clear
	return m
