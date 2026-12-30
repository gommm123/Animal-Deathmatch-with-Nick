extends Node
## Base for test suites: counting asserts, benches and time helpers.
const Bench := preload("res://tests/bench.gd")

var passed := 0
var failed := 0


func run(args: PackedStringArray) -> void:
	await _run_suite(args)


func _run_suite(args: PackedStringArray) -> void:
	var only := args[0] if args.size() > 0 else ""
	for m in get_method_list():
		var n := String(m.name)
		if n.begins_with("test_") and (only == "" or n.contains(only)):
			var before := passed + failed
			await call(n)
			if passed + failed == before:
				check(false, n + " made no assertions")
	print("Results: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		print("  ok   ", what)
	else:
		failed += 1
		print("  FAIL ", what)


func secs(t: float) -> void:
	for i in int(t * 120.0):
		await get_tree().physics_frame


## One animal, settled on its feet.
func solo(id: StringName) -> Animal:
	var a := Bench.animal(Bench.arena(get_tree().root), id)
	await secs(0.6)
	return a


## How far an animal sticks out in front of its hips at rest.
func reach(id: StringName) -> float:
	var spec := AnimalRegistry.get_spec(id)
	var pose := spec.rest_pose()
	var front := 0.0
	for p in spec.parts:
		for s in p.shapes:
			for e: Vector2 in [s.a, s.b]:
				front = maxf(front, ((pose[p.id] as Transform2D) * e).x + float(s.r))
	return front


## Two settled animals with `air` pixels between their leading edges and
## combat running. Anything recorded while settling is thrown away.
func pair(left: StringName, right: StringName, air: float) -> Dictionary:
	var w := Bench.arena(get_tree().root)
	var a := Bench.animal(w, left, 0, -reach(left) - air * 0.5, 1)
	var b := Bench.animal(w, right, 1, reach(right) + air * 0.5, -1)
	a.opponent = b
	b.opponent = a
	var c := CombatSystem.new()
	w.add_child(c)
	c.setup(a, b)
	c.seed_rng(4)
	var hits: Array[HitResult] = []
	var misses: Array = []
	c.hit.connect(func(r: HitResult) -> void: hits.append(r))
	c.whiffed.connect(func(an: Animal, _p: BodyPart, _v: Vector3) -> void: misses.append(an))
	c.bite_missed.connect(func(an: Animal, _p: Vector3) -> void: misses.append(an))
	await secs(0.4)
	if air >= 0.0 and not hits.is_empty():
		check(false, "animals touched before the test began")
	hits.clear()
	misses.clear()
	return {"world": w, "a": a, "b": b, "combat": c, "hits": hits, "misses": misses}


func hold(a: Animal, actions: Array, t: float) -> void:
	a.commands.clear()
	for k: StringName in actions:
		a.commands[k] = 1.0
	await secs(t)
	a.commands.clear()


## Position along the fighting line and height of the body, in centimetres.
func along(a: Animal) -> float:
	return a.torso_center().x * 100.0


func tall(a: Animal) -> float:
	return a.center_of_mass().y * 100.0


func done(a: Animal) -> void:
	a.get_parent().free()
