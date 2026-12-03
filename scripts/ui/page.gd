class_name Page
extends Control
## The original game's page, drawn as the 3D game's own screens. The story code writes its talk, menus, fights'
## controls and logs into a small page (dom.gd); this turns each part of that page into panels, text and buttons,
## and sends the player's clicks back to it. Nothing here knows the story: it draws whatever the page holds.

const INLINE := ["#text", "b", "strong", "em", "i", "span", "small", "br", "kbd", "code", "a", "u", "sup", "sub", "abbr", "mark", "s", "q", "cite", "var"]
const SKIP := ["canvas", "svg", "script", "style", "img", "audio", "video", "template", "noscript", "link", "meta"]
const OVERLAYS := ["#cardfx", "#mg", "#chars", "#modal", "#settings"]

var st: StoryHost
var dom: JSDom
var top_bar: PanelContainer
var strip: Control           # a fight's turn order
var main_panel: PanelContainer
var main_scroll: ScrollContainer
var bottom: PanelContainer   # a fight's controls
var log_panel: PanelContainer
var sheet: PanelContainer
var sheet_scroll: ScrollContainer
var sheet_more: Button
var main_more: Button
var shade: ColorRect
var overlay: PanelContainer
var overlay_scroll: ScrollContainer
var _gen := -1
var _sigs := {}
var _view := ""
var compact_main := false    # a map or a fight is up: the page's own column keeps to a corner
var hidden_for_photo := false
var _choice_n := 0
var _fit_frames := 0

func _process(_d: float) -> void:
	if top_bar.visible:
		strip.position.y = top_bar.position.y + top_bar.size.y + 8
		if compact_main:
			main_panel.position.y = strip.position.y + (strip.size.y + 8 if strip.visible else 0)
	# keep the panels fitted to their words: a label can reflow a few frames after it is built
	if not sheet.visible:
		sheet_more.visible = false
	if not main_panel.visible:
		main_more.visible = false
	if _fit_frames > 0 or main_panel.visible or sheet.visible or overlay.visible:
		_fit_frames = maxi(_fit_frames - 1, 0)
		_fit_main()

func _in_sheet(e) -> bool:
	while e != null:
		if e.attrs.get("id", "") == "sheet":
			return true
		e = e.parent
	return false

func setup(story: StoryHost) -> Page:
	st = story
	dom = story.dom
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	main_panel = _panel(UI.box(UI.BG, UI.BRASS_DIM, 1, 4, 30, 0.86))
	main_scroll = _scroller(main_panel)
	log_panel = _panel(UI.box(UI.BG, Color(0, 0, 0, 0), 0, 4, 16, 0.62))
	bottom = _panel(UI.box(UI.BG, UI.BRASS_DIM, 1, 4, 16, 0.9))
	strip = HFlowContainer.new()
	strip.add_theme_constant_override("h_separation", 6)
	strip.add_theme_constant_override("v_separation", 6)
	add_child(strip)
	top_bar = _panel(UI.box(UI.BG, Color(0, 0, 0, 0), 0, 0, 18, 0.72))
	sheet = _panel(UI.box(Color("#14110e"), UI.BRASS_DIM, 1, 4, 34, 0.95))
	sheet_scroll = _scroller(sheet)
	# a long passage can push its choices below the panel's edge: a small tab says so, and takes you there
	sheet_more = _more_tab(sheet_scroll)
	# the chapter openings and other long pages in the middle column get the same tab
	main_more = _more_tab(main_scroll)
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	add_child(shade)
	overlay = _panel(UI.box(Color("#14110e"), UI.BRASS, 1, 4, 34, 0.97))
	overlay_scroll = _scroller(overlay)
	_layout()
	resized.connect(_layout)
	return self

func _more_tab(sc: ScrollContainer) -> Button:
	var b := UI.button("More below", func():
		var tw := create_tween()
		tw.tween_property(sc, "scroll_vertical", int(sc.get_v_scroll_bar().max_value), 0.35), 19)
	b.add_theme_stylebox_override("normal", UI.box(Color("#2a2016"), UI.BRASS, 1, 10, 8, 0.97))
	b.add_theme_stylebox_override("hover", UI.box(Color("#3a2c1c"), UI.BRASS, 1, 10, 8, 1.0))
	b.add_theme_stylebox_override("pressed", UI.box(Color("#3a2c1c"), UI.BRASS, 1, 10, 8, 1.0))
	b.add_theme_color_override("font_color", UI.BRASS)
	b.add_theme_color_override("font_hover_color", Color("#e8c27a"))
	b.focus_mode = Control.FOCUS_NONE
	b.visible = false
	add_child(b)
	return b

## a tab on a panel's bottom edge while words are hidden below it
func _place_more(b: Button, panel: Control, sc: ScrollContainer) -> void:
	var vbar := sc.get_v_scroll_bar()
	var hidden_below := vbar.max_value - vbar.page - float(sc.scroll_vertical)
	b.visible = panel.visible and hidden_below > 24.0 and not hidden_for_photo and not overlay.visible
	if b.visible:
		b.size = b.get_combined_minimum_size()
		b.position = Vector2(panel.position.x + (panel.size.x - b.size.x) / 2.0, panel.position.y + panel.size.y - b.size.y / 2.0)

func _panel(sb: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	p.visible = false
	add_child(p)
	return p

func _scroller(p: PanelContainer) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(s)
	return s

var reserve_bottom := 0.0     # room kept clear under the sheet (the watch controls)

func _layout() -> void:
	var W := size.x if size.x > 0 else 1920.0
	var H := size.y if size.y > 0 else 1080.0
	top_bar.position = Vector2(0, 0)
	top_bar.size = Vector2(W, 0)
	strip.position = Vector2(24, 112)
	strip.size = Vector2(W - 48, 40)
	var sw := minf(760.0, W * 0.42)
	sheet.position = Vector2(W - sw - 28, 120)
	# keep the panel's fitted height across a change of view: snapping it to full height here, then fitting it back to
	# the words a few frames later, flashed a tall empty panel on every scene change
	var sh_max := H - 150 - reserve_bottom
	sheet.size = Vector2(sw, minf(sheet.size.y, sh_max) if sheet.size.y >= 160.0 else sh_max)
	if compact_main:
		main_panel.position = Vector2(24, 120)
		main_panel.size = Vector2(minf(560.0, W * 0.3), 0)
		main_panel.custom_minimum_size = Vector2(0, 0)
	else:
		var mw := minf(1040.0, W - 120)
		main_panel.position = Vector2((W - mw) / 2.0, 130)
		# as with the story panel: keep the height it had and let the fit grow it to its words, never a full-height flash
		main_panel.size = Vector2(mw, clampf(main_panel.size.y, 72.0, H - 190))
	if _view == "battle":
		log_panel.position = Vector2(W - minf(520.0, W * 0.28) - 24, 170)
		log_panel.size = Vector2(minf(520.0, W * 0.28), 0)
	else:
		log_panel.position = Vector2(24, H - 230)
		log_panel.size = Vector2(minf(620.0, W * 0.34), 0)
	var bw := minf(1180.0, W - 120)
	bottom.position = Vector2((W - bw) / 2.0, H - 200)
	bottom.size = Vector2(bw, 0)
	var ow := minf(1120.0, W - 100)
	overlay.position = Vector2((W - ow) / 2.0, 70)
	overlay.size = Vector2(ow, H - 140)

## redraw whatever part of the page changed since last time
func refresh(force := false) -> void:
	var v := st.view()
	if not force and dom.gen == _gen and v == _view:
		return
	_gen = dom.gen
	if v != _view:
		_view = v
		compact_main = v in ["explore", "battle"]
		_layout()
		force = true
	var app = st.el("#app")
	var parts := {"top": null, "order": null, "ubar": null, "log": null, "main": [], "roster": null}
	if app != null:
		for c in app.children:
			if c.is_text() or _skip(c):
				continue
			var id: String = c.attrs.get("id", "")
			var cls: String = c.attrs.get("class", "")
			if c.tag == "header" or " hud" in " " + cls:
				parts["top"] = c
			elif id == "order":
				parts["order"] = c
			elif id == "ubar":
				parts["ubar"] = c
			elif id == "elog" or id == "blog":
				parts["log"] = c
			elif "maprow" in cls:
				for mc in c.children:
					if not mc.is_text() and not _skip(mc) and mc.tag != "p" and mc.attrs.get("id", "") != "bMap":
						# the map's Roster button sits up with Squad and Settings, not alone in an empty panel
						if mc.attrs.get("id", "") == "bRoster":
							parts["roster"] = mc
						else:
							parts["main"].append(mc)
			elif "cvwrap" in cls or ("keys" in cls and "hint" in cls):
				continue
			else:
				parts["main"].append(c)
	_put("top", top_bar, ([parts["top"], parts["roster"]] if parts["roster"] else [parts["top"]]) if parts["top"] else [], force)
	_put("order", strip, [parts["order"]] if parts["order"] else [], force, false)
	_put("ubar", bottom, [parts["ubar"]] if parts["ubar"] else [], force)
	_put("log", log_panel, [parts["log"]] if parts["log"] else [], force)
	_put("main", main_scroll, parts["main"], force)
	main_panel.visible = main_scroll.get_child_count() > 0 and _has_content(parts["main"])
	var sh = st.el("#sheet")
	_put("sheet", sheet_scroll, [sh] if sh != null and _shown(sh) else [], force)
	sheet.visible = sh != null and _shown(sh)
	_fit_frames = 4
	var ov = null
	for sel in OVERLAYS:
		var e = st.el(sel)
		if e != null and _shown(e) and _has_content([e]):
			ov = e
	_put("overlay", overlay_scroll, [ov] if ov != null else [], force)
	overlay.visible = ov != null
	shade.visible = ov != null
	if hidden_for_photo:
		for c in get_children():
			(c as CanvasItem).visible = false

## the page's own column takes the room its words need, and steps aside for a conversation
func _fit_main() -> void:
	var W := size.x if size.x > 0 else 1920.0
	var H := size.y if size.y > 0 else 1080.0
	# a label added this frame has no width yet, so it measures as one word to a line: measuring then flashed a
	# panel at full height for a frame or two on every scene change. Leave a panel as it is until its words have a width.
	if overlay.visible and not _unsettled(overlay_scroll):
		# a card, a menu or the settings: as tall as what it holds, set a little above the middle, never a tall empty box
		var ow_want := 0.0
		for c in overlay_scroll.get_children():
			if c is Control and not (c is ScrollBar):
				ow_want = maxf(ow_want, (c as Control).get_combined_minimum_size().y)
		overlay.size.y = clampf(ow_want + 72.0, 160.0, H - 140.0)
		overlay.position.y = maxf(70.0, (H - overlay.size.y) * 0.42)
	if sheet.visible and _unsettled(sheet_scroll):
		sheet_more.visible = false
	elif sheet.visible:
		var sw0 := minf(760.0, W * 0.42)
		_narrow(sheet_scroll, sw0 - 80.0)
		if sheet.size.x > sw0 + 1.0:
			sheet.size.x = sw0
			sheet.position.x = W - sw0 - 28
		var sh_want := 0.0
		for c in sheet_scroll.get_children():
			if c is Control and not (c is ScrollBar):
				sh_want = maxf(sh_want, (c as Control).get_combined_minimum_size().y)
		sheet.size.y = clampf(sh_want + 72.0, 160.0, H - 150.0 - reserve_bottom)
		_place_more(sheet_more, sheet, sheet_scroll)
	else:
		sheet_more.visible = false
	if _unsettled(main_scroll):
		main_more.visible = false
		return
	main_more.visible = false
	if compact_main:
		# the small side note (a fight's objective, a hint): as tall as its words, no taller
		var cw := 0.0
		for c in main_scroll.get_children():
			if c is Control and not (c is ScrollBar):
				cw = maxf(cw, (c as Control).get_combined_minimum_size().y)
		main_panel.size = Vector2(minf(560.0, W * 0.3), clampf(cw + 48.0, 44.0, 320.0))
		return
	var sw := minf(760.0, W * 0.42)
	var mw := minf(1040.0, W - 120)
	var x := (W - mw) / 2.0
	if sheet.visible:
		mw = minf(mw, W - sw - 110)
		x = 40.0
	var want := 0.0
	for c in main_scroll.get_children():
		if c is Control and not (c is ScrollBar):
			want = maxf(want, (c as Control).get_combined_minimum_size().y)
	var top := 130.0
	main_panel.position = Vector2(x, top)
	main_panel.size = Vector2(mw, clampf(want + 56.0, 72.0, H - top - 60.0))
	_place_more(main_more, main_panel, main_scroll)

## true while any of the words in here has not been given its width yet
func _unsettled(n: Node) -> bool:
	if _fit_frames <= 0:
		return false
	for c in n.get_children():
		if c is RichTextLabel and (c as Control).is_visible_in_tree() and (c as Control).size.x < 40.0 and (c as RichTextLabel).text != "":
			return true
		if c is Control and _unsettled(c):
			return true
	return false

## anything wider than its panel wraps instead of pushing the panel off the screen
func _narrow(n: Node, avail: float) -> void:
	for c in n.get_children():
		if c is ScrollBar:
			continue
		if c is Control and (c as Control).get_combined_minimum_size().x > avail:
			if c is Button and (c as Button).autowrap_mode == TextServer.AUTOWRAP_OFF:
				(c as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				(c as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			elif c is Label and (c as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
				(c as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			elif c is HBoxContainer and OS.get_environment("FTR_DUMP") != "":
				print("WIDE row ", c.get_child_count(), " ", (c as Control).get_combined_minimum_size())
			if (c as Control).custom_minimum_size.x > avail:
				(c as Control).custom_minimum_size.x = avail
		_narrow(c, avail)

func _has_content(els: Array) -> bool:
	for e in els:
		if e != null and dom.text_of(e).replace("\u00a0", " ").replace("\u200b", "").strip_edges() != "":
			return true
	return false

func _shown(e) -> bool:
	return not e.attrs.has("hidden") and str(e.style.d.get("display", "") if e.style != null else "") != "none"

func _skip(e) -> bool:
	if e.is_text():
		return false
	if e.tag in SKIP or e.attrs.has("hidden") or e.attrs.get("aria-hidden", "") == "true":
		return true
	if e.style != null and str(e.style.d.get("display", "")) == "none":
		return true
	return false

func _sig(els: Array) -> String:
	var s := ""
	for e in els:
		if e != null:
			s += _sig1(e)
	return s

func _sig1(e) -> String:
	if e.is_text():
		return e.text
	var s: String = "<" + e.tag
	for k in e.attrs:
		s += " " + k + "=" + str(e.attrs[k])
	if e.style != null and e.style.d.has("display"):
		s += " d=" + str(e.style.d["display"])
	s += ">"
	for c in e.children:
		s += _sig1(c)
	return s

func _put(key: String, holder: Control, els: Array, force: bool, _panel := true) -> void:
	var sig := _sig(els) + _view
	if not force and _sigs.get(key, "") == sig:
		return
	_sigs[key] = sig
	_choice_n = 0
	for c in holder.get_children():
		if c is ScrollBar:
			continue
		holder.remove_child(c)
		c.queue_free()
	var box: BoxContainer = HBoxContainer.new() if key == "top" else VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	for e in els:
		if e != null:
			if key == "log":
				_log(e, box)
			elif key == "order":
				_order(e, holder)
			elif key == "top" and e.tag == "button":
				_node(e, box, {})
			elif key == "top":
				for c in e.children:
					if not c.is_text() and not _skip(c):
						_node(c, box, {})
				if box.get_child_count() > 0:
					(box.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			else:
				_children(e, box, {})
	if key == "order":
		box.queue_free()
		holder.visible = holder.get_child_count() > 0
		return
	holder.add_child(box)
	var p := holder.get_parent() if holder is ScrollContainer else holder
	if p is PanelContainer and holder is not ScrollContainer:
		(holder as Control).visible = box.get_child_count() > 0
	if holder is ScrollContainer:
		(holder as ScrollContainer).scroll_vertical = 0

# ---------------------------------------------------------------- turning elements into controls

func _children(e, parent: Control, ctx: Dictionary) -> void:
	var run: Array = []
	for c in e.children:
		if _skip(c):
			continue
		if _is_inline(c) and not _clickable(c):
			run.append(c)
			continue
		_flush(run, parent, ctx, e)
		run = []
		_node(c, parent, ctx)
	_flush(run, parent, ctx, e)

func _flush(run: Array, parent: Control, ctx: Dictionary, owner_el) -> void:
	if run.is_empty():
		return
	var bb := ""
	var prev_el := false
	for c in run:
		var piece := _bb(c)
		if piece == "":
			continue
		if prev_el and not c.is_text() and c.tag == "span" and bb != "" and not bb.ends_with(" ") and not piece.begins_with(" "):
			bb += "   ·   "
		bb += piece
		prev_el = not c.is_text() and c.tag in ["span", "b", "strong"]
	bb = bb.strip_edges()
	if bb == "":
		return
	parent.add_child(_rich(bb, _style_of(owner_el, ctx)))

func _node(e, parent: Control, ctx: Dictionary) -> void:
	if e.is_text():
		var t: String = _ws(e.text).strip_edges()
		if t != "":
			parent.add_child(_rich(_esc(t), ctx))
		return
	if _clickable(e):
		parent.add_child(_button(e, ctx))
		return
	match e.tag:
		"input":
			var ty: String = e.attrs.get("type", "text")
			if ty == "checkbox" or ty == "radio":
				var cb := CheckBox.new()
				cb.button_pressed = bool(dom.el_get(e, "checked"))
				cb.text = e.attrs.get("aria-label", "")
				cb.toggled.connect(func(_on): st.click(e))
				parent.add_child(cb)
			elif ty == "range":
				var sl := HSlider.new()
				sl.min_value = float(e.attrs.get("min", "0"))
				sl.max_value = float(e.attrs.get("max", "100"))
				sl.step = float(e.attrs.get("step", "1"))
				sl.value = float(str(dom.el_get(e, "value")))
				sl.custom_minimum_size = Vector2(260, 30)
				sl.value_changed.connect(func(val): dom.input(e, str(val)))
				parent.add_child(sl)
			elif ty != "hidden" and ty != "file":
				var le := LineEdit.new()
				le.text = str(dom.el_get(e, "value"))
				le.placeholder_text = e.attrs.get("placeholder", "")
				le.custom_minimum_size = Vector2(360, 54)
				le.text_changed.connect(func(tx): dom.input(e, tx))
				le.text_submitted.connect(func(_tx): st.key("Enter", "Enter"))
				parent.add_child(le)
			return
		"select":
			var ob := OptionButton.new()
			var opts: Array = dom.query(e, "option", true)
			var cur := str(dom.el_get(e, "value"))
			for i in opts.size():
				ob.add_item(_ws(dom.text_of(opts[i])).strip_edges())
				if str(opts[i].attrs.get("value", dom.text_of(opts[i]))) == cur:
					ob.select(i)
			ob.item_selected.connect(func(i): dom.input(e, str(opts[i].attrs.get("value", dom.text_of(opts[i])))))
			parent.add_child(ob)
			return
		"textarea":
			var te := TextEdit.new()
			te.text = str(dom.el_get(e, "value"))
			te.custom_minimum_size = Vector2(500, 160)
			te.text_changed.connect(func(): dom.input(e, te.text))
			parent.add_child(te)
			return
		"hr":
			var hs := HSeparator.new()
			parent.add_child(hs)
			return
		"table":
			_table(e, parent, ctx)
			return
	var c2 := _style_of(e, ctx)
	if _all_inline(e):
		var bb := _bb_children(e).strip_edges()
		if bb != "":
			parent.add_child(_rich(bb, c2))
		return
	var cls: String = e.attrs.get("class", "")
	var box: Container
	if _is_row(e):
		var hf := HFlowContainer.new()
		hf.add_theme_constant_override("h_separation", 10)
		hf.add_theme_constant_override("v_separation", 10)
		box = hf
	else:
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8 if "choices" in cls else 12)
		box = vb
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var holder: Control = box
	if _boxed(cls):
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL2, UI.BRASS_DIM, 1, 3, 14, 0.9))
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_child(box)
		holder = pc
	_children(e, box, c2)
	if box.get_child_count() > 0:
		parent.add_child(holder)
	else:
		holder.queue_free()

func _table(e, parent: Control, ctx: Dictionary) -> void:
	var rows: Array = dom.query(e, "tr", true)
	var cols := 1
	for r in rows:
		cols = maxi(cols, dom.query(r, "td, th", true).size())
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 22)
	for r in rows:
		var cells: Array = dom.query(r, "td, th", true)
		for i in cols:
			if i < cells.size():
				var c2 := ctx.duplicate()
				c2["size"] = 22
				if cells[i].tag == "th":
					c2["col"] = UI.BRASS
				g.add_child(_rich(_bb_children(cells[i]).strip_edges(), c2))
			else:
				g.add_child(Control.new())
	parent.add_child(g)

func _is_row(e) -> bool:
	var cls: String = e.attrs.get("class", "")
	for k in ["row", "hudr", "abil", "uhead", "qline", "tabs", "btns", "maprow", "chips", "bar", "pills", "inline", "acts", "buttons", "dice", "tags", "flex", "cards", "deck"]:
		if (" " + cls + " ").contains(" " + k + " "):
			return true
	# a block whose children are all buttons lays them out side by side
	var any := false
	for c in e.children:
		if c.is_text():
			if c.text.strip_edges() != "":
				return false
			continue
		if _skip(c):
			continue
		if not _clickable(c) or "choice" in c.attrs.get("class", ""):
			return false
		any = true
	return any

func _boxed(cls: String) -> bool:
	for k in ["card", "box", "panel", "stake", "sheetc", "csheet", "item", "deed", "entry", "quest", "objective", "warn", "notice"]:
		if (" " + cls + " ").contains(" " + k + " "):
			return true
	return false

func _is_inline(e) -> bool:
	return e.tag in INLINE

func _all_inline(e) -> bool:
	for c in e.children:
		if _skip(c):
			continue
		if not _is_inline(c) or _clickable(c):
			return false
		if not c.is_text() and not _all_inline(c):
			return false
	return true

func _clickable(e) -> bool:
	if e.is_text():
		return false
	if e.tag == "button" or e.tag == "a" and e.attrs.has("href"):
		return true
	var cls: String = e.attrs.get("class", "")
	if "choice" in cls.split(" ") or ("chip" in cls.split(" ") and not e.listeners.is_empty()):
		return true
	for k in e.attrs:
		if k in ["data-way", "data-who", "data-k", "data-u", "data-i", "data-id", "data-slot", "data-tab", "data-act", "data-go"] and e.tag != "div" or (k == "role" and e.attrs[k] == "button"):
			return true
	if e.props.has("onclick") and e.props["onclick"] != null:
		return true
	if e.listeners.has("click") and not e.listeners["click"].is_empty():
		return true
	return false

func _button(e, ctx: Dictionary) -> Control:
	var cls: String = e.attrs.get("class", "")
	var label := _btn_text(e).strip_edges()
	if label == "":
		label = e.attrs.get("aria-label", e.attrs.get("title", "·"))
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	if e.attrs.has("title"):
		b.tooltip_text = e.attrs["title"]
	b.disabled = e.attrs.has("disabled")
	var choice := "choice" in cls.split(" ")
	if choice:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", 25)
		_choice_n += 1
		if _choice_n <= 9 and _in_sheet(e):
			b.text = "%d.  %s" % [_choice_n, label]
	elif "chip" in cls.split(" "):
		b.add_theme_font_size_override("font_size", 19)
		var side := Color("#e08a7a") if " e " in " " + cls + " " else (Color("#9fb3d9") if " a " in " " + cls + " " else UI.BRASS)
		var now := "now" in cls.split(" ")
		var sb := UI.box(Color("#1d1814") if not now else Color("#3a2c1c"), side if now else side.darkened(0.45), 2 if now else 1, 3, 10, 0.92)
		sb.shadow_size = 0
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_color_override("font_color", side.lightened(0.2) if now else side)
	else:
		var small: bool = "mini" in cls or "icon" in cls or e.attrs.get("id", "") in ["bSquad", "bTitle", "bSet", "bMap", "bRoster", "bPack", "bJournal"]
		b.add_theme_font_size_override("font_size", 21 if small else 25)
		if "primary" in cls.split(" "):
			var sb2 := UI.box(Color("#4a361e"), UI.BRASS, 2, 3, 18, 1.0)
			sb2.shadow_size = 0
			b.add_theme_stylebox_override("normal", sb2)
			b.add_theme_color_override("font_color", Color("#fff3da"))
		if "danger" in cls or "warn" in cls:
			b.add_theme_color_override("font_color", UI.BAD)
		if "on" in cls.split(" ") or "sel" in cls.split(" ") or e.attrs.get("aria-pressed", "") == "true":
			var sb3 := UI.box(Color("#3a2c1c"), UI.BRASS, 2, 3, 16, 1.0)
			sb3.shadow_size = 0
			b.add_theme_stylebox_override("normal", sb3)
	if e.attrs.get("id", "") == "bSet":
		b.text = "Settings"
	b.pressed.connect(func(): st.click(e))
	b.mouse_entered.connect(func():
		if not b.disabled:
			Sfx.play("click", -22.0, 1.6))
	return b

func _order(e, holder: Control) -> void:
	for c in e.children:
		if c.is_text() or _skip(c):
			continue
		var cls: String = c.attrs.get("class", "")
		if "rnd" in cls.split(" "):
			# the turn of the round: a small brass marker of its own, so it reads against the board behind the bar
			var l := UI.label(_ws(dom.text_of(c)).strip_edges().capitalize() + "  ›", 20, UI.BRASS, "sc")
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var pc := PanelContainer.new()
			var sb := UI.box(Color("#120d08"), UI.BRASS_DIM, 0, 3, 8, 0.72)
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			sb.shadow_size = 0
			pc.add_theme_stylebox_override("panel", sb)
			pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pc.add_child(l)
			holder.add_child(pc)
			continue
		var b := _button(c, {}) as Button
		# the chip's bar is its health: carried over as a thin line under the name
		var bar = dom.query(c, "i", false)
		if bar != null and bar.style != null:
			var w := str(bar.style.d.get("width", "100%")).trim_suffix("%")
			var pct := clampf(float(w) / 100.0, 0, 1)
			var hp := ColorRect.new()
			hp.color = Color(0.62, 0.83, 0.66) if pct > 0.5 else (Color(0.9, 0.7, 0.35) if pct > 0.25 else Color(0.9, 0.45, 0.38))
			hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(hp)
			hp.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			hp.anchor_right = pct
			hp.offset_left = 3
			hp.offset_right = -3
			hp.offset_top = -5
			hp.offset_bottom = -2
		holder.add_child(b)

func _log(e, box: VBoxContainer) -> void:
	var lines: Array = []
	for c in e.children:
		if c.is_text() or _skip(c):
			continue
		lines.append(c)
	# the story writes the newest line first: show the five newest, the newest brightest
	for i in range(mini(5, lines.size())):
		var c2 := {"size": 21, "col": UI.INK if i == 0 else UI.DIM, "font": "sans"}
		box.add_child(_rich(_bb_children(lines[i]).strip_edges(), c2))

# ---------------------------------------------------------------- text

func _style_of(e, ctx: Dictionary) -> Dictionary:
	var c := ctx.duplicate()
	if e == null or e.is_text():
		return c
	var cls: String = " " + str(e.attrs.get("class", "")) + " "
	var id: String = e.attrs.get("id", "")
	match e.tag:
		"h1":
			c["size"] = 46
			c["col"] = UI.BRASS
		"h2":
			c["size"] = 38
			c["col"] = UI.BRASS
		"h3", "h4":
			c["size"] = 30
			c["col"] = UI.BRASS
			c["font"] = "sc"
		"h5", "h6":
			c["size"] = 22
			c["col"] = UI.BRASS
			c["font"] = "sc"
		"li":
			c["bullet"] = true
	if " loc " in cls or " title " in cls or " ttl " in cls:
		c["size"] = 40 if not compact_main else 34
		c["col"] = UI.BRASS
	if " kick " in cls:
		c["size"] = 19
		c["col"] = UI.DIM
		c["font"] = "sc"
	if " sub " in cls or " warren " in cls:
		c["size"] = 21
		c["col"] = UI.DIM
		c["font"] = "sans"
	if " sp " in cls or " who " in cls or " speaker " in cls:
		c["size"] = 26
		c["col"] = UI.BRASS
		c["font"] = "sc"
	if " note " in cls or " hint " in cls or " bhint " in cls or " small " in cls or " cap " in cls:
		c["size"] = 21
		c["col"] = UI.DIM
		c["font"] = "fell_i"
	if " stat " in cls or " tag " in cls:
		c["size"] = 20
		c["col"] = UI.DIM
		c["font"] = "sans"
	if " good " in cls:
		c["col"] = UI.GOOD
	if " bad " in cls or " warn " in cls:
		c["col"] = UI.BAD
	if " big " in cls or " chap " in cls or " chtitle " in cls:
		c["size"] = 48
		c["col"] = UI.BRASS
	if id == "bRound":
		c["col"] = UI.BRASS
		c["font"] = "sc"
	return c

func _rich(bb: String, ctx: Dictionary) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var size: int = ctx.get("size", 26)
	var fnt: String = ctx.get("font", "fell")
	r.add_theme_font_override("normal_font", UI.font(fnt))
	r.add_theme_font_override("italics_font", UI.font("fell_i"))
	r.add_theme_font_override("bold_font", UI.font("sans_b") if fnt == "sans" else UI.font("sc"))
	for k in ["normal_font_size", "italics_font_size", "bold_font_size"]:
		r.add_theme_font_size_override(k, size)
	r.add_theme_color_override("default_color", ctx.get("col", UI.INK))
	r.add_theme_constant_override("line_separation", 4)
	if ctx.get("bullet", false):
		bb = "•  " + bb
	r.text = bb
	return r

func _bb_children(e) -> String:
	var s := ""
	var prev_el := false
	for c in e.children:
		var piece := _bb(c)
		if piece == "":
			continue
		# two spans side by side with nothing between (a quest and a purse, set apart by the browser's CSS)
		if prev_el and not c.is_text() and c.tag == "span" and s != "" and not s.ends_with(" ") and not piece.begins_with(" "):
			s += "   ·   "
		s += piece
		prev_el = not c.is_text() and c.tag in ["span", "b", "strong"]
	return s

## a button's words: its parts (the odds, the name, the reason) set apart as the browser lays them out
func _btn_text(e) -> String:
	var parts: Array = []
	var cur := ""
	for c in e.children:
		if c.is_text():
			cur += _ws(c.text)
			continue
		if _skip(c):
			continue
		var t := _ws(dom.text_of(c))
		if t.strip_edges() == "":
			continue
		if c.tag in ["span", "small", "div", "p"] or (c.tag == "b" and cur.strip_edges() != "" and not cur.ends_with(" ")):
			if cur.strip_edges() != "":
				parts.append(cur.strip_edges())
			cur = ""
			parts.append(t.strip_edges())
		else:
			cur += t
	if cur.strip_edges() != "":
		parts.append(cur.strip_edges())
	var out := ""
	for i in parts.size():
		var pc: String = parts[i]
		if i > 0:
			out += "   " if pc.begins_with(",") or pc.begins_with(".") else "  ·  "
		out += pc
	return out

func _bb(e) -> String:
	if e.is_text():
		return _esc(_ws(e.text))
	if _skip(e):
		return ""
	var inner := _bb_children(e)
	var cls: String = " " + str(e.attrs.get("class", "")) + " "
	match e.tag:
		"br":
			return "\n"
		"b", "strong":
			return "[b]" + inner + "[/b]"
		"em", "i", "cite", "var":
			return "[i]" + inner + "[/i]"
		"small":
			return "[font_size=20][color=#a89c88]" + inner + "[/color][/font_size]"
		"kbd", "code":
			return "[color=#c9973f]" + inner + "[/color]"
		"q":
			return "“" + inner + "”"
	if " good " in cls:
		return "[color=#9fd3a8]" + inner + "[/color]"
	if " bad " in cls or " hurt " in cls or " warn " in cls:
		return "[color=#e08a7a]" + inner + "[/color]"
	if " note " in cls or " dim " in cls or " hint " in cls:
		return "[color=#a89c88][i]" + inner + "[/i][/color]"
	if " trick " in cls or " magic " in cls or " violet " in cls:
		return "[color=#a08de0]" + inner + "[/color]"
	if " gold " in cls or " brass " in cls or " sp " in cls or " name " in cls:
		return "[color=#c9973f]" + inner + "[/color]"
	return inner

func _ws(t: String) -> String:
	var out := t.replace("\n", " ").replace("\t", " ")
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out

func _esc(t: String) -> String:
	return t.replace("[", "[lb]")
