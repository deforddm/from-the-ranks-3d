class_name Reading
extends Control
## Tuft's reading at the tunnel mouth: cards laid out on the rubble, the ones that refuse her turned and set
## aside, and the one that doesn't. With Tattersail's Fold, one card can be folded back and drawn again.

signal done

const POOL := ["oponn", "obelisk", "knight", "assassin"]
const REFUSERS := ["sceptre", "orb", "herald"]

var _row: HBoxContainer
var _line: RichTextLabel
var _btns: HBoxContainer
var _chosen := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.02, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 30)
	add_child(v)
	var t := UI.label("The Deck of Dragons", 44, UI.BRASS, "sc")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 34)
	_row.custom_minimum_size = Vector2(0, 380)
	v.add_child(_row)
	_line = RichTextLabel.new()
	_line.bbcode_enabled = true
	_line.fit_content = true
	_line.scroll_active = false
	_line.custom_minimum_size = Vector2(1100, 0)
	_line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_line.add_theme_font_size_override("normal_font_size", 28)
	_line.add_theme_font_size_override("italics_font_size", 28)
	v.add_child(_line)
	_btns = HBoxContainer.new()
	_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_btns.add_theme_constant_override("separation", 20)
	v.add_child(_btns)
	_lay_out.call_deferred()

func _wait(s: float) -> void:
	await get_tree().create_timer(0.01 if Game.selftest else s).timeout

func _card(key: String) -> CardFace:
	var c := CardFace.new()
	c.setup(key, false)
	c.custom_minimum_size = Vector2(230, 345)
	c.pivot_offset = Vector2(115, 172)
	_row.add_child(c)
	return c

func _flip(c: CardFace, glow := false) -> void:
	var tw := create_tween()
	tw.tween_property(c, "scale:x", 0.0, 0.16)
	tw.tween_callback(func():
		c.face_up = true
		if glow:
			c.glow = 1.0
		c.queue_redraw()
		Sfx.play("card"))
	tw.tween_property(c, "scale:x", 1.0, 0.16)
	await tw.finished

func _lay_out() -> void:
	var n := 3 if Game.f("p_foldFail") else 2
	var refusers := REFUSERS.duplicate()
	refusers.shuffle()
	var cards: Array = []
	for i in range(n):
		cards.append(_card(refusers[i % refusers.size()]))
	var drawn := DB.card_deal(POOL)
	var last := _card(drawn)
	_say("[i]Tuft lays the reading out on the rubble, one card at a time.[/i]")
	await _wait(0.6)
	for c in cards:
		await _flip(c)
		await _wait(0.35)
		var tw := create_tween()
		tw.tween_property(c, "modulate", Color(0.45, 0.42, 0.4, 0.6), 0.3)
		_say("[i]%s refuses her.[/i]" % DB.CARDS[c.key]["name"])
		await _wait(0.5)
	await _flip(last, true)
	var tg := create_tween()
	tg.tween_property(last, "glow", 0.0, 1.6)
	_chosen = drawn
	_show_card_text(drawn)
	if Game.S.get("tricks", {}).has("fold"):
		var who := Game.name_of(str(Game.S["tricks"]["fold"]))
		_btns.add_child(UI.button("Keep it", _keep))
		_btns.add_child(UI.button("Tattersail's Fold (%s): draw again" % who, _fold.bind(last)))
		if Game.autoplay:
			_keep.call_deferred()
	else:
		_btns.add_child(UI.button("Continue", _keep))
		if Game.autoplay:
			_keep.call_deferred()

func _show_card_text(k: String) -> void:
	var c: Dictionary = DB.CARDS[k]
	_say("[b]%s[/b]  ·  %s\n[i]%s[/i]" % [c["name"], c["fx"], UI.story(str(c["txt"]))])

func _say(t: String) -> void:
	_line.text = "[center]" + t + "[/center]"

func _fold(first: CardFace) -> void:
	for b in _btns.get_children():
		b.queue_free()
	var pool := POOL.filter(func(k): return k != first.key)
	var second := DB.card_deal(pool)
	var c := _card(second)
	await _wait(0.3)
	await _flip(c, true)
	var tg := create_tween()
	tg.tween_property(c, "glow", 0.0, 1.6)
	_say("[i]Her hands fold the first card back into the spread, the way Tattersail's did. The Deck lets her. Keep either.[/i]")
	_btns.add_child(UI.button("Keep " + str(DB.CARDS[first.key]["name"]), _keep_key.bind(first.key)))
	_btns.add_child(UI.button("Keep " + str(DB.CARDS[second]["name"]), _keep_key.bind(second)))

func _keep_key(k: String) -> void:
	_chosen = k
	_keep()

func _keep() -> void:
	Game.S["card"] = _chosen
	Game.note("The Deck: %s. %s" % [DB.CARDS[_chosen]["name"], DB.CARDS[_chosen]["fx"]], "good")
	Game.save()
	done.emit()
	queue_free()
