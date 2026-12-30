class_name AnimalHealth
extends RefCounted
## Whole-body condition: blood, brain and breath. Part damage lives in each
## BodyPart's InjuryState; this reads all of it and decides what still works.

signal knocked_out(seconds: float)
signal woke_up
signal terminal(cause: StringName)

const CAUSES := {
	&"bled_out": "BLED OUT",
	&"knockout": "COMPLETE KNOCKOUT",
	&"fatal_injury": "FATAL INJURIES",
	&"crippled": "TOO BROKEN TO FIGHT",
	&"forfeit": "RAN AWAY",
}

var animal: Animal
var blood := 100.0
var consciousness := 100.0
## 0..1.5: how scrambled the brain is right now.
var concussion := 0.0
## Never heals. Drives how long each knockout lasts.
var head_trauma := 0.0
var ko_elapsed := 0.0
var ko_length := 0.0
var knockouts := 0
var dead := false
var cause: StringName = &""
var fatal_part := ""

var _out := false
var _crippled_time := 0.0


func _init(p_animal: Animal) -> void:
	animal = p_animal
	blood = animal.spec.blood


func is_conscious() -> bool:
	return not _out and not dead


func blood_ratio() -> float:
	return clampf(blood / animal.spec.blood, 0.0, 1.0)


func dizziness() -> float:
	return clampf(concussion, 0.0, 1.0)


func bleeding() -> float:
	var total := 0.0
	for p in animal.part_list:
		total += p.injury.bleeding
	return total


## Global multiplier on every motor.
func muscle() -> float:
	if dead or _out:
		return 0.0
	var m := lerpf(0.35, 1.0, clampf(blood_ratio() / 0.65, 0.0, 1.0))
	var torso := (animal.part(&"chest").injury.total() + animal.part(&"pelvis").injury.total()) / 200.0
	m *= lerpf(1.0, 0.80, torso) # Wind knocked out of it; the joints do the rest.
	m *= lerpf(1.0, 0.72, dizziness())
	return m


## 0..1: how much weight one limb can take. The chain is as good as its worst
## link, and a ruined foot spoils a perfect leg.
func bearing(group: StringName, side: StringName) -> float:
	var upper: JointMotor = animal.motors[StringName(("thigh_" if group == &"leg" else "upper_arm_") + side)]
	var lower: JointMotor = animal.motors[StringName(("shin_" if group == &"leg" else "forearm_") + side)]
	return minf(upper.hold, lower.hold) * lerpf(0.12, 1.0, lower.child.injury.joint().force())


## 0..1: how well the hind legs can carry the body.
func leg_support() -> float:
	return clampf((bearing(&"leg", &"l") + bearing(&"leg", &"r")) * 0.5, 0.0, 1.0)


func broken_limbs() -> int:
	var n := 0
	for pair: Array in [["upper_arm_l", "forearm_l"], ["upper_arm_r", "forearm_r"], ["thigh_l", "shin_l"], ["thigh_r", "shin_r"]]:
		for id: String in pair:
			var inj := animal.part(StringName(id)).injury
			if inj.fracture != InjuryState.Fracture.NONE or inj.is_destroyed():
				n += 1
				break
	return n


func rattle_brain(force: float) -> void:
	if dead:
		return
	var f := force * animal.tuning.head_trauma / animal.spec.skull
	head_trauma += f * 2.0
	# An already concussed brain takes the next one harder.
	consciousness -= f * 7.2 * (1.0 + concussion * 0.6)
	concussion = minf(1.5, concussion + f * 0.115)
	if consciousness <= 0.0 and not _out:
		_go_down()


func _go_down() -> void:
	_out = true
	knockouts += 1
	consciousness = 0.0
	ko_elapsed = 0.0
	ko_length = 1.4 + head_trauma * 0.045 + (knockouts - 1) * 1.1
	animal.bite.release()
	knocked_out.emit(ko_length)


func step(dt: float) -> void:
	if dead:
		return
	var t := animal.tuning
	var total_bleed := 0.0
	for p in animal.part_list:
		var inj := p.injury
		if inj.bleeding > 0.0:
			total_bleed += inj.bleeding
			# Clots slow a wound but a deep one never fully closes.
			var floor_rate := inj.cuts * 0.004
			inj.bleeding = maxf(floor_rate, inj.bleeding - inj.bleeding * t.clotting * dt)
	blood -= total_bleed * t.bleed_rate * dt
	concussion = maxf(minf(0.35, head_trauma * 0.004), concussion - t.concussion_recovery * dt)
	if blood <= 0.0:
		blood = 0.0
		die(&"bled_out")
		return
	if _out:
		ko_elapsed += dt
		if ko_elapsed >= t.knockout_count:
			die(&"knockout")
		elif ko_elapsed >= ko_length:
			_out = false
			consciousness = maxf(28.0, 62.0 - head_trauma * 0.3)
			woke_up.emit()
	else:
		var ceiling := clampf(100.0 - head_trauma * 0.4, 35.0, 100.0)
		consciousness = move_toward(consciousness, ceiling, t.consciousness_recovery * dt)
	_check_crippled(dt)


## Vital parts that are completely destroyed end it on the spot.
func check_fatal(p: BodyPart) -> void:
	if p.spec.vital and p.injury.is_fatal():
		fatal_part = p.spec.label
		die(&"fatal_injury")


func _check_crippled(dt: float) -> void:
	var broken := broken_limbs()
	# Hurt is not beaten: it has to be unable to get anywhere for a good while.
	var stuck := broken >= 4 or (broken >= 3 and not animal.balance.is_standing())
	_crippled_time = _crippled_time + dt if stuck else maxf(0.0, _crippled_time - dt)
	if _crippled_time > 11.0:
		die(&"crippled")


func die(why: StringName) -> void:
	if dead:
		return
	dead = true
	cause = why
	animal.bite.release()
	terminal.emit(why)


func cause_text() -> String:
	if cause == &"fatal_injury":
		return "FATAL %s INJURY" % fatal_part
	return CAUSES.get(cause, "DEFEATED")
