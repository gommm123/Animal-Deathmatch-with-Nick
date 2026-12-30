class_name WoundTextures
extends RefCounted
## Paints the four kinds of injury once, for decals to stamp onto the skin.

const SIZE := 128

static var _cache := {}


static func get_texture(kind: StringName, gore: bool) -> ImageTexture:
	var key := "%s%s" % [kind, gore]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_paint(kind, gore))
	return _cache[key]


static func _seg(p: Vector2, a: Vector2, b: Vector2, wa: float, wb: float) -> float:
	var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
	return p.distance_to(a.lerp(b, t)) - lerpf(wa, wb, t)


static func _paint(kind: StringName, gore: bool) -> Image:
	var img := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	var red := Color("3a0406") if gore else Color("ffb52e")
	var dark := red.darkened(0.72)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x, y) / SIZE * 2.0 - Vector2.ONE
			var c := Color(dark, 0.0)
			var fray := sin(p.x * 61.0 + p.y * 17.0) * sin(p.y * 47.0 - p.x * 23.0) * 0.5 + sin(p.x * 113.0) * sin(p.y * 97.0) * 0.25
			match kind:
				&"scratch":
					# Four furrows, deep at the start, tailing off the way the claw left.
					var d := 9.0
					for i in 4:
						var o := (i - 1.5) * 0.40 + 0.05 * sin(p.y * 3.0 + i * 2.0)
						var from := -0.86 + absf(i - 1.3) * 0.12
						var to := 0.92 - absf(i - 1.7) * 0.20
						var t := (p.y - from) / (to - from)
						if t > 0.0 and t < 1.0:
							d = minf(d, absf(p.x - o) - 0.092 * pow(sin(PI * pow(t, 0.62)), 0.7))
					c = _flesh(d + fray * 0.045, red, dark)
				&"bite":
					# Two bows of punctures round a crushed middle.
					var d := 9.0
					for row: float in [-1.0, 1.0]:
						for i in 6:
							var a := (i - 2.5) * 0.30
							var fang := i == 1 or i == 4
							var at := Vector2(sin(a) * 0.95, row * (0.36 + 0.26 * cos(a * 1.2)))
							d = minf(d, _seg(p, at, at + Vector2(0, -row * (0.17 if fang else 0.08)), 0.13 if fang else 0.075, 0.03))
					c = _flesh(d + fray * 0.05, red, dark)
					if c.a < 0.75:
						var bed := smoothstep(0.86, 0.25, p.length() + fray * 0.12)
						c = Color(dark.lerp(red, 0.25), maxf(c.a, 0.72 * bed))
				&"fracture":
					# Shattered: the splintered end stands out through torn skin.
					var d := _seg(p, Vector2(-0.30, 0.34), Vector2(0.22, -0.40), 0.15, 0.035) + absf(fray) * 0.06
					d = minf(d, _seg(p, Vector2(0.05, 0.30), Vector2(0.38, 0.02), 0.09, 0.02) + absf(fray) * 0.04)
					if d < 0.0:
						c = Color("b9ab8c").darkened(0.45 * smoothstep(-0.10, 0.0, d) + 0.2 * absf(fray))
					else:
						c = Color(dark.lerp(red, smoothstep(0.35, 0.0, d)), 0.95 * smoothstep(0.92, 0.55, p.length() + fray * 0.16))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


## A cut in section: black-red depth, raw edge, then stained skin.
static func _flesh(d: float, red: Color, dark: Color) -> Color:
	if d < 0.0:
		return dark.lerp(red, smoothstep(-0.075, 0.0, d))
	if d < 0.035:
		return red
	return Color(red.darkened(0.45), 0.70 * (1.0 - smoothstep(0.035, 0.15, d)))
