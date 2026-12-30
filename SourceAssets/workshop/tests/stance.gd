extends Node
## Prints where every joint and sole is in the resting stance, in cm: x forward, z up.
func run(args: PackedStringArray) -> void:
	for a in args:
		var s := AnimalRegistry.get_spec(StringName(a))
		var pose := s.rest_pose_3d()
		var com := Vector3.ZERO
		for p in s.parts:
			var t: Transform3D = pose[p.id]
			com += (t * PartSpec.to_local(p.com)) * p.mass / s.total_mass()
			var low := INF
			for c in p.shapes:
				for q: Vector2 in [c.a, c.b]:
					low = minf(low, ((t * PartSpec.to_local(q, float(c.get("z", 0.0)))).y - float(c.r) * 0.01) * 100.0)
			print("%-14s joint x %6.1f  up %6.1f   lowest skin %6.1f" % [p.id, -t.origin.z * 100.0, t.origin.y * 100.0, low])
		print("%s: centre of mass x %.1f up %.1f, %.1f kg" % [a, -com.z * 100.0, com.y * 100.0, s.total_mass()])
	get_tree().quit()
