class_name AnimalRegistry
extends RefCounted
## The roster. Adding an animal = one spec file, one art file, one line here.

const ORDER: Array[StringName] = [&"bear", &"gorilla", &"tiger", &"crocodile", &"kangaroo", &"direwolf", &"lion", &"hippo", &"titanis", &"eagle"]

static var _cache := {}


static func get_spec(id: StringName) -> AnimalSpec:
	if not _cache.has(id):
		match id:
			&"bear":
				_cache[id] = BearSpec.new()
			&"gorilla":
				_cache[id] = GorillaSpec.new()
			&"tiger":
				_cache[id] = TigerSpec.new()
			&"crocodile":
				_cache[id] = CrocodileSpec.new()
			&"kangaroo":
				_cache[id] = KangarooSpec.new()
			&"direwolf":
				_cache[id] = DirewolfSpec.new()
			&"lion":
				_cache[id] = LionSpec.new()
			&"hippo":
				_cache[id] = HippoSpec.new()
			&"titanis":
				_cache[id] = TitanisSpec.new()
			&"eagle":
				_cache[id] = EagleSpec.new()
			_:
				push_error("Unknown animal: %s" % id)
				return get_spec(ORDER[0])
	return _cache[id]


static func other(id: StringName) -> StringName:
	return ORDER[(ORDER.find(id) + 1) % ORDER.size()]
