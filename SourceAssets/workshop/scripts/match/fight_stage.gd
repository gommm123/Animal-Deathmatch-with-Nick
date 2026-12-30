class_name FightStage
extends Node3D
## An arena with two animals in it and all the systems that make them hurt
## each other. Used by real matches and by the brawl behind the main menu.

var arena: Arena
var fighters: Array[Animal] = []
var drivers: Array[AnimalDriver] = []
var combat: CombatSystem
var fx: FxLayer
var camera: FightCamera


## `controllers`: per fighter, either &"cpu" or a Controls profile name.
func setup(arena_script: GDScript, ids: Array[StringName], controllers: Array[StringName]) -> void:
	arena = arena_script.new()
	add_child(arena)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var a := Animal.new()
		add_child(a)
		a.build(AnimalRegistry.get_spec(ids[i]), i, Vector3(arena.spawn_distance * side, 0, 0), PI * 0.5 * side)
		fighters.append(a)
		add_child(AnimalSkin.create(a.spec, a))
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	combat = CombatSystem.new()
	add_child(combat)
	combat.setup(fighters[0], fighters[1])
	combat._rng.randomize()
	fx = FxLayer.new()
	fx.stage = self
	add_child(fx)
	fx.connect_combat(combat, fighters)
	for i in 2:
		var d: AnimalDriver
		if controllers[i] == &"cpu":
			var ai := AIDriver.new()
			ai.difficulty = Settings.difficulty
			d = ai
		else:
			var p := PlayerDriver.new()
			p.profile = controllers[i]
			d = p
		d.animal = fighters[i]
		if d is AIDriver:
			(d as AIDriver).watch(combat)
		add_child(d)
		drivers.append(d)
	camera = FightCamera.new()
	camera.stage = self
	add_child(camera)
	camera.snap()


func set_control(on: bool) -> void:
	for a in fighters:
		a.control_enabled = on
