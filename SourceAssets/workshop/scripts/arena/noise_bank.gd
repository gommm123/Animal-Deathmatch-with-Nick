class_name NoiseBank
extends RefCounted
## Tiling height and normal maps, grown from noise once and shared by every
## environment material. No image files involved.

static var _cache := {}


## Kinds: "rough" (soil, bark), "cell" (pebbles, cracked rock), "broad" (big
## slow patches), each with a matching "_n" normal map.
static func get_texture(id: String) -> NoiseTexture2D:
	if not _cache.has(id):
		_cache[id] = _make(id)
	return _cache[id]


static func _make(id: String) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 11
	match id.trim_suffix("_n"):
		"rough":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.012
			n.fractal_type = FastNoiseLite.FRACTAL_FBM
			n.fractal_octaves = 6
			n.fractal_gain = 0.55
		"cell":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			n.cellular_jitter = 0.9
			n.frequency = 0.028
			n.fractal_type = FastNoiseLite.FRACTAL_FBM
			n.fractal_octaves = 2
		"broad":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.006
			n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.seamless_blend_skirt = 0.2
	t.generate_mipmaps = true
	t.as_normal_map = id.ends_with("_n")
	t.bump_strength = 7.0 if id == "cell_n" else 9.0
	t.noise = n
	return t


static func bind(m: ShaderMaterial, ids: Array) -> void:
	for id: String in ids:
		m.set_shader_parameter(id, get_texture(id))


static func ready_all() -> bool:
	for id: String in _cache:
		if (_cache[id] as NoiseTexture2D).get_image() == null:
			return false
	return true
