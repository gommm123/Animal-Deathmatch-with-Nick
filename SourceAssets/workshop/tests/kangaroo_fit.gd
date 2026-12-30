extends Node
## How far the resting skin stands off the capsules physics uses, per bone, in
## cm: + is flesh outside every capsule, - is capsule showing through. Also the
## lowest skin point. args: <animal>
func run(args: PackedStringArray) -> void:
	var spec := AnimalRegistry.get_spec(StringName(args[0]))
	var skin := ModelLibrary.skin_for(spec)
	var sculpt := ModelLibrary.sculpt_for(spec)
	var caps := []
	for p in spec.parts:
		var t := sculpt.bind_pose(p.id)
		for c in p.shapes:
			caps.append([t * PartSpec.to_local(c.a, float(c.get("z", 0.0))), t * PartSpec.to_local(c.b, float(c.get("z", 0.0))), float(c.r) * 0.01])
	var by := {}
	for i in range(0, skin.vertices.size(), 3):
		var x := skin.vertices[i]
		var d := INF
		for c: Array in caps:
			d = minf(d, x.distance_to(Geometry3D.get_closest_point_to_segment(x, c[0], c[1])) - float(c[2]))
		(by.get_or_add(skin.bones[skin.bone_ids[i * 4]], []) as Array).append(Vector2(d * 100.0, x.y * 100.0))
	for bone: StringName in by:
		var ds: Array = (by[bone] as Array).map(func(v: Vector2) -> float: return v.x)
		var low: float = (by[bone] as Array).map(func(v: Vector2) -> float: return v.y).min()
		ds.sort()
		print("%-14s most inside %6.1f  median %5.1f  95%% %5.1f  most outside %5.1f  lowest %6.1f" % [bone, ds[0], ds[ds.size() / 2], ds[int(ds.size() * 0.95)], ds[-1], low])
	get_tree().quit()
