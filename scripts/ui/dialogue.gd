class_name Dialogue
extends Control
## The story panel: who speaks, what happens, and the choices. A choice with a check asks who handles it,
## shows the odds, and rolls a d20 in front of you.

signal action(go: Dictionary)
signal staged(scene: String, at: String)
signal closed
signal shown(id: String)

var story := Prologue.new()
var node_id := ""
var cur: Dictionary = {}
var panel: PanelContainer
var speaker: Label
var body: RichTextLabel
var choices: VBoxContainer
var card_holder: Control
var card: CardFace
var dice: Control
var _dice_n: Label
var _dice_res: RichTextLabel
var _dice_who: Label
var _dice_die: Control
var _busy := false
var _tw: Tween
var _choice_buttons: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 1, 4, 30, 0.95))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -660
	panel.offset_right = 660
	panel.offset_bottom = -26
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	speaker = UI.label("", 24, UI.BRASS, "sc")
	v.add_child(speaker)
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.custom_minimum_size = Vector2(1240, 0)
	body.add_theme_constant_override("line_separation", 6)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.gui_input.connect(_body_click)
	v.add_child(body)
	var sep := HSeparator.new()
	var sl := StyleBoxLine.new()
	sl.color = Color(UI.BRASS_DIM, 0.6)
	sep.add_theme_stylebox_override("separator", sl)
	v.add_child(sep)
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 8)
	v.add_child(choices)
	card_holder = Control.new()
	card_holder.anchor_left = 1.0
	card_holder.anchor_right = 1.0
	card_holder.offset_left = -330
	card_holder.offset_top = 120
	card_holder.offset_right = -60
	card_holder.offset_bottom = 520
	card_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card_holder)
	_build_dice()
	visible = false

func _body_click(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_finish_type()

func _finish_type() -> void:
	if _tw and _tw.is_running():
		_tw.kill()
		body.visible_ratio = 1.0

func is_open() -> bool:
	return visible

## show a node of the story
func show_node(id: String) -> void:
	node_id = id
	Game.S["node"] = id
	cur = story.node(id)
	visible = true
	staged.emit(str(cur.get("scene", "")), str(cur.get("at", "")))
	if cur.has("fx"):
		(cur["fx"] as Callable).call()
	speaker.text = str(cur.get("sp", ""))
	body.text = UI.story(str(cur.get("txt", "")))
	body.visible_ratio = 0.0
	if _tw:
		_tw.kill()
	_tw = create_tween()
	var dur := clampf(body.get_parsed_text().length() / 260.0, 0.35, 2.6)
	if Game.selftest:
		dur = 0.01
	_tw.tween_property(body, "visible_ratio", 1.0, dur)
	_show_card(cur.get("card", []))
	_render_choices()
	Game.save()
	shown.emit(id)

## the choices open to the player right now (for the self-test)
func available() -> Array:
	return (cur.get("ch", []) as Array).filter(_choice_ok)

func pick(c: Dictionary) -> void:
	_choose(c)

func _show_card(c: Array) -> void:
	for ch in card_holder.get_children():
		ch.queue_free()
	card = null
	if c.is_empty():
		return
	card = CardFace.new()
	card.setup(str(c[0]), false)
	card.size = Vector2(270, 405)
	card.pivot_offset = Vector2(135, 0)
	card_holder.add_child(card)
	card.modulate.a = 0.0
	var cf := card
	var tw := cf.create_tween()
	tw.tween_property(cf, "modulate:a", 1.0, 0.3)
	tw.tween_property(cf, "scale:x", 0.0, 0.18).set_delay(0.25)
	tw.tween_callback(func():
		cf.face_up = bool(c[1])
		cf.glow = 1.0
		cf.queue_redraw()
		Sfx.play("card"))
	tw.tween_property(cf, "scale:x", 1.0, 0.18)
	tw.tween_property(cf, "glow", 0.0, 1.2)

func _choice_ok(c: Dictionary) -> bool:
	if c.has("req"):
		return bool((c["req"] as Callable).call())
	return true

func _render_choices() -> void:
	for ch in choices.get_children():
		ch.queue_free()
	_choice_buttons.clear()
	var n := 0
	for c in cur.get("ch", []):
		if not _choice_ok(c):
			continue
		n += 1
		var t := "%d.  %s" % [n, UI.story(str(c["t"])).replace("[i]", "").replace("[/i]", "")]
		if c.has("check"):
			var chk: Array = c["check"]
			t += "   ·  %s %d" % [Checks.STATN.get(str(chk[0]), str(chk[0])), Checks.dc_of(c)]
			if c.has("trick"):
				t += "  ✦"
		if c.has("tag"):
			t += "   (" + str(c["tag"]) + ")"
		var b := UI.button(t, _choose.bind(c), 25)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if c.has("check"):
			b.add_theme_color_override("font_color", Color("#f0d9a8"))
		choices.add_child(b)
		_choice_buttons.append([b, c])

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or _busy or not (e is InputEventKey) or not e.pressed:
		return
	var k: int = e.keycode
	if k >= KEY_1 and k <= KEY_9:
		var i := k - KEY_1
		if i < _choice_buttons.size():
			_finish_type()
			(_choice_buttons[i][0] as Button).pressed.emit()
			get_viewport().set_input_as_handled()
	elif k == KEY_SPACE or k == KEY_ENTER:
		_finish_type()

func _choose(c: Dictionary) -> void:
	if _busy:
		return
	_finish_type()
	if c.has("check"):
		_pick_roller(c)
		return
	if c.has("fx"):
		(c["fx"] as Callable).call()
	_route(c.get("go", null))

func _route(go: Variant) -> void:
	if go == null:
		close()
	elif go is String:
		show_node(go)
	elif go is Dictionary:
		visible = false
		action.emit(go)

func close() -> void:
	visible = false
	Game.S["node"] = ""
	Game.save()
	closed.emit()

# ---------------------------------------------------------------- who handles it

func _pick_roller(c: Dictionary) -> void:
	for ch in choices.get_children():
		ch.queue_free()
	_choice_buttons.clear()
	var chk: Array = c["check"]
	var st := str(chk[0])
	choices.add_child(UI.label("Who handles it?  %s, DC %d%s" % [Checks.STATN[st], Checks.dc_of(c), ("  ·  ✦ " + Checks.TRICKS[c["trick"]]["name"] + " to whoever makes it") if c.has("trick") else ""], 22, UI.BRASS, "sans_b"))
	var bestid := Checks.best(c)
	var i := 0
	for id in Checks.checkers(c):
		i += 1
		var p := Checks.odds_of(c, id)
		var es := Checks.edges_for(c, id)
		var base := Game.stat(id, st)
		var bits := ["%s %+d" % [st, base]]
		for e in es:
			bits.append("%s %+d" % [e[0], e[1]])
		var t := "%d.  %s%s   ·   %d%%, %s   ·   %s" % [i, Game.name_of(id), "  ★" if id == bestid else "", p, Checks.odds_word(p), ", ".join(bits)]
		var b := UI.button(t, _roll.bind(c, id), 23)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color", (DB.TPL[id]["col"] as Color).lerp(UI.INK, 0.45))
		choices.add_child(b)
		_choice_buttons.append([b, c])
	var back := UI.button("%d.  Back" % (i + 1), _render_choices, 22)
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	choices.add_child(back)
	_choice_buttons.append([back, {}])
	if Game.autoplay:
		_roll.call_deferred(c, bestid)

func _roll(c: Dictionary, id: String) -> void:
	if _busy:
		return
	_busy = true
	if c.has("fx"):
		(c["fx"] as Callable).call()
	var r := Checks.roll(c, id)
	await _show_dice(r)
	Checks.settle(r, c)
	_busy = false
	if r["pass"]:
		_route(c.get("go", null))
	else:
		_route(c.get("fail", c.get("go", null)))

# ---------------------------------------------------------------- the die

func _build_dice() -> void:
	dice = Control.new()
	dice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dice.mouse_filter = Control.MOUSE_FILTER_STOP
	dice.visible = false
	add_child(dice)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice.add_child(dim)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -360
	v.offset_right = 360
	v.offset_top = -260
	v.offset_bottom = 260
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice.add_child(v)
	_dice_who = UI.label("", 26, UI.BRASS, "sc")
	_dice_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_dice_who)
	_dice_die = D20.new()
	_dice_die.custom_minimum_size = Vector2(220, 220)
	_dice_die.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dice_die.pivot_offset = Vector2(110, 110)
	v.add_child(_dice_die)
	_dice_n = UI.label("", 84, UI.INK, "sc")
	_dice_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dice_n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dice_die.add_child(_dice_n)
	_dice_res = RichTextLabel.new()
	_dice_res.bbcode_enabled = true
	_dice_res.fit_content = true
	_dice_res.scroll_active = false
	_dice_res.custom_minimum_size = Vector2(720, 0)
	_dice_res.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_dice_res)


func _show_dice(r: Dictionary) -> void:
	dice.visible = true
	var bits: Array = ["%s %+d" % [str(r["label"]).to_lower(), int(r["base"])]]
	for e in r["edges"]:
		bits.append("%s %+d" % [e[0], e[1]])
	_dice_who.text = "%s  ·  %s %d" % [Game.name_of(str(r["who"])), r["label"], int(r["dc"])]
	_dice_res.text = "[center][color=#a89c88]" + " · ".join(bits) + "[/color][/center]"
	(_dice_die as D20).tint = UI.BRASS
	Sfx.play("dice")
	var t0 := Time.get_ticks_msec()
	var dur := 60 if Game.selftest else 950
	while Time.get_ticks_msec() - t0 < dur:
		var k := float(Time.get_ticks_msec() - t0) / dur
		_dice_n.text = str(randi_range(1, 20))
		_dice_die.rotation = sin(k * 40.0) * 0.3 * (1.0 - k)
		_dice_die.scale = Vector2.ONE * (1.0 + sin(k * PI) * 0.15)
		await get_tree().create_timer(0.045 + k * 0.09).timeout
	_dice_die.rotation = 0.0
	_dice_die.scale = Vector2.ONE
	_dice_n.text = str(int(r["nat"]))
	var tier := str(r["tier"])
	var col := "#9fd3a8" if r["pass"] else "#e08a7a"
	if tier == "near":
		col = "#e8c073"
	(_dice_die as D20).tint = Color(col)
	_dice_res.text = "[center][font_size=34]%d [color=#a89c88]%s %d[/color] = [b]%d[/b]   [color=%s]%s[/color][/font_size]\n[color=#a89c88]%s[/color]%s[/center]" % [
		int(r["nat"]), "+" if int(r["mod"]) >= 0 else "−", absi(int(r["mod"])), int(r["tot"]), col, Checks.TIERW[tier], " · ".join(bits),
		("\n[color=#c9b6ff]✦ %s learns %s[/color]" % [Game.name_of(str(r["who"])), Checks.TRICKS[r["trick"]]["name"]]) if r["ok"] and str(r["trick"]) != "" else ""]
	Sfx.play("level" if tier == "crit" else ("bell" if r["pass"] else "miss"), -4.0)
	var wait := 0.05 if Game.selftest else 2.2
	var t1 := Time.get_ticks_msec()
	var clicked := [false]
	var cb := func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed):
			clicked[0] = true
	dice.gui_input.connect(cb)
	while Time.get_ticks_msec() - t1 < wait * 1000.0 and not clicked[0]:
		await get_tree().process_frame
	dice.gui_input.disconnect(cb)
	dice.visible = false
