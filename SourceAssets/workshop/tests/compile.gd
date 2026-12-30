extends Node
## Loads every script and scene in the project; exits 1 if any fails to compile.

func run(_args: PackedStringArray) -> void:
	var bad := 0
	var n := 0
	for path in _files("res://"):
		n += 1
		var r: Resource = load(path)
		if r == null or (r is GDScript and not (r as GDScript).can_instantiate()):
			bad += 1
			print("FAIL ", path)
	print("Compile: %d files, %d bad" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)


func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			out.append_array(_files(dir.path_join(d)))
	return out
