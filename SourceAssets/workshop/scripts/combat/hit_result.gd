class_name HitResult
extends RefCounted
## Everything one contact did, passed to effects, sound, stats and the HUD.

var kind: StringName          ## &"blunt", &"slash", &"bite", &"crush", &"wrench" or &"ground"
var attacker: Animal          ## null for the ground
var attacker_part: BodyPart
var victim: Animal
var victim_part: BodyPart
## The anatomical region it landed in.
var zone: ZoneInjury
var position := Vector3.ZERO
var direction := Vector3.ZERO ## Points into the victim.
var speed := 0.0
var force := 0.0
var damage := 0.0
var overhand := false
var fracture := InjuryState.Fracture.NONE ## New break caused by this hit.
var bled := false


## 0..1 "how hard should the game react".
func weight() -> float:
	var w := clampf(force / 11.0, 0.0, 1.0)
	if fracture != InjuryState.Fracture.NONE:
		w = maxf(w, 0.8)
	if kind == &"wrench":
		w = maxf(w, 0.75)
	if kind == &"bite":
		w = maxf(w, 0.55)
	return w


func is_heavy() -> bool:
	return weight() > 0.55
