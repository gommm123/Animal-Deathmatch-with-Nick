class_name Portrait3D
extends SubViewport
## A live 3D bust of an animal on a transparent background, for posters.

var skin: AnimalSkin
var spin := 0.0
var _cam := Camera3D.new()
var _spec: AnimalSpec


static func create(spec: AnimalSpec, pixels: Vector2i, out_cold := false) -> Portrait3D:
	var p := Portrait3D.new()
	p._spec = spec
	p.size = pixels
	p.transparent_bg = true
	p.own_world_3d = true
	p.msaa_3d = Viewport.MSAA_4X
	p.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	p.skin = AnimalSkin.create(spec)
	p.skin.knocked_out = out_cold
	return p


func _ready() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("b9d3e6")
	e.ambient_light_energy = 0.4
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 7.0
	e.tonemap_exposure = 1.1
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.12
	we.environment = e
	add_child(we)
	for l: Array in [[Vector3(-38, 40, 0), Color("fff0d8"), 1.05, true], [Vector3(-20, -140, 0), Color("9fdcff"), 0.8, false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		d.shadow_enabled = l[3]
		add_child(d)
	add_child(skin)
	_cam.fov = 30
	add_child(_cam)
	_aim()


func _process(delta: float) -> void:
	spin += delta
	_aim()


func _aim() -> void:
	var head: Transform3D = _spec.rest_pose_3d()[&"head"]
	var croc := _spec.id == &"crocodile"
	var reach := 1.9 if croc else 1.0
	var at := head.origin + Vector3(0, 0.06 if croc else (0.12 if _spec.id == &"gorilla" else 0.02), -0.28 * reach)
	var a := deg_to_rad(24.0 if croc else 15.0) + sin(spin * 0.5) * 0.12
	var d := (3.6 if croc else 2.75) if _spec.id != &"gorilla" else 2.95
	_cam.position = at + Vector3(sin(a) * d, 0.12, -cos(a) * d)
	_cam.look_at(at)
