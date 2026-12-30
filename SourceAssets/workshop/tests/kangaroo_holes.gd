extends Node
## Looks for open edges in the baked skin: places where the surface was cut
## because two limbs touched while modelled. args: <animal>
## The head and the trunk are separate sheets that overlap at the neck, so a
## ring of open edges on neck, head and jaw is expected.
func run(args: PackedStringArray) -> void:
	var skin := ModelLibrary.skin_for(AnimalRegistry.get_spec(StringName(args[0])))
	var seen := {}
	for t in range(0, skin.indices.size(), 3):
		for e in 3:
			var a := skin.indices[t + e]
			var b := skin.indices[t + (e + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			seen[key] = int(seen.get(key, 0)) + 1
	var by := {}
	for key: Vector2i in seen:
		if seen[key] == 1:
			var bone := String(skin.bones[skin.bone_ids[key.x * 4]])
			var box: AABB = by[bone][1] if by.has(bone) else AABB(skin.vertices[key.x], Vector3.ZERO)
			by[bone] = [(int(by[bone][0]) if by.has(bone) else 0) + 1, box.expand(skin.vertices[key.x])]
	if args.has("ears"):
		for key: Vector2i in seen:
			var v := skin.vertices[key.x]
			if seen[key] == 1 and v.y > 2.14:
				print("ear edge ", v * 100.0)
	for bone: String in by:
		var box: AABB = by[bone][1]
		print("%-14s %4d open edges, forward %.0f..%.0f up %.0f..%.0f right %.0f..%.0f cm" % [bone, by[bone][0], -box.end.z * 100, -box.position.z * 100, box.position.y * 100, box.end.y * 100, box.position.x * 100, box.end.x * 100])
	get_tree().quit()
