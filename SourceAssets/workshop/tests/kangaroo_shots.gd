extends Node
## Studio for the kangaroo sculpt, lit from the front. Each sheet is a grid of
## 800 x 700 frames in screenshots/<label>_kangaroo_<sheet>.png.
## args: <label> <body|face|hands|bones|pose1|pose2|pose3> ... [--bald]
var skin: AnimalSkin
var spec: AnimalSpec
var cam := Camera3D.new()

## [part to look at, offset in that part (cm, side-view), camera direction, distance, joints]
## Joints: part -> [bend, turn, roll] in degrees added to rest; bend + is nose down.
const SHEETS := {
	"body": [
		["pelvis", Vector3(26, 0, 0), Vector3(0.62, 0.12, -1), 6.4, {}],
		["pelvis", Vector3(26, 0, 0), Vector3(1, 0.05, 0), 6.4, {}],
		["pelvis", Vector3(26, 0, 0), Vector3(0, 0.05, -1), 6.4, {}],
		["pelvis", Vector3(26, 0, 0), Vector3(0.7, 0.25, 1), 6.4, {}],
		["pelvis", Vector3(26, 0, 0), Vector3(0, 0.2, 1), 6.4, {}],
		["pelvis", Vector3(26, 0, 0), Vector3(-1, 0.15, -0.5), 6.4, {}],
	],
	"face": [
		["head", Vector3(24, -8, 0), Vector3(0, 0, -1), 2.0, {}],
		["head", Vector3(24, -8, 0), Vector3(0.8, 0.12, -1), 2.0, {}],
		["head", Vector3(24, -8, 0), Vector3(1, 0.02, 0), 2.0, {}],
		["head", Vector3(24, -8, 0), Vector3(-0.7, 0.05, -1), 2.0, {"jaw": [26, 0, 0]}],
		["head", Vector3(24, -8, 0), Vector3(1, -0.15, -0.35), 2.0, {"jaw": [30, 0, 0]}],
		["head", Vector3(10, -8, 0), Vector3(0.6, 0.35, 1), 2.4, {}],
	],
	"hands": [
		["forearm_r", Vector3(0, 28, 0), Vector3(0.7, 0.1, -1), 1.7, {}],
		["forearm_r", Vector3(0, 20, 0), Vector3(1, 0.1, 0), 1.7, {}],
		["forearm_l", Vector3(0, 20, 0), Vector3(-0.8, 0.7, -0.5), 1.7, {}],
		["shin_r", Vector3(10, 48, 0), Vector3(0.6, 0.4, -1), 2.0, {}],
		["shin_r", Vector3(6, 34, 0), Vector3(1, 0.1, 0.1), 2.2, {}],
		["shin_l", Vector3(10, 48, 0), Vector3(0.1, 1.2, -1), 2.0, {}],
	],
	"torso": [
		["chest", Vector3(20, 0, 0), Vector3(0.2, 0.0, -1), 2.9, {"forearm_r": [70, 0, 0], "forearm_l": [70, 0, 0], "upper_arm_r": [30, 0, 0], "upper_arm_l": [30, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(0.9, 0.1, -0.6), 2.9, {}],
		["chest", Vector3(20, 0, 0), Vector3(0.35, 0.3, 1), 2.9, {}],
		["thigh_r", Vector3(0, 26, 0), Vector3(1, 0.05, -0.2), 2.9, {}],
		["pelvis", Vector3(0, 10, 0), Vector3(0.8, 0.2, 1), 2.9, {}],
		["tail_2", Vector3(-10, 0, 0), Vector3(1, 0.4, 0.3), 3.4, {}],
	],
	"pose1": [
		["neck", Vector3(16, 0, 0), Vector3(1, 0.05, -0.2), 2.6, {"neck": [-32, 0, 0], "head": [-40, 0, 0]}],
		["neck", Vector3(16, 0, 0), Vector3(1, 0.05, -0.2), 2.6, {"neck": [56, 0, 0], "head": [40, 0, 0]}],
		["neck", Vector3(16, 0, 0), Vector3(0.9, 0.2, 0.8), 2.6, {"neck": [56, 0, 0], "head": [40, 0, 0]}],
		["neck", Vector3(16, 0, 0), Vector3(0.1, 0.05, -1), 2.6, {"neck": [0, 30, 18], "head": [0, 25, 15]}],
		["neck", Vector3(16, 0, 0), Vector3(0.6, 0.4, 1), 2.6, {"neck": [0, 30, 18], "head": [0, 25, 15]}],
		["neck", Vector3(16, 0, 0), Vector3(-1, 0.1, -0.5), 2.6, {"neck": [40, 30, -18], "head": [-40, -25, 0], "chest": [38, 20, 15]}],
	],
	"pose2": [
		["chest", Vector3(20, 0, 0), Vector3(0.9, 0.05, -0.7), 3.6, {"upper_arm_r": [-96, 0, 0], "upper_arm_l": [48, 0, 0], "forearm_r": [98, 0, 0], "forearm_l": [-38, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(0.7, 0.2, 1), 3.6, {"upper_arm_r": [-96, 0, 0], "upper_arm_l": [48, 0, 0], "forearm_r": [98, 0, 0], "forearm_l": [-38, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(-0.9, 0.05, -0.7), 3.6, {"upper_arm_r": [-96, 0, 0], "upper_arm_l": [48, 0, 0], "forearm_r": [98, 0, 0], "forearm_l": [-38, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(0.15, 0.05, -1), 3.6, {"upper_arm_r": [10, 0, 34], "upper_arm_l": [10, 0, -34], "forearm_r": [60, 0, 0], "forearm_l": [60, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(0.9, 0.1, 0.4), 3.6, {"chest": [40, 0, 0]}],
		["chest", Vector3(20, 0, 0), Vector3(0.9, 0.1, -0.4), 3.6, {"chest": [-28, 24, 18]}],
	],
	"pose3": [
		["pelvis", Vector3(0, 0, 0), Vector3(1, 0.05, -0.2), 5.4, {"thigh_r": [-68, 0, 0], "shin_r": [-60, 0, 0], "thigh_l": [30, 0, 0]}],
		["pelvis", Vector3(0, 0, 0), Vector3(1, 0.05, -0.2), 5.4, {"thigh_r": [74, 0, 0], "shin_r": [66, 0, 0], "thigh_l": [-68, 0, 0], "shin_l": [66, 0, 0]}],
		["pelvis", Vector3(0, 0, 0), Vector3(0.8, 0.2, 1), 5.4, {"tail_1": [44, 30, 0], "tail_2": [40, 30, 0], "tail_3": [40, 20, 0]}],
		["pelvis", Vector3(0, 0, 0), Vector3(1, 0.1, 0.5), 5.4, {"tail_1": [-36, 0, 0], "tail_2": [-30, 0, 0], "tail_3": [-30, 0, 0]}],
		["pelvis", Vector3(0, 0, 0), Vector3(0.1, 0.05, -1), 4.6, {"thigh_r": [0, 0, 14], "thigh_l": [0, 0, -14]}],
		["pelvis", Vector3(0, 0, 0), Vector3(1, -0.2, -0.9), 4.6, {"thigh_r": [74, 0, 0], "shin_r": [-66, 0, 0]}],
	],
}


func pose(bends: Dictionary) -> void:
	var rest := spec.rest_pose_3d()
	var out := {}
	for p in spec.parts:
		if p.parent == &"":
			out[p.id] = rest[p.id]
		else:
			var local := (rest[p.parent] as Transform3D).affine_inverse() * (rest[p.id] as Transform3D)
			var b: Array = bends.get(String(p.id), [0, 0, 0])
			local.basis = Basis(Vector3.BACK, deg_to_rad(b[2])) * Basis(Vector3.UP, deg_to_rad(b[1])) * local.basis * Basis(Vector3.RIGHT, -deg_to_rad(b[0]))
			out[p.id] = (out[p.parent] as Transform3D) * local
		skin._skeleton.set_bone_pose(skin._skeleton.find_bone(p.id), out[p.id])
		if p.end_id() != &"":
			skin._skeleton.set_bone_pose(skin._skeleton.find_bone(p.end_id()), AnimalSkin._end_pose(p, out[p.id], Basis.IDENTITY))
	for e: Array in skin._eyes:
		(e[0] as MeshInstance3D).transform = (out[&"head"] as Transform3D) * (e[1] as Transform3D)


func run(args: PackedStringArray) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f7f7a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c4ccd0")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.ssao_enabled = true
	add_child(env)
	for l: Array in [[Vector3(-34, 215, 0), 1.3, true], [Vector3(-20, 60, 0), 0.55, false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.light_color = Color("fff0d8")
		sun.shadow_enabled = l[2]
		add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("6b5540")
	ground.material_override = fm
	add_child(ground)
	cam.fov = 26
	add_child(cam)
	spec = AnimalRegistry.get_spec(&"kangaroo")
	skin = AnimalSkin.create(spec)
	add_child(skin)
	await get_tree().process_frame
	skin.set_process(false)
	if args.has("--bald") and skin._coat:
		for mi: MeshInstance3D in skin._skeleton.get_children():
			mi.visible = mi.material_override != skin._coat
	for sheet_name in args.slice(1):
		if sheet_name.begins_with("--"):
			continue
		var shots: Array = SHEETS["face" if sheet_name == "bones" else sheet_name]
		if sheet_name == "bones":
			shots = [SHEETS.body[0], SHEETS.body[1], SHEETS.body[3], SHEETS.face[0], SHEETS.face[1], SHEETS.face[4]]
			var res := (skin._skeleton.get_child(0) as MeshInstance3D).skin
			for mi: MeshInstance3D in skin._skeleton.get_children():
				mi.visible = false
			for e: Array in skin._eyes:
				(e[0] as MeshInstance3D).visible = false
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			skin._mesh(ModelLibrary.bones_for(spec).to_mesh(), mat, res)
		var sheet := Image.create(2400, 1400, false, Image.FORMAT_RGB8)
		for i in shots.size():
			var s: Array = shots[i]
			pose(s[4])
			var at: Vector3 = skin.bone_transform(StringName(s[0])) * (Vector3((s[1] as Vector3).z, -(s[1] as Vector3).y, -(s[1] as Vector3).x) * 0.01)
			cam.position = at + (s[2] as Vector3).normalized() * float(s[3])
			cam.look_at(at)
			for f in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img = img.get_region(Rect2i(286, 0, 1028, 900))
			img.resize(800, 700, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 800, 700), Vector2i((i % 3) * 800, (i / 3) * 700))
		sheet.save_png("res://screenshots/%s_kangaroo_%s.png" % [args[0], sheet_name])
	get_tree().quit()
