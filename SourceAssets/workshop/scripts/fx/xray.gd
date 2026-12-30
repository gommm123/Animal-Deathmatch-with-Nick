class_name XrayMoment
extends Node
## The instant a heavy blow lights up what it did. Watches real hits, picks the
## few that deserve it, opens the flesh exactly where they landed, holds on the
## bone while it is still whole, lets it break, and hands the fight back.
##
## FULL   a bone went: slow motion, close in, about a second.
## GLANCE a hard knock to the skull, or a crushing body blow: the bone shows
##        through for a third of a second and the fight hardly pauses.

signal broke(r: HitResult, at: Vector3)

enum Kind { NONE, GLANCE, FULL }

## Force a blow needs, by what it hits. Everyday scratches and shoves are 1-4.
const SKULL_GLANCE := 3.4
const SKULL_FULL := 9.0
const BODY_GLANCE := 9.0
const FULL_LENGTH := 1.22
const GLANCE_LENGTH := 0.46
## When the bone gives, in seconds after contact.
const FULL_BREAK := 0.36
const GLANCE_BREAK := 0.09
const FULL_REST := 3.2
const GLANCE_REST := 0.9

var stage: FightStage
## Only real matches slow down and move the camera; the menu brawl does not.
var cinematic := false
var kind := Kind.NONE
var hit: HitResult
var age := 0.0
## 0..1: how open the flesh is right now.
var level := 0.0
## Which way the lens steps round to get a clear view of it, radians.
var swing := 0.0
var shown := 0
var glances := 0

var _rest := 0.0
var _local := Vector3.ZERO
var _radius := 0.5
var _crack := -1
var _how := 0.0
var _snapped := false


## Which treatment a blow has earned.
static func verdict(r: HitResult) -> Kind:
	var group := r.victim_part.spec.group
	if r.kind == &"slash" or group == &"tail":
		return Kind.NONE
	if r.fracture != InjuryState.Fracture.NONE:
		return Kind.FULL
	if group == &"head" or group == &"jaw":
		# Teeth on a skull that holds show nothing: the biter's face is in the way.
		if r.kind in [&"blunt", &"ground"]:
			return Kind.FULL if r.force >= SKULL_FULL else (Kind.GLANCE if r.force >= SKULL_GLANCE else Kind.NONE)
		return Kind.NONE
	return Kind.GLANCE if r.kind == &"blunt" and r.force >= BODY_GLANCE else Kind.NONE


## Returns true if this blow gets a moment (and so its crack will be heard then).
func consider(r: HitResult) -> bool:
	var skin := r.victim_part.skin
	if skin == null:
		return false
	var want := verdict(r)
	var crack := -1
	var how := 0.0
	if r.fracture != InjuryState.Fracture.NONE:
		how = 2.0 if r.fracture == InjuryState.Fracture.SHATTERED else 1.0
		crack = skin.add_crack(r.victim_part, r.position, r.direction, how)
	if want == Kind.NONE or not Settings.xray:
		return false
	if kind != Kind.NONE and (want < kind or age < 0.5):
		return false
	if _rest > 0.0 or not cinematic:
		if want == Kind.FULL and (_rest < GLANCE_REST or crack >= 0):
			want = Kind.GLANCE
		elif _rest > 0.0:
			return false
	_begin(r, want, crack, how)
	return true


func _begin(r: HitResult, what: Kind, crack: int, how: float) -> void:
	_end()
	kind = what
	hit = r
	age = 0.0
	_crack = crack
	_how = how
	_snapped = false
	var p := r.victim_part
	var croc := p.animal.spec.id == &"crocodile"
	# Look at the bone, not the skin: pull in from the point of contact.
	var heart := p.world_com()
	var at := r.position.lerp(heart, 0.55 if p.spec.group in [&"head", &"jaw", &"neck"] else 0.35)
	match p.spec.group:
		&"head", &"jaw":
			_radius = 0.80 if croc else 0.62
		&"torso":
			_radius = 0.62
		&"neck":
			_radius = 0.5
		_:
			_radius = 0.50 if not croc else 0.40
	_local = p.to_local(at)
	if crack >= 0:
		p.skin.set_crack(crack, 0.0)
	p.skin.frame_bones(p)
	p.skin.set_xray(1)
	if p.animal.opponent and p.animal.opponent.part_list[0].skin:
		p.animal.opponent.part_list[0].skin.set_xray(3 if what == Kind.FULL and r.kind in [&"bite", &"crush", &"wrench"] else 2)
	swing = _clearest_side(at) if what == Kind.FULL and cinematic else 0.0
	if what == Kind.FULL:
		shown += 1
	else:
		glances += 1


## Tries the present angle first, then steps either way round, and takes the
## first with nothing in front of the wound; failing that, the least blocked.
func _clearest_side(at: Vector3) -> float:
	var cam := stage.camera
	var space := cam.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var from := cam.global_position - at
	from.y = clampf(from.y, 0.15, 0.7)
	from = from.normalized()
	var reach := _radius * 3.9
	var best := 0.0
	var room := -1.0
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.25, -1.25]:
		var q := PhysicsRayQueryParameters3D.create(at + from.rotated(Vector3.UP, turn) * reach, at, 6)
		q.exclude = [hit.victim_part.get_rid()]
		q.hit_from_inside = true
		var found := space.intersect_ray(q)
		var clear := reach if found.is_empty() else (found.position as Vector3).distance_to(q.from)
		if clear > room + 0.12:
			room = clear
			best = turn
		if found.is_empty() or clear > reach - _radius * 0.6:
			return turn
	return best


func _length() -> float:
	return FULL_LENGTH if kind == Kind.FULL else GLANCE_LENGTH


## Where the camera should be looking.
func focus() -> Vector3:
	return hit.victim_part.to_global(_local) if hit and is_instance_valid(hit.victim_part) else Vector3.ZERO


func radius() -> float:
	return _radius


## How far in the camera has pushed, 0..1.
func close_up() -> float:
	if kind == Kind.NONE or not cinematic:
		return 0.0
	if kind == Kind.GLANCE: # A lean, not a cut.
		return 0.42 * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(GLANCE_LENGTH - 0.18, GLANCE_LENGTH, age))
	return smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(FULL_LENGTH - 0.22, FULL_LENGTH, age))


## How dark the world has gone, 0..1.
func dark() -> float:
	return level * (1.0 if kind == Kind.FULL else 0.62)


## Speed of the fight while it lasts.
func pace() -> float:
	if kind == Kind.NONE or not cinematic:
		return 1.0
	var out := smoothstep(_length() - (0.24 if kind == Kind.FULL else 0.16), _length(), age)
	return lerpf(0.035 if age < (FULL_BREAK if kind == Kind.FULL else GLANCE_BREAK) else 0.075, 1.0, out * out)


## `real` is wall-clock seconds.
func step(real: float) -> void:
	_rest = maxf(0.0, _rest - real)
	if kind == Kind.NONE:
		return
	if not is_instance_valid(hit.victim_part):
		_end()
		return
	age += real
	var full := kind == Kind.FULL
	level = smoothstep(0.0, 0.10 if full else 0.05, age) * (1.0 - smoothstep(_length() - 0.16, _length(), age))
	var at := focus()
	RenderingServer.global_shader_parameter_set("xray_at", Vector4(at.x, at.y, at.z, _radius * level))
	var skin := hit.victim_part.skin
	var breaks := FULL_BREAK if full else GLANCE_BREAK
	if age >= breaks and not _snapped:
		_snapped = true
		broke.emit(hit, hit.position.lerp(at, 0.5))
	if _crack >= 0 and _snapped:
		# Gives with a jolt, then settles open.
		var t := age - breaks
		skin.set_crack(_crack, _how * (1.0 - exp(-t * 26.0)) * (1.0 + 0.35 * exp(-t * 7.0) * sin(t * 30.0)))
	var brain := 1.0 if hit.victim_part.spec.group in [&"head", &"jaw"] else 0.55
	skin.set_bleed_inside(hit.position, clampf(hit.force / 9.0, 0.25, 1.0) * brain * smoothstep(breaks - 0.05, breaks + 0.3, age))
	if age >= _length():
		_rest = FULL_REST if full else GLANCE_REST
		_end()


func _end() -> void:
	if kind == Kind.NONE:
		return
	kind = Kind.NONE
	level = 0.0
	RenderingServer.global_shader_parameter_set("xray_at", Vector4.ZERO)
	for a in stage.fighters:
		if is_instance_valid(a) and a.skin:
			a.skin.set_xray(0)
	if is_instance_valid(hit.victim_part) and _crack >= 0:
		hit.victim_part.skin.set_crack(_crack, _how)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("xray_at", Vector4.ZERO)
