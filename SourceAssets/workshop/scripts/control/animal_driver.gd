class_name AnimalDriver
extends Node
## Base for anything that operates an animal. Writes Animal.commands only, so
## humans and the CPU are held to exactly the same joints.

var animal: Animal


func _init() -> void:
	process_physics_priority = -5


func drive(_dt: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	if animal:
		drive(delta)
