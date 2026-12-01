class_name Ending
extends Control
## The last page of the prologue: how it ended, where the squad stands, and what comes next.

signal back

func show_ending(kind: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.02, 0.86)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -560
	v.offset_right = 560
	v.offset_top = -380
	v.offset_bottom = 380
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 22)
	add_child(v)
	var E: Dictionary = Prologue.ENDINGS.get(kind, Prologue.ENDINGS["given"])
	v.add_child(_c(UI.label("Prologue · the end", 26, UI.DIM, "fell_i")))
	v.add_child(_c(UI.label(str(E["title"]), 80, UI.BRASS, "sc")))
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size = Vector2(1100, 0)
	t.text = "[center]" + UI.story(str(E["txt"])) + "[/center]"
	t.add_theme_font_size_override("normal_font_size", 30)
	t.add_theme_font_size_override("italics_font_size", 30)
	v.add_child(t)
	var s := RichTextLabel.new()
	s.bbcode_enabled = true
	s.fit_content = true
	s.custom_minimum_size = Vector2(1100, 0)
	s.add_theme_font_override("normal_font", UI.font("sans"))
	s.add_theme_font_size_override("normal_font_size", 22)
	var bits: Array = []
	bits.append("Sergeant %s, level %d" % [Game.sgt_name(), int(Game.S["lvl"])])
	if str(Game.S.get("card", "")) != "":
		bits.append("the Deck turned %s" % DB.CARDS[Game.S["card"]]["name"])
	var loy: Array = []
	for id in Game.S["loy"]:
		var l := int(Game.S["loy"][id])
		loy.append("%s %s" % [Game.name_of(id), ("+%d" % l) if l > 0 else str(l)])
	s.text = "[center][color=#a89c88]%s\n%s[/color][/center]" % ["   ·   ".join(bits), "   ·   ".join(loy)]
	v.add_child(s)
	v.add_child(_c(UI.label("Chapter One continues in a future update. This game updates itself.", 26, UI.INK, "fell_i")))
	var b := UI.button("Back to the title", func(): back.emit(), 28)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	Game.S["ending"] = kind
	Game.S["node"] = ""
	Game.save()

func _c(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
