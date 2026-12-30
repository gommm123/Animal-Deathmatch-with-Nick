class_name DamageModel
extends RefCounted
## Pure combat arithmetic: contact physics in, injuries out. No nodes, no
## effects, so every rule here can be unit tested and retuned on its own.

## No single blow may take more than this from one part, so nobody dies in one.
const MAX_SINGLE_HIT := 42.0
const MAX_VITAL_HIT := 11.0
## Trunk, neck and head take less lasting harm from one blow than a limb does:
## animals should come apart before they die.
const VITAL_SHARE := 0.72

## Combat force: momentum exchanged by the two masses, in thousands.
static func impact_force(attack_mass: float, victim_mass: float, closing_speed: float) -> float:
	var reduced := attack_mass * victim_mass / maxf(attack_mass + victim_mass, 0.001)
	return reduced * maxf(closing_speed, 0.0) / 1000.0


## Already damaged flesh and bone give way more easily.
static func vulnerability(injury: InjuryState, t: Tuning) -> float:
	var v := 1.0 + injury.total() / 100.0 * t.injury_vulnerability
	if injury.fracture != InjuryState.Fracture.NONE:
		v += 0.25
	return v


static func blunt_damage(force: float, spec: PartSpec, injury: InjuryState, t: Tuning) -> float:
	var over := maxf(0.0, force - t.min_impact_force)
	return minf(over * t.blunt_damage / spec.toughness * vulnerability(injury, t) * (VITAL_SHARE if spec.vital else 1.0), MAX_VITAL_HIT if spec.vital else MAX_SINGLE_HIT)


## Force this region's bone can take right now. Damage all round it, and cracks
## from earlier blows, both bring that down.
static func bone_limit(spec: PartSpec, injury: InjuryState, t: Tuning, zone: ZoneInjury = null) -> float:
	var z := zone if zone else injury.main()
	return spec.bone * z.bone * t.bone_strength * lerpf(1.0, 0.5, injury.total() / 100.0) * lerpf(1.0, 0.7, z.stress / 100.0)


## Returns the fracture this force would newly cause (NONE if the bone holds).
static func fracture_from(force: float, spec: PartSpec, injury: InjuryState, t: Tuning, zone: ZoneInjury = null) -> InjuryState.Fracture:
	var bone := bone_limit(spec, injury, t, zone)
	match zone.fracture if zone else injury.fracture:
		InjuryState.Fracture.NONE:
			if force >= bone * 1.9:
				return InjuryState.Fracture.SHATTERED
			if force >= bone:
				return InjuryState.Fracture.BROKEN
		InjuryState.Fracture.BROKEN:
			if force >= bone * 1.15:
				return InjuryState.Fracture.SHATTERED
	return InjuryState.Fracture.NONE


## Blows the bone survives still crack it a little: share of the way to a break
## that this one adds, 0..100.
static func bone_stress(force: float, spec: PartSpec, t: Tuning, zone: ZoneInjury) -> float:
	var k := force / (spec.bone * zone.bone * t.bone_strength)
	return clampf((k - 0.18) * 46.0, 0.0, 60.0)


static func slash_depth(force: float, claw_power: float, spec: PartSpec, injury: InjuryState, t: Tuning) -> float:
	return (1.2 + force * 2.9) * claw_power * t.claw_damage / spec.toughness * vulnerability(injury, t)


## Blood per second from a fresh cut of this depth on this part.
static func bleed_from_cut(depth: float, spec: PartSpec) -> float:
	var artery := 1.0
	match spec.group:
		&"neck":
			artery = 1.9
		&"head":
			artery = 1.25
		&"arm", &"leg":
			artery = 0.85
	return depth * 0.029 * artery


static func brain_share(spec: PartSpec) -> float:
	match spec.group:
		&"head":
			return 1.0
		&"jaw":
			return 0.7
		&"neck":
			return 0.35
	return 0.0
