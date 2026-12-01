class_name UI
extends RefCounted
## The look of the game's screens: From the Ranks' palette and type, in one place.

const BG := Color("#0d0b0a")
const PANEL := Color("#1a1613")
const PANEL2 := Color("#231d18")
const BRASS := Color("#c9973f")
const BRASS_DIM := Color("#7a5c2a")
const INK := Color("#e6dac2")
const DIM := Color("#a89c88")
const GOOD := Color("#9fd3a8")
const BAD := Color("#e08a7a")
const VIOLET := Color("#a08de0")

static var _f := {}

static func font(nm: String) -> Font:
	if not _f.has(nm):
		var path: String = {"fell": "res://fonts/Fell-Regular.ttf", "fell_i": "res://fonts/Fell-Italic.ttf", "sc": "res://fonts/FellSC-Regular.ttf",
			"sans": "res://fonts/AlegreyaSans-Regular.ttf", "sans_b": "res://fonts/AlegreyaSans-Bold.ttf"}.get(nm, "res://fonts/Fell-Regular.ttf")
		_f[nm] = load(path)
	return _f[nm]

static func box(col := PANEL, border := BRASS_DIM, bw := 1, radius := 3, pad := 18, alpha := 0.94) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.r, col.g, col.b, alpha)
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 10
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("fell")
	t.default_font_size = 26
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", font("fell"))
	t.set_font("italics_font", "RichTextLabel", font("fell_i"))
	t.set_font("bold_font", "RichTextLabel", font("sc"))
	t.set_font_size("normal_font_size", "RichTextLabel", 27)
	t.set_font_size("italics_font_size", "RichTextLabel", 27)
	t.set_font_size("bold_font_size", "RichTextLabel", 27)
	# buttons
	var n := box(PANEL2, BRASS_DIM, 1, 3, 16, 0.96)
	n.shadow_size = 0
	var h := box(Color("#3a2c1c"), BRASS, 1, 3, 16, 0.98)
	h.shadow_size = 0
	var p := box(Color("#4a361e"), BRASS, 2, 3, 16, 1.0)
	p.shadow_size = 0
	var d := box(Color("#16120f"), Color("#3a3028"), 1, 3, 16, 0.9)
	d.shadow_size = 0
	t.set_stylebox("normal", "Button", n)
	t.set_stylebox("hover", "Button", h)
	t.set_stylebox("pressed", "Button", p)
	t.set_stylebox("focus", "Button", h)
	t.set_stylebox("disabled", "Button", d)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color("#fff3da"))
	t.set_color("font_pressed_color", "Button", Color("#fff3da"))
	t.set_color("font_focus_color", "Button", Color("#fff3da"))
	t.set_color("font_disabled_color", "Button", Color("#6a6052"))
	t.set_font("font", "Button", font("fell"))
	t.set_font_size("font_size", "Button", 25)
	t.set_stylebox("panel", "PanelContainer", box())
	t.set_stylebox("panel", "Panel", box())
	# line edit
	var le := box(Color("#120f0c"), BRASS_DIM, 1, 3, 12, 1.0)
	le.shadow_size = 0
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", box(Color("#120f0c"), BRASS, 1, 3, 12, 1.0))
	t.set_color("font_color", "LineEdit", INK)
	t.set_font_size("font_size", "LineEdit", 30)
	# sliders and checks
	t.set_color("font_color", "CheckButton", INK)
	t.set_font_size("font_size", "CheckButton", 24)
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	var sl := StyleBoxFlat.new()
	sl.bg_color = Color("#3a3028")
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", sl)
	var sa := StyleBoxFlat.new()
	sa.bg_color = BRASS
	sa.content_margin_top = 3
	sa.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", sa)
	t.set_stylebox("grabber_area_highlight", "HSlider", sa)
	t.set_stylebox("panel", "TooltipPanel", box(PANEL, BRASS, 1, 3, 10))
	t.set_font("font", "TooltipLabel", font("sans"))
	t.set_font_size("font_size", "TooltipLabel", 20)
	t.set_color("font_color", "TooltipLabel", INK)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#3a3028")
	sb.set_corner_radius_all(4)
	t.set_stylebox("scroll", "VScrollBar", sb)
	var gb := StyleBoxFlat.new()
	gb.bg_color = BRASS_DIM
	gb.set_corner_radius_all(4)
	t.set_stylebox("grabber", "VScrollBar", gb)
	t.set_stylebox("grabber_highlight", "VScrollBar", gb)
	t.set_stylebox("grabber_pressed", "VScrollBar", gb)
	return t

static func label(text: String, size := 26, col := INK, fnt := "fell") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(fnt))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

static func button(text: String, cb: Callable, size := 25) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("click", -8.0)
		cb.call())
	b.mouse_entered.connect(func():
		if not b.disabled:
			Sfx.play("click", -20.0, 1.6))
	return b

## story text: *x* in italics, straight quotes curled, {sgt} and {who} filled in
static func story(t: String) -> String:
	t = t.replace("{sgt}", Game.sgt_name())
	var w := str(Game.last_roll.get("who", ""))
	t = t.replace("{who}", Game.name_of(w) if w != "" else Game.sgt_name())
	var out := ""
	var ital := false
	var prev := " "
	var i := 0
	while i < t.length():
		var ch := t[i]
		if ch == "*":
			out += "[/i]" if ital else "[i]"
			ital = not ital
		elif ch == "\"":
			var open := prev == " " or prev == "\n" or prev == "(" or prev == "[" or prev == "]" or prev == "—" or prev == "*" or i == 0
			if prev == "*" and ital == false:
				open = false
			out += "“" if open else "”"
		elif ch == "'":
			out += "’" if (prev != " " and prev != "\n") else "‘"
		else:
			out += ch
		prev = ch
		i += 1
	if ital:
		out += "[/i]"
	return out
