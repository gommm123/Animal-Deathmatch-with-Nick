class_name InjuryState
extends RefCounted
## Everything wrong with ONE rigid body. A limb segment holds two anatomical
## regions (shoulder and upper arm, shin and foot); the totals here are for
## whoever only cares about the whole piece.

enum Fracture { NONE, BROKEN, SHATTERED }

const MAX_WOUNDS := 14

## [0] is the piece itself; [1], if any, is the shoulder, hip, hand or foot.
var zones: Array[ZoneInjury] = [ZoneInjury.new(&"body", "BODY")]
var bleeding := 0.0    ## Blood lost per second from this part.
## [{kind, pos: Vector3, normal: Vector3 (into the flesh), size}] in part space.
var wounds: Array[Dictionary] = []

## Whole-piece sums, 0..100. Setting one puts the difference on the main region.
var trauma: float:
	get: return _sum(&"trauma")
	set(v): _set_main(&"trauma", v)
var cuts: float:
	get: return _sum(&"cuts")
	set(v): _set_main(&"cuts", v)
var flesh: float:
	get: return _sum(&"flesh")
	set(v): _set_main(&"flesh", v)
## The worst break anywhere in it.
var fracture: Fracture:
	get:
		var worst := Fracture.NONE
		for z in zones:
			worst = maxi(worst, z.fracture) as Fracture
		return worst
	set(v):
		if v == Fracture.NONE:
			for z in zones:
				z.fracture = v
		else:
			zones[0].fracture = v


func _sum(key: StringName) -> float:
	var s := 0.0
	for z in zones:
		s += float(z.get(key))
	return minf(s, 100.0)


func _set_main(key: StringName, v: float) -> void:
	var rest := 0.0
	for i in range(1, zones.size()):
		rest += float(zones[i].get(key))
	zones[0].set(key, clampf(v - rest, 0.0, 100.0))


func main() -> ZoneInjury:
	return zones[0]


## The shoulder, hip, hand or foot; the piece itself where there is none.
func joint() -> ZoneInjury:
	return zones[-1]


func total() -> float:
	return clampf(trauma + cuts * 0.7 + flesh * 0.7, 0.0, 100.0)


func is_destroyed() -> bool:
	return trauma >= 100.0 or total() >= 100.0


## Past saving, for a part an animal cannot live without. Takes more than ruin:
## fights should be decided by broken bodies, not by one unlucky rib.
func is_fatal() -> bool:
	return trauma >= 100.0 or trauma + cuts * 0.6 + flesh * 0.6 >= 165.0


## Strength left in the whole piece, 0..1.
func strength() -> float:
	var s := 1.0
	for z in zones:
		s *= z.force()
	return s


func add_wound(kind: StringName, pos: Vector3, normal: Vector3, size: float) -> void:
	wounds.append({"kind": kind, "pos": pos, "normal": normal, "size": size})
	if wounds.size() > MAX_WOUNDS:
		# Drop the oldest bruise first; cuts and cracks tell the story.
		for i in wounds.size():
			if wounds[i].kind == &"bruise":
				wounds.remove_at(i)
				return
		wounds.remove_at(0)
