extends Node
## Sculpts an animal's skin, coat and skeleton and saves them. Run through
## tools/bake.sh; args: <animal> [skin|bones], both if left out.
func run(args: PackedStringArray) -> void:
	var t := Time.get_ticks_msec()
	var spec := AnimalRegistry.get_spec(StringName(args[0]))
	var only := args[1] if args.size() > 1 else ""
	var err := OK
	if only != "bones":
		var s := ModelLibrary.sculpt_for(spec)
		var m := s.bake()
		var coat := s.bake_coat(m)
		err = ResourceSaver.save(m, ModelLibrary.path_for(spec.id), ResourceSaver.FLAG_COMPRESS)
		err = maxi(err, ResourceSaver.save(coat, ModelLibrary.coat_path_for(spec.id), ResourceSaver.FLAG_COMPRESS))
		print("%s: %d volumes, %d spikes -> %d vertices, %d triangles, %d hairs, saved %s in %.1f s" % [args[0], s.prims.size(), s.spikes.size(), m.vertices.size(), m.indices.size() / 3, coat.indices.size() / 15, error_string(err), (Time.get_ticks_msec() - t) / 1000.0])
	if only != "skin":
		t = Time.get_ticks_msec()
		var s := SkeletonModel.sculpt(spec)
		var b := s.bake(SkeletonModel.cell_for(spec), SkeletonModel.cell_for(spec))
		err = ResourceSaver.save(b, ModelLibrary.bones_path_for(spec.id), ResourceSaver.FLAG_COMPRESS)
		print("%s bones: %d volumes -> %d vertices, %d triangles, saved %s in %.1f s" % [args[0], s.prims.size(), b.vertices.size(), b.indices.size() / 3, error_string(err), (Time.get_ticks_msec() - t) / 1000.0])
	get_tree().quit()
