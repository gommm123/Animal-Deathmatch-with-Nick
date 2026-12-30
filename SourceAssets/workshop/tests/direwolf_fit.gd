extends Node
## How far the skin stands outside the physical capsules at rest, in cm, per
## bone: half of the points, 95 of 100, and the worst. args: <animal>...
func run(args: PackedStringArray) -> void:
	for a in args:
		var spec := AnimalRegistry.get_spec(StringName(a))
		var sculpt := ModelLibrary.sculpt_for(spec)
		var skin := ModelLibrary.skin_for(spec)
		var caps := []
		for p in spec.parts:
			for s in p.shapes:
				var t := sculpt.bind_pose(p.id)
				var z := float(s.get("z", 0.0))
				caps.append([t * PartSpec.to_local(s.a, z), t * PartSpec.to_local(s.b, z), float(s.r) * 0.01])
		var out := {}
		for i in range(0, skin.vertices.size(), 9):
			var x := skin.vertices[i]
			var gap := INF
			for c: Array in caps:
				gap = minf(gap, x.distance_to(Geometry3D.get_closest_point_to_segment(x, c[0], c[1])) - float(c[2]))
			(out.get_or_add(skin.bones[skin.bone_ids[i * 4]], []) as Array).append(gap * 100.0)
		for id: StringName in out:
			var v: Array = out[id]
			v.sort()
			print("%-9s %-12s half %5.1f   95%% %5.1f   worst %5.1f" % [a, id, v[v.size() / 2], v[int(v.size() * 0.95)], v[-1]])
	get_tree().quit()
