extends Node
## The running game: the title, then Book One as the original story code tells it. The story keeps its own state and
## its own page; this draws that page over a 3D world built from the story's maps: the places the squad walks, the
## boards they fight on, and an orbit of the last place for the scenes in between.

const WALK_KEYS := {KEY_W: Vector2i(0, -1), KEY_UP: Vector2i(0, -1), KEY_S: Vector2i(0, 1), KEY_DOWN: Vector2i(0, 1),
	KEY_A: Vector2i(-1, 0), KEY_LEFT: Vector2i(-1, 0), KEY_D: Vector2i(1, 0), KEY_RIGHT: Vector2i(1, 0)}
const SOUND := {"click": "click", "coin": "coin", "step": "step", "shadow": "shadow", "shuffle": "card", "heal": "heal", "flip": "card",
	"up": "level", "hurt": "hit", "burner": "burner", "sword": "clash", "growl": "shadow", "slam": "hit", "sharper": "sharper", "open": "card",
	"close": "card", "bow": "bolt", "smoker": "fire", "reveal": "magic", "ice": "magic", "dice": "dice", "win": "level", "trick": "card",
	"pick": "click", "mortal": "rumble", "miss": "miss", "magic": "magic", "lose": "fall", "house": "bell", "death": "fall", "cusser": "cusser",
	"choice": "click", "chapter": "bell"}

var st: StoryHost
var page: Page
var world: TileWorld
var camp: Camp
var layer: CanvasLayer
var ui: Control
var title: Title
var fade: ColorRect
var flash: ColorRect
var pause: PanelContainer
var loading: Label
var ap: AutoPlay

var mode := "boot"          # boot, title, story
var world_key := ""
var _area := {}
var _area_gen := -1
var _area_t := 0.0
var _ways: Node3D
var _hl: Node3D
var _hl_sig := ""
var _fx: Node3D
var _anim_seen := {}
var _units := {}            # key -> last unit dict
var _view := ""
var _auto_t := 0.0
var _shot_t := 2.0
var _shot_n := 0
var _run_t := 0.0
var _last_hover := Vector2i(-1, -1)
var _walk_held := 0.0
var _board_off := 0.0

func _ready() -> void:
	camp = Camp.new()
	add_child(camp)
	layer = CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UI.theme()
	layer.add_child(ui)
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 1, 1, 0)
	ui.add_child(flash)
	fade = ColorRect.new()
	fade.color = Color(0.02, 0.016, 0.014, 1)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	loading = UI.label("From the Ranks", 40, UI.BRASS, "sc")
	loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ui.add_child(loading)
	camp.title_mode = true
	camp.set_active(false)
	camp.cam.make_current()
	_env(camp.env)
	Sfx.music("title")
	Sfx.ambience("wind")
	_boot.call_deferred()

func _boot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	st = StoryHost.new()
	print("story loaded in ", st.load_ms, " ms")
	st.sound.connect(_on_sound)
	st.music.connect(_on_music)
	st.fx.connect(_on_fx)
	st.to_title.connect(_to_title, CONNECT_DEFERRED)
	ap = AutoPlay.new(st, 7)
	world = TileWorld.new(st)
	add_child(world)
	world.visible = false
	world.clicked_tile.connect(_on_tile)
	world.clicked_fig.connect(_on_fig)
	world.hover_tile.connect(_on_hover)
	page = Page.new().setup(st)
	ui.add_child(page)
	page.visible = false
	ui.move_child(flash, -1)
	ui.move_child(fade, -1)
	loading.queue_free()
	if OS.get_environment("FTR_WATCH") != "":
		# a test of the watch mode: start it as the title's button would, photographing it as it goes
		_to_title()
		await get_tree().create_timer(1.5).timeout
		if Game.shots_dir != "":
			title._watch()
			await get_tree().create_timer(0.5).timeout
			await _shot("title")
		_start_watch(int(OS.get_environment("FTR_WATCH")), "story")
		if OS.get_environment("FTR_PACE") != "":
			_watch_pace_i = clampi(int(OS.get_environment("FTR_PACE")), 0, WATCH_PACES.size() - 1)
		return
	if Game.selftest or Game.autoplay or Game.shots_dir != "":
		var ch := int(OS.get_environment("FTR_CH")) if OS.get_environment("FTR_CH") != "" else 0
		if Game.shots_dir != "":
			_to_title()
			await get_tree().create_timer(2.0).timeout
			await _shot("title")
		_new_game("Hask", "soldier")
		if ch > 0:
			st.run("startChapter", [ch])
		return
	_to_title()

func _env(e: Environment) -> void:
	get_viewport().find_world_3d().environment = e

func _fade_in(t := 1.0) -> void:
	fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, t)

# ---------------------------------------------------------------- the title

func _to_title() -> void:
	_end_watch()
	mode = "title"
	Game.mode = "menu"
	_close_pause()
	if page:
		page.visible = false
	if world:
		world.visible = false
	world_key = ""
	if tent_set:
		tent_set.set_active(false)
	camp.visible = true
	camp.cam.make_current()
	_env(camp.env)
	Sfx.music("title")
	Sfx.ambience("wind")
	if title:
		title.queue_free()
	title = Title.new()
	title.saves_fn = func(): return st.plain(st.run("__saves")) if st else []
	title.drop_fn = func(id): st.run("__dropSlot", [id])
	ui.add_child(title)
	ui.move_child(flash, -1)
	ui.move_child(fade, -1)
	title.start_new.connect(_new_game)
	title.load_slot.connect(_load_game)
	title.start_watch.connect(_start_watch)
	_fade_in(1.0)

func _new_game(nm: String, diff: String) -> void:
	st.run("__newGame", [nm, diff])
	_enter_story()

func _load_game(slot: String) -> void:
	if st.run("__loadSlot", [slot]):
		_enter_story()

func _enter_story() -> void:
	mode = "story"
	Game.mode = "play"
	if title:
		title.queue_free()
		title = null
	camp.visible = false
	page.visible = true
	world_key = ""
	_view = ""
	page.refresh(true)
	_fade_in(0.8)

# ---------------------------------------------------------------- each frame

var _trace := OS.get_environment("FTR_TRACE") != ""
var _trace_t := 0.0
var _trace_last := ""

func _process(delta: float) -> void:
	if st == null or mode != "story":
		return
	_run_t += delta
	st.tick(delta * 1000.0)
	if mode != "story":
		return
	var v := st.view()
	if _trace:
		_trace_t -= delta
		if _trace_t <= 0.0:
			_trace_t = 5.0
			var sp = st.plain(st.S(), 2)
			var nd := "%s|%s" % [str(sp.get("chapter", "")), str(sp.get("node", ""))] if sp is Dictionary else ""
			if nd != _trace_last:
				_trace_last = nd
				print("TRACE t=%d %s %s" % [int(_run_t), v, nd])
	if v != _view:
		_view = v
		page.compact_main = v in ["explore", "battle"]
		page.refresh(true)
	match v:
		"explore":
			_hide_sets()
			_sync_explore(delta)
		"battle":
			_hide_sets()
			_sync_battle(delta)
		"title":
			return
		_:
			_sync_scene(delta)
	page.refresh()
	_hand_hud_sync()
	if OS.get_environment("FTR_TAKEBACK") != "":
		# a test of taking the squad from the AI and handing it back
		var tb := float(OS.get_environment("FTR_TAKEBACK"))
		if Game.spectate and not has_meta("tb1") and _run_t > tb:
			set_meta("tb1", true)
			_watch_take_over()
			print("TAKEBACK: took over, hud=", _hand_hud != null)
		elif _took_over and not has_meta("tb2") and _run_t > tb + 6.0:
			set_meta("tb2", true)
			_shot("handback")
		elif _took_over and has_meta("tb2") and not has_meta("tb3") and _run_t > tb + 8.0:
			set_meta("tb3", true)
			_watch_hand_back()
			print("TAKEBACK: handed back, spectate=", Game.spectate, " hud=", _watch_hud != null)
	if Game.spectate:
		_watch(delta, v)
		if Game.shots_dir != "":
			_shot_t -= delta
			if _shot_t <= 0.0:
				_shot_t = float(OS.get_environment("FTR_EVERY")) if OS.get_environment("FTR_EVERY") != "" else 3.0
				_shot(v)
			if _shot_n >= (int(OS.get_environment("FTR_SHOTS")) if OS.get_environment("FTR_SHOTS") != "" else 24):
				get_tree().quit(0)
	elif Game.autoplay or Game.selftest or Game.shots_dir != "":
		_autoplay(delta, v)
	elif v == "explore":
		_held_walk(delta)

# ---------------------------------------------------------------- the places

func _decor_for(a: Dictionary) -> String:
	var d := str(a.get("decor", ""))
	if d == "lakefront" and str(a.get("sub", "")).begins_with("Dawn"):
		return "lakefront_dawn"
	if str(a.get("id", "")) == "quorl_hill":
		return "quorl_hill"
	if d == "" or not TileWorld.DECOR.has(d):
		var id := str(a.get("id", ""))
		if id.begins_with("pale"):
			return "pale" if not bool(a.get("dark", false)) else "camp_night"
		if id.contains("roof"):
			return "roof_night"
		if id.contains("hill") or id.contains("barrow") or id.contains("ridge"):
			return "hills"
		if id.contains("daru") or id.contains("gadrobi") or id.contains("worry"):
			return "city_night"
		return "plain"
	return d

func _ambience(decor: String) -> void:
	var t: String = TileWorld.DECOR.get(decor, {}).get("time", "day")
	if decor == "tunnel":
		Sfx.ambience("tunnel")
	elif decor == "dark" or t == "under":
		Sfx.ambience("dark")
	elif decor.begins_with("city") or decor.begins_with("estate") or decor.begins_with("lakefront") or decor.begins_with("roof"):
		Sfx.ambience("tent")
	else:
		Sfx.ambience("wind")

func _get_area() -> Dictionary:
	var a = st.plain(st.run("__area"), 5)
	return a if a is Dictionary else {}

func _build_area(a: Dictionary, over := "") -> void:
	var decor := over if over != "" else _decor_for(a)
	world.build(a.get("map", []), decor, str(a.get("id", "")), bool(a.get("dark", false)))
	world.visible = true
	world.orbit = false
	world.cam_pitch = 0.95
	world.cam_dist = 16.0
	world.cam_yaw = 0.0
	world.cam.make_current()
	_env(world.env)
	_ambience(decor)
	_ways = Node3D.new()
	world.add_child(_ways)
	_hl = null
	_fx = null
	var p = st.plain(st.run("__pos"))
	if p is Dictionary:
		var at := world.tile_pos(_num(p["x"]), _num(p["y"]))
		var sgt := world.add_fig("p", "sgt", _sgt_name(), at)
		world.cam_focus = at
		sgt.set_meta("noclick", true)
		# underground or after dark the squad carries its own lantern, so the walk never goes black
		var tm := str(world.look.get("time", ""))
		if tm in ["under", "dark", "night"]:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.74, 0.45)
			lamp.light_energy = 2.4 if tm != "night" else 1.4
			lamp.omni_range = 10.0
			lamp.omni_attenuation = 0.8
			lamp.shadow_enabled = false
			lamp.position = Vector3(0.4, 2.3, 0.6)
			sgt.add_child(lamp)
		var trail: Array = p.get("trail", [])
		var i := 0
		for m in p.get("mates", []):
			var t = trail[i] if i < trail.size() else {"x": p["x"], "y": p["y"]}
			var f := world.add_fig("m:" + str(m), str(m), "", world.tile_pos(_num(t["x"]), _num(t["y"])))
			f.set_meta("noclick", true)
			i += 1
	for n in a.get("npcs", []):
		var f2 := world.add_fig("n:" + str(n["i"]), str(n.get("kind", "")), str(n.get("name", "")), world.tile_pos(_num(n["x"]), _num(n["y"])))
		f2.visible = bool(n.get("show", true))
		f2.face(world.tile_pos(_num(n["x"]), _num(n["y"]) + 1.0))
	for fk in a.get("folk", []):
		var f3 := world.add_fig("f:" + str(fk["i"]), str(fk.get("kind", "")), "", world.tile_pos(_num(fk["x"]), _num(fk["y"])))
		f3.rotation.y = randf() * TAU
	_draw_ways(a)
	world.cam_place(10.0)

## a scene's own set: the map, its look, and the squad standing together in it
func _build_set(set_: Dictionary) -> void:
	var decor: String = set_["decor"]
	world.build(set_["map"], decor, "set", false)
	world.visible = true
	world.cam.make_current()
	_env(world.env)
	_ambience(decor)
	_ways = Node3D.new()
	world.add_child(_ways)
	_hl = null
	_fx = null
	var at0: Array = set_["at"]
	var at := world.tile_pos(at0[0], at0[1])
	var sgt := world.add_fig("p", "sgt", _sgt_name(), at)
	sgt.set_meta("noclick", true)
	# the squad's own lantern, so the faces in the middle of the room are never lost in the dark
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.74, 0.45)
	lamp.light_energy = 1.8
	lamp.omni_range = 9.0
	lamp.omni_attenuation = 0.8
	lamp.position = Vector3(0.4, 2.4, 0.6)
	sgt.add_child(lamp)
	var p = st.plain(st.run("__pos"))
	var mates: Array = p.get("mates", []) if p is Dictionary else []
	var spots := [Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1), Vector2(0, -1), Vector2(-1, -1), Vector2(2, 1), Vector2(-2, 0),
		Vector2(-1, 0), Vector2(0, 1), Vector2(1, -1), Vector2(2, 0), Vector2(-2, 1), Vector2(2, -1), Vector2(-2, -1)]
	# the mates stand round the sergeant on open floor, never in a wall or on the furniture
	var k := 0
	for i in mates.size():
		while k < spots.size():
			var sp: Vector2 = spots[k]
			k += 1
			var c := world._cell(int(at0[0] + sp.x), int(at0[1] + sp.y))
			if c != "." and c != ",":
				continue
			var f := world.add_fig("m:" + str(mates[i]), str(mates[i]), "", world.tile_pos(at0[0] + sp.x, at0[1] + sp.y))
			f.set_meta("noclick", true)
			break
	world.cam_focus = Vector3.ZERO
	world.cam_place(10.0)

func _sgt_name() -> String:
	var S = st.S()
	return str(st.I.prop(S, "name")) if S != null else "Sergeant"

## a way out on the far edge of the map can put its name up under the top bar: slide that name down the screen
## until it sits just under the bar, and back up when the camera moves on
func _ways_clear(delta: float) -> void:
	var cam := world.cam
	if cam == null or page == null or page.top_bar == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var bar := page.top_bar.position.y + page.top_bar.size.y if page.top_bar.visible else 0.0
	var f := vs.y / (2.0 * tan(deg_to_rad(cam.fov) / 2.0))
	for c in _ways.get_children():
		if not (c is Label3D):
			continue
		var lb: Label3D = c
		if cam.is_position_behind(lb.global_position):
			continue
		var sp := cam.unproject_position(lb.global_position)
		var y0 := sp.y
		# a name far above the screen stays there: only one just under or behind the bar slides down
		var need := maxf(bar + 34.0 - y0, 0.0) if y0 > bar - 240.0 else 0.0
		lb.offset.y = lerpf(lb.offset.y, -need / (lb.pixel_size * f), clampf(delta * 8.0, 0.0, 1.0))
		# and one cut off at the side of the screen slides in until the whole name shows
		var half := ThemeDB.fallback_font.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.font_size).x * lb.pixel_size * f * 0.5 + 18.0
		var dx := 0.0
		var right := vs.x
		# the story panel on the right cuts a name off the same way: one just caught by its edge slides out from under it
		if page.sheet != null and page.sheet.visible:
			var sx := page.sheet.position.x
			var sy0 := page.sheet.position.y
			var sy1 := sy0 + page.sheet.size.y
			if sp.y > sy0 - 20.0 and sp.y < sy1 + 20.0 and sp.x + half > sx and sp.x - half < sx + 160.0:
				right = sx - 6.0
		if sp.x > -260.0 and sp.x < vs.x + 260.0:
			dx = clampf(sp.x, half, maxf(right - half, half)) - sp.x
		lb.offset.x = lerpf(lb.offset.x, dx / (lb.pixel_size * f), clampf(delta * 8.0, 0.0, 1.0))

func _draw_ways(a: Dictionary) -> void:
	for c in _ways.get_children():
		c.queue_free()
	var done := {}
	for w in a.get("ways", []):
		var k := str(w.get("node", ""))
		if done.has(k):
			continue
		done[k] = true
		var p := world.tile_pos(_num(w["x"]), _num(w["y"]))
		var lead := bool(w.get("lead", false))
		var lb := Label3D.new()
		lb.text = str(w.get("label", ""))
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = true
		lb.pixel_size = 0.0011
		lb.font_size = 26
		lb.outline_size = 8
		lb.modulate = Color("#f0c878") if lead else Color("#d8c8a8")
		lb.position = p + Vector3(0, 2.2, 0)
		_ways.add_child(lb)
		var l := OmniLight3D.new()
		l.light_color = Color("#e8b060")
		l.light_energy = 1.2 if lead else 0.6
		l.omni_range = 3.0
		l.position = p + Vector3(0, 1.0, 0)
		_ways.add_child(l)
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.06
		cm.height = 1.6
		m.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#c9973f")
		mat.emission_enabled = true
		mat.emission = Color("#e8b060")
		mat.emission_energy_multiplier = 1.5
		m.material_override = mat
		m.position = p + Vector3(0, 0.8, 0)
		_ways.add_child(m)

func _sync_explore(delta: float) -> void:
	_area_t -= delta
	if _area_t <= 0.0 or st.dom.gen != _area_gen or world_key == "":
		_area_t = 0.5
		_area_gen = st.dom.gen
		_area = _get_area()
	if _area.is_empty():
		return
	var key := "area:" + str(_area.get("id", "")) + ":" + str(_area.get("decor", "")) + ":" + str(_area.get("map", []).hash())
	if key != world_key:
		world_key = key
		_build_area(_area)
	world.orbit = false
	_ways_clear(delta)
	var p = st.plain(st.run("__pos"))
	if not (p is Dictionary):
		return
	var sp := 7.5
	var sgt: Node3D = world.figs.get("p")
	var target := world.tile_pos(_num(p["x"]), _num(p["y"]))
	if sgt:
		_glide(sgt, target, sp, delta)
		world.cam_focus = world.cam_focus.lerp(sgt.position, clampf(delta * 4.0, 0, 1))
	var trail: Array = p.get("trail", [])
	var i := 0
	for m in p.get("mates", []):
		var k := "m:" + str(m)
		var f: Node3D = world.figs.get(k)
		if f == null:
			f = world.add_fig(k, str(m), "", target)
			f.set_meta("noclick", true)
		var t = trail[mini(i, trail.size() - 1)] if trail.size() else p
		var goal := world.tile_pos(_num(t["x"]), _num(t["y"])) + Vector3(0.35 * ((i % 2) * 2 - 1), 0, 0.2)
		_glide(f, goal, sp, delta)
		i += 1
	for n in _area.get("npcs", []):
		var f2: Node3D = world.figs.get("n:" + str(n["i"]))
		if f2 == null:
			continue
		f2.visible = bool(n.get("show", true))
		var goal2 := world.tile_pos(_num(n["x"]), _num(n["y"]))
		if f2.position.distance_to(goal2) > 0.05:
			_glide(f2, goal2, 4.0, delta)
		elif sgt and sgt.position.distance_to(f2.position) < 5.0 and not bool(n.get("still", false)):
			_turn_to(f2, sgt.position, delta)
		_mark(f2, bool(n.get("fresh", false)) and f2.visible)

## move a figure toward a point at a walking pace, turning to where it goes
func _glide(f: Node3D, goal: Vector3, sp: float, delta: float) -> void:
	var d := goal - f.position
	d.y = 0
	var dist := d.length()
	if dist > 0.03:
		if dist > 6.0:
			f.position = goal
		else:
			f.position = f.position.move_toward(goal, sp * delta * (1.0 + maxf(0.0, dist - 2.0)))
			_turn_to(f, goal, delta)
		f.set("moving", true)
		f.set("speed", sp)
	else:
		f.set("moving", false)

func _turn_to(f: Node3D, p: Vector3, delta: float) -> void:
	var d := p - f.position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	f.rotation.y = lerp_angle(f.rotation.y, atan2(d.x, d.z), clampf(delta * 10.0, 0, 1))

## the gold mark over somebody with something new to say
func _mark(f: Node3D, on: bool) -> void:
	var m: Label3D = f.get_node_or_null("fresh")
	if on and m == null:
		m = Label3D.new()
		m.name = "fresh"
		m.text = "!"
		m.font_size = 96
		m.outline_size = 16
		m.modulate = Color("#f0c060")
		m.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = true
		m.pixel_size = 0.006
		m.position = Vector3(0, 2.9, 0)
		f.add_child(m)
	if m:
		m.visible = on
		if on:
			m.position.y = 2.9 + sin(_run_t * 3.0) * 0.12

func _held_walk(delta: float) -> void:
	_walk_held = maxf(0.0, _walk_held - delta)
	if pause and pause.visible:
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		return
	var v := Vector2.ZERO
	for k in WALK_KEYS:
		if Input.is_physical_key_pressed(k):
			v += Vector2(WALK_KEYS[k])
	if v == Vector2.ZERO or _walk_held > 0.0:
		return
	var sgt: Node3D = world.figs.get("p")
	var p = st.plain(st.run("__pos"))
	if sgt == null or not (p is Dictionary) or bool(p.get("walking")) or bool(p.get("sheet")):
		return
	if sgt.position.distance_to(world.tile_pos(_num(p["x"]), _num(p["y"]))) > 0.9:
		return
	# the keys walk in the camera's frame: up is away from the camera
	var b := world.cam.global_transform.basis
	var fwd := Vector2(-b.z.x, -b.z.z).normalized()
	var right := Vector2(b.x.x, b.x.z).normalized()
	var w := fwd * -v.y + right * v.x
	var ang := snappedf(w.angle(), PI / 4.0)
	var dx := int(round(cos(ang)))
	var dy := int(round(sin(ang)))
	st.run("__walkDir", [dx, dy])
	if _still(p) and dx != 0 and dy != 0:
		st.run("__walkDir", [dx, 0])
		if _still(p):
			st.run("__walkDir", [0, dy])
	_walk_held = 0.05

func _still(p: Dictionary) -> bool:
	var q = st.plain(st.run("__pos"))
	return q is Dictionary and int(q["x"]) == int(p["x"]) and int(q["y"]) == int(p["y"]) and not bool(q.get("walking"))

func _on_tile(x: int, y: int) -> void:
	if mode != "story" or (pause and pause.visible):
		return
	if _view == "explore":
		st.run("__tap", [x, y])
	elif _view == "battle":
		st.run("battleTap", [x, y])

func _on_fig(key: String) -> void:
	if mode != "story" or (pause and pause.visible):
		return
	if _view == "explore":
		var parts := key.split(":")
		if parts.size() < 2:
			return
		var list: Array = _area.get("npcs" if parts[0] == "n" else "folk", [])
		for n in list:
			if str(n["i"]) == parts[1]:
				st.run("__tap", [int(n["x"]), int(n["y"])])
				return
	elif _view == "battle" and _units.has(key):
		st.run("battleTap", [int(_units[key]["x"]), int(_units[key]["y"])])

func _on_hover(x: int, y: int) -> void:
	_last_hover = Vector2i(x, y)

# ---------------------------------------------------------------- the fights

func _sync_battle(delta: float) -> void:
	var bv = st.plain(st.run("__battleView"), 5)
	if not (bv is Dictionary):
		return
	var key := "battle:" + str(bv.get("title", "")) + ":" + str(bv.get("map", []).hash())
	if key != world_key:
		world_key = key
		_build_board(bv)
	elif world.orbit:
		# back from a scene that slowly circled the board: square the camera up again
		_board_cam()
	world.orbit = false
	var seen := {}
	var cur_pos = null
	for u in bv.get("units", []):
		var k := str(u["key"])
		seen[k] = true
		_units[k] = u
		var goal := world.tile_pos(_num(u["x"]), _num(u["y"]))
		var f: Node3D = world.figs.get(k)
		if f == null:
			f = world.add_fig(k, str(u.get("kind", "")), "", goal)
			# a little larger than life on the board, so soldiers read at the fight's distance
			f.scale = Vector3.ONE * 1.25
			if _board_dim and f.has_method("night_lift"):
				f.call("night_lift", 0.2)
			f.face(world.tile_pos(_num(u["x"]), _num(u["y"]) + (1.0 if u.get("side") == "e" else -1.0)))
		_glide(f, goal, 6.0, delta)
		if bool(u.get("fell", false)) or _num(u.get("hp", 1)) <= 0:
			f.call("set_down", true)
		f.call("set_ring", bool(u.get("cur", false)), Color("#f0c060") if u.get("side") == "p" else Color("#e06050"))
		if bool(u.get("cur", false)):
			cur_pos = goal
		_unit_label(f, u)
	for k in world.figs.keys():
		if str(k).begins_with("u") and not seen.has(k):
			world.drop_fig(k)
			_units.erase(k)
	if cur_pos != null:
		# keep the whole board in view; drift only a little toward whoever is acting
		if _board_settle:
			# the fight opens with the whole board already framed, not a few seconds of the camera pulling back to find it
			_board_settle = false
			for i in 120:
				_fit_board(0.1)
				world.cam_focus = Vector3(cur_pos.x * 0.2, 0, _board_off)
				world.cam_place(10.0)
		_fit_board(delta)
		world.cam_focus = world.cam_focus.lerp(Vector3(cur_pos.x * 0.2, 0, _board_off), clampf(delta * 2.5, 0, 1))
	_declutter_tags(delta)
	var an = bv.get("anim")
	if an is Dictionary and world.figs.has(str(an["key"])):
		var ak := "%s>%s,%s@%s" % [an["key"], an["tx"], an["ty"], bv.get("round", 0)]
		if not _anim_seen.has(ak):
			_anim_seen[ak] = true
			var f2: Node3D = world.figs[str(an["key"])]
			var tp := world.tile_pos(_num(an["tx"]), _num(an["ty"]))
			f2.call("face", tp)
			var kit := Looks.kit(st, str(_units.get(str(an["key"]), {}).get("kind", "")))
			var w := str(kit.get("weapon", "sword"))
			f2.call("act", "shoot" if w == "crossbow" else "cast" if w == "staff" else "thrust" if w == "spear" else "strike")
	_highlights(bv)
	for fx in bv.get("fx", []):
		_spawn_fx(fx)
	for pt in bv.get("parts", []):
		_spawn_parts(pt)

## faint lines between the tiles, so the board reads even when nothing is highlighted
func _grid_lines() -> void:
	# a dark line reads on sunlit ground, a pale one on dusk grass and night stone: draw both, the pale one finer
	for spec in [[Color(0.06, 0.04, 0.02, 0.32), 0.05, 0.03], [Color(1.0, 0.92, 0.74, 0.22), 0.035, 0.07]]:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = spec[0]
		var lw: float = spec[1]
		var ly: float = spec[2]
		var T := TileWorld.T
		var w := world.W * T
		var h := world.H * T
		for i in world.W + 1:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(lw, 0.01, h)
			m.mesh = bm
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = Vector3(-w / 2.0 + i * T, ly, 0)
			world.add_child(m)
		for j in world.H + 1:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, 0.01, lw)
			m.mesh = bm
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = Vector3(0, ly, -h / 2.0 + j * T)
			world.add_child(m)

## keep the whole board, names over the far row included, between the top bars and the turn panel:
## slide the view toward whichever edge is cut off, and pull back when both are
func _fit_board(delta: float) -> void:
	var cam := world.cam
	var vs := get_viewport().get_visible_rect().size
	if cam == null or vs.y <= 0.0:
		return
	var hz := world.H * TileWorld.T / 2.0
	var far_pt := Vector3(0, 3.3, -hz)
	var near_pt := Vector3(0, 0, hz - TileWorld.T * 0.3)
	if cam.is_position_behind(far_pt) or cam.is_position_behind(near_pt):
		return
	var top := cam.unproject_position(far_pt).y / vs.y
	var bot := cam.unproject_position(near_pt).y / vs.y
	# a soldier's name lifted clear of a crowd, or one standing past the far row, can sit higher than the far row's names
	var fs := vs.y / (2.0 * tan(deg_to_rad(cam.fov) / 2.0))
	for key in _units.keys():
		var fig: Node3D = world.figs.get(key)
		if fig == null or not fig.visible:
			continue
		var tag: Node3D = fig.get_node_or_null("tag")
		if tag == null or not tag.visible or cam.is_position_behind(tag.global_position):
			continue
		var lft := 30.0 + float(tag.get_meta("lift", 0.0))
		var ty := cam.unproject_position(tag.global_position).y - lft * 0.00036 * fs - lb_row() * fs * 1.3 / 2.0
		top = minf(top, ty / vs.y)
	# the board's near corners are its widest point on screen
	var wx := world.W * TileWorld.T / 2.0
	var lx := cam.unproject_position(Vector3(-wx, 0, hz)).x / vs.x
	var rx := cam.unproject_position(Vector3(wx, 0, hz)).x / vs.x
	var wide := lx < 0.03 or rx > 0.97
	var roomy := lx > 0.1 and rx < 0.9
	var lo := 0.2
	var hi := 0.82
	# the turn order strip hangs below the top bar: keep the far row's names (lifted clear of each other) below it
	if page != null and page.strip != null and page.strip.visible and page.strip.size.y > 0.0:
		lo = clampf((page.strip.position.y + page.strip.size.y) / vs.y + 0.07, 0.2, 0.32)
	# the turn panel sits over the bottom of the screen: keep the near row's names clear of its top
	if page != null and page.bottom != null and page.bottom.visible and page.bottom.size.y > 0.0:
		hi = clampf(page.bottom.position.y / vs.y - 0.05, 0.62, 0.82)
	var k := clampf(delta, 0.0, 0.1)
	if (top < lo and bot > hi) or wide:
		world.cam_dist = minf(world.cam_dist + 6.0 * k, 46.0)
	elif top < lo:
		_board_off -= 3.0 * k
	elif bot > hi:
		_board_off += 3.0 * k
	elif top > lo + 0.06 and bot < hi - 0.06 and roomy and world.cam_dist > 15.0:
		world.cam_dist = maxf(world.cam_dist - 3.0 * k, 15.0)
	elif (top - lo) - (hi - bot) > 0.08:
		# room above and none below (or the other way): slide the board to the middle of the room, so it can come closer
		_board_off += 1.5 * k
	elif (hi - bot) - (top - lo) > 0.08:
		_board_off -= 1.5 * k
	_board_off = clampf(_board_off, -hz, hz)

## names of soldiers standing close print on top of each other: going from the front of the board back,
## lift any name that would cover one already placed until it sits clear, bar and all
var _tagdbg := OS.get_environment("FTR_TAGDBG") != ""

func _declutter_tags(delta: float) -> void:
	var cam := world.cam
	var vs := get_viewport().get_visible_rect().size
	if cam == null or vs.y <= 0.0:
		return
	# the drawn text runs about a third larger than the font's own measure (outline and glyph padding)
	var f := vs.y / (2.0 * tan(deg_to_rad(cam.fov) / 2.0)) * 1.3
	var items := []
	for key in _units.keys():
		var fig: Node3D = world.figs.get(key)
		if fig == null or not fig.visible:
			continue
		var tag: Node3D = fig.get_node_or_null("tag")
		if tag == null or not tag.visible:
			continue
		var gp := tag.global_position
		if cam.is_position_behind(gp):
			continue
		var lb: Label3D = tag.get_node("name")
		var fnt: Font = lb.font if lb.font else ThemeDB.fallback_font
		var w := fnt.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.font_size).x * lb.pixel_size * f
		# the order tags are placed in must hold still from frame to frame: two soldiers on the same row sit at
		# nearly the same height on screen, and sorting by that alone let them swap who lifts every frame, so the
		# eased tags met halfway, one over the other. Nearest row first, then a fixed order along the row.
		var tl := world.pos_tile(fig.global_position)
		items.append([cam.unproject_position(gp), w, tag, lb, tl.y, tl.x, str(key)])
	items.sort_custom(func(a, b):
		if a[4] != b[4]:
			return a[4] > b[4]
		if a[5] != b[5]:
			return a[5] < b[5]
		return a[6] < b[6])
	var row := lb_row() * f
	# a tag is its name and the bar hung under it: one stacked a bare line above another lost its bar behind the
	# lower name, so tags clear each other by a line and a bar
	var step := row * 1.22
	var placed: Array[Vector3] = []
	for it in items:
		var sp: Vector2 = it[0]
		var hw: float = it[1] / 2.0 + 4.0
		var y := sp.y - 30.0 * 0.00036 * f / 1.3
		var lift := 0
		while lift < 6:
			var hit := false
			for r in placed:
				if absf(r.x - sp.x) < hw + r.z and absf(r.y - (y - lift * step)) < step * 0.95:
					hit = true
					break
			if not hit:
				break
			lift += 1
		placed.append(Vector3(sp.x, y - lift * step, hw))
		if _tagdbg and Engine.get_process_frames() % 90 == 0:
			print("TAGDBG %s sp=%s y=%.0f lift=%d row=%.1f hw=%.0f cur=%.1f" % [it[3].text, sp, y, lift, row, hw, float(it[2].get_meta("lift", 0.0))])
		var tag: Node3D = it[2]
		var lb2: Label3D = it[3]
		var want := float(lift) * step / (0.00036 * f / 1.3)
		var cur := float(tag.get_meta("lift", 0.0))
		cur = lerpf(cur, want, clampf(delta * 16.0, 0.0, 1.0))
		tag.set_meta("lift", cur)
		lb2.offset.y = 30.0 + cur
		for nm in ["bg", "fg"]:
			var bar: MeshInstance3D = tag.get_node(nm)
			var q: QuadMesh = bar.mesh
			# the name grows with the figure's scale on the board and the bar does not, so the bar's step is scaled to match
			q.center_offset.y = cur * 0.00036 * tag.global_transform.basis.get_scale().y
	# words in the air (damage, "miss", "steady") go above the name tags and above each other. Settled here every frame,
	# not once when they appear, because soldiers step, tags lift and the camera eases while a word is still rising.
	# The oldest word keeps its place; each newer one steps up until it sits clear.
	var taken := []
	var bar_d := 30.0 * 0.00036 * f / 1.3 + 4.0
	# a word stepping down must not slip under the turn panel
	var floor_y := vs.y
	if page != null and page.bottom != null and page.bottom.visible:
		floor_y = page.bottom.position.y - 4.0
	for rec in _float_stack.get("recent", []):
		if not is_instance_valid(rec[2]) or not (rec[2] as Node).is_inside_tree():
			continue
		var o: Label3D = rec[2]
		if cam.is_position_behind(o.global_position):
			continue
		var ofnt: Font = o.font if o.font else ThemeDB.fallback_font
		var ow := ofnt.get_string_size(o.text, HORIZONTAL_ALIGNMENT_LEFT, -1, o.font_size).x * o.pixel_size * f
		var oh := float(o.font_size) * o.pixel_size * f
		var per := o.pixel_size * f / 1.3
		var base := cam.unproject_position(o.global_position)
		# try the nearest spots first: up a line, down a line, a word's width to either side, and so on outward
		var dx := ow * 0.75 + 12.0
		var pick := Vector2.ZERO
		var tag_pick := Vector2(INF, INF)
		var found := false
		for cand in FLOAT_SPOTS:
			var cx: float = base.x + cand.x * dx
			var cy: float = base.y - cand.y * oh
			var hit := cy + oh / 2.0 > floor_y
			for r in placed:
				# a tag is its name and the health bar under it, down to where the tag hangs
				if absf(r.x - cx) < ow / 2.0 + r.z and absf(r.y + bar_d / 2.0 - cy) < (oh + row + bar_d) / 2.0:
					hit = true
					break
			if hit:
				continue
			if tag_pick.x == INF:
				tag_pick = cand
			for t in taken:
				if absf(t.x - cx) < (ow / 2.0 + t.z) and absf(t.y - cy) < (oh + t.w) / 2.0 * 0.85:
					hit = true
					break
			if not hit:
				pick = cand
				found = true
				break
		# nowhere clear at all (a packed melee): keep off the names at least, and let words share air
		if not found and tag_pick.x != INF:
			pick = tag_pick
		var want := Vector2(pick.x * dx / per, pick.y * oh / per)
		if not o.has_meta("placed"):
			o.set_meta("placed", true)
			o.offset = want
		else:
			var k := clampf(delta * 10.0, 0.0, 1.0)
			o.offset = o.offset.lerp(want, k)
		taken.append(Vector4(base.x + o.offset.x * per, base.y - o.offset.y * per, ow / 2.0 + 4.0, oh))

## where a word in the air may sit, nearest first: (words to the side, lines up)
const FLOAT_SPOTS := [Vector2(0, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0, 2), Vector2(1, 0), Vector2(-1, 0),
	Vector2(0, -2), Vector2(0, 3), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(0, 4),
	Vector2(0, -3), Vector2(1, 2), Vector2(-1, 2), Vector2(1, -2), Vector2(-1, -2)]

## one line of a name tag, in the tag's own screen-fixed units
func lb_row() -> float:
	return 40.0 * 1.55 * 0.00036

var _board_settle := false
var _board_dim := false

func _board_cam() -> void:
	# the scene before may have left the slow orbit running; the snap below must not turn it
	world.orbit = false
	world.cam_pitch = 1.1
	# pull back far enough to see the whole board between the top bars and the turn panel
	world.cam_dist = clampf(world.H * TileWorld.T * 1.36 + 2.0, 19.0, 36.0)
	world.cam_yaw = 0.0
	_board_off = 0.0
	_board_settle = true

## fights the book gives no ground style: where each really happens, so only the sapper tunnels are caves.
## "area:x" takes the ground of the place the squad is standing in, x when there is none.
const BOARD_GROUND := {
	"The cadre row": "area:camp_night", "The cadre tent": "area:camp_night", "The picket line": "area:camp_night",
	"The Second's burial field": "area:pale", "Pell's wagon": "camp_night", "The tent lines": "camp_night",
	"The burial chamber": "barrow", "The lit grass": "area:plain_night", "The crest": "area:hills_night",
	"The carters' yard behind the gatehouse": "city_dusk", "The Blue Hand's vat-house": "vault",
	"The tannery ridge": "roof_night", "The cooperage yard": "city_dusk", "The head of the row": "area:hills_night",
	"The kitchen court, through the arch": "estate_terrace", "The east gallery": "estate_terrace",
	"The long pier": "dock", "The tanners' yard": "city_dusk",
}

## "one lantern on the wagon, swinging": hung off the tailboard of the second wagon in Pell's line
func _pell_lantern(rows: Array) -> void:
	for i in rows.size():
		var c := str(rows[i]).find("WWWW")
		if c < 0:
			continue
		var pivot := Node3D.new()
		pivot.position = world.tile_pos(c + 1, i) + Vector3(0, 2.05, 1.05)
		world.props.add_child(pivot)
		Build.lantern(pivot, Vector3(0, -0.36, 0), 1.6, 6.5)
		var tw := pivot.create_tween().set_loops()
		tw.tween_property(pivot, "rotation:z", 0.28, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(pivot, "rotation:z", -0.28, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		return

func _build_board(bv: Dictionary) -> void:
	var style := str(bv.get("style", ""))
	var decor := "pale"
	var dark := bool(bv.get("dark", false))
	var by_style := {"city": "city_dusk", "roof": "roof_night", "terrace": "estate_terrace", "garden": "estate_night",
		"storm": "estate_storm", "cellar": "tunnel", "dock": "lakefront", "plain": "plain", "hills": "hills"}
	var ground := str(BOARD_GROUND.get(str(bv.get("title", "")), "")) if style == "" else ""
	if ground.begins_with("area:"):
		var a0 := _get_area()
		ground = _decor_for(a0) if not a0.is_empty() else ground.substr(5)
		if ground == "tunnel":
			ground = "pale"
	if ground == "dock":
		style = "dock"
		ground = ""
	if ground != "":
		decor = ground
	elif style.contains("tunnel") or style.contains("cave") or (style == "" and not bool(bv.get("open", false))):
		decor = "tunnel"
	elif by_style.has(style):
		decor = by_style[style]
	else:
		var a := _get_area()
		if not a.is_empty():
			decor = _decor_for(a)
	# the Worry Gate fight in the last chapter is the morning after the Fete: daylight, not the city's dusk
	if str(bv.get("title", "")) == "The Worry Gate" and decor == "city_dusk" and not dark:
		decor = "city_day"
	if dark and decor in ["plain", "plain_road", "hills", "pale", "city_dusk"]:
		decor = {"plain": "plain_night", "plain_road": "plain_night", "hills": "hills_night", "pale": "camp_night", "city_dusk": "city_night"}[decor]
	world.low = true
	world.dock = style == "dock"
	var rows: Array = bv.get("map", []).duplicate()
	if str(bv.get("title", "")) == "Pell's wagon":
		# the long block in the middle of the quartermaster's ground is his wagons, drawn up in a line
		for i in rows.size():
			rows[i] = str(rows[i]).replace("####", "WWWW")
	world.build(rows, decor, str(bv.get("title", "")), dark)
	world.low = false
	if str(bv.get("title", "")) == "Pell's wagon":
		_pell_lantern(rows)
	world.dock = false
	world.visible = true
	_board_cam()
	world.cam.make_current()
	# a fight needs to be readable: lift the dark a little on the board
	world.env.ambient_light_energy += 0.12
	# and a soft fill over the board so no one fights in the pitch dark
	var fill := OmniLight3D.new()
	# a board whose own light is night (the quay, the estate terrace) is as dark as one named so
	var dim := decor == "tunnel" or dark or decor.ends_with("night") or str(TileWorld.DECOR.get(decor, {}).get("time", "")) == "night"
	_board_dim = dim and decor != "tunnel"
	fill.light_color = Color(1.0, 0.82, 0.6) if decor == "tunnel" else Color(0.75, 0.82, 1.0)
	fill.light_energy = 1.6 if decor == "tunnel" else (1.0 if dim else 0.35)
	fill.omni_range = maxf(world.W, world.H) * TileWorld.T * 0.95 + 6.0
	fill.omni_attenuation = 0.6
	fill.shadow_enabled = false
	fill.position = Vector3(0, 9.0, 0)
	world.add_child(fill)
	if dim:
		# a soft light from the camera's side, so faces and kit read even on the far rows
		var key := DirectionalLight3D.new()
		key.light_color = fill.light_color
		key.light_energy = 0.42
		key.shadow_enabled = false
		key.rotation_degrees = Vector3(-52, 0, 0)
		world.add_child(key)
	_grid_lines()
	_env(world.env)
	_ambience(decor)
	_units.clear()
	_anim_seen.clear()
	_hl = Node3D.new()
	world.add_child(_hl)
	_hl_sig = ""
	_fx = Node3D.new()
	world.add_child(_fx)
	world.cam_place(10.0)

const BAR_W := 0.042
const BAR_H := 0.0032

func _bar_quad(parent: Node3D, w: float, col: Color, off: float, nm: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = nm
	var q := QuadMesh.new()
	# sized in the same screen-fixed space as the name above it, so the bar stays under the text at any zoom
	q.size = Vector2(w * BAR_W, BAR_H * (1.35 if nm == "bg" else 1.0))
	q.center_offset = Vector3(off, 0, 0)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.fixed_size = true
	mat.no_depth_test = true
	mat.albedo_color = col
	mat.render_priority = 2 if nm == "fg" else 1
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func _unit_label(f: Node3D, u: Dictionary) -> void:
	var tag: Node3D = f.get_node_or_null("tag")
	var enemy: bool = u.get("side") == "e"
	if tag == null:
		tag = Node3D.new()
		tag.name = "tag"
		tag.position = Vector3(0, 2.45, 0)
		f.add_child(tag)
		var lb := Label3D.new()
		lb.name = "name"
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.pixel_size = 0.00036
		lb.font_size = 40
		lb.outline_size = 10
		lb.position = Vector3.ZERO
		lb.offset = Vector2(0, 30)
		lb.fixed_size = true
		lb.render_priority = 3
		lb.outline_render_priority = 2
		tag.add_child(lb)
		_bar_quad(tag, 1.04, Color(0.05, 0.04, 0.03, 0.85), 0.0, "bg")
		_bar_quad(tag, 1.0, Color("#c84a3a") if enemy else Color("#7fbf7a"), 0.0, "fg")
	var hp := float(u.get("hp", 0))
	var mx := maxf(1.0, float(u.get("max", 1)))
	var fr := clampf(hp / mx, 0.0, 1.0)
	var fg: MeshInstance3D = tag.get_node("fg")
	var q: QuadMesh = fg.mesh
	q.size = Vector2(maxf(0.0001, fr * BAR_W), BAR_H)
	q.center_offset = Vector3(-(1.0 - fr) * BAR_W / 2.0, float(tag.get_meta("lift", 0.0)) * 0.00036 * (tag.global_transform.basis.get_scale().y if tag.is_inside_tree() else 1.0), 0.0001)
	var marks := ""
	for kv in [["burn", "burning"], ["rime", "rimed"], ["veil", "veiled"], ["dazzle", "dazzled"]]:
		if bool(u.get(kv[0])):
			marks += " · " + kv[1]
	var lb2: Label3D = tag.get_node("name")
	var down := hp <= 0.0
	if down:
		# A fallen soldier keeps a small, dim name; a dead enemy loses its tag so labels don't pile up.
		lb2.text = "%s · down" % str(u.get("name", ""))
		lb2.modulate = Color(0.75, 0.68, 0.58, 0.7)
		lb2.pixel_size = 0.0003
	else:
		lb2.text = "%s  %d/%d%s" % [str(u.get("name", "")), int(hp), int(mx), marks]
		lb2.modulate = Color("#f0c060") if bool(u.get("boss")) else (Color("#f0b0a0") if enemy else Color("#ece0c8"))
		lb2.pixel_size = 0.00036
	tag.get_node("bg").visible = not down
	fg.visible = not down
	tag.position.y = 2.45
	tag.visible = not bool(u.get("fell")) and not (down and enemy)

func _quad(p: Vector3, col: Color, s := 0.9) -> void:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(TileWorld.T * s, TileWorld.T * s)
	m.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = p + Vector3(0, 0.06, 0)
	_hl.add_child(m)

func _highlights(bv: Dictionary) -> void:
	if _hl == null:
		return
	var sig := str([bv.get("reach"), bv.get("atk"), bv.get("tgt"), bv.get("aim"), bv.get("my"), bv.get("fires"), bv.get("smoke"), bv.get("stakes"), _last_hover])
	if sig == _hl_sig:
		return
	_hl_sig = sig
	for c in _hl.get_children():
		c.queue_free()
	if bool(bv.get("my")):
		var reach: Array = bv.get("reach", [])
		var all_bad := reach.size() > 2
		for r in reach:
			if not bool(r.get("bad")):
				all_bad = false
				break
		for r in reach:
			var rp := world.tile_pos(_num(r["x"]), _num(r["y"]))
			_quad(rp, Color(0.95, 0.78, 0.35, 0.3))
			if bool(r.get("bad")) and not all_bad:
				# A red corner: moving here draws a free swing.
				_quad(rp + Vector3(TileWorld.T * 0.3, 0.01, TileWorld.T * 0.3), Color(1.0, 0.25, 0.18, 0.85), 0.28)
		if all_bad:
			# Every step out of here draws a free swing: say it once, on the mover's own tile, not on every tile.
			for u in bv.get("units", []):
				if bool(u.get("cur", false)):
					var up := world.tile_pos(_num(u["x"]), _num(u["y"]))
					for cx in [-1.0, 1.0]:
						for cz in [-1.0, 1.0]:
							_quad(up + Vector3(TileWorld.T * 0.3 * cx, 0.01, TileWorld.T * 0.3 * cz), Color(1.0, 0.25, 0.18, 0.85), 0.28)
					break
		for r in bv.get("atk", []):
			_quad(world.tile_pos(_num(r["x"]), _num(r["y"])), Color(1.0, 0.35, 0.25, 0.3))
		for r in bv.get("tgt", []):
			_quad(world.tile_pos(_num(r["x"]), _num(r["y"])), Color(1.0, 0.25, 0.2, 0.55), 0.98)
		var aim = bv.get("aim")
		if aim is Dictionary:
			var rr := int(aim.get("r", 0))
			for dy in range(-rr, rr + 1):
				for dx in range(-rr, rr + 1):
					_quad(world.tile_pos(_num(aim["x"]) + dx, _num(aim["y"]) + dy), Color(0.85, 0.6, 1.0, 0.38))
		if _last_hover.x >= 0:
			_quad(world.tile_pos(_last_hover.x, _last_hover.y), Color(1, 0.9, 0.6, 0.22), 1.0)
	for f in bv.get("fires", []):
		Build.fire(_hl, world.tile_pos(_num(f["x"]), _num(f["y"])))
	for s in bv.get("smoke", []):
		# smoke and dust: a few soft rounded puffs hanging over the tile, not a flat grey slab in the air
		var sp := world.tile_pos(_num(s["x"]), _num(s["y"]))
		var r := RandomNumberGenerator.new()
		r.seed = hash(Vector2i(int(_num(s["x"])), int(_num(s["y"]))))
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.58, 0.53, 0.46, 0.15)
		sm.cull_mode = BaseMaterial3D.CULL_BACK
		for k in 5:
			var pm := SphereMesh.new()
			var rad := r.randf_range(0.6, 0.95)
			pm.radius = rad
			pm.height = rad * 1.4
			pm.radial_segments = 12
			pm.rings = 6
			var mi := MeshInstance3D.new()
			mi.mesh = pm
			mi.material_override = sm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = sp + Vector3(r.randf_range(-0.5, 0.5), r.randf_range(0.5, 1.4), r.randf_range(-0.5, 0.5))
			_hl.add_child(mi)
	for s in bv.get("stakes", []):
		Build.box(_hl, Vector3(0.15, 1.2, 0.15), Build.mat("wood_dark"), world.tile_pos(_num(s["x"]), _num(s["y"])) + Vector3(0, 0.6, 0))

func _num(v, d := 0.0) -> float:
	if v is float or v is int:
		return float(v)
	if v is String and v.is_valid_float():
		return v.to_float()
	if v is bool:
		return 1.0 if v else 0.0
	return d

var _float_stack := {}

func _spawn_fx(fx: Dictionary) -> void:
	if _fx == null:
		return
	var p := world.tile_pos(_num(fx.get("x", 0)), _num(fx.get("y", 0)))
	match str(fx.get("kind", "")):
		"txt":
			var lb := Label3D.new()
			lb.text = str(fx.get("txt", ""))
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.no_depth_test = true
			lb.fixed_size = true
			# numbers read big; status words ("steady", "posted up") are asides and stay small so they don't bury the name tags
			var word := str(fx.get("txt", "")).strip_edges()
			var is_num := word.begins_with("-") or word.begins_with("+") or word.is_valid_int()
			lb.pixel_size = (0.00115 if bool(fx.get("big")) else 0.00085) if is_num else 0.0007
			lb.font_size = 40
			lb.outline_size = 10
			var fc := Looks.col(fx.get("col"), Color("#f0e0c0"))
			if fc.get_luminance() < 0.5:
				# a dark colour (a warren's purple, a shadow's grey) vanishes on dark stone: lift it, keep its hue
				fc = fc.lerp(Color.WHITE, clampf(0.62 - fc.get_luminance(), 0.2, 0.55))
			lb.modulate = fc
			lb.outline_modulate = Color(0.04, 0.03, 0.03, 1)
			# a word in the air prints over the name tags, never under them
			lb.render_priority = 5
			lb.outline_render_priority = 4
			# words landing on the same tile together stack instead of printing over each other
			var now := Time.get_ticks_msec()
			# start at the waist and rise to the shoulders, fading well below the name tag so the two never print over each other
			var y0 := 0.9
			var keep: Array = []
			for rec in _float_stack.get("recent", []):
				# still in the air: a word lives as long as its tween, which runs on game time, not the wall clock
				if is_instance_valid(rec[2]) and (rec[2] as Label3D).modulate.a > 0.05:
					keep.append(rec)
					# a word near another still in the air goes above where that one has risen to by now, even a tile or two away
					if Vector2((rec[1] as Vector3).x - p.x, (rec[1] as Vector3).z - p.z).length() < 4.5:
						y0 = maxf(y0, (rec[2] as Node3D).position.y - (rec[1] as Vector3).y + 0.4)
			keep.append([now, p, lb])
			_float_stack["recent"] = keep
			y0 = minf(y0, 2.3)
			lb.position = p + Vector3(0, y0, 0)
			# where it finally prints, clear of the name tags and the other words, is settled every frame in _declutter_tags
			_fx.add_child(lb)
			# settle where it prints before the first frame draws it, not a frame late over someone's name
			_declutter_tags(0.0)
			var tw := create_tween()
			tw.tween_property(lb, "position:y", y0 + 0.55, 1.3)
			tw.parallel().tween_property(lb, "modulate:a", 0.0, 0.8).set_delay(0.5)
			# the outline fades with it, or a dark ghost of the word hung on after the word itself had gone
			tw.parallel().tween_property(lb, "outline_modulate:a", 0.0, 0.6).set_delay(0.5)
			tw.tween_callback(lb.queue_free)
			var t := str(fx.get("txt", ""))
			if t.begins_with("-") or t.is_valid_int():
				for k in world.figs:
					var f: Node3D = world.figs[k]
					if f.position.distance_to(p) < 0.6:
						f.call("flinch")
		"boom":
			_burst(p, Looks.col(fx.get("col"), Color("#ffb050")), 1.0 + _num(fx.get("r", 1)))
			if Game.settings.get("shake", true):
				world.shake(0.8)
		"ring":
			_burst(p, Looks.col(fx.get("col"), Color("#a08de0")), 1.0 + _num(fx.get("r", 1)) * 0.8)
		"bolt", "arc":
			var a = fx.get("from")
			var b = fx.get("to")
			if a is Dictionary and b is Dictionary:
				_streak(world.tile_pos(_num(a["x"]), _num(a["y"])), world.tile_pos(_num(b["x"]), _num(b["y"])), Looks.col(fx.get("col"), Color("#ffe0a0")))
			else:
				_burst(p, Looks.col(fx.get("col"), Color("#ffe0a0")), 0.8)

func _burst(p: Vector3, col: Color, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 4.0
	l.omni_range = 4.0 * r
	l.position = p + Vector3(0, 1.2, 0)
	_fx.add_child(l)
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	m.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.6)
	m.material_override = mat
	m.position = p + Vector3(0, 0.6, 0)
	_fx.add_child(m)
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * r * 2.2, 0.45)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.tween_property(l, "light_energy", 0.0, 0.6)
	tw.chain().tween_callback(func(): m.queue_free(); l.queue_free())

func _streak(a: Vector3, b: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var ln := maxf(0.1, a.distance_to(b))
	bm.size = Vector3(0.06, 0.06, ln)
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	m.material_override = mat
	_fx.add_child(m)
	m.position = (a + b) / 2.0 + Vector3(0, 1.3, 0)
	if ln > 0.11:
		m.look_at(b + Vector3(0, 1.3, 0), Vector3.UP)
	# the line is only the wake: it starts faint and the shot itself flies down it, a bright head with a glow,
	# and flares where it lands
	mat.albedo_color = Color(col.r, col.g, col.b, 0.35)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.tween_callback(m.queue_free)
	if ln <= 0.11:
		return
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.albedo_color = col.lightened(0.35)
	var hs := SphereMesh.new()
	hs.radius = 0.07
	hs.height = 0.14
	hs.radial_segments = 8
	hs.rings = 4
	var head := MeshInstance3D.new()
	head.mesh = hs
	head.material_override = hm
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(head)
	var from := a + Vector3(0, 1.3, 0)
	var to := b + Vector3(0, 1.3, 0)
	head.look_at_from_position(from, to, Vector3.UP)
	head.scale = Vector3(1, 1, 4.5)
	var hl := OmniLight3D.new()
	hl.light_color = col
	hl.light_energy = 1.6
	hl.omni_range = 2.6
	head.add_child(hl)
	var t := clampf(ln / 26.0, 0.1, 0.3)
	var ht := head.create_tween()
	ht.tween_property(head, "position", to, t)
	ht.tween_callback(func():
		if is_instance_valid(head):
			head.queue_free()
		if _fx != null and is_instance_valid(_fx):
			_burst(b, col, 0.35))

func _spawn_parts(pt: Dictionary) -> void:
	if _fx == null:
		return
	var pr := CPUParticles3D.new()
	pr.one_shot = true
	pr.amount = clampi(int(pt.get("n", 4)) * 3, 4, 40)
	pr.lifetime = 0.7
	pr.explosiveness = 0.9
	pr.direction = Vector3(0, 1, 0)
	pr.spread = 60
	pr.initial_velocity_min = 2.0
	pr.initial_velocity_max = 4.0
	pr.gravity = Vector3(0, -9, 0)
	pr.scale_amount_min = 0.06
	pr.scale_amount_max = 0.12
	var mesh := SphereMesh.new()  # droplets and chips, not cubes
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Looks.col(pt.get("col"), Color("#8a2018"))
	mat.roughness = 0.35
	mesh.material = mat
	pr.mesh = mesh
	pr.position = world.tile_pos(_num(pt.get("x", 0)), _num(pt.get("y", 0))) + Vector3(0, 1.2, 0)
	_fx.add_child(pr)
	pr.emitting = true
	get_tree().create_timer(1.5).timeout.connect(pr.queue_free)

# ---------------------------------------------------------------- the scenes between

const SCENE_DECOR := {
	"tunnel": "tunnel", "dark": "dark",
	"plain": "plain", "plain_dusk": "plain_dusk", "plain_night": "plain_night",
	"hills": "hills", "hills_dusk": "hills_dusk", "hills_night": "hills_night",
	"hills_puppet": "hills_dusk", "hills_rent": "hills_night",
	"city_street": "city_dusk", "city_dusk": "city_dusk", "city_day": "city_day",
	"alley_night": "city_night", "lakefront_dawn": "lakefront_dawn",
	"roof_night": "roof_night", "roof_andii": "roof_night", "roof": "roof_night", "roof_shapes": "roof_night",
	"fete_street": "city_night", "fete_street_night": "city_night", "fete_hall": "estate_terrace", "fete_garden": "estate_night",
	"garden_storm": "estate_storm", "dragon_sky": "plain_dusk", "quorl_hill": "quorl_hill",
	"road_east": "plain_road", "ship": "lakefront",
	"alley_crimson": "city_night", "plain_andii": "plain_night", "plain_glass": "plain_night", "plain_grey": "plain_dawn",
	"hills_kill": "hills_night", "hills_rake": "hills_night", "hills_hounds": "hills_night",
}
const SCENE_CAMP := ["camp_night", "fire", "c1_picket", "c1_picket_empty"]
const CELLAR_MAP := [
	"############",
	"#88......8.#",
	"#..........#",
	"#....8.....#",
	"#..........#",
	"#..........#",
	"#8.......88#",
	"############"]
## scenes set somewhere the story has no walkable map for get a set of their own, built like any other map
const SCENE_SETS := {
	"cellar": {"decor": "vault", "at": [4, 4], "map": CELLAR_MAP},
	# up the ladder and out: the Gadrobi crossing in the late gold light, four streets meeting, the Works' planks
	# and stakes in the middle of it and the Fete's stalls along the corners
	"fete_crossing": {"decor": "city_dusk", "at": [5, 5], "map": [
		"####......####",
		"####.9....####",
		"###........###",
		"..............",
		"......88......",
		"..............",
		"###........###",
		"####....9.####",
		"####......####"]},
	"inn": {"decor": "inn", "at": [6, 6], "map": [
		"##########K###",
		"#UUQQQQ......#",
		"#...........U#",
		"#..b....b....#",
		"#..t....t..b.#",
		"#..b....b..t.#",
		"#............#",
		"#..b.........#",
		"#..t.......UU#",
		"##############"]},
	"room": {"decor": "room", "at": [3, 3], "map": [
		"#########",
		"#Y....t.#",
		"#.......#",
		"#.......#",
		"#.....8.#",
		"#########"]},
	# the Fete's scenes are set on the estate's own maps, wherever the squad happens to be standing when they play
	"fete_hall": {"decor": "estate_terrace", "area": "simtal_terrace"},
	"fete_garden": {"decor": "estate_night", "area": "simtal_garden"},
	"garden_storm": {"decor": "estate_storm", "area": "simtal_garden"},
	"garden_after": {"decor": "estate_storm", "area": "simtal_garden"},
	# the barrow on the plain: a low dry-stone chamber, a slab with nothing on it, and the way back out
	"rhivi_barrow": {"decor": "barrow", "at": [4, 4], "map": [
		"##########",
		"#........#",
		"#...ZZ...#",
		"#........#",
		"#........#",
		"####..####"]},
}
var tent_set: TentSet

func _hide_sets() -> void:
	if tent_set and tent_set.active:
		tent_set.set_active(false)
	if camp.visible and mode == "story":
		camp.visible = false

func _sync_scene(_delta: float) -> void:
	var kind := str(st.plain(st.run("__sceneKind")))
	var a := _get_area()
	var key := "scene:" + kind + ":" + str(a.get("id", ""))
	if key != world_key:
		world_key = key
		_hide_sets()
		if kind == "tent":
			if tent_set == null:
				tent_set = TentSet.new()
				add_child(tent_set)
			world.visible = false
			tent_set.set_active(true)
			_env(tent_set.env)
			Sfx.ambience("tent")
			return
		if kind in SCENE_CAMP:
			world.visible = false
			camp.title_mode = true
			camp.visible = true
			camp.cam.make_current()
			_env(camp.env)
			Sfx.ambience("wind")
			return
		if SCENE_SETS.has(kind):
			var set_: Dictionary = SCENE_SETS[kind].duplicate()
			if set_.has("area"):
				var src = st.plain(st.I.prop(st.I.prop(st.g("AREAS"), set_["area"]), "map")) if st.g("AREAS") != null else null
				var st0 = st.plain(st.I.prop(st.I.prop(st.g("AREAS"), set_["area"]), "start")) if st.g("AREAS") != null else null
				if src is Array and not src.is_empty():
					set_["map"] = src
					set_["at"] = [_num(st0["x"]), _num(st0["y"])] if st0 is Dictionary else [src[0].length() / 2, src.size() / 2]
			if str(st.plain(st.run("__sceneSub"))).to_lower().contains("dawn") and str(set_["decor"]).begins_with("estate"):
				set_["decor"] = "estate_dawn"
			if set_.has("map"):
				_build_set(set_)
				return
		if a.is_empty():
			return
		_area = a
		var over: String = SCENE_DECOR.get(kind, "")
		if str(st.plain(st.run("__sceneSub"))).to_lower().contains("dawn"):
			# a scene set at dawn gets dawn light, not the night look of the place
			var base := over if over != "" else _decor_for(a)
			for pre in ["estate", "lakefront", "city", "plain", "hills", "roof"]:
				if base.begins_with(pre):
					over = pre + "_dawn"
					break
		_build_area(a, over)
	if not world.visible:
		return
	world.orbit = true
	world.cam_dist = 22.0
	world.cam_pitch = 0.78
	world.cam_focus = world.cam_focus.lerp(Vector3.ZERO, 0.02)

# ---------------------------------------------------------------- the story's signals

func _on_sound(key: String, _arg) -> void:
	var k: String = SOUND.get(key, "")
	if k == "":
		return
	if k == "step" and str(_area.get("decor", "")).begins_with("city"):
		k = "step_stone"
	Sfx.play(k, -6.0 if k.begins_with("step") else 0.0)

func _on_music(key: String) -> void:
	if key.begins_with("battle") or key == "boss":
		Sfx.music("battle")
	elif key in ["dark", "barrow", "shadow"]:
		Sfx.music("dark")
	elif key in ["end", "title"]:
		Sfx.music("title")
	else:
		Sfx.music("camp")

func _on_fx(kind: String, a, _b) -> void:
	match kind:
		"shake":
			if Game.settings.get("shake", true) and world:
				world.shake(1.0)
		"flash":
			flash.color = Color(0.8, 0.1, 0.05, 0.16) if str(a) == "red" else Color(1, 0.95, 0.85, 0.45)
			var tw := create_tween()
			tw.tween_property(flash, "color:a", 0.0, 0.4)
		"card":
			Sfx.play("card")
		"retile":
			if _view == "battle":
				world_key = ""
		"full":
			Game.settings["fullscreen"] = not bool(Game.settings["fullscreen"])
			Game.save_settings()
			Game.apply_window()
		"settings":
			_open_pause()

# ---------------------------------------------------------------- keys and the pause panel

func _unhandled_input(ev: InputEvent) -> void:
	if mode != "story":
		return
	if pause and pause.visible:
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_close_pause()
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and Game.spectate:
		var kw := ev as InputEventKey
		if kw.pressed and not kw.echo:
			match kw.keycode:
				KEY_SPACE, KEY_P:
					_watch_toggle()
				KEY_EQUAL, KEY_KP_ADD, KEY_PERIOD:
					_watch_pace(1)
				KEY_MINUS, KEY_KP_SUBTRACT, KEY_COMMA:
					_watch_pace(-1)
				KEY_T:
					_watch_take_over()
		if kw.keycode != KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			return
	if ev is InputEventKey and _took_over and not Game.spectate:
		var kh := ev as InputEventKey
		if kh.pressed and not kh.echo and kh.keycode == KEY_T and not (get_viewport().gui_get_focus_owner() is LineEdit):
			_watch_hand_back()
			get_viewport().set_input_as_handled()
			return
	if ev is InputEventKey:
		var ke := ev as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if _view == "explore" and WALK_KEYS.has(ke.keycode):
			get_viewport().set_input_as_handled()
			return
		var k := _js_key(ke)
		if k != "":
			st.key(k, k, ke.shift_pressed)
			get_viewport().set_input_as_handled()
		return
	if world and world.visible and _view in ["explore", "battle"]:
		if world.handle_input(ev):
			get_viewport().set_input_as_handled()

func _js_key(ke: InputEventKey) -> String:
	match ke.keycode:
		KEY_ESCAPE:
			return "Escape"
		KEY_ENTER, KEY_KP_ENTER:
			return "Enter"
		KEY_SPACE:
			return " "
		KEY_UP:
			return "ArrowUp"
		KEY_DOWN:
			return "ArrowDown"
		KEY_LEFT:
			return "ArrowLeft"
		KEY_RIGHT:
			return "ArrowRight"
	if ke.unicode > 32 and ke.unicode < 127:
		return char(ke.unicode).to_lower()
	return ""

func _open_pause() -> void:
	if pause == null:
		pause = PanelContainer.new()
		pause.add_theme_stylebox_override("panel", UI.box(UI.BG, UI.BRASS, 1, 4, 40, 0.96))
		ui.add_child(pause)
	for c in pause.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(640, 0)
	pause.add_child(v)
	v.add_child(UI.label("Paused", 44, UI.BRASS, "sc"))
	v.add_child(UI.button("Back to the game", _close_pause, 26))
	for kv in [["Volume", "master"], ["Music", "music"]]:
		var row := HBoxContainer.new()
		var l := UI.label(kv[0], 24)
		l.custom_minimum_size = Vector2(200, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 1
		s.step = 0.05
		s.value = float(Game.settings[kv[1]])
		s.custom_minimum_size = Vector2(380, 30)
		var key: String = kv[1]
		s.value_changed.connect(func(x): Game.settings[key] = x; Sfx.apply_volumes(); Game.save_settings())
		row.add_child(s)
		v.add_child(row)
	for kv in [["Fullscreen", "fullscreen"], ["Screen shake in fights", "shake"]]:
		var c := CheckButton.new()
		c.text = kv[0]
		c.button_pressed = bool(Game.settings[kv[1]])
		var key2: String = kv[1]
		c.toggled.connect(func(on): Game.settings[key2] = on; Game.save_settings(); Game.apply_window())
		v.add_child(c)
	var help := UI.label("Right-drag turns the view, the wheel zooms. WASD or the arrows walk, Space talks to whoever is beside you. J journal, P pack, M maps, C squad.", 19, UI.DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	v.add_child(UI.button("Save and go to the title", func(): st.run("__saveNow"); _close_pause(); st.run("showTitle"), 24))
	v.add_child(UI.button("Save and quit", func(): st.run("__saveNow"); get_tree().quit(), 24))
	pause.visible = true
	pause.reset_size()
	pause.position = (ui.size - pause.get_combined_minimum_size()) / 2.0
	ui.move_child(pause, -1)
	ui.move_child(fade, -1)

func _close_pause() -> void:
	if pause:
		pause.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and st and mode == "story":
		st.run("__saveNow")

# ---------------------------------------------------------------- playing itself, for the photos and the self-test

# ---------------------------------------------------------------- watching the AI play

const WATCH_PACES := [0.5, 1.0, 2.0, 4.0, 8.0]
var _watch_pace_i := 1
var _watch_paused := false
var _watch_t := 0.0
var _watch_losses := 0
var _watch_last_v := ""
var _watch_line := ""
var _watch_hud: PanelContainer
var _watch_status: Label
var _watch_note: Label
var _watch_pause_b: Button
var _watch_pace_l: Label
## the player took the sergeant from the AI and can hand him back
var _took_over := false
var _hand_hud: PanelContainer

func _start_watch(ch: int, diff: String) -> void:
	_drop_hand_hud()
	st.I.B.ls_freeze(true)
	Game.spectate = true
	_watch_losses = 0
	_watch_last_v = ""
	_watch_pace_i = 1
	_watch_paused = false
	_watch_t = 3.0
	_watch_line = "The AI takes up the sergeant's kit."
	ap.rng.randomize()
	ap.seen.clear()
	st.run("__newGame", ["Hask", diff])
	if ch > 0:
		st.run("startChapter", [ch])
	_enter_story()
	_watch_hud_build()

func _end_watch() -> void:
	_drop_hand_hud()
	if not Game.spectate:
		return
	Game.spectate = false
	if st:
		st.I.B.ls_freeze(false)
	if _watch_hud:
		_watch_hud.queue_free()
		_watch_hud = null
	if page:
		page.reserve_bottom = 0.0

## the AI's pace: a beat to read each page before it chooses, quick steps on the map, a breath between blows
func _watch(delta: float, v: String) -> void:
	_watch_hud_sync()
	if _watch_paused or (pause and pause.visible):
		return
	_watch_t -= delta * float(WATCH_PACES[_watch_pace_i])
	if _watch_t > 0.0:
		return
	var p = st.plain(st.run("__pos"))
	if p is Dictionary and bool(p.get("walking")):
		_watch_t = 0.1
		return
	# a fight lost twice on a harder setting goes on on Story, so a watched run always reaches the end
	var eased := false
	if _watch_last_v == "battle" and v != "battle" and not (st.shown("#sheet") and st.el("#bRetry") != null):
		_watch_losses = 0
	_watch_last_v = v
	if st.shown("#sheet") and st.el("#bRetry") != null:
		_watch_losses += 1
		if _watch_losses >= 2 and bool(st.run("__watchEase")):
			eased = true
	var did := ap.act(v)
	_watch_t = _watch_delay(v, did)
	var t := _watch_say(did)
	if eased:
		t = "Lost this fight twice, so it tries again on Story."
		_watch_t = maxf(_watch_t, 3.0)
	if t != "":
		_watch_line = t

func _watch_delay(v: String, did: String) -> float:
	for ov in ["#cardfx", "#mg", "#chars", "#modal"]:
		if st.shown(ov):
			return 3.5
	if st.shown("#sheet"):
		if st.el("#dice") != null:
			return 2.2
		# about as long as it takes to read the page, so the choice doesn't come before the words do
		var n := st.dom.text_of(st.el("#sheet")).strip_edges().length()
		return clampf(1.6 + n / 24.0, 2.5, 16.0)
	if v == "explore":
		return 0.32
	if v == "battle":
		return 0.35 if did == "battle-wait" else 1.1
	return 3.0

func _watch_say(did: String) -> String:
	if did.begins_with("choose:"):
		return "Chose: " + did.substr(7).strip_edges()
	if did == "dice":
		return "Rolled the dice."
	if did.begins_with("chapter-btn:"):
		return "Pressed on: " + did.substr(12).strip_edges()
	if did.begins_with("battle:"):
		return "Fighting."
	if did.begins_with("explore:"):
		return "On the move."
	return ""

func _watch_hud_build() -> void:
	if _watch_hud:
		_watch_hud.queue_free()
	_watch_hud = PanelContainer.new()
	_watch_hud.add_theme_stylebox_override("panel", UI.box(UI.BG, UI.BRASS, 1, 4, 14, 0.9))
	_watch_hud.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_watch_hud)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size = Vector2(300, 0)
	_watch_hud.add_child(v)
	_watch_status = UI.label("", 20, UI.BRASS, "sc")
	v.add_child(_watch_status)
	_watch_note = UI.label("", 17, UI.DIM, "fell_i")
	_watch_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_watch_note.custom_minimum_size = Vector2(300, 0)
	_watch_note.max_lines_visible = 2
	v.add_child(_watch_note)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	v.add_child(r1)
	_watch_pause_b = UI.button("Pause", _watch_toggle, 18)
	_watch_pause_b.custom_minimum_size = Vector2(92, 0)
	r1.add_child(_watch_pause_b)
	r1.add_child(UI.button("Slower", _watch_pace.bind(-1), 18))
	_watch_pace_l = UI.label("1×", 20, UI.INK, "sans_b")
	_watch_pace_l.custom_minimum_size = Vector2(36, 0)
	_watch_pace_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r1.add_child(_watch_pace_l)
	r1.add_child(UI.button("Faster", _watch_pace.bind(1), 18))
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	v.add_child(r2)
	r2.add_child(UI.button("Take over", _watch_take_over, 18))
	r2.add_child(UI.button("Leave", _watch_leave, 18))
	ui.move_child(flash, -1)
	ui.move_child(fade, -1)
	page.reserve_bottom = 190.0
	_watch_hud_sync()

func _watch_hud_sync() -> void:
	if _watch_hud == null:
		return
	var vs := ui.size if ui.size.x > 0 else Vector2(1920, 1080)
	var ms := _watch_hud.get_combined_minimum_size()
	_watch_hud.size = ms
	_watch_hud.position = Vector2(vs.x - ms.x - 24, vs.y - ms.y - 20)
	_watch_status.text = "Watching the AI" + ("  ·  paused" if _watch_paused else "")
	_watch_note.text = _watch_line
	_watch_pause_b.text = "Resume" if _watch_paused else "Pause"
	var pc := float(WATCH_PACES[_watch_pace_i])
	_watch_pace_l.text = ("½×" if pc < 1.0 else "%d×" % int(pc))

func _watch_toggle() -> void:
	_watch_paused = not _watch_paused
	_watch_hud_sync()

func _watch_pace(d: int) -> void:
	_watch_pace_i = clampi(_watch_pace_i + d, 0, WATCH_PACES.size() - 1)
	_watch_hud_sync()

## the player takes the sergeant from here; from now on the game saves as any other
func _watch_take_over() -> void:
	Game.spectate = false
	st.I.B.ls_freeze(false)
	if _watch_hud:
		_watch_hud.queue_free()
		_watch_hud = null
	page.reserve_bottom = 0.0
	st.run("__saveNow")
	_took_over = true
	_hand_hud_build()

## the player gives the sergeant back: what they did is saved, then the AI plays on from here
func _watch_hand_back() -> void:
	if not _took_over or Game.spectate or st == null:
		return
	st.run("__saveNow")
	_drop_hand_hud()
	st.I.B.ls_freeze(true)
	Game.spectate = true
	_watch_paused = false
	_watch_last_v = ""
	_watch_t = 1.5
	_watch_line = "The AI takes the sergeant back."
	_watch_hud_build()

func _drop_hand_hud() -> void:
	_took_over = false
	if _hand_hud:
		_hand_hud.queue_free()
		_hand_hud = null
		if page and not Game.spectate:
			page.reserve_bottom = 0.0

func _hand_hud_build() -> void:
	if _hand_hud:
		_hand_hud.queue_free()
	_hand_hud = PanelContainer.new()
	_hand_hud.add_theme_stylebox_override("panel", UI.box(UI.BG, UI.BRASS, 1, 4, 12, 0.85))
	_hand_hud.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_hand_hud)
	# keep the story's choices clear of the panel
	page.reserve_bottom = 100.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_hand_hud.add_child(v)
	v.add_child(UI.label("You have the squad", 18, UI.BRASS, "sc"))
	var b := UI.button("Hand back to the AI  (T)", _watch_hand_back, 17)
	v.add_child(b)
	ui.move_child(flash, -1)
	ui.move_child(fade, -1)
	_hand_hud_sync()

func _hand_hud_sync() -> void:
	if _hand_hud == null:
		return
	var vs := ui.size if ui.size.x > 0 else Vector2(1920, 1080)
	var ms := _hand_hud.get_combined_minimum_size()
	_hand_hud.size = ms
	# low on the right, clear of the turn panel and the story's choices
	_hand_hud.position = Vector2(vs.x - ms.x - 24, vs.y - ms.y - 20)
	_hand_hud.visible = mode != "title" and not (pause and pause.visible)

func _watch_leave() -> void:
	st.run("showTitle")

func _autoplay(delta: float, v: String) -> void:
	_auto_t -= delta
	if _auto_t <= 0.0:
		_auto_t = 0.8 if Game.shots_dir != "" else 0.15
		var p = st.plain(st.run("__pos"))
		if not (p is Dictionary and bool(p.get("walking"))):
			var did := ap.act(v)
			if Game.selftest:
				print("auto ", v, " ", did)
	if Game.shots_dir != "":
		_shot_t -= delta
		if _shot_t <= 0.0:
			_shot_t = float(OS.get_environment("FTR_EVERY")) if OS.get_environment("FTR_EVERY") != "" else 3.0
			_shot(v)
		if _shot_n >= (int(OS.get_environment("FTR_SHOTS")) if OS.get_environment("FTR_SHOTS") != "" else 24):
			get_tree().quit(0)
	if Game.selftest and _run_t > 60.0:
		print("SELFTEST: ran a minute, view ", v)
		get_tree().quit(0)

func _shot(nm: String) -> void:
	if Game.shots_dir == "":
		return
	_shot_n += 1
	var n := _shot_n
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := Game.shots_dir.path_join("%02d_%s.png" % [n, nm])
	img.save_png(path)
	print("shot ", path)
	if OS.get_environment("FTR_DUMP") != "":
		_dump_ui(page.main_scroll, 0)
		if page.sheet.visible:
			print("UI SHEET size=", page.sheet.size, " min=", page.sheet.get_combined_minimum_size(), " kids=", page.sheet_scroll.get_child_count(), " fitframes=", page._fit_frames, " vis=", page.sheet.is_visible_in_tree())
			_dump_ui(page.sheet_scroll, 0)

func _dump_ui(n: Node, d: int) -> void:
	if d > 6:
		return
	var extra := ""
	if n is Control:
		extra = " min=" + str((n as Control).get_combined_minimum_size()) + " size=" + str((n as Control).size)
	if n is RichTextLabel:
		extra += " txt=" + (n as RichTextLabel).get_parsed_text().left(40)
	print("UI ", "  ".repeat(d), n.get_class(), extra)
	for c in n.get_children():
		_dump_ui(c, d + 1)
