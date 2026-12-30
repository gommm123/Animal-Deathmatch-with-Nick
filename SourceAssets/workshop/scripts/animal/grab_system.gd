class_name GrabSystem
extends RefCounted
## Front paws that hold on. A paw touching the opponent while the key is down
## is tied to that spot by a limited spring. Weight does the pinning; thrashing
## wears the hold out.

signal grabbed(victim: BodyPart, point: Vector3)
signal lost(victim: BodyPart)

const REACH := 0.18

var animal: Animal
## side -> {part: BodyPart, spot: Vector3}
var holds := {}
## 1 = fresh, 0 = slipping off.
var grip := 1.0

var _cool := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal


func is_holding() -> bool:
	return not holds.is_empty()


## On top of a toppled opponent and hanging on.
func is_pinning() -> bool:
	return is_holding() and animal.opponent != null and not animal.opponent.balance.is_standing() \
		and animal.torso_center().y > animal.opponent.torso_center().y + 0.08


func step(dt: float) -> void:
	_cool = maxf(0.0, _cool - dt)
	if animal.spec.paw_grip <= 0.0 or animal.opponent == null:
		return
	if animal.command(&"grab") < 0.5 or not animal.health.is_conscious():
		if is_holding():
			release_all()
		grip = minf(1.0, grip + dt * 0.8)
		return
	if _cool <= 0.0:
		for side: StringName in [&"l", &"r"]:
			if not holds.has(side):
				_try_side(side)
	if not is_holding():
		return
	var best := 0.0
	for side: StringName in holds:
		best = maxf(best, strength_of(side))
	grip -= dt * (0.09 + animal.opponent.struggle * 0.62) / (animal.spec.paw_grip * lerpf(0.2, 1.0, best))
	if grip <= 0.0:
		_cool = 1.0
		grip = 0.5
		release_all()
		return
	for side: StringName in holds.keys():
		_pull(side)


func _paw(side: StringName) -> BodyPart:
	return animal.part(StringName("forearm_" + side))


## 0..1: whether this paw can close on anything, and how hard.
func strength_of(side: StringName) -> float:
	var paw := _paw(side)
	return paw.injury.joint().force() * lerpf(0.3, 1.0, paw.injury.main().force()) * lerpf(0.4, 1.0, paw.parent_part.injury.strength())


func _try_side(side: StringName) -> void:
	if strength_of(side) < 0.14:
		return # The fingers do not answer.
	var paw := _paw(side)
	var at := paw.tip()
	var r := float(paw.spec.shapes[1].r) * PartSpec.M + REACH
	for p in animal.opponent.part_list:
		if p.spec.group == &"jaw":
			continue
		for s in p.spec.shapes:
			var e := p.shape_ends(s)
			var near := Geometry3D.get_closest_point_to_segment(at, e[0], e[1])
			if near.distance_to(at) < r + float(s.r) * PartSpec.M:
				holds[side] = {"part": p, "spot": p.to_local(at)}
				grabbed.emit(p, at)
				return


func _pull(side: StringName) -> void:
	var h: Dictionary = holds[side]
	var victim: BodyPart = h.part
	var paw := _paw(side)
	var from := paw.tip()
	var to := victim.to_global(h.spot)
	if from.distance_to(to) > 0.8:
		holds.erase(side)
		lost.emit(victim)
		return
	Animal.tie(paw, from, victim, to, 500.0, 24.0, 420.0 * animal.spec.paw_grip * strength_of(side))


func release_all() -> void:
	if holds.is_empty():
		return
	var v: BodyPart = holds.values()[0].part
	holds.clear()
	lost.emit(v)
