extends Node
## Step 2. Paints four texture maps per animal from the unwrapped skin of step 1.
## Needs a real screen. args: <animal> <folder with working files> [size]

const NAMES := ["BC", "N", "ORM", "Masks"]
const BACKS := [Color(0.05, 0.04, 0.03), Color(0.5, 0.5, 1.0), Color(1, 0.7, 0), Color(0.5, 0, 0)]


func run(args: PackedStringArray) -> void:
	var id := args[0]
	var size := int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 4096
	var mesh: ArrayMesh = ResourceLoader.load(args[1].path_join(id + "_unwrapped.res"))
	var dir := "res://ue5_migration/assets/characters/%s/" % id
	var mat := ShaderMaterial.new()
	mat.shader = _shader("paint", true)
	mat.set_shader_parameter("grain", AnimalSkin.grain())
	mat.set_shader_parameter("pattern", AnimalSkin.PATTERNS.get(StringName(id), 0))
	var flat := SubViewport.new()
	flat.size = Vector2i(size, size)
	flat.transparent_bg = true
	flat.own_world_3d = true
	flat.msaa_3d = Viewport.MSAA_DISABLED
	flat.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(flat)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	cam.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	flat.add_child(cam)
	cam.position.z = 5
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	flat.add_child(mi)
	var pad := SubViewport.new()
	pad.size = flat.size
	pad.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(pad)
	var card := TextureRect.new()
	card.texture = flat.get_texture()
	card.size = Vector2(size, size)
	card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var edge := ShaderMaterial.new()
	edge.shader = _shader("bleed", false)
	card.material = edge
	pad.add_child(card)
	for k in 4:
		mat.set_shader_parameter("show", k)
		edge.set_shader_parameter("back", BACKS[k])
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := pad.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := "%sT_%s_%s.png" % [dir, id.capitalize(), NAMES[k]]
		print("%s %s" % [path.get_file(), error_string(img.save_png(path))])
	_check(mesh, id, dir)
	get_tree().quit()


## Reads two maps back at points of the skin and compares with what the skin says.
func _check(mesh: ArrayMesh, id: String, dir: String) -> void:
	var masks := Image.load_from_file(ProjectSettings.globalize_path("%sT_%s_Masks.png" % [dir, id.capitalize()]))
	var orm := Image.load_from_file(ProjectSettings.globalize_path("%sT_%s_ORM.png" % [dir, id.capitalize()]))
	var a := mesh.surface_get_arrays(0)
	var off := 0.0
	var worst := 0.0
	var dark := 0.0
	var n := 0
	for i in range(0, a[Mesh.ARRAY_VERTEX].size(), 97):
		var uv: Vector2 = a[Mesh.ARRAY_TEX_UV][i]
		var p := Vector2i(uv * masks.get_width()).clamp(Vector2i.ZERO, Vector2i.ONE * (masks.get_width() - 1))
		var e := absf(masks.get_pixelv(p).g - clampf(a[Mesh.ARRAY_CUSTOM1][i * 4 + 3] / 20.0, 0.0, 1.0))
		off += e
		worst = maxf(worst, e)
		dark += absf(orm.get_pixelv(p).r - (1.0 - clampf(a[Mesh.ARRAY_CUSTOM0][i * 4 + 3], 0.0, 1.0)))
		n += 1
	print("%s: %d points read back; hair map off by %.4f on average (worst %.3f), occlusion by %.4f" % [id, n, off / n, worst, dark / n])


func _shader(name_: String, spatial: bool) -> Shader:
	var s := Shader.new()
	s.code = FileAccess.get_file_as_string("res://ue5_migration/tools/%s.gdshader" % name_)
	assert(not spatial or s.code.begins_with("shader_type spatial"))
	return s
