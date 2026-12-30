class_name FightCamera
extends Camera3D
## The 3D fighting-game camera, built from notes on the reference match:
## waist-high and nearly level, square to the line between the fighters but
## swung a few degrees off it so both have depth, close enough that they fill
## most of the frame, orbiting as they circle, leaning in on heavy blows.

## Degrees off square-on; the source of the three-quarter view.
@export var three_quarter := 27.0
@export var height := 1.35
@export var lens := 37.0
@export var min_distance := 4.0
@export var max_distance := 11.5
## Share of the frame the animals may use: left/right, above and below centre.
@export var room := Vector3(0.94, 0.66, 0.80)

var stage: FightStage
## Extra zoom while something dramatic happens, 0..1.
var emphasis := 0.0
## Finishing move view: closer, lower, drifting round.
var finale := 0.0
## Menu use: shifts the picture sideways, in half-screens.
var shift_x := 0.0
var orbit_offset := 0.0

var _yaw := 0.0
var _dist := 9.0
var _pivot := Vector3(0, 1.0, 0)
var _side := 1.0
var _noise := FastNoiseLite.new()
var _t := 0.0
var _kick := Vector3.ZERO
var _focus := Vector3.ZERO
var _rim := DirectionalLight3D.new()
var _fill := DirectionalLight3D.new()


func _ready() -> void:
	fov = lens
	near = 0.1
	far = 220.0
	_noise.frequency = 0.9
	process_priority = 20
	# Lights that travel with the lens keep the animals carved out of the
	# background from every side, the way the reference always rim-lights them.
	_rim.light_color = Color("9fdcff")
	_rim.light_energy = 1.15
	_rim.shadow_enabled = false
	_rim.light_volumetric_fog_energy = 0.0
	_rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_rim.light_cull_mask = 6
	_fill.light_color = Color("ffe9d0")
	_fill.light_energy = 0.36
	_fill.shadow_enabled = false
	_fill.light_volumetric_fog_energy = 0.0
	_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_fill.light_cull_mask = 6
	add_child(_rim)
	add_child(_fill)
	_rim.rotation_degrees = Vector3(-28, 152, 0)
	_fill.rotation_degrees = Vector3(-12, -24, 0)
	var at := CameraAttributesPractical.new()
	at.dof_blur_far_enabled = true
	at.dof_blur_far_transition = 9.0
	at.dof_blur_amount = 0.055
	attributes = at
	make_current()


## Weather decides how much help the travelling lights have to give.
func set_lights(fill: float, rim: float, tint: Color) -> void:
	_fill.light_energy = fill
	_rim.light_energy = rim
	_rim.light_color = Color("9fdcff").lerp(tint, 0.3)


## Leans in on a blow: `at` is where it landed, `power` 0..1.
func punch(at: Vector3, power: float) -> void:
	if power > emphasis:
		_focus = at
	emphasis = maxf(emphasis, power)


func snap() -> void:
	_frame(1.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	emphasis = move_toward(emphasis, 0.0, delta * 1.5)
	_frame(1.0 - exp(-delta * 5.5), 1.0 - exp(-delta * 3.2))
	var k := pow(stage.fx.shake, 1.6)
	h_offset = -shift_x * _dist * tan(deg_to_rad(fov * 0.5)) * 1.78 + _noise.get_noise_2d(_t * 34.0, 0) * 0.3 * k
	v_offset = _noise.get_noise_2d(0, _t * 34.0) * 0.3 * k
	_look_inside()
	stage.arena.clear_view(global_position, _pivot, delta)


## While a bone is on show the lens goes right up to it, on the side it was
## already watching from, and drifts a little so the break has depth.
func _look_inside() -> void:
	var x := stage.fx.xray
	var k := x.close_up()
	if k <= 0.001:
		return
	var at := x.focus()
	var from := global_position - at
	from.y = clampf(from.y, 0.15, 0.7)
	var away := from.normalized().rotated(Vector3.UP, x.swing + 0.10 - x.age * 0.16)
	var eye := at + away * x.radius() * (3.9 - x.age * 0.32)
	eye.y = maxf(eye.y, 0.3)
	var there := Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	global_transform = global_transform.interpolate_with(there, k)
	fov = lerpf(fov, 34.0, k)
	h_offset *= 1.0 - k * 0.6
	v_offset *= 1.0 - k * 0.6
	(attributes as CameraAttributesPractical).dof_blur_far_distance = lerpf((attributes as CameraAttributesPractical).dof_blur_far_distance, x.radius() * 6.0, k)


## Points that must stay in shot: noses, backs, hips, hands, feet; tails count
## for less so a crocodile does not push the camera into the next jungle.
func _points() -> Array:
	var out := []
	for a in stage.fighters:
		for p in a.part_list:
			var tail := p.spec.group == &"tail"
			if tail and p.spec.id != &"tail_1" and p.spec.id != &"tail_2":
				continue
			var r := float(p.spec.shapes[0].r) * PartSpec.M
			for s in p.spec.shapes:
				out.append([p.shape_ends(s)[1], r * (0.4 if tail else 0.9)])
			out.append([p.global_position, r * 0.9])
	return out


func _frame(weight: float, slow: float) -> void:
	var a := stage.fighters[0].torso_center()
	var b := stage.fighters[1].torso_center()
	var line := b - a
	line.y = 0.0
	if line.length() > 0.7:
		# Square to the fighters, on whichever side the camera already is.
		var want := atan2(line.x, line.z) - PI * 0.5
		if absf(wrapf(want - _yaw, -PI, PI)) > PI * 0.5 and weight < 1.0:
			want += PI
			_side = -1.0
		else:
			_side = 1.0
		var lean := deg_to_rad(three_quarter) * _side
		_yaw = want if weight >= 1.0 else wrapf(_yaw + wrapf(want - _yaw, -PI, PI) * slow, -PI, PI)
		_set_view(_yaw + lean + orbit_offset + finale * -0.42, weight, slow)
	else:
		_set_view(_yaw + deg_to_rad(three_quarter) * _side + orbit_offset + finale * -0.42, weight, slow)
	for f in stage.fighters:
		f.screen_right = Vector3(cos(_yaw), 0, -sin(_yaw))


func _set_view(yaw: float, weight: float, slow: float) -> void:
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	var pts := _points()
	for e: Array in pts:
		var q: Vector3 = e[0]
		var v := Vector3(q.dot(right), q.y, q.dot(back))
		lo = lo.min(v - Vector3.ONE * float(e[1]))
		hi = hi.max(v + Vector3.ONE * float(e[1]))
	var mid := (lo + hi) * 0.5
	var pivot := right * mid.x + back * mid.z
	pivot.y = _pivot.y
	_pivot = pivot if weight >= 1.0 else _pivot.lerp(pivot, weight)
	# Nearest distance at which every point still fits.
	var tan_v := tan(deg_to_rad(lens * 0.5))
	var tan_h := tan_v * 16.0 / 9.0
	var need := min_distance
	for e: Array in pts:
		var q: Vector3 = (e[0] as Vector3) - _pivot
		var r := float(e[1])
		var toward := q.dot(back)
		need = maxf(need, (absf(q.dot(right)) + r) / (tan_h * room.x) + toward)
		# The ground is pinned low in the frame, so what matters is total height.
		need = maxf(need, ((e[0] as Vector3).y + r) / (tan_v * (room.y + room.z)) + toward)
	need = minf(need, max_distance)
	# Plant the ground low in the frame, as the reference does, so spare height
	# goes above the fighters rather than under them.
	var sole := tan_v * need * room.z * 0.94
	var highest := hi.y - tan_v * need * room.y
	_pivot.y = lerpf(_pivot.y, clampf(maxf(sole, highest), 0.8, 4.0), weight)
	# Pull back quickly so nobody is cut off, creep in slowly.
	_dist = need if weight >= 1.0 else lerpf(_dist, need, weight if need > _dist else slow * 1.1)
	var drama := clampf(emphasis * 0.26 + finale * 0.16, 0.0, 0.34)
	var look := _pivot.lerp(_focus, clampf(emphasis * 0.4 + finale * 0.2, 0.0, 0.5)) if emphasis > 0.0 or finale > 0.0 else _pivot
	var d := _dist * (1.0 - drama)
	var eye := look + back * d
	eye.y = lerpf(maxf(height, look.y + 0.22), 1.0, finale * 0.6)
	global_position = eye
	look_at(Vector3(look.x, look.y - 0.05, look.z))
	fov = lens - emphasis * 3.0
	(attributes as CameraAttributesPractical).dof_blur_far_distance = d + 5.5
