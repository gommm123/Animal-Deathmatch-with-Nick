class_name FootingReflex
extends RefCounted
## Makes hand-driven legs matter. A hind foot you push with digs in; a bent
## knee lifts its foot free; paws you are not using slide instead of anchoring
## the body. Also tells the balance reflex to give way while the legs fold.

const GRIP := 1.6
const GLIDE := 0.1

var animal: Animal
## 0..1: how far the hips are being let down on purpose.
var slack := 0.0
## True while hind legs are being worked by hand.
var striding := false

var _feet := {}


func _init(p_animal: Animal) -> void:
	animal = p_animal
	for side: String in ["_l", "_r"]:
		_feet[side] = [animal.part(StringName("shin" + side)), animal.part(StringName("forearm" + side))]


func step(dt: float) -> void:
	var fold := 0.0
	striding = false
	var walking := absf(animal.gait.drive) > 0.05
	var circling := absf(animal.gait.strafe) > 0.05
	var turning := animal.is_turned() or absf(wrapf(animal.heading - Animal._yaw_of(animal.trunk()[0]), -PI, PI)) > 0.3
	var use := {}
	for side: String in ["_l", "_r"]:
		var hip := animal.command(StringName("hip%s_down" % side)) - animal.command(StringName("hip%s_up" % side))
		var knee := animal.command(StringName("knee%s_down" % side)) - animal.command(StringName("knee%s_up" % side))
		if hip != 0.0 or knee != 0.0:
			striding = true
		use[side] = Vector2(hip, knee)
		if knee < 0.0:
			fold += 0.5
	if animal.leap.is_loading():
		fold = 1.0
	slack = move_toward(slack, fold, dt * 7.0)
	for side: String in ["_l", "_r"]:
		var hind: BodyPart = _feet[side][0]
		var fore: BodyPart = _feet[side][1]
		var u: Vector2 = use[side]
		var arm_used := animal.command(StringName("shoulder%s_down" % side)) + animal.command(StringName("shoulder%s_up" % side)) > 0.0
		if animal.lunging > 0.1: # Slide into the blow.
			_apply_friction(hind, 0.3)
			_apply_friction(fore, 0.15)
			continue
		if circling or turning:
			_apply_friction(hind, 0.35) # Shuffling round: feet have to slide.
			_apply_friction(fore, 0.25)
			continue
		if not striding or walking or not animal.balance.is_standing():
			_apply_friction(hind, hind.spec.friction)
			_apply_friction(fore, fore.spec.friction)
			continue
		_apply_friction(hind, GRIP if slack > 0.75 or (u != Vector2.ZERO and u.y >= 0.0) else GLIDE)
		_apply_friction(fore, GRIP if arm_used else GLIDE)


func _apply_friction(p: BodyPart, friction: float) -> void:
	# The side of a rolled ankle does not grip like the sole of a foot.
	friction = lerpf(minf(friction, 0.45), friction, p.injury.joint().force())
	if not is_equal_approx(p.physics_material_override.friction, friction):
		p.physics_material_override.friction = friction
