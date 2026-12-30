class_name AnimalSkin
extends Node3D
## The visible animal: one continuous skinned mesh whose bones follow the rigid
## bodies, plus a coat of drawn hair, eyes, teeth and wounds. Also poses by itself for menus.

const PATTERNS := {&"tiger": 1, &"crocodile": 2, &"hippo": 3, &"lion": 4, &"eagle": 5, &"titanis": 6}
const INKS := {&"bear": Color("0a0706"), &"gorilla": Color("08080a"), &"tiger": Color("0c0705"), &"crocodile": Color("080a06"), &"kangaroo": Color("0c0705"), &"direwolf": Color("08080a"), &"lion": Color("0c0705"), &"hippo": Color("0c0809"), &"titanis": Color("0a0706"), &"eagle": Color("0a0706")}

const LIDS := {&"bear": Color("3a2a20"), &"gorilla": Color("3a3432"), &"tiger": Color("4a3020"), &"crocodile": Color("3c4028"), &"kangaroo": Color("4a3428"), &"direwolf": Color("2a2624"), &"lion": Color("3a2818"), &"hippo": Color("4a3434"), &"titanis": Color("5a2a22"), &"eagle": Color("4a3a24")}
## Pale hairs scattered through the coat: [colour, share].
const GRIZZLE := {&"bear": [Color("b39a78"), 0.17], &"gorilla": [Color("bab6ae"), 0.20], &"tiger": [Color("e6c48e"), 0.10], &"kangaroo": [Color("d8b48c"), 0.12], &"direwolf": [Color("cfc8ba"), 0.24], &"lion": [Color("d8ae6c"), 0.10], &"titanis": [Color("b8a684"), 0.08]}
## How much of the coat is drawn at each graphics level.
## Bones and ghost flesh live apart, where wound decals cannot land on them.
const BONE_LAYER := 1 << 12
const COAT_SHARE: Array[float] = [0.4, 0.75, 1.0, 1.0]

var spec: AnimalSpec
var animal: Animal
## Where it is bloody and bruised. Only live fighters have one.
var blood: BloodMap
## Menu use: drives a gentle breathing pose instead of physics.
var idle_time := 0.0
var idle_roar := 0.0
var knocked_out := false

var _skeleton := Skeleton3D.new()
var _hide: ShaderMaterial
var _coat: ShaderMaterial
var _teeth: ShaderMaterial
var _eyes: Array = []
var _rest := {}
var _flash := 0.0
var _decals := {}
var _mood := -1
var _layer := 2
var _inks: Array[ShaderMaterial] = []
var _bones: MeshInstance3D
var _bone_mat: ShaderMaterial
var _ghosts: Array[MeshInstance3D] = []
## Every material whose shape follows the damage.
var _fleshy: Array = []
## Limb shafts knocked out of line: [{id, at, axis, half, way, far}].
var _bends: Array[Dictionary] = []
## [{part, at, axis, push, how}]: every break this fight, in the modelling pose.
var _cracks: Array[Dictionary] = []
var _binds := {}
var _recoil := -1.0
static var _flat_hide: Shader
static var _grain: ImageTexture3D


static func create(p_spec: AnimalSpec, p_animal: Animal = null) -> AnimalSkin:
	var s := AnimalSkin.new()
	s.spec = p_spec
	s.animal = p_animal
	if p_animal:
		s._layer = 2 << p_animal.player_index
		for p in p_animal.part_list:
			p.skin = s
		p_animal.skin = s
	return s


func _ready() -> void:
	top_level = animal != null
	process_priority = 5
	_rest = spec.rest_pose_3d()
	add_child(_skeleton)
	var sculpt := ModelLibrary.sculpt_for(spec)
	var skin := Skin.new()
	for p in spec.parts:
		var b := _skeleton.add_bone(p.id)
		_skeleton.set_bone_rest(b, _rest[p.id])
		_skeleton.set_bone_pose(b, _rest[p.id])
		skin.add_bind(b, sculpt.bind_pose(p.id).affine_inverse())
	for p in spec.parts:
		if p.end_id() != &"":
			var b := _skeleton.add_bone(p.end_id())
			_skeleton.set_bone_pose(b, _end_pose(p, _rest[p.id], Basis.IDENTITY))
			skin.add_bind(b, sculpt.bind_pose(p.end_id()).affine_inverse())
	var ink := ShaderMaterial.new()
	ink.shader = load("res://shaders/outline.gdshader")
	ink.set_shader_parameter("ink", INKS.get(spec.id, Color("140c10")))
	_hide = ShaderMaterial.new()
	_hide.shader = _hide_shader(animal != null)
	_hide.set_shader_parameter("pattern", PATTERNS.get(spec.id, 0))
	_hide.set_shader_parameter("grain", grain())
	ink.set_shader_parameter("width", 2.4)
	_hide.next_pass = ink
	_inks = [ink]
	_teeth = ShaderMaterial.new()
	_teeth.shader = _hide.shader
	_teeth.set_shader_parameter("enamel", 1.0)
	_teeth.set_shader_parameter("grain", grain())
	var thin := ink.duplicate() as ShaderMaterial
	thin.set_shader_parameter("width", 1.2)
	_teeth.next_pass = thin
	_mesh(ModelLibrary.skin_for(spec).to_mesh(), _hide, skin)
	if not sculpt.spikes.is_empty():
		_mesh(sculpt.bake_spikes().to_mesh(), _teeth, skin)
	var coat := ModelLibrary.coat_for(spec)
	if not coat.indices.is_empty():
		_coat = ShaderMaterial.new()
		_coat.shader = load("res://shaders/coat.gdshader")
		_coat.set_shader_parameter("pattern", PATTERNS.get(spec.id, 0))
		var pale: Array = GRIZZLE.get(spec.id, [Color.GRAY, 0.1])
		_coat.set_shader_parameter("grizzle", pale[0])
		_coat.set_shader_parameter("grizzle_share", pale[1])
		_mesh(coat.to_mesh(COAT_SHARE[Settings.quality]), _coat, skin).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for e in sculpt.eyes:
		var mi := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = e.r
		ball.height = e.r * 2.0
		ball.radial_segments = 24
		ball.rings = 12
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/eye.gdshader")
		mat.set_shader_parameter("side", e.side)
		mat.set_shader_parameter("iris", e.iris)
		mat.set_shader_parameter("slit", e.slit)
		mat.set_shader_parameter("lid", LIDS.get(spec.id, Color("33261f")))
		mi.mesh = ball
		mi.material_override = mat
		mi.layers = _layer | 1
		add_child(mi)
		_eyes.append([mi, Transform3D(Basis.looking_at(e.look, Vector3.UP), e.at), mat])
	for id in sculpt.bone_names():
		_binds[id] = sculpt.bind_pose(id)
	if animal:
		_build_insides(sculpt, skin)
	if DisplayServer.get_name() == "headless":
		set_process(false)


## What a heavy blow can light up: the bones, and two films of flesh round
## them. Hidden, and so free, until it does.
func _build_insides(sculpt: Sculpt, skin: Skin) -> void:
	blood = BloodMap.new(spec, sculpt)
	_fleshy = [_hide, _coat, _teeth] + _inks
	for m: ShaderMaterial in _fleshy:
		if m:
			m.set_shader_parameter("blood", blood.texture)
			m.set_shader_parameter("blood_lo", blood.lo)
			m.set_shader_parameter("blood_size", blood.extent())
			m.set_shader_parameter("bloody", 1.0)
			m.set_shader_parameter("blood_tint", Color("3a0608") if Settings.gore else Color("c98a1e"))
	if DisplayServer.get_name() == "headless":
		return
	_bone_mat = ShaderMaterial.new()
	_bone_mat.shader = load("res://shaders/bones.gdshader")
	_bone_mat.set_shader_parameter("grain", grain())
	_bone_mat.set_shader_parameter("xray_role", 1.0)
	_bones = _mesh(ModelLibrary.bones_for(spec).to_mesh(), _bone_mat, skin)
	_bones.layers = BONE_LAYER
	_bones.visible = false
	var flesh: Mesh = null
	for mi: MeshInstance3D in _skeleton.get_children():
		if mi.material_override == _hide:
			flesh = mi.mesh
	for path: String in ["ghost_back", "ghost"]:
		var film := ShaderMaterial.new()
		film.shader = load("res://shaders/%s.gdshader" % path)
		for key: String in ["blood", "blood_lo", "blood_size", "bloody"]:
			film.set_shader_parameter(key, _hide.get_shader_parameter(key))
		_fleshy.append(film)
		film.render_priority = -1 if path == "ghost_back" else 2
		var g := _mesh(flesh, film, skin)
		g.layers = BONE_LAYER
		g.visible = false
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghosts.append(g)


## 0 nothing, 1 this animal is being looked into, 2 the other one is, 3 the
## other one is and this one has its teeth in it.
func set_xray(role: int) -> void:
	for m: ShaderMaterial in _inks:
		m.set_shader_parameter("xray_role", float(role))
	_paint(&"xray_role", float(role))
	for e: Array in _eyes:
		(e[2] as ShaderMaterial).set_shader_parameter("xray_role", float(role))
	if _bones:
		_bones.visible = role == 1
		for g in _ghosts:
			g.visible = role == 1
		if role == 1:
			_write_cracks()


## A look at the skull leaves out the shoulders behind it.
func frame_bones(p: BodyPart) -> void:
	if _bone_mat == null:
		return
	var skull := p.spec.group in [&"head", &"jaw"]
	_bone_mat.set_shader_parameter("only", Vector2(spec.parts.find(spec.find_part(&"neck")), spec.parts.find(spec.find_part(&"jaw"))) if skull else Vector2(-1, 99))


## Breaks the bone nearest `at`. Long bones snap across; skulls, ribs and hips
## star and cave in. Returns which crack it is.
func add_crack(p: BodyPart, at: Vector3, push: Vector3, how: float) -> int:
	var s: Dictionary = p.spec.shapes[0]
	var a := PartSpec.to_local(s.a)
	var b := PartSpec.to_local(s.b)
	var local := p.to_local(at)
	var core := Geometry3D.get_closest_point_to_segment(local, a, b)
	var bind: Transform3D = _binds[p.spec.id]
	var axis := Vector3.ZERO
	var where: Vector3
	var id := p.spec.id
	var zone := p.zone_at(at)
	if p.is_limb() and zone != p.injury.main():
		# A joint, a paw, a foot: many small bones, crushed rather than snapped.
		if p.has_end:
			id = p.spec.end_id()
			var paw: Dictionary = p.spec.shapes[1]
			where = PartSpec.to_local((paw.a as Vector2).lerp(paw.b, 0.45), float(paw.get("z", 0.0)))
		else:
			where = a.lerp(b, 0.06)
	elif p.is_limb():
		var t := clampf((core - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0.22, 0.78)
		where = a.lerp(b, t)
		axis = bind.basis * (b - a).normalized()
		_kink(p, bind * where, axis, (bind.basis * p.global_basis.inverse() * push).normalized(), (b - a).length() * 0.62, how)
	else:
		var out := local - core
		where = core + out.normalized() * minf(out.length(), float(s.r) * PartSpec.M * 0.66)
	_cracks.append({"part": spec.parts.find(p.spec), "id": id, "at": bind * where, "axis": axis, "push": (bind.basis * p.global_basis.inverse() * push).normalized(), "how": how, "wide": 2.2 if p.spec.group == &"torso" else 1.0})
	if _cracks.size() > 10:
		_cracks.pop_front()
	_write_cracks()
	return _cracks.size() - 1


func _kink(p: BodyPart, at: Vector3, axis: Vector3, way: Vector3, half: float, how: float) -> void:
	way = way.slide(axis).normalized() if way.slide(axis).length() > 0.1 else axis.cross(Vector3.UP).normalized()
	var far := float(p.spec.shapes[0].r) * PartSpec.M * (0.32 if how < 1.5 else 0.55)
	for b in _bends:
		if b.id == p.spec.id:
			b.goal = far # The same bone, broken worse.
			return
	_bends.append({"id": p.spec.id, "at": at, "axis": axis, "half": half, "way": way, "far": 0.0, "goal": far})
	if _bends.size() > 6:
		_bends.pop_front()


func set_crack(i: int, how: float) -> void:
	if i >= 0 and i < _cracks.size():
		_cracks[i].how = how
		_write_cracks()


func cracks() -> Array[Dictionary]:
	return _cracks


func _write_cracks() -> void:
	if _bone_mat == null:
		return
	var at := []
	var axis := []
	var push := []
	var pose := []
	for c in _cracks:
		at.append(Vector4(c.at.x, c.at.y, c.at.z, c.part))
		axis.append(Vector4(c.axis.x, c.axis.y, c.axis.z, c.how))
		push.append(Vector4(c.push.x, c.push.y, c.push.z, c.wide))
		pose.append(Projection(bone_transform(c.id) * (_binds[c.id] as Transform3D).affine_inverse()))
	while at.size() < 10:
		at.append(Vector4(0, 0, 0, -1))
		axis.append(Vector4.ZERO)
		push.append(Vector4.ZERO)
		pose.append(Projection.IDENTITY)
	_bone_mat.set_shader_parameter("crack_at", at)
	_bone_mat.set_shader_parameter("crack_axis", axis)
	_bone_mat.set_shader_parameter("crack_push", push)
	_bone_mat.set_shader_parameter("crack_pose", pose)
	_bone_mat.set_shader_parameter("cracks", _cracks.size())


## Blood pooling inside, seen only through the X-ray.
func set_bleed_inside(at: Vector3, amount: float) -> void:
	if _bone_mat:
		_bone_mat.set_shader_parameter("bruise_at", Vector4(at.x, at.y, at.z, amount))


## Flesh gives under a blow and the shock runs outward through it.
func take_blow(p: BodyPart, at: Vector3, push: Vector3, power: float) -> void:
	if blood == null:
		return
	var b := blood.to_bind(p, at)
	_recoil = 0.0
	_shape(&"recoil_at", Vector4(b.x, b.y, b.z, power))
	_shape(&"recoil_push", Vector4(push.x, push.y, push.z, 0.0))


func _shape(what: StringName, value: Variant) -> void:
	for m: ShaderMaterial in _fleshy:
		if m:
			m.set_shader_parameter(what, value)


## The broken bone pushes the limb out of line where it broke, for good.
func _write_bends() -> void:
	var at := []
	var axis := []
	var way := []
	for b in _bends:
		var turn := bone_transform(b.id).basis * (_binds[b.id] as Transform3D).basis.inverse()
		var w: Vector3 = turn * (b.way as Vector3)
		at.append(Vector4(b.at.x, b.at.y, b.at.z, b.half))
		axis.append(Vector4(b.axis.x, b.axis.y, b.axis.z, b.far))
		way.append(Vector4(w.x, w.y, w.z, 0))
	while at.size() < 6:
		at.append(Vector4(0, 0, 0, 1))
		axis.append(Vector4.ZERO)
		way.append(Vector4.ZERO)
	_shape(&"bend_at", at)
	_shape(&"bend_axis", axis)
	_shape(&"bend_push", way)
	_shape(&"bends", _bends.size())


func bends() -> Array[Dictionary]:
	return _bends


## Portraits draw on a see-through background, where the engine cannot scatter
## light under skin; they get the same shader without that one line.
static func _hide_shader(scatter: bool) -> Shader:
	var full: Shader = load("res://shaders/hide.gdshader")
	if scatter:
		return full
	if _flat_hide == null:
		_flat_hide = Shader.new()
		var lines := full.code.split("\n")
		_flat_hide.code = "\n".join(Array(lines).filter(func(l: String) -> bool: return not l.contains("SSS_STRENGTH")))
	return _flat_hide


## Solid white noise in half floats, so smearing it never shows steps.
static func grain() -> ImageTexture3D:
	if _grain == null:
		const N := 64
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var slices: Array[Image] = []
		for z in N:
			var raw := PackedByteArray()
			raw.resize(N * N * 2)
			for i in N * N:
				raw.encode_half(i * 2, rng.randf())
			slices.append(Image.create_from_data(N, N, false, Image.FORMAT_RH, raw))
		_grain = ImageTexture3D.new()
		_grain.create(Image.FORMAT_RH, N, N, N, false, slices)
	return _grain


func _mesh(mesh: ArrayMesh, mat: Material, skin: Skin) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = _layer | 1
	mi.skin = skin
	# Bones roam far from the bind pose; never cull on the old bounds.
	mi.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 60, 120))
	_skeleton.add_child(mi)
	mi.skeleton = mi.get_path_to(_skeleton)
	return mi


static func _end_pose(p: PartSpec, limb: Transform3D, bend: Basis) -> Transform3D:
	return limb * Transform3D(bend, p.ankle())


func bone_transform(id: StringName) -> Transform3D:
	return _skeleton.get_bone_pose(_skeleton.find_bone(id))


func _process(delta: float) -> void:
	if animal:
		for i in animal.part_list.size():
			var part := animal.part_list[i]
			var at := part.get_global_transform_interpolated()
			_skeleton.set_bone_pose(i, at)
			if part.has_end:
				_skeleton.set_bone_pose(_skeleton.find_bone(part.spec.end_id()), _end_pose(part.spec, at, part.end_basis()))
	else:
		_pose_idle(delta)
	var head := bone_transform(&"head")
	for e: Array in _eyes:
		(e[0] as MeshInstance3D).transform = head * (e[1] as Transform3D)
	var mood := _read_mood()
	if mood != _mood:
		_mood = mood
		for e: Array in _eyes:
			(e[2] as ShaderMaterial).set_shader_parameter("mood", mood)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 7.0)
		_paint("flash", _flash)
	if _bones and _bones.visible:
		_write_cracks()
	if _recoil >= 0.0:
		_recoil += delta
		var v: Vector4 = _hide.get_shader_parameter("recoil_push")
		v.w = _recoil
		_shape(&"recoil_push", v)
		if _recoil > 0.7:
			_recoil = -1.0
			_shape(&"recoil_at", Vector4.ZERO)
	if not _bends.is_empty():
		for b in _bends: # Gives way over a moment, not in one frame.
			b.far = move_toward(b.far, b.goal, delta * 0.35)
		_write_bends()
	if animal:
		blood.step(delta, animal)
		var rattled := daze(animal.health)
		for e: Array in _eyes:
			(e[2] as ShaderMaterial).set_shader_parameter("daze", rattled)
		_paint("pallor", pallor(animal.health))
		var tired := weariness(animal.health)
		for e: Array in _eyes:
			(e[2] as ShaderMaterial).set_shader_parameter("droop", tired)


func _paint(what: StringName, value: Variant) -> void:
	_hide.set_shader_parameter(what, value)
	if _coat:
		_coat.set_shader_parameter(what, value)


## The coat loses colour as the animal loses blood. 0..0.54.
static func pallor(h: AnimalHealth) -> float:
	return smoothstep(0.85, 0.12, h.blood_ratio()) * 0.54


## Eyelids sink with blood loss or a brain close to switching off. 0..0.8.
static func weariness(h: AnimalHealth) -> float:
	return maxf(smoothstep(0.65, 0.10, h.blood_ratio()), smoothstep(55.0, 12.0, h.consciousness)) * 0.8


## How badly the eyes slip and drift: nothing for a tap, everything for a
## brain that has been bounced off its own skull. 0..1.
static func daze(h: AnimalHealth) -> float:
	return smoothstep(0.22, 1.0, h.concussion)


func _read_mood() -> int:
	if animal == null:
		return 3 if knocked_out else 1
	if not animal.health.is_conscious():
		return 3
	return 1 if animal.bite.jaw_open_ratio() > 0.4 or animal.bite.gripped else 0


## Breathing, swaying, jaw working: enough to look alive on a menu.
func _pose_idle(delta: float) -> void:
	idle_time += delta
	var t := idle_time
	var out := {}
	for p in spec.parts:
		var bend := 0.0
		var side := 0.0
		match p.group:
			&"torso":
				bend = sin(t * 1.6) * 0.012
			&"neck":
				bend = sin(t * 1.6 + 0.6) * 0.04 - 0.05 * idle_roar
				side = sin(t * 0.7) * 0.1
			&"head":
				bend = sin(t * 1.6 + 1.0) * 0.03 - 0.1 * idle_roar
				side = sin(t * 0.7 + 0.5) * 0.12
			&"jaw":
				bend = 0.16 + sin(t * 1.6) * 0.05 + 0.5 * idle_roar
			&"tail":
				side = sin(t * 1.3 - float(String(p.id).right(1)) * 0.8) * 0.18
			&"arm":
				bend = sin(t * 1.6 + 0.3) * 0.015
		if p.parent == &"":
			out[p.id] = _rest[p.id]
		else:
			var local := (_rest[p.parent] as Transform3D).affine_inverse() * (_rest[p.id] as Transform3D)
			local.basis = Basis(Vector3.UP, side) * local.basis * Basis(Vector3.RIGHT, -bend)
			out[p.id] = (out[p.parent] as Transform3D) * local
		_skeleton.set_bone_pose(_skeleton.find_bone(p.id), out[p.id])
		if p.end_id() != &"":
			_skeleton.set_bone_pose(_skeleton.find_bone(p.end_id()), _end_pose(p, out[p.id], Basis.IDENTITY))


func flash(_p: BodyPart, amount: float) -> void:
	_flash = clampf(maxf(_flash, amount * 0.07), 0.0, 0.09)


## Stamps this part's wounds onto the skin.
func refresh_wounds(p: BodyPart) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var have: Array = _decals.get_or_add(p, [])
	for d: Decal in have:
		d.queue_free()
	have.clear()
	var bites := 0
	for i in range(p.injury.wounds.size() - 1, -1, -1): # Newest first.
		var w: Dictionary = p.injury.wounds[i]
		if w.kind == &"bite": # Once the meat shows, tooth marks are beside the point.
			bites += 1
			if bites > 2 or p.zone_at(p.to_global(w.pos)).flesh > 34.0:
				continue
		# A bruise soaks into the skin itself, and a clean break shows nothing
		# outside; only a shattered bone comes through.
		if w.kind == &"bruise" or (w.kind == &"fracture" and p.injury.fracture != InjuryState.Fracture.SHATTERED):
			continue
		var spine: Dictionary = p.spec.shapes[0]
		var pos: Vector3 = w.pos
		var core := Geometry3D.get_closest_point_to_segment(pos, PartSpec.to_local(spine.a), PartSpec.to_local(spine.b))
		var out := (pos - core).normalized() if pos.distance_to(core) > 0.02 else Vector3.UP
		var slide := (w.normal as Vector3).slide(out)
		var tangent := slide.normalized() if slide.length() > 0.1 else out.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		var d := Decal.new()
		var width: float = {&"scratch": 0.46, &"bite": 0.44, &"fracture": 0.30}.get(w.kind, 0.36) * float(w.size)
		d.size = Vector3(width, 0.5, width * (1.55 if w.kind == &"scratch" else 1.0))
		d.texture_albedo = WoundTextures.get_texture(w.kind, Settings.gore)
		d.cull_mask = _layer
		d.upper_fade = 0.1
		d.lower_fade = 0.1
		d.normal_fade = 0.55
		p.add_child(d)
		d.transform = Transform3D(Basis(tangent.cross(out).normalized(), out, tangent).orthonormalized(), core + out * (pos.distance_to(core) + 0.02))
		d.set_meta(&"kind", w.kind)
		have.append(d)
