class_name Hud
extends Control
## What stays on screen while you walk the camp: the squad and how they feel about you, silver and munitions,
## the level, the last few things that happened, and what E will do.

signal menu

var _top: Label
var _right: RichTextLabel
var _squad: VBoxContainer
var _log: RichTextLabel
var _prompt: Label
var _help: Label
var _lines: Array = []
var _log_t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# top bar
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 0, 0, 14, 0.78))
	bar.anchor_right = 1.0
	bar.offset_bottom = 54
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var h := HBoxContainer.new()
	bar.add_child(h)
	_top = UI.label("Book One · Ashes of the Pale · Prologue", 24, UI.BRASS, "sc")
	h.add_child(_top)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	_right = RichTextLabel.new()
	_right.bbcode_enabled = true
	_right.fit_content = true
	_right.scroll_active = false
	_right.autowrap_mode = TextServer.AUTOWRAP_OFF
	_right.custom_minimum_size = Vector2(900, 0)
	_right.add_theme_font_override("normal_font", UI.font("sans"))
	_right.add_theme_font_size_override("normal_font_size", 21)
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_right)
	var mb := UI.button("Menu", func(): menu.emit(), 20)
	h.add_child(mb)
	# the squad
	var sq := PanelContainer.new()
	sq.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 1, 4, 14, 0.8))
	sq.position = Vector2(20, 76)
	sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sq)
	_squad = VBoxContainer.new()
	_squad.add_theme_constant_override("separation", 2)
	sq.add_child(_squad)
	# the log
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.fit_content = true
	_log.scroll_active = false
	_log.anchor_top = 1.0
	_log.anchor_bottom = 1.0
	_log.offset_left = 24
	_log.offset_right = 760
	_log.offset_top = -260
	_log.offset_bottom = -24
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.add_theme_font_override("normal_font", UI.font("sans"))
	_log.add_theme_font_override("italics_font", UI.font("fell_i"))
	_log.add_theme_font_size_override("normal_font_size", 21)
	_log.add_theme_font_size_override("italics_font_size", 22)
	_log.add_theme_constant_override("outline_size", 6)
	_log.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_log)
	_prompt = UI.label("", 30, UI.INK, "sc")
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -500
	_prompt.offset_right = 500
	_prompt.offset_top = -150
	_prompt.offset_bottom = -100
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_constant_override("outline_size", 10)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	add_child(_prompt)
	_help = UI.label("WASD or click to walk  ·  Shift to run  ·  right-drag or Q / R to turn  ·  wheel to zoom  ·  E to talk  ·  Esc for the menu", 18, UI.DIM, "sans")
	_help.anchor_left = 1.0
	_help.anchor_right = 1.0
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_left = -1100
	_help.offset_right = -24
	_help.offset_top = -40
	_help.offset_bottom = -14
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_help)
	Game.log_line.connect(_on_line)
	refresh()

func set_prompt(t: String) -> void:
	_prompt.text = t

func show_walk(on: bool) -> void:
	_help.visible = on
	_prompt.visible = on

func _on_line(t: String) -> void:
	_lines.append(t)
	if _lines.size() > 6:
		_lines.pop_front()
	_log.text = "\n".join(_lines)
	_log.modulate.a = 1.0
	_log_t = 9.0
	refresh()

func _process(delta: float) -> void:
	if _log_t > 0.0:
		_log_t -= delta
		if _log_t < 2.0:
			_log.modulate.a = maxf(0.0, _log_t / 2.0)

func refresh() -> void:
	if Game.S.is_empty():
		return
	var inv: Dictionary = Game.S["inv"]
	var lvl := int(Game.S["lvl"])
	var nxt: int = DB.LEVELS[mini(lvl, DB.LEVELS.size() - 1)]
	var card := ""
	if str(Game.S.get("card", "")) != "":
		card = "   ·   [color=#e8c073]%s[/color]" % DB.CARDS[Game.S["card"]]["name"]
	_right.text = "[right]Silver [color=#e8c073]%d[/color]   ·   Sharpers %d   Burners %d   Cussers %d   Salves %d   ·   Level %d  [color=#a89c88](%d / %d)[/color]%s[/right]" % [
		int(Game.S["silver"]), int(inv["sharper"]), int(inv["burner"]), int(inv["cusser"]), int(inv["salve"]), lvl, int(Game.S["xp"]), nxt, card]
	for c in _squad.get_children():
		c.queue_free()
	for id in Game.S["squad"]:
		var t: Dictionary = DB.TPL[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dot := ColorRect.new()
		dot.color = t["col"]
		dot.custom_minimum_size = Vector2(6, 26)
		row.add_child(dot)
		var nm := UI.label(Game.name_of(id), 22, (t["col"] as Color).lerp(UI.INK, 0.4), "sans_b")
		nm.custom_minimum_size = Vector2(110, 0)
		row.add_child(nm)
		var role := UI.label(str(t["role"]).split(" · ")[0], 18, UI.DIM, "sans")
		role.custom_minimum_size = Vector2(110, 0)
		row.add_child(role)
		if id != "sgt":
			var l := int(Game.S["loy"].get(id, 0))
			var pips := ""
			for i in range(-3, 4):
				if i == 0:
					continue
				pips += ("●" if (i > 0 and l >= i) or (i < 0 and l <= i) else "·")
			var lc := UI.GOOD if l > 0 else (UI.BAD if l < 0 else UI.DIM)
			var pl := UI.label(pips, 18, lc, "sans")
			pl.tooltip_text = "How %s feels about you: %+d" % [Game.name_of(id), l]
			pl.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(pl)
			if Game.S.get("rattled", {}).has(id):
				row.add_child(UI.label("rattled", 17, UI.BAD, "fell_i"))
		_squad.add_child(row)
