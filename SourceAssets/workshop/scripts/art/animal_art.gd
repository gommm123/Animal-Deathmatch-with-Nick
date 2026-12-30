class_name AnimalArt
extends RefCounted
## Drawing helpers for ink-on-screen effects.


static func blood(shade := 0.0) -> Color:
	var c := Color("d3152b") if Settings.gore else Color("ffb52e")
	return c.darkened(shade)


static func ellipse(center: Vector2, r: Vector2, rot := 0.0, n := 26) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(center + (Vector2(cos(TAU * i / n) * r.x, sin(TAU * i / n) * r.y)).rotated(rot))
	return out


static func fill(c: CanvasItem, poly: PackedVector2Array, color: Color) -> void:
	c.draw_colored_polygon(poly, color)


static func contour(c: CanvasItem, poly: PackedVector2Array, color: Color, width: float) -> void:
	var closed := poly.duplicate()
	closed.append(poly[0])
	closed.append(poly[1])
	c.draw_polyline(closed, color, width)


## Tapered curved spike: claws, fangs, slashes.
static func spike(base: Vector2, tip: Vector2, width: float, bend := 0.0) -> PackedVector2Array:
	var dir := tip - base
	var side := dir.normalized().orthogonal()
	var mid := base + dir * 0.55 + side * bend
	var out := PackedVector2Array()
	out.append(base + side * width * 0.5)
	out.append(mid + side * width * 0.36)
	out.append(tip)
	out.append(mid - side * width * 0.36)
	out.append(base - side * width * 0.5)
	return out


