class_name ZoneInjury
extends RefCounted
## Damage to one anatomical region: a shoulder, a paw, a neck. Five kinds of
## hurt pile up separately, because a snapped bone, a chewed muscle, a slashed
## tendon and a swollen joint do not fail in the same way.

enum Stage { FINE, MINOR, MODERATE, SEVERE, CRITICAL }

## Function lost at which each stage begins, 0..100.
const STEPS: Array[float] = [0.0, 8.0, 26.0, 50.0, 78.0]

var id: StringName
var label := ""
## Bones differ: a paw is a bag of small ones, a hip is a girder.
var bone := 1.0
## Deep parts of the trunk stiffen and weaken but never go limp.
var core := false

var trauma := 0.0  ## Bruising and swelling: stiff, sore, short of reach.
var cuts := 0.0    ## Slashes: bleed, and slow the tendons under them.
var flesh := 0.0   ## Muscle bitten or torn away: weak, shaking, late.
var stress := 0.0  ## Bone cracking under repeated blows; at 100 it goes.
var fracture: InjuryState.Fracture = InjuryState.Fracture.NONE


func _init(p_id: StringName, p_label: String, p_bone := 1.0, p_core := false) -> void:
	id = p_id
	label = p_label
	bone = p_bone
	core = p_core


## How much of this region's job it can no longer do, 0..100.
func severity() -> float:
	var broken: float = [0.0, 48.0, 84.0][fracture]
	return clampf(broken + trauma * 0.34 + cuts * 0.30 + flesh * 0.92 + stress * 0.14, 0.0, 100.0)


func stage() -> Stage:
	var s := severity()
	for i in range(STEPS.size() - 1, 0, -1):
		if s >= STEPS[i]:
			return i as Stage
	return Stage.FINE


## Strength left in it, 0..1. Bone carries the load, muscle makes it.
func force() -> float:
	var f := 1.0 - 0.90 * pow(flesh * 0.01, 1.15)
	f *= (1.0 - 0.32 * trauma * 0.01) * (1.0 - 0.16 * cuts * 0.01) * (1.0 - 0.16 * stress * 0.01)
	var snapped: Array = [1.0, 0.62, 0.36] if core else [1.0, 0.27, 0.05]
	return maxf(f * float(snapped[fracture]), 0.01)


## How fast it still moves. Cuts matter most here.
func pace() -> float:
	return (1.0 - 0.45 * cuts * 0.01) * (1.0 - 0.28 * trauma * 0.01) * (1.0 - 0.40 * flesh * 0.01) * float([1.0, 0.62, 0.45][fracture])


## Share of its range it can still be made to use. Swelling and breaks lock it.
func reach() -> float:
	var kept: Array = [1.0, 0.80, 0.60] if core else [1.0, 0.52, 0.22]
	return (1.0 - 0.38 * trauma * 0.01) * (1.0 - 0.18 * cuts * 0.01) * (1.0 - 0.34 * flesh * 0.01) * float(kept[fracture])


## How loosely the joint hangs together, 0..1: bends where it should not.
func laxity() -> float:
	return 0.0 if core else maxf(float([0.0, 0.5, 1.0][fracture]), flesh * 0.0025)


## Trembling when asked to work, 0..1.
func shake() -> float:
	return clampf(flesh * 0.0065 + stress * 0.0012 + float([0.0, 0.35, 0.18][fracture]), 0.0, 1.0)


## How late it answers, 0..1.
func lag() -> float:
	return clampf(flesh * 0.0075 + cuts * 0.0025 + float([0.0, 0.22, 0.45][fracture]), 0.0, 1.0)
