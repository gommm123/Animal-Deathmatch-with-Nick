class_name FxLayer
extends Node3D
## Makes contact physical. Nothing is drawn over the fight: fur comes loose,
## flesh jolts, blood flies the way the blow went, soaks into whoever it lands
## on, runs, drips, pools and gets walked through. Heavy blows hand over to
## XrayMoment, which shows what broke.

const MAX_BITS := 460
const MAX_SPLATS := 240
const MAX_PUFFS := 90
const GRAVITY := 9.0

var stage: FightStage
var shake := 0.0
## 0..1: how far the world has dropped back behind a big hit.
var drama := 0.0
var animals: Array[Animal] = []
var xray := XrayMoment.new()

var _bits: Array[Dictionary] = []
var _splats: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _drip := {}
var _step := {}
var _stop_until := 0
var _clock := 0.0
var _drops := MultiMesh.new()
var _chips := MultiMesh.new()
var _splat_mesh := MultiMesh.new()
var _haze := MultiMesh.new()
var _lens := ColorRect.new()


func _ready() -> void:
	xray.stage = stage
	xray.broke.connect(_on_broke)
	add_child(xray)
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 8
	drop.rings = 4
	var wet_skin := StandardMaterial3D.new()
	wet_skin.vertex_color_use_as_albedo = true
	wet_skin.vertex_color_is_srgb = true
	wet_skin.roughness = 0.12
	wet_skin.metallic_specular = 0.7
	_setup_multimesh(_drops, drop, MAX_BITS, wet_skin)
	var shard := PrismMesh.new()
	shard.size = Vector3.ONE
	var dry := StandardMaterial3D.new()
	dry.vertex_color_use_as_albedo = true
	dry.vertex_color_is_srgb = true
	dry.roughness = 0.75
	_setup_multimesh(_chips, shard, MAX_BITS, dry)
	var pool := PlaneMesh.new()
	pool.size = Vector2(2.6, 2.6)
	var wet := ShaderMaterial.new()
	wet.shader = load("res://shaders/splat.gdshader")
	_setup_multimesh(_splat_mesh, pool, MAX_SPLATS, wet)
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	var haze := ShaderMaterial.new()
	haze.shader = load("res://shaders/haze.gdshader")
	_haze.use_custom_data = true
	_setup_multimesh(_haze, card, MAX_PUFFS, haze)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/lens.gdshader")
	_lens.material = glass
	_lens.visible = false
	layer.add_child(_lens)


func _setup_multimesh(mm: MultiMesh, mesh: Mesh, count: int, mat: Material) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
	add_child(mi)


func connect_combat(combat: CombatSystem, fighters: Array[Animal]) -> void:
	animals = fighters
	combat.hit.connect(on_hit)
	combat.whiffed.connect(func(_a: Animal, _p: BodyPart, v: Vector3) -> void:
		Sfx.play(&"whoosh", clampf(v.length() / 15.0, 0.3, 0.9)))
	combat.bite_missed.connect(func(_a: Animal, _at: Vector3) -> void: Sfx.play(&"snap", 0.6))
	combat.pounced.connect(on_pounce)
	for a in fighters:
		a.fell.connect(func() -> void: _on_fall(a))
		a.leap.launched.connect(func(k: float) -> void:
			dust(_ground_under(a), 3 + int(k * 5))
			Sfx.play(&"whoosh", 0.5 + k * 0.5, 0.75))
		a.leap.landed.connect(func(clean: bool) -> void:
			if not clean:
				dust(_ground_under(a), 5))
		a.bite.roll_started.connect(func() -> void:
			Sfx.play(&"roar_" + a.spec.id, 1.0, 0.8)
			dust(_ground_under(a), 8)
			stage.camera.punch(a.part(&"head").global_position, 0.6)
			add_shake(0.5))
		a.paws.grabbed.connect(func(v: BodyPart, at: Vector3) -> void:
			tufts(v, at, Vector3.UP, 4)
			Sfx.play(&"thud", 0.5, 1.4))


func _ground_under(a: Animal) -> Vector3:
	var c := a.torso_center()
	return Vector3(c.x, 0.05, c.z)


static func red(shade := 0.0) -> Color:
	return (Color("54070b") if Settings.gore else Color("ffb52e")).darkened(shade)


# --- What each kind of blow does --------------------------------------------

func on_hit(r: HitResult) -> void:
	var w := r.weight()
	var skin := r.victim_part.skin
	if skin:
		skin.take_blow(r.victim_part, r.position, r.direction, {&"slash": 0.03, &"bite": 0.05, &"crush": 0.02, &"wrench": 0.07}.get(r.kind, 0.035 + w * 0.085))
	var shown := xray.consider(r)
	match r.kind:
		&"slash":
			_rake(r, w)
		&"bite":
			_maul(r, w)
		&"crush":
			_chew(r)
		&"wrench":
			_tear(r)
		&"ground":
			dust(r.position, 2 + int(w * 5))
			_bruise(r, w * 0.7)
			add_shake(w * 0.3)
			Sfx.play(&"thud", 0.3 + w * 0.6, 0.85)
		_:
			_batter(r, w)
	if skin and skin.blood:
		_mark_flesh(r, skin.blood)
	if r.fracture == InjuryState.Fracture.SHATTERED and skin and skin.blood: # Bone through the skin
		skin.blood.stamp(skin.blood.to_bind(r.victim_part, r.position), 0.15, 0.7)
		skin.blood.run_from(r.victim_part, r.victim_part.to_local(r.position), 0.5, 0.055)
		spray(r.position, -r.direction, 10, 2.4)
	if shown:
		Sfx.play(&"boom", 0.9 if xray.kind == XrayMoment.Kind.FULL else 0.5)
		stage.camera.punch(r.position, 0.4)
	elif r.fracture != InjuryState.Fracture.NONE:
		_on_broke(r, r.position)
		freeze(0.09)


## What is really gone from this region decides what is seen to be gone: the
## picture is drawn from the injury, never the other way round.
func _mark_flesh(r: HitResult, map: BloodMap) -> void:
	var z := r.zone if r.zone else r.victim_part.zone_at(r.position)
	var at := map.to_bind(r.victim_part, r.position)
	if r.kind in [&"bite", &"crush", &"wrench"]:
		var gone := z.flesh * 0.01
		map.stamp(at, 0.11 + gone * 0.15, 0.10 + gone * 0.95, 2)
	elif r.kind == &"slash" and z.flesh > 6.0:
		map.stamp(at, 0.09, 0.05 + z.flesh * 0.004, 2)
	if r.fracture != InjuryState.Fracture.NONE:
		map.swell(at, 0.17, 0.75 if r.fracture == InjuryState.Fracture.SHATTERED else 0.5)
		map.stamp(at, 0.20, 0.6, 1)


## The bone goes: heard, and thrown in splinters.
func _on_broke(r: HitResult, at: Vector3) -> void:
	if r.fracture != InjuryState.Fracture.NONE:
		var bad := r.fracture == InjuryState.Fracture.SHATTERED
		Sfx.play(&"bone", 1.1 if bad else 0.95, 0.85 if bad else 1.0)
		for i in 34 if bad else 18:
			_bit(at + _loose(0.05), _loose(randf_range(0.4, 1.0) * (3.4 if bad else 2.2)) + r.direction * 0.8, Color("cfc7b0").darkened(randf() * 0.35), Vector3(randf_range(0.004, 0.018), randf_range(0.008, 0.042), randf_range(0.002, 0.008)), &"chip")
		add_shake(0.55 if bad else 0.4)
	elif r.victim_part.spec.group in [&"head", &"jaw"]:
		Sfx.play(&"skull", 0.8)
		add_shake(0.3)


func _bruise(r: HitResult, w: float) -> void:
	var skin := r.victim_part.skin
	if skin and skin.blood:
		skin.blood.stamp(skin.blood.to_bind(r.victim_part, r.position), 0.13 + w * 0.13, 0.16 + w * 0.5, 1)


func _batter(r: HitResult, w: float) -> void:
	var p := r.victim_part
	var blood := p.skin.blood if p.skin else null
	_bruise(r, w)
	tufts(p, r.position, r.direction, int(w * 9))
	if w > 0.35:
		dust(Vector3(r.position.x, 0.05, r.position.z), int(w * 5))
	# Hitting an open wound bursts it.
	if p.injury.cuts > 8.0:
		spray(r.position, r.direction, 5 + int(w * 14), 2.0 + w * 3.0)
		mist(r.position, r.direction, 2)
		if blood:
			blood.stamp(blood.to_bind(p, r.position), 0.12, 0.35)
	if p.spec.group in [&"head", &"jaw"] and r.force > 3.0 and blood:
		_bleed_from_nose(p.animal, clampf(r.force / 9.0, 0.3, 1.0), r.direction)
	if w > 0.5:
		_emphasise(r.position, w * 0.6)
	add_shake(w * w * 0.95)
	freeze(0.02 + w * 0.06 if w > 0.25 else 0.0)
	Sfx.play(&"smash" if w > 0.45 else &"thud", 0.35 + w * 0.9, 1.1 - w * 0.35)


## A head blow hard enough to matter shows at the nose and mouth.
func _bleed_from_nose(a: Animal, much: float, way: Vector3) -> void:
	var head := a.part(&"head")
	var nose := head.spec_to_global(a.spec.mouth + Vector2(4, -8))
	var b := head.skin.blood
	b.stamp(b.to_bind(head, nose), 0.10, 0.35 + much * 0.4)
	b.run_from(head, head.to_local(nose), 0.25 + much * 0.3, 0.04)
	spray(nose, (way + a.forward() * 0.5).normalized(), int(4 + much * 14), 1.8 + much * 3.2)
	mist(nose, way, 1 + int(much * 2))


## Claws: parallel furrows in the direction the paw was really travelling.
func _rake(r: HitResult, w: float) -> void:
	var p := r.victim_part
	var way := r.direction
	var deep := clampf(r.damage / 16.0, 0.15, 1.0)
	if p.skin and p.skin.blood:
		var b := p.skin.blood
		var core := p.world_com()
		var out := (r.position - core).normalized()
		var along := way.slide(out).normalized() if way.slide(out).length() > 0.15 else Vector3.DOWN.slide(out).normalized()
		var across := along.cross(out).normalized()
		for lane: float in [-1.0, 0.0, 1.0]:
			var at := r.position + across * lane * 0.075
			b.smear(b.to_bind(p, at - along * 0.10), b.to_bind(p, at + along * (0.13 + deep * 0.14)), 0.055, 0.30 + deep * 0.55)
		b.run_from(p, p.to_local(r.position + along * 0.1), 0.25 + deep * 0.4, 0.045)
		_bloody(r.attacker_part, r.attacker_part.tip(), 0.11, 0.25 + deep * 0.3)
	spray(r.position, way, 5 + int(r.damage * 0.9), 2.6 + w * 4.4, 0.35)
	tufts(p, r.position, way, 3 + int(deep * 7))
	if deep > 0.45:
		mist(r.position, way, 2)
		_emphasise(r.position, 0.25 + w * 0.25)
	add_shake(0.08 + w * 0.25)
	freeze(0.02 + w * 0.04)
	Sfx.play(&"slash", 0.5 + w * 0.6)
	if deep > 0.3:
		Sfx.play(&"splat", 0.4 + deep * 0.4)


## Teeth: deep, wet and local. The muzzle comes away red.
func _maul(r: HitResult, w: float) -> void:
	var p := r.victim_part
	if p.skin and p.skin.blood:
		var b := p.skin.blood
		b.stamp(b.to_bind(p, r.position), 0.19 + w * 0.05, 0.85)
		for i in 3:
			b.run_from(p, p.to_local(r.position + _loose(0.07)), randf_range(0.35, 0.75), 0.055)
	_bloody(r.attacker_part, r.position, 0.21, 0.6)
	_bloody(r.attacker.part(&"jaw"), r.position, 0.18, 0.6)
	spray(r.position, Vector3.UP * 0.5 - r.direction * 0.6, 20 + int(w * 14), 2.8)
	mist(r.position, Vector3.UP, 3)
	tufts(p, r.position, Vector3.UP, 7)
	add_shake(0.4)
	freeze(0.07)
	_emphasise(r.position, 0.4)
	Sfx.play(&"chomp", 1.0)
	Sfx.play(&"splat", 0.8)


func _chew(r: HitResult) -> void:
	var p := r.victim_part
	if p.skin and p.skin.blood:
		p.skin.blood.stamp(p.skin.blood.to_bind(p, r.position), 0.17, 0.35)
		p.skin.blood.run_from(p, p.to_local(r.position), 0.5, 0.05)
	_bloody(r.attacker_part, r.position, 0.22, 0.3)
	spray(r.position, Vector3(0, 0.7, 0), 9, 2.0)
	Sfx.play(&"chomp", 0.5, 0.8)
	Sfx.play(&"splat", 0.5, 0.8)


## The death roll: flesh turned against itself.
func _tear(r: HitResult) -> void:
	var p := r.victim_part
	if p.skin and p.skin.blood:
		p.skin.blood.stamp(p.skin.blood.to_bind(p, r.position), 0.26, 0.8)
	_bloody(r.attacker_part, r.position, 0.26, 0.5)
	for i in 3: # Flung out all the way round.
		spray(r.position, _loose(1.0), 11, 5.0, 0.4)
	mist(r.position, Vector3.UP, 4)
	tufts(p, r.position, Vector3.UP, 12)
	dust(Vector3(r.position.x, 0.05, r.position.z), 7)
	add_shake(0.8)
	freeze(0.05)
	_emphasise(r.position, 0.6)
	Sfx.play(&"smash", 0.9, 0.9)
	Sfx.play(&"splat", 1.0)


func on_pounce(a: Animal, foe: Animal, at: Vector3, force: float) -> void:
	var w := clampf(force / 26.0, 0.2, 1.0)
	dust(Vector3(at.x, 0.05, at.z), 8)
	var near := foe.part(&"chest")
	tufts(near, at, a.forward(), 8)
	if near.skin:
		near.skin.take_blow(near, at, a.forward(), 0.06 + w * 0.06)
	add_shake(0.3 + w * 0.45)
	freeze(0.04 + w * 0.04)
	_emphasise(at, 0.35 + w * 0.3)
	Sfx.play(&"smash", 0.5 + w * 0.5, 1.0)


func _on_fall(a: Animal) -> void:
	dust(_ground_under(a), 7)
	Sfx.play(&"thud", 0.6, 0.7)
	for p in a.part_list: # Whatever is bloody leaves its mark where it lands.
		if p.injury.cuts > 6.0 and p.global_position.y < 1.0:
			splat(Vector3(p.global_position.x, 0, p.global_position.z), randf_range(0.10, 0.2) + p.injury.cuts * 0.002, _loose(1.0), 1.6)


## Blood on whoever drew it.
func _bloody(p: BodyPart, at: Vector3, radius: float, amount: float) -> void:
	if p.skin and p.skin.blood:
		p.skin.blood.stamp(p.skin.blood.to_bind(p, at), radius, amount)


func _emphasise(at: Vector3, power: float) -> void:
	if xray.kind != XrayMoment.Kind.FULL:
		stage.camera.punch(at, power)
	drama = maxf(drama, power)


func add_shake(amount: float) -> void:
	shake = minf(1.0, shake + amount * Settings.screen_shake * Tuning.active().screen_shake)


## Brief full stop on impact, measured in real time.
func freeze(seconds: float) -> void:
	if not Settings.hit_stop or seconds <= 0.0 or xray.kind != XrayMoment.Kind.NONE or DisplayServer.get_name() == "headless":
		return
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(seconds * 1000.0 * Tuning.active().hit_stop))


func is_frozen() -> bool:
	return Time.get_ticks_msec() < _stop_until


# --- Things in the air -------------------------------------------------------

func _loose(speed: float) -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * speed


## Blood thrown along `dir`; `spread` 0 is a jet, 1 is everywhere.
func spray(at: Vector3, dir: Vector3, count: int, speed: float, spread := 0.65) -> void:
	for i in count:
		var fast := randf()
		var v := (dir + _loose(spread * randf_range(0.4, 1.0))) * lerpf(0.25, 1.0, fast) * speed + Vector3(0, randf_range(0.2, 1.7), 0)
		var fat := randf_range(0.0025, 0.007) if randf() < 0.85 else randf_range(0.008, 0.013)
		_bit(at + _loose(0.03), v, red(randf() * 0.4), Vector3.ONE * fat, &"wet")


## Hair knocked or pulled out, in the animal's own colours.
func tufts(p: BodyPart, at: Vector3, dir: Vector3, count: int) -> void:
	if p.animal.spec.id == &"crocodile":
		return
	var tone: Color = {&"bear": Color("3a2a1c"), &"gorilla": Color("3b3733"), &"tiger": Color("7a4620")}.get(p.animal.spec.id, Color.DIM_GRAY)
	for i in count:
		_bit(at + _loose(0.08), dir * randf_range(0.2, 1.6) + _loose(randf_range(0.4, 1.7)) + Vector3(0, 0.7, 0), tone.lightened(randf() * 0.25).darkened(randf() * 0.4), Vector3(0.0035, randf_range(0.03, 0.085), 0.0035), &"hair")


func dust(at: Vector3, count: int) -> void:
	for i in count:
		var a := randf() * TAU
		_puff(at + Vector3(cos(a), 0.05, sin(a)) * randf_range(0.1, 0.7), Vector3(cos(a), randf_range(0.15, 0.6), sin(a)) * randf_range(0.3, 1.1), randf_range(0.5, 1.15), randf_range(0.7, 1.3), Color(0.40, 0.33, 0.25, 0.30))


func mist(at: Vector3, dir: Vector3, count: int) -> void:
	for i in count:
		_puff(at + _loose(0.05), dir * randf_range(0.3, 1.4) + _loose(0.4), randf_range(0.22, 0.5), randf_range(0.28, 0.6), Color(red(0.1), 0.42))


func _puff(p: Vector3, v: Vector3, size: float, life: float, c: Color) -> void:
	if _puffs.size() >= MAX_PUFFS:
		_puffs.pop_front()
	_puffs.append({"p": p, "v": v, "s": size, "life": life, "c": c.srgb_to_linear(), "t": 0.0, "seed": randf()})


func _bit(p: Vector3, v: Vector3, c: Color, size: Vector3, kind: StringName) -> void:
	if _bits.size() >= MAX_BITS:
		_bits.pop_front()
	_bits.append({"p": p, "v": v, "c": c, "s": size, "k": kind, "t": 0.0, "turn": _loose(1.0), "rate": randf_range(4.0, 16.0), "spun": randf() * TAU})


## A mark on the ground. `long` stretches it the way it was travelling.
func splat(at: Vector3, r: float, way := Vector3.RIGHT, long := 1.0) -> void:
	way.y = 0.0
	_splats.append({"p": Vector3(at.x, 0.012 + randf() * 0.004, at.z), "r": r, "c": red(0.12 + randf() * 0.2).srgb_to_linear(), "way": way.normalized() if way.length() > 0.05 else Vector3.RIGHT, "long": long})
	if _splats.size() > MAX_SPLATS:
		_splats.pop_front()
	_write_splats()


func _process(delta: float) -> void:
	var real := minf(delta / maxf(Engine.time_scale, 0.001), 0.05) if xray.cinematic else delta
	_clock += delta
	xray.step(real)
	stage.arena.set_dark(xray.dark())
	shake = maxf(0.0, shake - (real if xray.kind != XrayMoment.Kind.NONE else delta) * 2.4)
	drama = maxf(0.0, drama - delta * 1.7)
	stage.arena.set_drama(maxf(smoothstep(0.35, 0.95, drama) * 0.4, stage.camera.finale * 0.75))
	_fly(delta)
	for a in animals:
		_drips(a, delta)
		_tracks(a, delta)
		_feeding(a, delta)
	_look_through_the_eyes(real)


func _fly(delta: float) -> void:
	var landed := false
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		b.t += delta
		b.spun += delta * float(b.rate)
		var hair: bool = b.k == &"hair"
		b.v.y -= GRAVITY * delta * (0.22 if hair else 1.0)
		if hair: # Air catches it at once.
			b.v = (b.v as Vector3) * exp(-delta * 3.4)
		b.p += b.v * delta
		if b.p.y <= 0.02:
			if b.k == &"wet":
				var v: Vector3 = b.v
				var level_speed := Vector2(v.x, v.z).length()
				splat(b.p, (b.s as Vector3).x * randf_range(4.0, 8.0), v, clampf(1.0 + level_speed * 0.55, 1.0, 3.4))
				_bits.remove_at(i)
			elif b.v != Vector3.ZERO:
				b.v = Vector3.ZERO
				b.rate = 0.0
				b.p.y = 0.02
		if b.t > (7.0 if b.k == &"chip" else 3.2):
			if i < _bits.size() and _bits[i] == b:
				_bits.remove_at(i)
	var drops := 0
	var chips := 0
	for b in _bits:
		if b.k == &"wet":
			var v: Vector3 = b.v
			var dir := v.normalized() if v.length() > 0.1 else Vector3.UP
			var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
			var r: float = (b.s as Vector3).x * 2.0
			_drops.set_instance_transform(drops, Transform3D(Basis(side * r, dir * r * clampf(v.length() * 0.75, 1.0, 5.5), side.cross(dir) * r), b.p))
			_drops.set_instance_color(drops, b.c)
			drops += 1
		else:
			_chips.set_instance_transform(chips, Transform3D(Basis(b.turn, float(b.spun)).scaled_local(b.s), b.p))
			_chips.set_instance_color(chips, b.c)
			chips += 1
	_drops.visible_instance_count = drops
	_chips.visible_instance_count = chips
	for i in range(_puffs.size() - 1, -1, -1):
		var q := _puffs[i]
		q.t += delta
		q.v = (q.v as Vector3) * exp(-delta * 2.6)
		q.p += q.v * delta
		if q.t >= q.life:
			_puffs.remove_at(i)
	_haze.visible_instance_count = _puffs.size()
	for i in _puffs.size():
		var q := _puffs[i]
		var k: float = q.t / q.life
		_haze.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(q.s) * (0.55 + sqrt(k) * 0.9)), q.p))
		_haze.set_instance_color(i, q.c)
		_haze.set_instance_custom_data(i, Color(k, q.seed, 0, 0))


func _write_splats() -> void:
	_splat_mesh.visible_instance_count = _splats.size()
	for i in _splats.size():
		var s := _splats[i]
		var way: Vector3 = s.way
		var side := way.cross(Vector3.UP)
		_splat_mesh.set_instance_transform(i, Transform3D(Basis(way * float(s.r) * float(s.long), Vector3.UP, side * float(s.r)), s.p))
		_splat_mesh.set_instance_color(i, s.c)


## Open wounds keep dripping, faster the worse they are; a bleeding animal that
## stays down lies in a pool that grows.
func _drips(a: Animal, dt: float) -> void:
	if a.health.dead and a.health.cause != &"bled_out":
		return
	for p in a.part_list:
		if p.injury.bleeding < 0.08:
			continue
		_drip[p] = float(_drip.get(p, 0.0)) + dt * clampf(p.injury.bleeding * 5.0, 0.8, 12.0)
		if _drip[p] < 1.0:
			continue
		_drip[p] = 0.0
		var low := p.global_position.y < 0.65 and not a.balance.is_standing()
		for w: Dictionary in p.injury.wounds:
			if w.kind != &"bruise" and randf() < 0.5:
				var at := p.to_global(w.pos)
				if low:
					_pool(at, p.injury.bleeding)
				else:
					_bit(at, p.linear_velocity * 0.4 + _loose(0.2), red(randf() * 0.3), Vector3.ONE * randf_range(0.006, 0.011), &"wet")
				break
	# A badly rattled head leaks from the nose.
	if a.health.concussion > 0.55 and randf() < dt * 2.2 * a.health.concussion:
		var head := a.part(&"head")
		_bit(head.spec_to_global(a.spec.mouth + Vector2(4, -4)), head.linear_velocity * 0.5, red(0.1), Vector3.ONE * 0.008, &"wet")


func _pool(at: Vector3, bleeding: float) -> void:
	for s in _splats:
		if Vector2(s.p.x - at.x, s.p.z - at.z).length() < 0.42 and s.long < 1.5:
			s.r = minf(float(s.r) + 0.010 + bleeding * 0.010, 0.62)
			_write_splats()
			return
	splat(at, 0.09)


## Feet that have been in blood print it on the stone until it wears off.
func _tracks(a: Animal, dt: float) -> void:
	if a.skin == null or a.skin.blood == null:
		return
	for p in a.part_list:
		if not (p.spec.id in [&"forearm_l", &"forearm_r", &"shin_l", &"shin_r"]):
			continue
		var was: Dictionary = _step.get_or_add(p, {"down": true, "ink": 0.0})
		var tip := p.tip()
		if a.skin.blood.read(a.skin.blood.to_bind(p, tip)) > 0.22:
			was.ink = 1.0
		elif p.grounded and was.ink < 0.7:
			for s in _splats: # Trod in it.
				if s.r > 0.10 and Vector2(s.p.x - tip.x, s.p.z - tip.z).length() < float(s.r):
					was.ink = 1.0
					break
		if p.grounded and not was.down and was.ink > 0.12:
			splat(tip, 0.055 + 0.055 * was.ink, a.forward(), 1.5)
			was.ink = maxf(0.0, was.ink - 0.16)
		was.down = p.grounded
		was.ink = maxf(0.0, was.ink - dt * 0.02)


## Jaws that are locked on keep the blood coming, and thrashing throws it.
func _feeding(a: Animal, dt: float) -> void:
	var v := a.bite.gripped
	if v == null:
		return
	_drip[a] = float(_drip.get(a, 0.0)) + dt * (3.0 + v.animal.struggle * 9.0 + (12.0 if a.bite.rolling else 0.0))
	if _drip[a] < 1.0:
		return
	_drip[a] = 0.0
	var at := a.bite.mouth_point()
	spray(at, v.velocity_at(at) * 0.25 + Vector3.DOWN * 0.2, 2 + int(v.animal.struggle * 4.0), 1.2)
	if v.skin and v.skin.blood:
		v.skin.blood.stamp(v.skin.blood.to_bind(v, at), 0.15, 0.10)
	_bloody(a.part(&"head"), at, 0.16, 0.06)


## Only the player's own concussion touches the picture and the sound, and only
## when they are alone on this side of the screen.
func _look_through_the_eyes(real: float) -> void:
	var daze := 0.0
	if xray.cinematic and Game.mode == Game.Mode.CPU and not animals.is_empty() and not animals[0].health.dead:
		daze = AnimalSkin.daze(animals[0].health)
	var glass := _lens.material as ShaderMaterial
	var now := move_toward(float(glass.get_shader_parameter("daze") if glass.get_shader_parameter("daze") != null else 0.0), daze, real * 1.6)
	var inside := xray.level if xray.kind == XrayMoment.Kind.FULL else xray.level * 0.5
	glass.set_shader_parameter("daze", now)
	glass.set_shader_parameter("inside", inside)
	_lens.visible = now > 0.01 or inside > 0.01
	Sfx.muffle(maxf(now * 0.85, inside * 0.7))
