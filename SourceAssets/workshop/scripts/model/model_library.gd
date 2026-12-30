class_name ModelLibrary
extends RefCounted
## Finds the sculpt for an animal and loads its baked skin.

static var _sculpts := {}
static var _baked := {}
static var _coats := {}
static var _bones := {}


static func sculpt_for(spec: AnimalSpec) -> Sculpt:
	if not _sculpts.has(spec.id):
		match spec.id:
			&"bear":
				_sculpts[spec.id] = BearModel.sculpt(spec)
			&"gorilla":
				_sculpts[spec.id] = GorillaModel.sculpt(spec)
			&"tiger":
				_sculpts[spec.id] = TigerModel.sculpt(spec)
			&"kangaroo":
				_sculpts[spec.id] = KangarooModel.sculpt(spec)
			&"direwolf":
				_sculpts[spec.id] = DirewolfModel.sculpt(spec)
			&"lion":
				_sculpts[spec.id] = LionModel.sculpt(spec)
			&"hippo":
				_sculpts[spec.id] = HippoModel.sculpt(spec)
			&"titanis":
				_sculpts[spec.id] = TitanisModel.sculpt(spec)
			&"eagle":
				_sculpts[spec.id] = EagleModel.sculpt(spec)
			_:
				_sculpts[spec.id] = CrocodileModel.sculpt(spec)
	return _sculpts[spec.id]


static func path_for(id: StringName) -> String:
	return "res://models/%s.res" % id


## The baked skin; sculpts it on the spot (slowly) if nobody ran the baker.
static func skin_for(spec: AnimalSpec) -> BakedModel:
	if not _baked.has(spec.id):
		var path := path_for(spec.id)
		_baked[spec.id] = load(path) if ResourceLoader.exists(path) else sculpt_for(spec).bake()
	return _baked[spec.id]


static func coat_path_for(id: StringName) -> String:
	return "res://models/%s_coat.res" % id


## Its hair, stroke by stroke.
static func coat_for(spec: AnimalSpec) -> BakedModel:
	if not _coats.has(spec.id):
		var path := coat_path_for(spec.id)
		_coats[spec.id] = load(path) if ResourceLoader.exists(path) else sculpt_for(spec).bake_coat(skin_for(spec))
	return _coats[spec.id]


static func bones_path_for(id: StringName) -> String:
	return "res://models/%s_bones.res" % id


## The skeleton inside it, for the moments a blow lights it up.
static func bones_for(spec: AnimalSpec) -> BakedModel:
	if not _bones.has(spec.id):
		var path := bones_path_for(spec.id)
		_bones[spec.id] = load(path) if ResourceLoader.exists(path) else SkeletonModel.sculpt(spec).bake(SkeletonModel.cell_for(spec), SkeletonModel.cell_for(spec))
	return _bones[spec.id]
