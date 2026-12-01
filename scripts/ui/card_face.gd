class_name CardFace
extends Control
## A card of the Deck of Dragons, painted in code: wooden, worn at the edges, each house with its own figure.

var key := "oponn"
var face_up := true
var glow := 0.0

func setup(k: String, up := true) -> CardFace:
	key = k
	face_up = up
	custom_minimum_size = Vector2(240, 360)
	queue_redraw()
	return self

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(240, 360)
	resized.connect(queue_redraw)

func _process(_d: float) -> void:
	if glow > 0.0:
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4 or h < 4:
		w = 240
		h = 360
	var k := w / 240.0
	var wood := Color("#3a2a1c")
	if glow > 0.0:
		var g: Color = DB.CARDS.get(key, {}).get("hue", UI.BRASS)
		for i in range(6):
			draw_rect(Rect2(Vector2(-6 - i * 4, -6 - i * 4) * k, Vector2(w + (12 + i * 8) * k, h + (12 + i * 8) * k)), Color(g.r, g.g, g.b, glow * 0.06), true)
	_round_rect(Rect2(0, 0, w, h), 12 * k, wood)
	_round_rect(Rect2(5 * k, 5 * k, w - 10 * k, h - 10 * k), 9 * k, Color("#241a12"))
	if not face_up:
		_back(w, h, k)
		return
	var c: Dictionary = DB.CARDS.get(key, DB.CARDS["orb"])
	var hue: Color = c["hue"]
	# the painted field, worn
	var field := Rect2(14 * k, 14 * k, w - 28 * k, h - 86 * k)
	for i in range(28):
		var t := float(i) / 27.0
		var col := Color("#1b1612").lerp(hue.darkened(0.55), 0.35 + 0.4 * sin(t * PI))
		draw_rect(Rect2(field.position.x, field.position.y + field.size.y * t, field.size.x, field.size.y / 27.0 + 1), col, true)
	draw_rect(field, hue.darkened(0.2), false, 2.0 * k)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	for i in range(40):
		var p := field.position + Vector2(rng.randf() * field.size.x, rng.randf() * field.size.y)
		draw_circle(p, rng.randf_range(0.5, 2.2) * k, Color(0, 0, 0, 0.18))
	var cx := w / 2.0
	var cy := field.position.y + field.size.y * 0.52
	_figure(key, Vector2(cx, cy), k, hue)
	# the name plate
	var plate := Rect2(14 * k, h - 66 * k, w - 28 * k, 52 * k)
	_round_rect(plate, 5 * k, Color("#120e0b"))
	draw_rect(plate, UI.BRASS_DIM, false, 1.0)
	var f := UI.font("sc")
	var nm := str(c["name"])
	var fs := int(19 * k)
	if nm.length() > 18:
		fs = int(15 * k)
	var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(cx - tw / 2.0, plate.position.y + 24 * k), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)
	var hs := str(c["house"])
	var f2 := UI.font("fell_i")
	var tw2 := f2.get_string_size(hs, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k)).x
	draw_string(f2, Vector2(cx - tw2 / 2.0, plate.position.y + 43 * k), hs, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k), hue.lightened(0.2))

func _back(w: float, h: float, k: float) -> void:
	var c := Vector2(w / 2, h / 2)
	for r in range(8, 0, -1):
		draw_circle(c, r * 13 * k, Color("#2c2016") if r % 2 == 0 else Color("#33261a"))
	var pts := PackedVector2Array()
	for i in range(7):
		var a := -PI / 2 + i * TAU / 7.0
		pts.append(c + Vector2(cos(a), sin(a)) * 70 * k)
	pts.append(pts[0])
	draw_polyline(pts, UI.BRASS_DIM, 2.0 * k)
	for i in range(7):
		draw_line(c, pts[i], Color(UI.BRASS_DIM, 0.6), 1.0)
	draw_circle(c, 9 * k, UI.BRASS_DIM)
	draw_rect(Rect2(14 * k, 14 * k, w - 28 * k, h - 28 * k), UI.BRASS_DIM, false, 1.5 * k)

func _round_rect(r: Rect2, rad: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	draw_style_box(sb, r)

func _poly(pts: Array, col: Color) -> void:
	var p := PackedVector2Array(pts)
	draw_colored_polygon(p, col)

## the figure on each card
func _figure(k_: String, c: Vector2, k: float, hue: Color) -> void:
	var dark := Color("#0e0b09")
	var light := hue.lightened(0.35)
	match k_:
		"oponn":
			# the Twins: two jesters back to back, a coin between them
			for s in [-1, 1]:
				var o := c + Vector2(s * 34 * k, 0)
				_poly([o + Vector2(-26 * k, 90 * k), o + Vector2(26 * k, 90 * k), o + Vector2(18 * k, -10 * k), o + Vector2(-18 * k, -10 * k)], dark)
				draw_circle(o + Vector2(0, -32 * k), 22 * k, light)
				draw_circle(o + Vector2(-s * 8 * k, -36 * k), 3 * k, dark)
				_poly([o + Vector2(-22 * k, -46 * k), o + Vector2(-40 * k * s if s > 0 else -4 * k, -84 * k), o + Vector2(0, -52 * k), o + Vector2(40 * k * -s if s < 0 else 4 * k, -84 * k), o + Vector2(22 * k, -46 * k)], hue)
				draw_circle(o + Vector2(-s * 30 * k, -84 * k), 5 * k, light)
			draw_circle(c + Vector2(0, 40 * k), 13 * k, Color("#f2d27a"))
			draw_circle(c + Vector2(0, 40 * k), 9 * k, Color("#c9973f"))
		"obelisk":
			_poly([c + Vector2(-26 * k, 100 * k), c + Vector2(26 * k, 100 * k), c + Vector2(16 * k, -80 * k), c + Vector2(0, -104 * k), c + Vector2(-16 * k, -80 * k)], Color("#6e665c"))
			_poly([c + Vector2(0, 100 * k), c + Vector2(26 * k, 100 * k), c + Vector2(16 * k, -80 * k), c + Vector2(0, -104 * k)], Color("#4e473f"))
			draw_line(c + Vector2(-70 * k, 100 * k), c + Vector2(70 * k, 100 * k), dark, 4 * k)
			for i in range(5):
				draw_line(c + Vector2(-8 * k, -40 * k + i * 22 * k), c + Vector2(8 * k, -36 * k + i * 22 * k), Color(0, 0, 0, 0.4), 2 * k)
		"knight":
			_poly([c + Vector2(-40 * k, 100 * k), c + Vector2(40 * k, 100 * k), c + Vector2(28 * k, -40 * k), c + Vector2(-28 * k, -40 * k)], dark)
			draw_circle(c + Vector2(0, -60 * k), 20 * k, dark)
			draw_line(c + Vector2(44 * k, 100 * k), c + Vector2(44 * k, -96 * k), Color("#1d1d33"), 9 * k)
			draw_line(c + Vector2(30 * k, -40 * k), c + Vector2(58 * k, -40 * k), Color("#1d1d33"), 6 * k)
			draw_line(c + Vector2(44 * k, 100 * k), c + Vector2(44 * k, -96 * k), Color(light, 0.35), 2 * k)
		"assassin":
			_poly([c + Vector2(-36 * k, 100 * k), c + Vector2(36 * k, 100 * k), c + Vector2(22 * k, -30 * k), c + Vector2(0, -88 * k), c + Vector2(-22 * k, -30 * k)], dark)
			draw_circle(c + Vector2(-5 * k, -48 * k), 3 * k, light)
			draw_circle(c + Vector2(6 * k, -48 * k), 3 * k, light)
			for s in [-1, 1]:
				draw_line(c + Vector2(s * 30 * k, 20 * k), c + Vector2(s * 62 * k, -18 * k), Color("#c8c8d8"), 3 * k)
			draw_arc(c + Vector2(0, 50 * k), 54 * k, PI * 1.1, PI * 1.9, 20, Color(light, 0.5), 2 * k)
		"sceptre":
			draw_line(c + Vector2(-40 * k, 90 * k), c + Vector2(40 * k, -90 * k), Color("#8a7a5a"), 8 * k)
			draw_circle(c + Vector2(40 * k, -90 * k), 12 * k, Color("#bfa76a"))
		"orb":
			draw_circle(c, 64 * k, Color("#3a3833"))
			draw_circle(c + Vector2(-14 * k, -14 * k), 52 * k, Color("#55524b"))
			draw_circle(c + Vector2(10 * k, 6 * k), 6 * k, Color("#fff6d8"))
			draw_circle(c + Vector2(10 * k, 6 * k), 14 * k, Color(1, 0.95, 0.8, 0.25))
		"herald":
			_poly([c + Vector2(-42 * k, 100 * k), c + Vector2(42 * k, 100 * k), c + Vector2(24 * k, -36 * k), c + Vector2(0, -92 * k), c + Vector2(-24 * k, -36 * k)], Color("#1a1f1c"))
			draw_circle(c + Vector2(0, -52 * k), 13 * k, Color("#c9cbbf"))
			draw_circle(c + Vector2(-4 * k, -54 * k), 2.6 * k, dark)
			draw_circle(c + Vector2(5 * k, -54 * k), 2.6 * k, dark)
			draw_line(c + Vector2(-50 * k, 100 * k), c + Vector2(-50 * k, -86 * k), Color("#d8d4c4"), 5 * k)
			draw_circle(c + Vector2(-50 * k, -92 * k), 9 * k, Color("#d8d4c4"))
		_:
			draw_circle(c, 40 * k, hue)
