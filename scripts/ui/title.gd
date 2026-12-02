class_name Title
extends Control
## The front of the book: the camp at night behind it, and New game, Continue, Load, Settings, Credits.

signal start_new(sgt_name: String, diff: String)
signal load_slot(slot: String)
signal start_watch(chapter: int, diff: String)

var _menu: VBoxContainer
var _panel: PanelContainer
var _body: VBoxContainer
var _status: Label
var saves_fn := Callable()     # the story's own saves, when it keeps them
var drop_fn := Callable()

func _saves() -> Array:
	if saves_fn.is_valid():
		return saves_fn.call()
	return Game.list_saves()

static func where_of(s: Dictionary) -> String:
	if s.has("ch"):
		var ch := int(s.get("ch", 0))
		var w := "Prologue" if ch == 0 else "Chapter %d" % ch
		if bool(s.get("done", false)):
			w = "finished"
		elif str(s.get("where", "")) != "":
			w += " · " + str(s["where"])
		return w
	return "Book One · Prologue"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.025, 0.02, 0.92))
	g.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0.75, 0)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var left := VBoxContainer.new()
	left.position = Vector2(120, 150)
	left.custom_minimum_size = Vector2(640, 0)
	left.add_theme_constant_override("separation", 6)
	add_child(left)
	left.add_child(UI.label("A Malazan soldier's story", 26, UI.DIM, "fell_i"))
	left.add_child(UI.label("From the Ranks", 96, UI.BRASS, "sc"))
	left.add_child(UI.label("Book One · Ashes of the Pale", 34, UI.INK, "sc"))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 50)
	left.add_child(gap)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 12)
	_menu.custom_minimum_size = Vector2(420, 0)
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_menu)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -20
	_panel.offset_right = 780
	_panel.offset_top = -380
	_panel.offset_bottom = 380
	_panel.visible = false
	add_child(_panel)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(sc)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 14)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_body)
	_status = UI.label("", 20, UI.DIM, "sans")
	_status.anchor_left = 1.0
	_status.anchor_right = 1.0
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = -1100
	_status.offset_right = -30
	_status.offset_top = -46
	_status.offset_bottom = -16
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_status)
	var fan := UI.label("A fan project, set in the world of Steven Erikson and Ian C. Esslemont's Malazan Book of the Fallen.", 18, Color(UI.DIM, 0.8), "sans")
	fan.anchor_top = 1.0
	fan.anchor_bottom = 1.0
	fan.offset_left = 30
	fan.offset_top = -46
	fan.offset_right = 1200
	fan.offset_bottom = -16
	add_child(fan)
	Updater.status_changed.connect(_on_status)
	_on_status(Updater.status)
	_build_menu()

func _on_status(t: String) -> void:
	_status.text = ("Version %s" % Game.VERSION) + ("   ·   " + t if t != "" else "")

func _build_menu() -> void:
	for c in _menu.get_children():
		c.queue_free()
	var saves := _saves()
	if saves.size() > 0:
		var s: Dictionary = saves[0]
		_menu.add_child(UI.button("Continue  ·  Sergeant %s" % str(s.get("name", "")), func(): load_slot.emit(str(s.get("slot", s.get("id", "")))), 30))
	_menu.add_child(UI.button("New game", _new_game, 30))
	if saves.size() > 0:
		_menu.add_child(UI.button("Load", _load, 30))
	_menu.add_child(UI.button("Watch the AI play", _watch, 30))
	_menu.add_child(UI.button("Settings", _settings, 30))
	_menu.add_child(UI.button("Credits", _credits, 30))
	_menu.add_child(UI.button("Quit", func(): get_tree().quit(), 30))
	for b in _menu.get_children():
		(b as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT

func _open(title: String) -> void:
	for c in _body.get_children():
		c.queue_free()
	_panel.visible = true
	_body.add_child(UI.label(title, 40, UI.BRASS, "sc"))

func _close() -> void:
	_panel.visible = false
	_build_menu()

# ---------------------------------------------------------------- new game

var _name_edit: LineEdit
var _diff := "soldier"
var _diff_box: VBoxContainer

func _new_game() -> void:
	_open("A new sergeant")
	_diff = "soldier"
	var t := UI.label("The night Pale fell, the Fourth squad of the Second Army's Ninth company drew grave detail. You are their sergeant.", 24, UI.INK, "fell")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(720, 0)
	_body.add_child(t)
	_body.add_child(UI.label("Your name", 22, UI.DIM, "sans_b"))
	_name_edit = LineEdit.new()
	_name_edit.text = "Hask"
	_name_edit.max_length = 18
	_name_edit.custom_minimum_size = Vector2(420, 0)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_body.add_child(_name_edit)
	_body.add_child(UI.label("How hard", 22, UI.DIM, "sans_b"))
	_diff_box = VBoxContainer.new()
	_diff_box.add_theme_constant_override("separation", 8)
	_body.add_child(_diff_box)
	_draw_diffs()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(UI.button("Begin", _begin, 30))
	row.add_child(UI.button("Back", _close, 26))
	_body.add_child(row)
	_name_edit.grab_focus()

func _draw_diffs() -> void:
	for c in _diff_box.get_children():
		c.queue_free()
	for k in DB.DIFFS:
		var d: Dictionary = DB.DIFFS[k]
		var b := UI.button(("●  " if k == _diff else "○  ") + str(d["name"]) + "  ·  " + str(d["desc"]), _pick_diff.bind(k), 22)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if k == _diff:
			b.add_theme_color_override("font_color", Color("#f0d9a8"))
		_diff_box.add_child(b)

func _pick_diff(k: String) -> void:
	_diff = k
	_draw_diffs()

func _begin() -> void:
	start_new.emit(_name_edit.text.strip_edges(), _diff)

# ---------------------------------------------------------------- watch

const WATCH_FROM := ["Prologue", "Chapter One", "Chapter Two", "Chapter Three", "Chapter Four", "Chapter Five", "Chapter Six", "Chapter Seven"]
var _watch_ch := 0
var _watch_box: VBoxContainer

func _watch() -> void:
	_open("Watch the AI play")
	_diff = "story"
	var t := UI.label("Sit back while the AI plays Book One as Sergeant Hask: it reads, chooses, walks and fights on its own. Pause or change its pace at any time, or take over and carry on yourself. Watching never touches your saves.\n\nOn the harder settings it plays its squad's abilities as you would, and if it loses the same fight twice it carries on on Story, so it always reaches the end.", 24, UI.INK, "fell")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(720, 0)
	_body.add_child(t)
	_body.add_child(UI.label("Start from", 22, UI.DIM, "sans_b"))
	_watch_box = VBoxContainer.new()
	_watch_box.add_theme_constant_override("separation", 6)
	_body.add_child(_watch_box)
	_draw_watch()
	_body.add_child(UI.label("How hard", 22, UI.DIM, "sans_b"))
	_diff_box = VBoxContainer.new()
	_diff_box.add_theme_constant_override("separation", 8)
	_body.add_child(_diff_box)
	_draw_diffs()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(UI.button("Start watching", func(): start_watch.emit(_watch_ch, _diff), 30))
	row.add_child(UI.button("Back", _close, 26))
	_body.add_child(row)

func _draw_watch() -> void:
	for c in _watch_box.get_children():
		c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_watch_box.add_child(grid)
	for i in WATCH_FROM.size():
		var b := UI.button(("●  " if i == _watch_ch else "○  ") + str(WATCH_FROM[i]), func(): _watch_ch = i; _draw_watch(), 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if i == _watch_ch:
			b.add_theme_color_override("font_color", Color("#f0d9a8"))
		grid.add_child(b)

# ---------------------------------------------------------------- load

func _load() -> void:
	_open("Load a game")
	for s in _saves():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var where := where_of(s)
		var when := str(s.get("saved", "")).replace("T", " ").left(16)
		if s.has("upd") and float(s.get("upd", 0)) > 0:
			when = Time.get_datetime_string_from_unix_time(int(float(s["upd"]) / 1000.0) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60, true).left(16)
		var b := UI.button("Sergeant %s  ·  %s  ·  level %d  ·  %s" % [str(s.get("name", "")), where, int(s.get("lvl", 1)), when],
			func(): load_slot.emit(str(s.get("slot", s.get("id", "")))), 22)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		row.add_child(UI.button("Delete", _delete.bind(str(s.get("slot", s.get("id", "")))), 20))
		_body.add_child(row)
	_body.add_child(UI.button("Back", _close, 26))

func _delete(slot: String) -> void:
	if drop_fn.is_valid():
		drop_fn.call(slot)
	else:
		Game.delete_slot(slot)
	if _saves().is_empty():
		_close()
	else:
		_load()

# ---------------------------------------------------------------- settings

func _settings() -> void:
	_open("Settings")
	_slider("Volume", "master")
	_slider("Music", "music")
	_check("Fullscreen", "fullscreen")
	_check("Screen shake in fights", "shake")
	_check("Update automatically", "auto_update")
	if Updater.state == "available":
		_body.add_child(UI.button("Update now", func(): Updater.download(), 24))
	_body.add_child(UI.button("Back", _close, 26))

func _slider(text: String, key: String) -> void:
	var row := HBoxContainer.new()
	var l := UI.label(text, 24)
	l.custom_minimum_size = Vector2(300, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 1
	s.step = 0.05
	s.value = float(Game.settings[key])
	s.custom_minimum_size = Vector2(360, 30)
	s.value_changed.connect(_set_vol.bind(key))
	row.add_child(s)
	_body.add_child(row)

func _set_vol(v: float, key: String) -> void:
	Game.settings[key] = v
	Sfx.apply_volumes()
	Game.save_settings()

func _check(text: String, key: String) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = bool(Game.settings[key])
	c.toggled.connect(_set_flag.bind(key))
	_body.add_child(c)

func _set_flag(on: bool, key: String) -> void:
	Game.settings[key] = on
	Game.save_settings()
	if key == "fullscreen":
		Game.apply_window()

# ---------------------------------------------------------------- credits

func _credits() -> void:
	_open("Credits")
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size = Vector2(720, 0)
	t.text = FileAccess.get_file_as_string("res://CREDITS.md").replace("# ", "").replace("## ", "") if FileAccess.file_exists("res://CREDITS.md") else ""
	t.add_theme_font_size_override("normal_font_size", 22)
	_body.add_child(t)
	_body.add_child(UI.button("Back", _close, 26))
