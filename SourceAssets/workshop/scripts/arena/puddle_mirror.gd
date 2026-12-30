class_name PuddleMirror
extends SubViewport
## True planar reflection for standing water: a second camera, the first one's
## mirror image below the ground, drawn at reduced size with only what is worth
## seeing in a puddle. The ground shader samples it where the water is.

## Everything but the floor itself (10) and small plants (11).
const SEES := 0xFFFFF & ~((1 << 9) | (1 << 10))

var scale_factor := 0.5

var _cam := Camera3D.new()


func _ready() -> void:
	msaa_3d = Viewport.MSAA_DISABLED
	use_hdr_2d = true
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_cam.cull_mask = SEES
	add_child(_cam)
	_cam.make_current()


## A plain linear copy of the arena's sky and haze, without the screen effects.
func use_environment(source: Environment) -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = source.sky
	e.ambient_light_source = source.ambient_light_source
	e.ambient_light_color = source.ambient_light_color
	e.ambient_light_energy = source.ambient_light_energy
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_cam.environment = e


func follow(eye: Camera3D) -> void:
	var main := eye.get_viewport().get_visible_rect().size
	var want := Vector2i((main * scale_factor).max(Vector2(64, 64)))
	if size != want:
		size = want
	var f := -eye.global_basis.z
	var u := eye.global_basis.y
	var at := eye.global_position
	# Reflect the view in y = 0. Negating the reflected up keeps the camera
	# right-handed; the picture comes out upside down and the shader flips it.
	_cam.global_position = Vector3(at.x, -at.y, at.z)
	_cam.look_at(_cam.global_position + Vector3(f.x, -f.y, f.z), Vector3(-u.x, u.y, -u.z))
	_cam.fov = eye.fov
	_cam.h_offset = eye.h_offset
	_cam.v_offset = eye.v_offset
	_cam.near = eye.near
	_cam.far = 70.0
