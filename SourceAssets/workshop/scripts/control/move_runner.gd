class_name MoveRunner
extends RefCounted
## Plays one CPU move: a wind-up that can be held, then a strike. A move is
## nothing but player keys with timings; whether it lands is up to physics.
##
## Move fields:
##   wind    [[action, start, end]]   end < 0 means "until the strike"
##   ready   seconds before the strike may start
##   wait    longest the wind-up is held for a better moment
##   strike  [[action, start, end]]
##   length  strike duration
##   reach   [nearest, farthest] nose-to-nose gap the strike works from
##   jaw     true: hold the mouth open until flesh is in it, then bite
##   @in, @out  walk toward or away from the opponent
##   grab    true: front paws try to hold on

var move: Dictionary = {}
var move_name: StringName = &""
var t := 0.0
var striking := false
var done := true
var total := 0.0
## Reaction time before a filled mouth shuts.
var jaw_delay := 0.05

var _jaw_t := 0.0
var _jaw_shut := false


func begin(p_name: StringName, p_move: Dictionary) -> void:
	move_name = p_name
	move = p_move
	t = 0.0
	total = 0.0
	striking = false
	done = false
	_jaw_t = 0.0
	_jaw_shut = false


func cancel() -> void:
	done = true


## `go`: the target is where the strike wants it.
func step(dt: float, animal: Animal, go: bool) -> void:
	if done:
		return
	t += dt
	total += dt
	if not striking and t >= float(move.get("ready", 0.0)):
		if go:
			striking = true
			t = 0.0
		elif t > float(move.ready) + float(move.get("wait", 0.5)):
			done = true
			return
	for k: Array in (move.strike if striking else move.get("wind", [])):
		if t >= float(k[1]) and (float(k[2]) < 0.0 or t < float(k[2])):
			match k[0]:
				&"@in": # Footwork, relative to where the opponent is.
					animal.commands[Tactics.toward(animal)] = 1.0
				&"@out":
					animal.commands[Tactics.away(animal)] = 1.0
				_:
					animal.commands[k[0]] = 1.0
	if move.get("grab", false) and striking:
		animal.commands[&"grab"] = 1.0
	if move.get("jaw", false) and not _jaw_shut:
		animal.commands[&"jaw_open"] = 1.0
		if animal.bite.armed and animal.bite.target_in_mouth(-3.0) != null:
			_jaw_t += dt
			if _jaw_t >= jaw_delay:
				_jaw_shut = true
				animal.commands.erase(&"jaw_open")
				if not striking:
					striking = true
					t = 0.0
	if striking and t >= float(move.length):
		done = true
