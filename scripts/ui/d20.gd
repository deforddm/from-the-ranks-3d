class_name D20
extends Control
## A d20 seen face-on: a hexagon with the triangles of an icosahedron inside it.

var tint := UI.BRASS:
	set(v):
		tint = v
		queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.48
	var outer := PackedVector2Array()
	for i in range(6):
		var a := -PI / 2 + i * TAU / 6.0
		outer.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(outer, Color("#1a1613"))
	var tri := PackedVector2Array()
	for i in range(3):
		var a := -PI / 2 + i * TAU / 3.0
		tri.append(c + Vector2(cos(a), sin(a)) * r * 0.62)
	draw_colored_polygon(tri, Color("#2a2119"))
	for i in range(6):
		draw_line(outer[i], outer[(i + 1) % 6], tint, 3.0, true)
	for i in range(3):
		draw_line(tri[i], tri[(i + 1) % 3], Color(tint, 0.7), 2.0, true)
	for i in range(6):
		draw_line(outer[i], tri[int(floor((i + 1) / 2.0)) % 3], Color(tint, 0.45), 1.5, true)
