extends Node
## Step 3. Everything that is not a character mesh: game numbers, corner
## silhouettes, wound and noise pictures, sounds and scenery. Headless is fine
## for "data"; "media" needs a real screen. args: data | media

const ROOT := "res://ue5_migration/"
const Glb := preload("res://ue5_migration/tools/glb_writer.gd")


func run(args: PackedStringArray) -> void:
	for d: String in ["data", "assets/ui", "assets/textures", "assets/audio", "assets/scenery"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + d))
	if args[0] == "animals": # Only the animals' own numbers, for Unreal.
		for d: String in ["data"]:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + d))
		_animals()
		get_tree().quit()
		return
	if args[0] == "data":
		_animals()
		_numbers()
		_injury_table()
		_silhouettes()
	else:
		await _media()
	get_tree().quit()


func _json(path: String, v: Variant) -> void:
	var f := FileAccess.open(ROOT + path, FileAccess.WRITE)
	f.store_string(JSON.stringify(v, "  ", false) + "\n")
	print("%s written" % path)


static func plain(v: Variant) -> Variant:
	if v is Color:
		return "#" + (v as Color).to_html(false)
	if v is Vector2:
		return [v.x, v.y]
	if v is Vector3:
		return [v.x, v.y, v.z]
	if v is Vector4:
		return [v.x, v.y, v.z, v.w]
	if v is StringName:
		return String(v)
	if v is Dictionary:
		var o := {}
		for k: Variant in v:
			o[str(k)] = plain(v[k])
		return o
	if v is Array or v is PackedStringArray:
		var o := []
		for x: Variant in v:
			o.append(plain(x))
		return o
	return v if v is float or v is int or v is bool or v is String else str(v)


## Side-view (x forward, y down) plus sideways offset -> Unreal actor axes, cm:
## X forward, Y right, Z up.
static func ue(p: Vector2, side := 0.0) -> Array:
	return [snappedf(p.x, 0.001), snappedf(side, 0.001), snappedf(-p.y, 0.001)]


func _animals() -> void:
	for id in AnimalRegistry.ORDER:
		var s := AnimalRegistry.get_spec(id)
		var sculpt := ModelLibrary.sculpt_for(s)
		var pose := s.rest_pose_3d()
		var out := {"id": String(id), "display_name": s.display_name, "units": "cm, kg, degrees; axes X forward, Y right, Z up. Torque in kg*cm2/s2 (Unreal's own unit; divide by 10000 for N*m). Pitch: + is nose up, limbs swing forward.", "total_mass": s.total_mass(), "whole_animal": {}, "bodies": [], "end_bones": [], "eyes": []}
		for p in s.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "parts" and p.usage & PROPERTY_USAGE_EDITOR:
				out.whole_animal[p.name] = plain(s.get(p.name))
		for p in s.parts:
			var world: Transform3D = pose[p.id]
			var caps := []
			for c in p.shapes:
				var z := float(c.get("z", 0.0))
				caps.append({"tag": String(c.tag), "from": ue(c.a, z), "to": ue(c.b, z), "radius": c.r, "unreal_sphyl_length": snappedf((c.a as Vector2).distance_to(c.b), 0.001)})
			var body := BodyPart.new()
			body.spec = p
			body._name_regions()
			var regions := []
			for z in body.injury.zones:
				regions.append({"id": String(z.id), "label": z.label, "bone_factor": z.bone, "core": z.core})
			body.free()
			var inertia := p.mass * p.inertia_radius * p.inertia_radius
			out.bodies.append({
				"bone": String(p.id), "label": p.label, "parent": String(p.parent) if p.parent != &"" else "root", "group": String(p.group), "side": String(p.side),
				"joint_in_parent": ue(p.attach, p.lateral), "world_at_rest": [snappedf(-world.origin.z * 100.0, 0.01), snappedf(world.origin.x * 100.0, 0.01), snappedf(world.origin.y * 100.0, 0.01)], "world_pitch_at_rest": -p.rest_deg,
				"mass": p.mass, "center_of_mass": ue(p.com), "inertia_kg_cm2": snappedf(inertia, 0.1), "friction": p.friction, "capsules": caps,
				"joint": {} if p.parent == &"" else {"pitch_min": -p.hi_deg, "pitch_max": -p.lo_deg, "yaw_half_range": p.yaw_deg, "roll_half_range": p.roll_deg, "max_torque": p.torque, "max_speed_deg_s": snappedf(rad_to_deg(p.max_speed), 0.1), "sideways_motor": p.yaw_deg > 0.0 or p.roll_deg > 0.0},
				"combat": {"weapon": p.weapon, "bone_strength": p.bone, "toughness": p.toughness, "vital": p.vital}, "regions": regions,
			})
			if p.end_id() != &"":
				var w := world * p.ankle()
				out.end_bones.append({"bone": String(p.end_id()), "parent": String(p.id), "world_at_rest": [snappedf(-w.z * 100.0, 0.01), snappedf(w.x * 100.0, 0.01), snappedf(w.y * 100.0, 0.01)], "in_parent": [snappedf(-p.ankle().z * 100.0, 0.01), snappedf(p.ankle().x * 100.0, 0.01), snappedf(p.ankle().y * 100.0, 0.01)]})
		for e in sculpt.eyes:
			out.eyes.append({"in_head": [snappedf(-e.at.z * 100.0, 0.01), snappedf(e.at.x * 100.0, 0.01), snappedf(e.at.y * 100.0, 0.01)], "radius": snappedf(e.r * 100.0, 0.01), "iris": plain(e.iris), "slit": e.slit})
		out["jaw_gape_in_mesh_deg"] = SkeletonModel.GAPE[id]
		_json("data/%s.json" % id, out)


func _props(o: Object) -> Dictionary:
	var out := {}
	for p in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR:
			out[p.name] = plain(o.get(p.name))
	return out


func _consts(path: String) -> Dictionary:
	var out := {}
	var all: Dictionary = (load(path) as GDScript).get_script_constant_map()
	for k: String in all:
		if all[k] is float or all[k] is int or all[k] is Dictionary or all[k] is Array or all[k] is Color or all[k] is Vector3:
			out[k] = plain(all[k])
	return out


func _numbers() -> void:
	_json("data/game_numbers.json", {
		"tuning": _props(Tuning.active()),
		"damage_model": _consts("res://scripts/combat/damage_model.gd"),
		"joint_motor": _consts("res://scripts/animal/joint_motor.gd"),
		"body_part": _consts("res://scripts/animal/body_part.gd"),
		"balance": {"LEGS": plain(BalanceController.LEGS)},
		"bite": _consts("res://scripts/animal/bite_system.gd"),
		"grab": _consts("res://scripts/animal/grab_system.gd"),
		"leap": _consts("res://scripts/animal/leap_controller.gd"),
		"xray": _consts("res://scripts/fx/xray.gd"),
		"camera": {"three_quarter": 27.0, "height_m": 1.35, "lens_vertical_fov": 37.0, "min_distance_m": 4.0, "max_distance_m": 11.5, "room": [0.94, 0.66, 0.80]},
		"weather": _consts("res://scripts/arena/weather.gd"),
		"arena": {"radius_m": 10.5, "spawn_distance_m": 3.4, "ground_friction": 1.5},
		"cpu_traits": plain(AIDriver.TRAITS),
		"cpu_moves": _moves(),
		"joint_actions": plain(JointActions.JOINTS), "body_actions": plain(JointActions.BODY), "action_labels": plain(JointActions.LABELS),
		"default_keys": _keys(),
	})


func _moves() -> Dictionary:
	var out := {}
	for id in AnimalRegistry.ORDER:
		out[String(id)] = plain(AIDriver.tactics_for(id).moves)
	return out


func _keys() -> Dictionary:
	var out := {}
	for profile: StringName in Controls.DEFAULTS:
		out[String(profile)] = {}
		for a: StringName in Controls.DEFAULTS[profile]:
			out[String(profile)][String(a)] = OS.get_keycode_string(Controls.DEFAULTS[profile][a])
	return out


## What the game's own injury code answers for a range of injuries.
func _injury_table() -> void:
	var f := FileAccess.open(ROOT + "data/injury_response.csv", FileAccess.WRITE)
	f.store_line("region_type,bone,trauma,cuts,flesh,stress,severity,stage,force,pace,reach,laxity,shake,lag")
	for core: bool in [false, true]:
		for broken in 3:
			for hurt: Array in [[0, 0, 0, 0], [25, 0, 0, 0], [50, 0, 0, 0], [100, 0, 0, 0], [0, 25, 0, 0], [0, 50, 0, 0], [0, 100, 0, 0], [0, 0, 20, 0], [0, 0, 40, 0], [0, 0, 60, 0], [0, 0, 80, 0], [0, 0, 100, 0], [0, 0, 0, 50], [0, 0, 0, 99], [30, 20, 40, 30]]:
				var z := ZoneInjury.new(&"x", "X", 1.0, core)
				z.fracture = broken as InjuryState.Fracture
				z.trauma = hurt[0]
				z.cuts = hurt[1]
				z.flesh = hurt[2]
				z.stress = hurt[3]
				f.store_line("%s,%s,%d,%d,%d,%d,%.1f,%s,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f" % ["trunk" if core else "limb/neck/head/jaw/tail", ["whole", "broken", "shattered"][broken], hurt[0], hurt[1], hurt[2], hurt[3], z.severity(), ZoneInjury.Stage.find_key(z.stage()), z.force(), z.pace(), z.reach(), z.laxity(), z.shake(), z.lag()])
	print("data/injury_response.csv written")


## The corner pictures. In the game they are drawn from the capsules; here each
## region is its own named shape, ready to be tinted one by one.
func _silhouettes() -> void:
	for id in AnimalRegistry.ORDER:
		var s := AnimalRegistry.get_spec(id)
		var pose := s.rest_pose()
		var box := Rect2(Vector2(0, -1), Vector2.ZERO)
		for p in s.parts:
			for sh in p.shapes:
				for q: Vector2 in [sh.a, sh.b]:
					box = box.merge(Rect2((pose[p.id] as Transform2D) * q, Vector2.ZERO).grow(float(sh.r) + 6.0))
		var order := s.parts.duplicate()
		var depth := func(p: PartSpec) -> int: return 0 if p.side == &"l" else (2 if p.group in [&"arm", &"leg"] else 1)
		var sorted := []
		for d in 3:
			for p: PartSpec in order:
				if depth.call(p) == d:
					sorted.append(p)
		var ink := ""
		var fill := ""
		for p: PartSpec in sorted:
			var limb := p.group in [&"arm", &"leg"]
			ink = ""
			var tone := "#7ca371" if p.side == &"l" else "#9ed08f"
			var main := ""
			var end := ""
			for i in p.shapes.size():
				var sh := p.shapes[i]
				if sh.tag == &"claw":
					continue
				var a: Vector2 = (pose[p.id] as Transform2D) * (sh.a as Vector2)
				var b: Vector2 = (pose[p.id] as Transform2D) * (sh.b as Vector2)
				var line := '<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke-linecap="round" stroke-width="%.1f"/>' % [a.x, a.y, b.x + 0.01, b.y, float(sh.r) * 2.0]
				if limb and i > 0:
					end += line
				else:
					main += line
				ink += '<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke-linecap="round" stroke-width="%.1f"/>' % [a.x, a.y, b.x + 0.01, b.y, float(sh.r) * 2.0 + 8.0]
			var region := String(p.id)
			# Each piece is inked on its own, the way the game draws it.
			fill += '<g id="%s_ink" stroke="#0b1012">%s</g>\n' % [region, ink]
			fill += '<g id="%s" stroke="%s">%s</g>\n' % [region, tone, main]
			if end != "":
				fill += '<g id="%s" stroke="%s">%s</g>\n' % [p.end_id(), tone, end]
			elif limb: # Shoulder or hip sits on the top of the limb.
				var top: Vector2 = (pose[p.id] as Transform2D) * (p.shapes[0].a as Vector2)
				fill += '<g id="%s_%s" fill="%s"><circle cx="%.1f" cy="%.1f" r="%.1f"/></g>\n' % ["shoulder" if p.group == &"arm" else "hip", p.side, tone, top.x, top.y, float(p.shapes[0].r)]
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%.1f %.1f %.1f %.1f" width="%.0f" height="%.0f">\n%s</svg>\n' % [box.position.x, box.position.y, box.size.x, box.size.y, box.size.x * 2, box.size.y * 2, fill]
		var f := FileAccess.open(ROOT + "assets/ui/silhouette_%s.svg" % id, FileAccess.WRITE)
		f.store_string(svg)
		f.close()
		var img := Image.new()
		var err := img.load_svg_from_string(svg, 1024.0 / (box.size.x * 2))
		img.save_png(ROOT + "assets/ui/T_Silhouette_%s.png" % String(id).capitalize())
		print("silhouette %s %s %s" % [id, error_string(err), img.get_size()])


func _media() -> void:
	for kind: StringName in [&"scratch", &"bite", &"fracture"]:
		var img := WoundTextures.get_texture(kind, true).get_image()
		print("wound %s %s" % [kind, error_string(img.save_png(ROOT + "assets/textures/T_Wound_%s.png" % String(kind).capitalize()))])
	for id: String in ["rough", "cell", "broad", "rough_n", "cell_n", "broad_n"]:
		var t := NoiseBank.get_texture(id)
		while t.get_image() == null:
			await get_tree().process_frame
		print("noise %s %s" % [id, error_string(t.get_image().save_png(ROOT + "assets/textures/T_Noise_%s.png" % id))])
	while Sfx._bank.is_empty():
		await get_tree().process_frame
	for name_: StringName in Sfx._bank:
		var w: AudioStreamWAV = Sfx._bank[name_]
		w.save_to_wav(ROOT + "assets/audio/S_%s.wav" % name_)
	print("%d sounds" % Sfx._bank.size())
	var meshes := {
		"Trunk_A": PlantKit.trunk(10.0, 0.75, 4, -0.8, 5), "Trunk_B": PlantKit.trunk(10.0, 0.75, 5, 0.4, 28), "Trunk_C": PlantKit.trunk(10.0, 0.75, 6, 0.9, 51), "Trunk_D": PlantKit.trunk(10.0, 0.75, 4, -0.2, 74),
		"Crown_A": PlantKit.crown(3.7, 300).mesh, "Crown_B": PlantKit.crown(3.7, 301).mesh, "LeafClump": PlantKit.clump(6, 1.0, 0.24, 0.75, 2), "GrassTuft": PlantKit.clump(7, 0.34, 0.016, 0.5, 3),
		"Fern": PlantKit.fern(9, 1.05), "BroadLeaf": PlantKit.clump(8, 1.7, 0.27, 0.72, 5), "Boulder_A": PlantKit.boulder(40, 28), "Boulder_B": PlantKit.boulder(41, 28), "Boulder_C": PlantKit.boulder(42, 28), "Mushroom": PlantKit.mushroom(),
	}
	for name_: String in meshes:
		var g := Glb.new()
		var parts := []
		var m: Mesh = meshes[name_]
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var d := {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "idx": a[Mesh.ARRAY_INDEX]}
			if d.idx == null or d.idx.is_empty():
				d.idx = PackedInt32Array(range(d.v.size()))
			if a[Mesh.ARRAY_TEX_UV]:
				d["uv"] = a[Mesh.ARRAY_TEX_UV]
			if a[Mesh.ARRAY_COLOR]:
				d["c"] = a[Mesh.ARRAY_COLOR]
			parts.append(g.primitive(d, g.material("M_" + name_, Color.GRAY, 0.9, true)))
		g.place("SM_" + name_, g.mesh("SM_" + name_, parts))
		g.save(ROOT + "assets/scenery/SM_%s.glb" % name_)
	print("%d scenery meshes" % meshes.size())
