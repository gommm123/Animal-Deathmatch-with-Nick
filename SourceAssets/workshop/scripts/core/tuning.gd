class_name Tuning
extends Resource
## Every global gameplay number in one place. Edit data/tuning.tres in the
## inspector, or press F3 during a fight to change them live and save.

static var _active: Tuning

@export_group("Joints")
## Scales every joint motor on every animal.
@export_range(0.2, 3.0) var joint_strength := 1.0
## Fraction of full motor torque used to hold the resting stance.
@export_range(0.1, 1.5) var hold_strength := 0.8
## Angle error (rad) at which a motor reaches full torque.
@export_range(0.05, 1.0) var motor_softness := 0.3
@export_range(0.3, 3.0) var joint_speed := 1.0
@export_range(0.1, 2.0) var joint_damping := 0.7

@export_group("Balance")
@export_range(0.0, 3.0) var righting_strength := 1.25
## Tilt error (degrees) past which an animal counts as fallen.
@export_range(20.0, 120.0) var fall_angle := 62.0
@export_range(0.0, 1.0) var balance_loss_per_force := 0.085
@export_range(0.0, 2.0) var balance_recovery := 0.4
## Footing lost per second by putting weight on a leg that cannot take it.
@export_range(0.0, 4.0) var bad_leg_drain := 1.15
@export_range(0.1, 4.0) var down_time := 0.7
## How much faster flailing your joints gets you back up.
@export_range(0.0, 4.0) var flail_recovery := 1.2

@export_group("Walking")
@export_range(0.0, 2.0) var walk_assist := 0.8
@export_range(20.0, 500.0) var walk_speed := 175.0
@export_range(0.2, 3.0) var gait_rate := 1.0
## Extra muscle for a hind leg you drive by hand while its foot is planted.
@export_range(1.0, 4.0) var planted_leg_boost := 2.4
## Body weight thrown in behind a downward arm swing, m/s2 per arm.
@export_range(0.0, 60.0) var swing_lunge := 34.0

@export_group("Damage")
## Contacts closing slower than this (px/s) never hurt.
@export_range(50.0, 1000.0) var min_impact_speed := 280.0
@export_range(0.0, 10.0) var min_impact_force := 1.3
@export_range(0.0, 20.0) var blunt_damage := 2.8
@export_range(0.0, 5.0) var claw_damage := 0.8
@export_range(0.0, 5.0) var bite_damage := 1.0
@export_range(0.1, 5.0) var bone_strength := 1.0
@export_range(0.0, 5.0) var knockback := 1.0
@export_range(0.0, 2.0) var ground_damage := 0.3
@export_range(0.05, 1.0) var hit_cooldown := 0.26
## Extra damage taken by an already ruined body part.
@export_range(0.0, 3.0) var injury_vulnerability := 0.7

@export_group("Injury")
@export_range(0.0, 5.0) var bleed_rate := 0.52
@export_range(0.0, 1.0) var clotting := 0.07
@export_range(0.0, 5.0) var head_trauma := 1.0
@export_range(0.0, 30.0) var consciousness_recovery := 5.0
@export_range(0.0, 1.0) var concussion_recovery := 0.06
@export_range(2.0, 15.0) var knockout_count := 6.0

@export_group("Feel")
@export_range(0.0, 3.0) var screen_shake := 1.0
@export_range(0.0, 3.0) var hit_stop := 1.0


static func active() -> Tuning:
	if _active == null:
		if ResourceLoader.exists("res://data/tuning.tres"):
			_active = load("res://data/tuning.tres")
		if _active == null:
			_active = Tuning.new()
	return _active
