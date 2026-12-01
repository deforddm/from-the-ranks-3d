extends Node
## The running game: the title, then the story, moving the squad between the camp, Tattersail's tent, the
## tunnels and the fights as the prologue calls for them.

const CLAW_CRATER := Vector3(-3.6, 0, -20.2)
const CLAW_MOUTH := Vector3(13.6, 0, -36.8)

var camp: Camp
var tent: TentSet
var arena: Arena
var layer: CanvasLayer
var ui: Control
var hud: Hud
var dialog: Dialogue
var title: Title
var battle: Battle
var overlay: Control
var fade: ColorRect

var scene := ""
var set_key := ""
var exploring := false
var _visit_queue: Array = []
var _visited := {}
var _tried := {}
var _steps := 0
var _shot_n := 0

func _ready() -> void:
	camp = Camp.new()
	add_child(camp)
	tent = TentSet.new()
	add_child(tent)
	tent.set_active(false)
	arena = Arena.new()
	add_child(arena)
	arena.visible = false
	layer = CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UI.theme()
	layer.add_child(ui)
	hud = Hud.new()
	ui.add_child(hud)
	hud.visible = false
	hud.menu.connect(_pause_menu)
	dialog = Dialogue.new()
	ui.add_child(dialog)
	dialog.staged.connect(_stage)
	dialog.action.connect(_action)
	dialog.closed.connect(_dialog_closed)
	dialog.shown.connect(_on_shown)
	camp.interact.connect(_interact)
	camp.prompt.connect(hud.set_prompt)
	fade = ColorRect.new()
	fade.color = Color(0.02, 0.016, 0.014, 1)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	if Game.selftest:
		_selftest.call_deferred()
		return
	_to_title()
	_fade_in()

func _fade_in(t := 1.2) -> void:
	fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, 0.01 if Game.selftest else t)

func _fade_out(t := 0.5) -> void:
	if Game.selftest:
		return
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, t)
	await tw.finished

func _env(e: Environment) -> void:
	get_viewport().find_world_3d().environment = e

# ---------------------------------------------------------------- the title

func _to_title() -> void:
	Game.mode = "menu"
	_clear_overlay()
	if battle:
		battle.queue_free()
		battle = null
	dialog.visible = false
	hud.visible = false
	exploring = false
	tent.set_active(false)
	arena.set_active(false)
	camp.visible = true
	camp.title_mode = true
	camp.set_active(false)
	camp.cam.make_current()
	_env(camp.env)
	Sfx.music("title")
	Sfx.ambience("wind")
	if title:
		title.queue_free()
	title = Title.new()
	ui.add_child(title)
	ui.move_child(fade, -1)
	title.start_new.connect(_new_game)
	title.load_slot.connect(_load_game)

func _new_game(nm: String, diff: String) -> void:
	await _fade_out()
	Game.new_game(nm, diff)
	_begin()
	dialog.show_node("intro_tat")
	_fade_in(1.0)

func _load_game(slot: String) -> void:
	if not Game.load_slot(slot):
		return
	await _fade_out()
	_begin()
	var node := str(Game.S.get("node", ""))
	if str(Game.S.get("ending", "")) != "":
		_finish(str(Game.S["ending"]))
	elif node != "":
		dialog.show_node(node)
	else:
		_explore(false)
		var p: Array = Game.S.get("pos", [])
		if p.size() == 2:
			camp.place_player(Vector3(float(p[0]), 0, float(p[1])), PI)
	_fade_in(0.8)

func _begin() -> void:
	Game.mode = "play"
	if title:
		title.queue_free()
		title = null
	camp.title_mode = false
	camp.refresh_squad()
	tent.refresh_squad()
	scene = ""
	set_key = ""
	hud.visible = true
	hud.refresh()

# ---------------------------------------------------------------- where the story is

func _stage(sc: String, at: String) -> void:
	hud.show_walk(false)
	exploring = false
	camp.talking = true
	if sc == "" and scene != "":
		return
	if sc != scene:
		scene = sc
		camp.set_active(false)
		camp.visible = sc == "camp"
		tent.set_active(sc == "tent")
		arena.set_active(sc == "tunnel" or sc == "dark")
		match sc:
			"tent":
				_env(tent.env)
				Sfx.music("camp")
				Sfx.ambience("tent")
			"camp":
				camp.set_active(true)
				_env(camp.env)
				Sfx.music("camp")
				Sfx.ambience("wind")
			"tunnel", "dark":
				Game.fset("descended")
				_build_set(sc)
				_env(arena.env)
				Sfx.music("dark" if sc == "dark" else "")
				Sfx.ambience("dark" if sc == "dark" else "tunnel")
	if sc == "camp":
		_place_claw()
		if at != "" and Camp.SPOTS.has(at):
			var spot: Vector3 = Camp.SPOTS[at]["pos"]
			if Vector2(camp.player.position.x - spot.x, camp.player.position.z - spot.z).length() > 6.0:
				var toward := Vector3(-spot.x, 0, -spot.z).normalized() * 3.0
				if at == "mouth":
					toward = Vector3(-2.0, 0, 3.0)
				camp.place_player(spot + toward, atan2(-toward.x, -toward.z))
		camp.focus_on("claw" if at == "mouth" and str(Game.S.get("node", "")).begins_with("claw") else at)
	elif sc == "tunnel" or sc == "dark":
		_set_people(str(Game.S.get("node", "")))

func _place_claw() -> void:
	var c: Fig = camp.npcs["claw"]
	var node := str(Game.S.get("node", ""))
	if node.begins_with("claw") and Game.f("descended"):
		c.visible = true
		c.position = camp.on_ground(CLAW_MOUTH)
	elif Game.f("descended"):
		c.visible = false
	else:
		c.visible = true
		c.position = camp.on_ground(CLAW_CRATER)

func _build_set(sc: String) -> void:
	var key := sc
	if key == set_key:
		return
	set_key = key
	var d: Dictionary = DB.BATTLES["deserters"] if sc == "tunnel" else DB.BATTLES["stone"]["stage2"]
	arena.build(d, "set_" + sc, sc == "dark")
	arena.cam_dist = 13.0
	arena.cam_pitch = 0.55
	arena.cam_focus = Arena.tile_pos(4, 6)
	var pp: Array = d["party"]
	var i := 0
	for id in Game.S["squad"]:
		var f := Fig.new().setup(DB.TPL[id]["kit"], "")
		var p: Array = pp[i % pp.size()]
		f.position = Arena.tile_pos(int(p[0]), int(p[1]) - 2)
		f.rotation.y = PI
		if id == "kettle":
			f.carry_lamp(true)
		f.set_meta("set_squad", true)
		arena.add_child(f)
		i += 1

func _set_people(node: String) -> void:
	for c in arena.get_children():
		if c.has_meta("set_foe"):
			c.queue_free()
	if scene == "tunnel" and node in ["approach", "p_desert_named", "desert_half", "desert_fight"]:
		var fl: Array = DB.BATTLES["deserters"]["foes"]
		var keep := fl.size()
		if node == "desert_half":
			keep = 2
		elif node == "p_desert_named":
			keep = 3
		for j in range(keep):
			var fd: Array = fl[j]
			var f := Fig.new().setup(DB.FOES[fd[0]]["kit"], "")
			f.position = Arena.tile_pos(int(fd[1]), int(fd[2]) + 1)
			f.set_meta("set_foe", true)
			arena.add_child(f)
			if node == "approach":
				f.get_node("body").position.y = -0.3
		Build.lantern(arena, Arena.tile_pos(3, 2) + Vector3(0, 0.4, 0), 1.6, 6.0)

func _process(delta: float) -> void:
	if arena.visible and battle == null and (scene == "tunnel" or scene == "dark"):
		arena.cam_yaw += delta * 0.04

# ---------------------------------------------------------------- walking the camp

func _explore(first: bool) -> void:
	Game.S["node"] = ""
	scene = "camp"
	tent.set_active(false)
	arena.set_active(false)
	camp.visible = true
	camp.talking = false
	camp.clear_focus()
	camp.set_active(true)
	_place_claw()
	_env(camp.env)
	Sfx.music("camp")
	Sfx.ambience("wind")
	if first:
		camp.place_player(Camp.START, Camp.START_FACING)
		Game.note("[i]Outside, the camp is burying the Second Army. The north wall is past the crater, where the sapper tunnel goes down.[/i]")
	exploring = true
	hud.show_walk(true)
	hud.refresh()
	Game.save()
	if Game.autoplay:
		_auto_walk.call_deferred()

func _interact(id: String) -> void:
	if not exploring:
		return
	Game.S["pos"] = [camp.player.position.x, camp.player.position.z]
	var node := id
	match id:
		"tent":
			node = "tat_map"
		"garrow":
			node = "garrow_again" if Game.f("garrow") else "garrow"
		"claw":
			node = "claw_again" if Game.f("clawMet") else "claw"
	dialog.show_node(node)

func _dialog_closed() -> void:
	if str(Game.S.get("ending", "")) != "" or battle != null:
		return
	var from_tent := scene == "tent"
	_explore(false)
	if from_tent:
		camp.place_player(Camp.START, Camp.START_FACING)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE and Game.mode == "play" and battle == null and overlay == null:
		_pause_menu()

# ---------------------------------------------------------------- the story's actions

func _action(go: Dictionary) -> void:
	match str(go.get("do", "")):
		"explore":
			await _fade_out(0.4)
			_explore(bool(go.get("first", false)))
			_fade_in(0.6)
		"cards":
			var r := Reading.new()
			ui.add_child(r)
			r.done.connect(func(): dialog.show_node("card"))
		"battle":
			_battle(str(go["id"]), go.get("opts", {}))
		"finish":
			_finish(str(go.get("kind", "given")))

func _battle(id: String, opts: Dictionary) -> void:
	await _fade_out(0.35)
	hud.visible = false
	dialog.visible = false
	camp.set_active(false)
	camp.visible = false
	tent.set_active(false)
	set_key = ""
	scene = ""
	battle = Battle.new()
	add_child(battle)
	battle.setup(arena, ui, id, opts)
	ui.move_child(fade, -1)
	battle.finished.connect(_battle_done.bind(id, opts))
	_fade_in(0.5)
	if Game.shots_dir != "":
		_shot_later("battle_" + id, 3.5)
	battle.start()

func _battle_done(result: String, id: String, opts: Dictionary) -> void:
	var b := battle
	if result == "won":
		battle = null
		b.queue_free()
		await _fade_out(0.4)
		hud.visible = true
		hud.refresh()
		Game.save()
		dialog.show_node("deep1" if id == "deserters" else "journal")
		_fade_in(0.6)
		return
	# the squad fell, and no god answered
	b.restore_snapshot()
	_show_overlay("The squad falls", "The dark under Pale keeps them. This time.", [
		["Try the fight again", func():
			battle = null
			b.queue_free()
			_clear_overlay()
			_battle(id, opts)],
		["Back to the title", func():
			battle = null
			b.queue_free()
			_to_title()]])
	if Game.autoplay:
		print("SELFTEST: the squad fell in ", id, "; trying again")
		battle = null
		b.queue_free()
		_clear_overlay()
		_battle(id, opts)

func _finish(kind: String) -> void:
	await _fade_out(0.6)
	dialog.visible = false
	hud.visible = false
	exploring = false
	scene = ""
	tent.set_active(false)
	arena.set_active(false)
	camp.visible = true
	camp.title_mode = true
	camp.set_active(false)
	camp.cam.make_current()
	_env(camp.env)
	Sfx.music("title")
	var e := Ending.new()
	ui.add_child(e)
	ui.move_child(fade, -1)
	e.show_ending(kind)
	overlay = e
	e.back.connect(func():
		overlay = null
		e.queue_free()
		_to_title())
	_fade_in(1.0)
	if Game.selftest:
		print("SELFTEST OK: ending ", kind, ", level ", Game.S["lvl"], ", card ", Game.S["card"], ", loyalty ", Game.S["loy"])
		if Game.shots_dir != "":
			await _shot("ending")
		get_tree().quit(0)

# ---------------------------------------------------------------- menus

func _pause_menu() -> void:
	if overlay != null or battle != null:
		return
	_show_overlay("Paused", "Sergeant %s · Book One · Prologue" % Game.sgt_name(), [
		["Resume", _clear_overlay],
		["Save", func():
			Game.save()
			Game.note("Saved.", "good")
			_clear_overlay()],
		["Save and go to the title", func():
			Game.save()
			_to_title()],
		["Save and quit", func():
			Game.save()
			get_tree().quit()]])

func _show_overlay(head: String, sub: String, buttons: Array) -> void:
	_clear_overlay()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.016, 0.014, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(bg)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -360
	p.offset_right = 360
	p.offset_top = -260
	p.offset_bottom = 260
	overlay.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var h := UI.label(head, 48, UI.BRASS, "sc")
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var s := UI.label(sub, 22, UI.DIM, "fell_i")
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	for b in buttons:
		v.add_child(UI.button(str(b[0]), b[1], 26))
	ui.move_child(fade, -1)

func _clear_overlay() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null

# ---------------------------------------------------------------- the self-test

func _selftest() -> void:
	print("SELFTEST: From the Ranks ", Game.VERSION)
	get_tree().create_timer(900.0).timeout.connect(func():
		print("SELFTEST FAIL: timed out")
		get_tree().quit(1))
	if Game.shots_dir != "":
		_to_title()
		_fade_in(0.01)
		await _shot("title")
		title.queue_free()
		title = null
	Game.new_game("Test", "soldier")
	for k in Game.S["loy"]:
		Game.S["loy"][k] = 1
	_visit_queue = ["garrow", "pell", "claw", "mouth"]
	_begin()
	dialog.show_node("intro_tat")
	fade.modulate.a = 0.0

func _on_shown(id: String) -> void:
	if not Game.autoplay:
		return
	_steps += 1
	if _steps > 400:
		print("SELFTEST FAIL: too many steps")
		get_tree().quit(1)
		return
	print("SELFTEST: node ", id)
	_visited[id] = true
	if Game.shots_dir != "" and id in ["intro_tat", "garrow", "approach", "deep1", "card"]:
		await _shot("node_" + id)
	await get_tree().create_timer(0.05).timeout
	if dialog.node_id != id or not dialog.visible:
		return
	var opts: Array = dialog.available()
	if opts.is_empty():
		print("SELFTEST FAIL: no choices at ", id)
		get_tree().quit(1)
		return
	var pickc = null
	var fight := "--fight" in OS.get_cmdline_user_args()
	if fight:
		for c in opts:
			if c.get("go", null) is Dictionary and str(c["go"].get("do", "")) == "battle":
				pickc = c
				break
	for c in opts:
		if pickc != null:
			break
		if c.has("check") and not _tried.has(str(c["t"])) and not (fight and id == "claw"):
			pickc = c
			break
	if pickc == null:
		for c in opts:
			if c.get("go", null) is Dictionary:
				pickc = c
				break
	if pickc == null:
		for c in opts:
			var g = c.get("go", null)
			if g is String and not _visited.has(g):
				pickc = c
				break
	if pickc == null:
		for c in opts:
			if c.get("go", null) == null:
				pickc = c
				break
	if pickc == null:
		pickc = opts[0]
	_tried[str(pickc["t"])] = true
	print("SELFTEST:   choose ", str(pickc["t"]).left(60))
	dialog.pick(pickc)

func _auto_walk() -> void:
	await get_tree().create_timer(0.1).timeout
	if not exploring:
		return
	var next := "mouth"
	while _visit_queue.size() > 0:
		var n: String = _visit_queue.pop_front()
		if camp.spot_open(n):
			next = n
			break
	if Game.shots_dir != "" and not _visited.has("_walk"):
		_visited["_walk"] = true
		await _shot("camp")
	print("SELFTEST: walk to ", next)
	_interact(next)

func _shot_later(nm: String, t: float) -> void:
	await get_tree().create_timer(t).timeout
	await _shot(nm)

func _shot(nm: String) -> void:
	if Game.shots_dir == "":
		return
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_shot_n += 1
	var path := Game.shots_dir.path_join("%02d_%s.png" % [_shot_n, nm])
	img.save_png(path)
	print("SELFTEST: shot ", path)
