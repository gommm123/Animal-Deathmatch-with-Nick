extends SceneTree
## Entry point for every test: run.gd -- <name> [args]. Loads the test only
## once autoloads exist and quits on the first script error, so nothing hangs.

class Watch extends Logger:
	var failed := false
	func _log_error(_f: String, _file: String, _line: int, _code: String, _why: String, _ed: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			failed = true

var watch := Watch.new()


func _initialize() -> void:
	OS.add_logger(watch)
	await process_frame
	var test_name := OS.get_cmdline_user_args()[0]
	var script: GDScript = load("res://tests/%s.gd" % test_name)
	if script == null or not script.can_instantiate():
		quit(3)
		return
	var node: Node = script.new()
	root.add_child(node)
	node.call("run", OS.get_cmdline_user_args().slice(1))


func _process(_d: float) -> bool:
	if watch.failed:
		print("ABORTED: script error")
		quit(3)
	return false
