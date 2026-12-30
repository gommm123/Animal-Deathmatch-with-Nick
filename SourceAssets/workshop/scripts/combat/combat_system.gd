class_name CombatSystem
extends Node
## Watches real contacts between the two animals (and the ground) and turns
## them into injuries. It never starts an attack; bodies colliding does that.

signal hit(result: HitResult)
signal whiffed(animal: Animal, part: BodyPart, velocity: Vector3)
## A leap arrived with the whole body behind it.
signal pounced(attacker: Animal, victim: Animal, point: Vector3, force: float)
signal bite_missed(animal: Animal, point: Vector3)

const SWING_SPEED := 8.5
const SWING_REST := 4.0
## Damage rules are written in centimetres per second.
const CM := 100.0

var animals: Array[Animal] = []
var active := true
var tuning: Tuning

var _cooldowns := {}   ## String key -> seconds left
var _swings := {}      ## BodyPart -> {t, hit, peak: Vector3, best: float}
var _rng := RandomNumberGenerator.new()


func setup(a: Animal, b: Animal) -> void:
	animals = [a, b]
	tuning = Tuning.active()
	process_physics_priority = -10
	for an in animals:
		an.bite.bit.connect(_on_bite.bind(an))
		an.bite.snapped_air.connect(func(p: Vector3) -> void: bite_missed.emit(an, p))
		an.bite.let_go.connect(_on_let_go.bind(an))
		an.bite.crushed.connect(_on_grind.bind(&"crush", an))
		an.bite.wrenched.connect(_on_grind.bind(&"wrench", an))


func seed_rng(s: int) -> void:
	_rng.seed = s


func _physics_process(delta: float) -> void:
	for k: String in _cooldowns.keys():
		_cooldowns[k] -= delta
		if _cooldowns[k] <= 0.0:
			_cooldowns.erase(k)
	if not active or animals.size() < 2:
		return
	for p in animals[0].part_list:
		for c in p.contacts:
			if c.other is BodyPart:
				_resolve_contact(p, c.other, c)
	for an in animals:
		_check_pounce(an)
		for p in an.part_list:
			for c in p.contacts:
				if not c.other is BodyPart:
					_resolve_ground(p, c)
		_track_swings(an, delta)


func _resolve_contact(a: BodyPart, b: BodyPart, c: Dictionary) -> void:
	var pos: Vector3 = c.pos
	# Contact normals point toward the reporting body; make n run a -> b.
	var n: Vector3 = -(c.normal as Vector3)
	var va := a.pre_velocity_at(pos)
	var vb := b.pre_velocity_at(pos)
	var push_a := maxf(0.0, va.dot(n))
	var push_b := maxf(0.0, -vb.dot(n))
	var closing := (va - vb).dot(n) * CM
	_try_slash(a, b, c.tag, pos, n, va - vb)
	_try_slash(b, a, c.other_tag, pos, -n, vb - va)
	if closing < tuning.min_impact_speed or push_a + push_b <= 0.0:
		return
	var key := _pair_key(a, b)
	if _cooldowns.has(key):
		return
	var raw := DamageModel.impact_force(a.effective_mass(), b.effective_mass(), closing)
	if raw < tuning.min_impact_force:
		return
	_cooldowns[key] = tuning.hit_cooldown
	# Whoever was moving into the hit is the one throwing it.
	var share_a := push_a / (push_a + push_b)
	if share_a > 0.25:
		_deliver_blunt(a, b, pos, n, closing, raw * share_a, va)
	if share_a < 0.75:
		_deliver_blunt(b, a, pos, -n, closing, raw * (1.0 - share_a), vb)


## The first touch of a leap: momentum of the whole animal, felt in the feet.
func _check_pounce(an: Animal) -> void:
	if not an.leap.leaping or an.leap.connected or not an.health.is_conscious():
		return
	for p in an.part_list:
		for c in p.contacts:
			if not c.other is BodyPart:
				continue
			_land_pounce(an, c.other, c.pos, p.pre_velocity_at(c.pos) - (c.other as BodyPart).pre_velocity_at(c.pos))
			return


func _land_pounce(an: Animal, on: BodyPart, at: Vector3, rel: Vector3) -> void:
	an.leap.connected = true
	var speed := rel.length() * CM
	if speed < tuning.min_impact_speed:
		return
	var foe := on.animal
	var theirs := foe.spec.total_mass()
	var force := DamageModel.impact_force(an.spec.total_mass(), theirs, speed)
	foe.balance.shake(force * 0.62 * 57.0 / theirs)
	var shove := rel.normalized() * force * 4.2 * tuning.knockback
	foe.part(&"chest").apply_central_impulse(shove * 0.6)
	foe.part(&"pelvis").apply_central_impulse(shove * 0.3)
	_mark_swing_hit(an.part(&"forearm_r"))
	pounced.emit(an, foe, at, force)


func _deliver_blunt(att: BodyPart, vic: BodyPart, pos: Vector3, dir: Vector3, speed: float, raw: float, vel: Vector3) -> void:
	var spec := att.animal.spec
	if not att.animal.health.is_conscious() or vic.animal.health.dead:
		return
	var r := HitResult.new()
	r.kind = &"blunt"
	r.attacker = att.animal
	r.attacker_part = att
	r.victim = vic.animal
	r.victim_part = vic
	r.position = pos
	r.direction = dir
	r.speed = speed
	r.force = raw * att.spec.weapon * spec.blunt_power * _behind(att, pos)
	var from_above := att.spec.group == &"arm" and vel.y < -3.2 and -vel.y > Vector2(vel.x, vel.z).length() * 0.6
	if from_above:
		r.overhand = true
		r.force *= spec.overhand_bonus
	if r.force < tuning.min_impact_force:
		return
	r.damage = DamageModel.blunt_damage(r.force, vic.spec, vic.injury, tuning)
	r.zone = vic.zone_at(pos)
	_strain_bone(r, r.force * spec.fracture_power * _rng.randf_range(0.88, 1.12))
	if att.spec.group == &"tail": # A tail takes the legs out from under you.
		vic.animal.balance.shake(r.force * 2.6 + 1.5)
	_wound(r, &"bruise")
	# A little extra shove so the crowd in the back can see it land.
	var shove := dir * r.force * 2.6 * tuning.knockback
	vic.apply_impulse(shove, pos - vic.global_position)
	vic.animal.part(&"chest").apply_central_impulse(shove * 0.8)
	_mark_swing_hit(att)
	_jar(att, pos, r.force)
	hit.emit(r)


## How much of a blow gets behind it, given what is wrong with the limb that
## throws it. A fist on a broken wrist folds instead of landing.
func _behind(att: BodyPart, at: Vector3) -> float:
	var k := att.zone_at(at).force()
	if att.is_limb():
		k = minf(k, att.injury.main().force())
		if att.parent_part and att.parent_part.is_limb():
			k *= lerpf(0.45, 1.0, att.parent_part.injury.strength())
	return lerpf(0.16, 1.0, k)


## Hitting something with a ruined paw hurts the paw.
func _jar(att: BodyPart, at: Vector3, force: float) -> void:
	var z := att.zone_at(at)
	if not att.is_limb() or z.severity() < ZoneInjury.STEPS[ZoneInjury.Stage.MODERATE]:
		return
	z.trauma = minf(100.0, z.trauma + force * 0.8 * z.severity() * 0.01)
	att.animal.flinch(att, 0.10 + force * 0.02)


## Breaks the bone, or brings it closer to breaking.
func _strain_bone(r: HitResult, force: float) -> void:
	var vic := r.victim_part
	r.fracture = DamageModel.fracture_from(force, vic.spec, vic.injury, tuning, r.zone)
	if r.fracture != InjuryState.Fracture.NONE:
		return
	r.zone.stress += DamageModel.bone_stress(force, vic.spec, tuning, r.zone)
	if r.zone.stress >= 100.0:
		r.zone.stress = 45.0
		if r.zone.fracture != InjuryState.Fracture.SHATTERED:
			r.fracture = (r.zone.fracture + 1) as InjuryState.Fracture


func _try_slash(att: BodyPart, vic: BodyPart, tag: StringName, pos: Vector3, dir: Vector3, rel: Vector3) -> void:
	if tag != &"claw" and tag != &"paw":
		return
	var power := att.animal.spec.claw_power
	if power <= 0.0 or not att.animal.health.is_conscious() or vic.animal.health.dead:
		return
	var speed := rel.length() * CM
	if speed < tuning.min_impact_speed * 1.25:
		return
	# The rake has to come from the paw, not from the victim running past it.
	if att.pre_velocity_at(pos).length() * CM < tuning.min_impact_speed * 0.9:
		return
	# Keyed by direction: two sets of claws meeting must both be able to cut.
	var key := "s%d>%d" % [att.get_instance_id(), vic.get_instance_id()]
	if _cooldowns.has(key):
		return
	_cooldowns[key] = tuning.hit_cooldown * 1.45
	var r := HitResult.new()
	r.kind = &"slash"
	r.attacker = att.animal
	r.attacker_part = att
	r.victim = vic.animal
	r.victim_part = vic
	r.position = pos
	r.direction = rel.normalized()
	r.speed = speed
	r.force = DamageModel.impact_force(att.effective_mass(), vic.effective_mass(), speed) * _behind(att, pos)
	if tag == &"paw":
		r.force *= 0.7
	r.damage = DamageModel.slash_depth(r.force, power, vic.spec, vic.injury, tuning)
	if -rel.y * CM > speed * 0.6: # Raking downward puts the whole shoulder into it.
		r.damage *= 1.35
	r.zone = vic.zone_at(pos)
	r.zone.cuts = minf(100.0, r.zone.cuts + r.damage)
	if r.zone.cuts > 45.0: # Claws in an open wound start taking meat.
		r.zone.flesh = minf(100.0, r.zone.flesh + r.damage * 0.35)
	vic.injury.bleeding += DamageModel.bleed_from_cut(r.damage, vic.spec)
	r.bled = true
	vic.injury.add_wound(&"scratch", vic.to_local(pos), vic.global_basis.inverse() * r.direction, clampf(0.75 + r.damage / 26.0, 0.8, 1.7))
	vic.animal.balance.shake(r.force * 0.3)
	vic.animal.flinch(vic, 0.05 + r.damage * 0.004)
	vic.skin_changed()
	vic.animal.health.check_fatal(vic)
	_mark_swing_hit(att)
	hit.emit(r)


func _resolve_ground(p: BodyPart, c: Dictionary) -> void:
	if p.animal.health.dead:
		return
	var n: Vector3 = c.normal
	var closing := -p.pre_velocity_at(c.pos).dot(n) * CM
	if p.is_limb():
		# Paws are made to meet the ground, and to be swung at it. What breaks
		# them is the whole animal coming down on top: count the trunk's fall.
		if p.animal.leap.leaping:
			return
		var falling := 0.0
		for q in p.animal.trunk():
			falling = maxf(falling, -q.pre_linear.dot(n) * CM)
		closing = minf(closing, falling)
	if closing < tuning.min_impact_speed * (1.35 if p.is_limb() else 1.5):
		return
	var key := "g%d" % p.get_instance_id()
	if _cooldowns.has(key):
		return
	_cooldowns[key] = 0.5
	var r := HitResult.new()
	r.kind = &"ground"
	r.victim = p.animal
	r.victim_part = p
	r.position = c.pos
	r.direction = -n
	r.speed = closing
	r.force = p.effective_mass() * closing / 1000.0 * tuning.ground_damage * (2.2 if p.is_limb() else 1.0)
	if r.force < tuning.min_impact_force:
		return
	r.damage = DamageModel.blunt_damage(r.force, p.spec, p.injury, tuning) * 0.5
	r.zone = p.zone_at(r.position)
	if p.is_limb(): # The whole weight of the animal comes down on that bone.
		_strain_bone(r, r.force * 1.6)
	_wound(r, &"bruise", 0.45)
	hit.emit(r)


## Applies trauma, fractures, brain and balance effects shared by blunt hits.
func _wound(r: HitResult, mark: StringName, brain := 1.0) -> void:
	var vic := r.victim_part
	var inj := vic.injury
	var zone := r.zone if r.zone else vic.zone_at(r.position)
	r.zone = zone
	zone.trauma = minf(100.0, zone.trauma + r.damage)
	var local := vic.to_local(r.position)
	var into := vic.global_basis.inverse() * r.direction
	if r.damage > 3.0:
		inj.add_wound(mark, local, into, clampf(0.6 + r.damage / 30.0, 0.6, 1.6))
	if r.fracture != InjuryState.Fracture.NONE:
		zone.fracture = r.fracture
		zone.trauma = minf(100.0, zone.trauma + (14.0 if r.fracture == InjuryState.Fracture.BROKEN else 26.0) * (1.0 if vic.is_limb() else 0.7))
		inj.add_wound(&"fracture", local, into, 1.0)
		if r.fracture == InjuryState.Fracture.SHATTERED:
			inj.bleeding += 0.5
	var share := DamageModel.brain_share(vic.spec)
	if share > 0.0:
		r.victim.health.rattle_brain(r.force * share * brain)
	if r.kind != &"ground":
		r.victim.balance.shake(r.force)
	r.victim.flinch(vic, 0.04 + r.damage * 0.006 + (0.35 if r.fracture != InjuryState.Fracture.NONE else 0.0))
	vic.skin_changed()
	r.victim.health.check_fatal(vic)


func _on_bite(victim: BodyPart, point: Vector3, force: float, biter: Animal) -> void:
	if not active:
		return
	if biter.leap.leaping and not biter.leap.connected: # Teeth first is still a pounce.
		_land_pounce(biter, victim, point, biter.part(&"head").pre_velocity_at(point) - victim.pre_velocity_at(point))
	var r := HitResult.new()
	r.kind = &"bite"
	r.attacker = biter
	r.attacker_part = biter.part(&"head")
	r.victim = victim.animal
	r.victim_part = victim
	r.position = point
	r.direction = biter.forward()
	r.force = force * tuning.bite_damage
	r.speed = force * 100.0
	r.damage = r.force * 2.4 / victim.spec.toughness * DamageModel.vulnerability(victim.injury, tuning)
	r.zone = victim.zone_at(point)
	_strain_bone(r, r.force * 0.85)
	r.bled = true
	# Teeth take muscle; it does not come back.
	r.zone.flesh = minf(100.0, r.zone.flesh + r.damage * 0.55)
	r.zone.cuts = minf(100.0, r.zone.cuts + r.damage * 0.28)
	victim.injury.bleeding += DamageModel.bleed_from_cut(r.damage * 0.9, victim.spec)
	victim.injury.add_wound(&"bite", victim.to_local(point), victim.global_basis.inverse() * -biter.forward(), 1.0)
	r.damage *= 0.55
	_wound(r, &"bruise", 0.35)
	hit.emit(r)


## Pulling free of a clamped jaw tears the wound wider.
func _on_let_go(victim: BodyPart, torn: bool, biter: Animal) -> void:
	if not torn or not active:
		return
	var r := HitResult.new()
	r.kind = &"slash"
	r.attacker = biter
	r.attacker_part = biter.part(&"head")
	r.victim = victim.animal
	r.victim_part = victim
	r.position = biter.bite.mouth_point()
	r.direction = -biter.forward()
	r.force = 3.0
	r.damage = 5.0
	r.bled = true
	r.zone = victim.zone_at(r.position)
	r.zone.cuts = minf(100.0, r.zone.cuts + r.damage * 0.5)
	r.zone.flesh = minf(100.0, r.zone.flesh + r.damage * 1.2)
	victim.injury.bleeding += DamageModel.bleed_from_cut(r.damage * 1.3, victim.spec)
	victim.skin_changed()
	victim.animal.health.check_fatal(victim)
	hit.emit(r)


## A fast fist that touches nobody has to read as a miss.
func _track_swings(an: Animal, dt: float) -> void:
	if not an.health.is_conscious() or not an.control_enabled:
		return
	for id: StringName in [&"forearm_l", &"forearm_r"]:
		var p := an.part(id)
		var tip := p.tip()
		var v := p.velocity_at(tip) - an.part(&"chest").linear_velocity
		var speed := v.length()
		if not _swings.has(p):
			if speed > SWING_SPEED:
				_swings[p] = {"t": 0.0, "hit": false, "peak": v, "meant": false}
			continue
		var s: Dictionary = _swings[p]
		s.t += dt
		# Only the strike counts; winding up is not a miss.
		var shoulder: JointMotor = an.motors[StringName("upper_arm_" + p.spec.side)]
		s.meant = s.meant or (shoulder.driven and shoulder.target > shoulder.angle() + 0.15)
		if v.length_squared() > (s.peak as Vector3).length_squared():
			s.peak = v
		if speed < SWING_REST or s.t > 0.7:
			if not s.hit and s.meant and not _cooldowns.has("h%d" % an.get_instance_id()):
				whiffed.emit(an, p, s.peak)
			_swings.erase(p)


func _mark_swing_hit(p: BodyPart) -> void:
	_cooldowns["h%d" % p.animal.get_instance_id()] = 0.45
	for candidate: BodyPart in [p, p.animal.parts.get(StringName("forearm_%s" % p.spec.side))]:
		if candidate and _swings.has(candidate):
			_swings[candidate].hit = true


func _pair_key(a: BodyPart, b: BodyPart) -> String:
	return "%d:%d" % [mini(a.get_instance_id(), b.get_instance_id()), maxi(a.get_instance_id(), b.get_instance_id())]


## Damage from a bite that is already on: slow crushing, or a whole-body twist.
func _on_grind(victim: BodyPart, point: Vector3, force: float, kind: StringName, biter: Animal) -> void:
	if not active or victim.animal.health.dead:
		return
	var twist := kind == &"wrench"
	var r := HitResult.new()
	r.kind = kind
	r.attacker = biter
	r.attacker_part = biter.part(&"head")
	r.victim = victim.animal
	r.victim_part = victim
	r.position = point
	r.direction = Vector3.UP if twist else biter.forward()
	r.force = force * tuning.bite_damage
	r.speed = force * 100.0
	r.damage = r.force * (1.9 if twist else 1.25) / victim.spec.toughness * DamageModel.vulnerability(victim.injury, tuning)
	r.zone = victim.zone_at(point)
	_strain_bone(r, r.force * (1.15 if twist else 0.7))
	r.bled = true
	r.zone.flesh = minf(100.0, r.zone.flesh + r.damage * (0.70 if twist else 0.62))
	r.zone.cuts = minf(100.0, r.zone.cuts + r.damage * 0.1)
	victim.injury.bleeding += DamageModel.bleed_from_cut(r.damage * 0.55, victim.spec)
	r.damage *= 0.6
	_wound(r, &"bruise", 0.3)
	hit.emit(r)
