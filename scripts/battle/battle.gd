class_name Battle
extends Node
## A fight under Pale, turn by turn on the grid, as From the Ranks fights it (src/031_battle.js): d20 and
## armour, initiative each round, free swings when you walk out of someone's reach, flanking, Moranth
## munitions, the squad's warrens, waves, a second ground, and a god who may answer when the squad falls.

signal finished(result: String)

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const AB := {
	"attack": {"name": "Attack", "desc": "A blow, a bolt or a lash at an enemy in reach."},
	"rally": {"name": "Rally", "desc": "Once a fight. Squadmates within 4 heal, shake off a daze, and get +2 to hit and +2 damage through next round."},
	"shove": {"name": "Shield Drive", "desc": "An adjacent enemy: 1d6+2, and on a hit it is driven back a tile. Into a wall or a body: +1d6. Recharges after 2 rounds."},
	"bash": {"name": "Shield Bash", "desc": "An adjacent enemy: 1d6+3, and on a hit it loses its next turn. Recharges after 2 rounds."},
	"sharper": {"name": "Sharper", "item": "sharper", "desc": "Throw, range 4. 1d10+2 where it lands, 1d6 to everything next to it, squad included. An enemy also loses at least a quarter of its full health where it lands."},
	"burner": {"name": "Burner", "item": "burner", "desc": "Throw, range 4. 1d6 to everything in a 3×3, and it burns for 2 rounds."},
	"cusser": {"name": "Cusser", "item": "cusser", "desc": "From the crossbow's cradle, range 3. 3d8 to the centre and everything next to it, 1d8 a step further. An enemy loses at least half its full health. Scatters on a 1 or 2."},
	"phantom": {"name": "Phantom", "strain": 2, "desc": "Meanas shadow over an enemy's eyes within 5, for its next 2 turns: half the blows that would land go into the dark. Strain 2."},
	"mockra": {"name": "Mockra Whisper", "strain": 2, "desc": "A whisper in an enemy's head within 4: on its next turn it backs away from the squad and does not attack. Strain 2."},
	"mend": {"name": "Mend", "strain": 3, "desc": "Denul on a squadmate within 3, or Ohl himself: 2d6+3. It can bring the fallen back to their feet. Strain 3."},
	"wash": {"name": "Denul Wash", "strain": 2, "desc": "Everyone within 2 heals 1d6+1, stops burning and steadies. Strain 2."},
	"salve": {"name": "Salve", "item": "salve", "desc": "Heal 2d4+4, yourself or an adjacent squadmate, standing or fallen."},
}

var arena: Arena
var ui: Control
var def: Dictionary = {}
var bkey := ""
var opts: Dictionary = {}
var stage := 1
var units: Array = []
var round_n := 0
var cur: Dictionary = {}
var mode := "attack"
var used := {}
var fires: Array = []
var boons := {}
var dust_round := 0
var waves: Array = []
var warren := {"meanas": 1.0, "denul": 1.0}
var ended := false
var hover := Vector2i(-1, -1)
var _snapshot := ""
var _busy := false
var _player_turn := false
var _over_ui := false

signal _turn_done

# the screen
var _title: Label
var _sub: Label
var _order: VBoxContainer
var _bar: HBoxContainer
var _who: RichTextLabel
var _log: RichTextLabel
var _tip: Label
var _banner: Label
var _lines: Array = []

func setup(a: Arena, layer: Control, battle_key: String, o: Dictionary) -> void:
	arena = a
	bkey = battle_key
	opts = o
	def = DB.BATTLES[battle_key]
	_snapshot = JSON.stringify(Game.S)
	_build_ui(layer)

func start() -> void:
	await _begin_stage(def, 1)

# ---------------------------------------------------------------- the grounds

func _begin_stage(d: Dictionary, st: int) -> void:
	stage = st
	var title := str(d.get("title", def.get("title", "")))
	var is_dark := bool(def.get("dark", false))
	arena.build(d, bkey, is_dark)
	arena.set_active(true)
	get_viewport().find_world_3d().environment = arena.env
	warren = d.get("warren", def.get("warren", {"meanas": 1.0, "denul": 1.0}))
	waves = d.get("waves", []).duplicate(true)
	fires.clear()
	Sfx.music(str(def.get("music", "battle")))
	Sfx.ambience("dark" if is_dark else "tunnel")
	# the squad: full health at the start of a fight, carried over between its grounds
	var keep := {}
	for u in units:
		if u["side"] == "p":
			keep[u["id"]] = u
	for u in units:
		if u.has("fig") and is_instance_valid(u["fig"]):
			u["fig"].queue_free()
	units.clear()
	var pp: Array = d["party"]
	var i := 0
	for id in Game.S["squad"]:
		var t: Dictionary = DB.TPL[id]
		var u := {"id": id, "side": "p", "key": id, "name": Game.name_of(id), "mhp": Game.max_hp(id), "ac": int(t["ac"]), "atk": int(t["atk"]),
			"dmg": t["dmg"], "rng": int(t["rng"]), "mv": int(t["mv"]), "init": int(t["init"]), "ab": (t["ab"] as Array).filter(func(a): return AB.has(a)), "magic": t.get("magic", false),
			"strain": 0, "cd": {}, "x": int(pp[i % pp.size()][0]), "y": int(pp[i % pp.size()][1]), "col": t["col"]}
		u["ab"].append("salve")
		if keep.has(id):
			u["hp"] = maxi(1, int(keep[id]["hp"]))
			u["strain"] = int(keep[id].get("strain", 0))
		else:
			u["hp"] = u["mhp"] - int(Game.S.get("bruised", {}).get(id, 0))
		if st == 1:
			u["hp"] = maxi(1, u["hp"])
		_spawn_fig(u)
		units.append(u)
		i += 1
	if st == 1:
		Game.S["bruised"] = {}
	var fl: Array = d["foes"].duplicate(true)
	if st == 1 and opts.has("drop"):
		var keep_f: Array = []
		for j in range(fl.size()):
			if not (j in opts["drop"]):
				keep_f.append(fl[j])
		fl = keep_f
	for fdef in fl:
		_add_foe(str(fdef[0]), int(fdef[1]), int(fdef[2]))
	round_n = 0
	_title.text = title
	_sub.text = str(d.get("warren_text", def.get("warren_text", "")))
	if st == 1:
		blog("[b]%s[/b]" % title)
		if str(opts.get("surprise", "")) == "p":
			blog("Surprise: your squad moves first.")
		elif str(opts.get("surprise", "")) == "e":
			blog("[i]Something moves before you do.[/i]")
		if opts.get("pre", false):
			blog(UI.story(str(def.get("pre_text", ""))))
	else:
		blog("[b]%s[/b]" % title)
	await _banner_show(title)
	if st == 1 and opts.get("pre", false):
		dust_round = 1
		var c := _foe_centre()
		await _sharper_blast(c, null)
	await _rounds()

## keep the whole ground in view, leaning toward whoever is acting
func _focus(p: Vector3) -> void:
	arena.cam_focus = Vector3(0, 0, 1.0).lerp(p, 0.35)

func _foe_centre() -> Vector2i:
	var best := Vector2i(3, 1)
	var bn := -1
	for u in foes():
		var n := 0
		for v in foes():
			if cheb(u, v) <= 1:
				n += 1
		if n > bn:
			bn = n
			best = Vector2i(u["x"], u["y"])
	return best

func _add_foe(key: String, x: int, y: int) -> Dictionary:
	var t: Dictionary = DB.FOES[key]
	var dif := Game.diff()
	var mhp := maxi(1, int(round(int(t["hp"]) * float(dif["foe_hp"]))))
	var p := _free_near(Vector2i(x, y))
	var u := {"id": key + str(units.size()), "side": "e", "key": key, "name": str(t["name"]), "hp": mhp, "mhp": mhp, "ac": int(t["ac"]), "atk": int(t["atk"]) + int(dif["foe_atk"]),
		"dmg": t["dmg"], "rng": int(t["rng"]), "mv": int(t["mv"]), "init": int(t["init"]), "ab": [], "verb": str(t.get("verb", "hits")),
		"boss": t.get("boss", false), "leader": t.get("leader", false), "cd": {}, "x": p.x, "y": p.y}
	_spawn_fig(u)
	units.append(u)
	return u

func _spawn_fig(u: Dictionary) -> void:
	var f := Fig.new()
	var k := str(u["key"])
	if u["side"] == "p":
		f.setup(DB.TPL[k]["kit"], u["name"])
		if k == "kettle":
			f.carry_lamp(true)
	elif k == "shade":
		f.setup({}, u["name"], "shade")
	elif k == "stone":
		f.setup({}, u["name"], "stone")
	else:
		f.setup(DB.FOES[k]["kit"], u["name"])
	arena.add_child(f)
	f.position = Arena.tile_pos(u["x"], u["y"])
	f.rotation.y = PI if u["side"] == "p" else 0.0
	f.label.visible = true
	f.label.modulate = (u["col"] as Color).lerp(UI.INK, 0.4) if u["side"] == "p" else Color("#e8b0a0")
	f.label.font_size = 34
	u["fig"] = f
	_hpbar(u)

func _hpbar(u: Dictionary) -> void:
	var f: Fig = u["fig"]
	var k := clampf(float(u["hp"]) / float(u["mhp"]), 0, 1)
	var bars := int(round(k * 10))
	f.label.text = "%s\n%s" % [u["name"], "▮".repeat(bars) + "▯".repeat(10 - bars)]
	f.label.visible = u["hp"] > 0 or u["side"] == "p"

# ---------------------------------------------------------------- who is where

func party() -> Array:
	return units.filter(func(u): return u["side"] == "p" and u["hp"] > 0)

func foes() -> Array:
	return units.filter(func(u): return u["side"] == "e" and u["hp"] > 0)

func unit_at(x: int, y: int) -> Variant:
	for u in units:
		if u["x"] == x and u["y"] == y and (u["hp"] > 0 or u["side"] == "p"):
			return u
	return null

func open_tile(x: int, y: int) -> bool:
	return not arena.solid(x, y) and unit_at(x, y) == null

func _free_near(p: Vector2i) -> Vector2i:
	if open_tile(p.x, p.y):
		return p
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if open_tile(p.x + dx, p.y + dy):
					return Vector2i(p.x + dx, p.y + dy)
	return p

static func cheb(a: Dictionary, b: Dictionary) -> int:
	return maxi(absi(int(a["x"]) - int(b["x"])), absi(int(a["y"]) - int(b["y"])))

func sees(a: Dictionary, b: Dictionary) -> bool:
	var x0 := int(a["x"])
	var y0 := int(a["y"])
	var x1 := int(b["x"])
	var y1 := int(b["y"])
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		if not (x0 == int(a["x"]) and y0 == int(a["y"])) and not (x0 == x1 and y0 == y1) and arena.solid(x0, y0):
			return false
		if x0 == x1 and y0 == y1:
			return true
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return true

func reach(u: Dictionary) -> Dictionary:
	## tiles u can walk to this turn, with the way there
	var start := Vector2i(u["x"], u["y"])
	var dist := {start: 0}
	var prev := {}
	var q: Array = [start]
	while q.size() > 0:
		var c: Vector2i = q.pop_front()
		if int(dist[c]) >= int(u["mv"]):
			continue
		for d in DIRS:
			var n: Vector2i = c + d
			if dist.has(n) or arena.solid(n.x, n.y):
				continue
			# no cutting a corner between two rocks
			if d.x != 0 and d.y != 0 and arena.solid(c.x + d.x, c.y) and arena.solid(c.x, c.y + d.y):
				continue
			var o = unit_at(n.x, n.y)
			if o != null and (o["side"] != u["side"] or o["hp"] <= 0):
				continue
			dist[n] = int(dist[c]) + 1
			prev[n] = c
			q.append(n)
	var out := {}
	for k in dist:
		if k != start and unit_at(k.x, k.y) == null:
			out[k] = _path(prev, start, k)
	return out

func _path(prev: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	var p: Array = [b]
	var c := b
	while c != a:
		c = prev[c]
		p.push_front(c)
	return p

# ---------------------------------------------------------------- the rounds

func _rounds() -> void:
	while not ended:
		round_n += 1
		await _waves()
		if ended:
			return
		var order := units.filter(func(u): return u["hp"] > 0)
		for u in order:
			u["ini"] = randi_range(1, 20) + int(u["init"]) + randf() * 0.1
		order.sort_custom(func(a, b): return a["ini"] > b["ini"])
		var surprise := str(opts.get("surprise", "")) if stage == 1 and round_n == 1 else ""
		if surprise != "":
			order = order.filter(func(u): return u["side"] == surprise)
		_show_order(order)
		for u in order:
			if ended:
				return
			if u["hp"] <= 0:
				continue
			cur = u
			_show_order(order)
			await _turn(u)
			if await _check_end():
				return
		for f in fires.duplicate():
			if int(f["until"]) < round_n:
				fires.erase(f)
		_draw_fires()

func _waves() -> void:
	for w in waves.duplicate():
		if int(w["round"]) == round_n:
			waves.erase(w)
			blog(UI.story(str(w["text"])))
			Sfx.play("rumble")
			for fd in w["foes"]:
				var u := _add_foe(str(fd[0]), int(fd[1]), int(fd[2]))
				u["fig"].scale = Vector3.ONE * 0.01
				var tw := create_tween()
				tw.tween_property(u["fig"], "scale", Vector3.ONE, 0.5)
			_focus(Arena.tile_pos(int(w["foes"][0][1]), int(w["foes"][0][2])))
			await _wait(0.9)

func _turn(u: Dictionary) -> void:
	u["moved"] = false
	u["acted"] = false
	_focus(u["fig"].position)
	for f in fires:
		if int(f["x"]) == u["x"] and int(f["y"]) == u["y"]:
			blog("%s is standing in fire." % u["name"])
			await _hurt(u, _roll([1, 4, 0]), "fire")
			if u["hp"] <= 0:
				return
	if u["side"] == "p" and int(u.get("strain", 0)) > 0:
		u["strain"] = int(u["strain"]) - 1
	if u.get("stun", false):
		u["stun"] = false
		blog("%s is still reeling, and loses the turn." % u["name"])
		_float(u, "dazed", Color("#e8c073"))
		await _wait(0.6)
		return
	if u["side"] == "e":
		await _wait(0.25)
		await _ai(u)
		return
	if Game.autoplay:
		await _auto(u)
		return
	_player_turn = true
	mode = "attack"
	_refresh()
	await _turn_done
	_player_turn = false
	arena.clear_marks()

# ---------------------------------------------------------------- the player's hand

func _unhandled_input(e: InputEvent) -> void:
	if not _player_turn or _busy or ended:
		return
	if e is InputEventMouseMotion:
		var t := arena.pick_tile(e.position)
		if t != hover:
			hover = t
			_hover()
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			arena.cam_yaw -= e.relative.x * 0.006
			arena.cam_pitch = clampf(arena.cam_pitch + e.relative.y * 0.004, 0.45, 1.35)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			var t := arena.pick_tile(e.position)
			if t.x >= 0:
				_click(t)
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			arena.cam_dist = clampf(arena.cam_dist - 1.0, 9.0, 26.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			arena.cam_dist = clampf(arena.cam_dist + 1.0, 9.0, 26.0)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			pass
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE or e.keycode == KEY_ENTER:
			_end_turn()
		elif e.keycode == KEY_ESCAPE:
			mode = "attack"
			_refresh()
		elif e.keycode == KEY_Q:
			arena.cam_yaw += 0.4
		elif e.keycode == KEY_E:
			arena.cam_yaw -= 0.4
		elif e.keycode >= KEY_1 and e.keycode <= KEY_9:
			var acts := _actions(cur)
			var i: int = e.keycode - KEY_1
			if i < acts.size():
				_pick_action(acts[i])

func _actions(u: Dictionary) -> Array:
	var out: Array = ["attack"]
	for a in u["ab"]:
		out.append(a)
	return out

func _can(u: Dictionary, a: String) -> bool:
	if u["acted"]:
		return false
	var A: Dictionary = AB[a]
	if A.has("item") and int(Game.S["inv"].get(A["item"], 0)) <= 0:
		return false
	if A.has("strain") and int(u.get("strain", 0)) + int(A["strain"]) > 6:
		return false
	if a == "rally" and used.get("rally", 0) >= 1:
		return false
	if int(u["cd"].get(a, -1)) >= round_n:
		return false
	return _targets(u, a).size() > 0

func _targets(u: Dictionary, a: String) -> Array:
	var out: Array = []
	match a:
		"attack":
			for f in foes():
				if _in_range(u, f):
					out.append(Vector2i(f["x"], f["y"]))
		"rally", "wash":
			out.append(Vector2i(u["x"], u["y"]))
		"shove", "bash":
			for f in foes():
				if cheb(u, f) == 1:
					out.append(Vector2i(f["x"], f["y"]))
		"sharper", "burner", "cusser":
			var r := 3 if a == "cusser" else 4
			for y in range(Arena.H):
				for x in range(Arena.W):
					var t := {"x": x, "y": y}
					if not arena.solid(x, y) and cheb(u, t) <= r and cheb(u, t) >= 1 and sees(u, t):
						out.append(Vector2i(x, y))
		"phantom", "mockra":
			var r := 5 if a == "phantom" else 4
			for f in foes():
				if cheb(u, f) <= r and sees(u, f):
					out.append(Vector2i(f["x"], f["y"]))
		"mend":
			for p in units:
				if p["side"] == "p" and cheb(u, p) <= 3 and sees(u, p) and p["hp"] < p["mhp"]:
					out.append(Vector2i(p["x"], p["y"]))
		"salve":
			for p in units:
				if p["side"] == "p" and cheb(u, p) <= 1 and p["hp"] < p["mhp"]:
					out.append(Vector2i(p["x"], p["y"]))
	return out

func _in_range(a: Dictionary, b: Dictionary) -> bool:
	var d := cheb(a, b)
	if d > int(a["rng"]):
		return false
	if d > 1:
		if dust_round == round_n:
			return false
		return sees(a, b)
	return true

func _pick_action(a: String) -> void:
	if _busy or not _player_turn:
		return
	if not _can(cur, a):
		return
	if a == "rally" or a == "wash":
		_do(a, Vector2i(cur["x"], cur["y"]))
		return
	mode = a
	_refresh()

func _click(t: Vector2i) -> void:
	var u := cur
	var tg := _targets(u, mode) if not u["acted"] or mode == "attack" else []
	if not u["acted"] and t in _targets(u, mode) and _can(u, mode):
		_do(mode, t)
		return
	if not u["moved"]:
		var r := reach(u)
		if r.has(t):
			_move_player(u, r[t])
			return
	# clicking an enemy while choosing something else: fall back to a plain attack
	if not u["acted"] and t in _targets(u, "attack"):
		_do("attack", t)

func _move_player(u: Dictionary, path: Array) -> void:
	_busy = true
	arena.clear_marks()
	await _walk(u, path)
	u["moved"] = true
	_busy = false
	if await _check_end():
		_turn_done.emit()
		return
	_after()

func _do(a: String, t: Vector2i) -> void:
	_busy = true
	arena.clear_marks()
	await _run(cur, a, t)
	cur["acted"] = true
	_busy = false
	if await _check_end():
		_turn_done.emit()
		return
	mode = "attack"
	_after()

func _after() -> void:
	if ended:
		return
	if cur["hp"] <= 0 or (cur["moved"] and cur["acted"]):
		await _wait(0.3)
		_turn_done.emit()
		return
	if cur["moved"] and not _has_any(cur):
		await _wait(0.3)
		_turn_done.emit()
		return
	_refresh()

func _has_any(u: Dictionary) -> bool:
	for a in _actions(u):
		if _can(u, a):
			return true
	return false

func _end_turn() -> void:
	if _player_turn and not _busy:
		_turn_done.emit()

func _hover() -> void:
	arena.clear_marks("hover")
	_tip.text = ""
	if hover.x < 0:
		return
	arena.mark(hover.x, hover.y, Color(1, 1, 1, 0.12), "hover", 0.04)
	var o = unit_at(hover.x, hover.y)
	if o != null and o["side"] == "e" and (mode == "attack" or mode == "shove" or mode == "bash") and Vector2i(o["x"], o["y"]) in _targets(cur, mode):
		var p := _hit_chance(cur, o)
		var d: Array = cur["dmg"] if mode == "attack" else ([1, 6, 2] if mode == "shove" else [1, 6, 3])
		_tip.text = "%s → %s   %d%% to hit   %dd%d%+d" % [cur["name"], o["name"], p, d[0], d[1], d[2]]
	elif o != null:
		_tip.text = "%s   %d / %d   armour %d" % [o["name"], o["hp"], o["mhp"], o["ac"]]

func _refresh() -> void:
	if ended:
		return
	arena.clear_marks("m")
	var u := cur
	if not u["moved"]:
		for k in reach(u):
			arena.mark(k.x, k.y, Color(0.45, 0.7, 1.0, 0.16))
	if not u["acted"]:
		var col := Color(1.0, 0.35, 0.25, 0.42)
		if mode in ["mend", "salve", "rally", "wash"]:
			col = Color(0.4, 1.0, 0.6, 0.4)
		elif mode in ["sharper", "burner", "cusser"]:
			col = Color(1.0, 0.7, 0.25, 0.22)
		elif mode in ["phantom", "mockra"]:
			col = Color(0.65, 0.5, 1.0, 0.4)
		for t in _targets(u, mode):
			arena.mark(t.x, t.y, col)
	arena.mark(u["x"], u["y"], Color(1.0, 0.85, 0.4, 0.35))
	_draw_fires()
	_show_bar()

func _draw_fires() -> void:
	arena.clear_marks("fire")
	for f in fires:
		arena.mark(int(f["x"]), int(f["y"]), Color(1.0, 0.45, 0.1, 0.35), "fire", 0.02)

# ---------------------------------------------------------------- doing things

func _run(u: Dictionary, a: String, t: Vector2i) -> void:
	var tu = unit_at(t.x, t.y)
	match a:
		"attack":
			if tu != null:
				await _attack(u, tu, {})
		"rally":
			used["rally"] = 1
			Sfx.play("heal")
			u["fig"].act("cast", 0.8)
			blog("%s: \"On me, you sorry lot!\" The squad steadies." % u["name"])
			for p in party():
				if cheb(u, p) <= 4:
					_heal(p, 3 + int(Game.S["lvl"]))
					p["rally_until"] = round_n + 1
					p["stun"] = false
			await _wait(0.6)
		"shove", "bash":
			u["cd"][a] = round_n + 2
			if tu == null:
				return
			var r := await _attack(u, tu, {"dmg": [1, 6, 2] if a == "shove" else [1, 6, 3], "verb": "drives a shield into" if a == "shove" else "shield-bashes", "anim": "bash"})
			if r.get("hit", false) and tu["hp"] > 0:
				if a == "bash":
					if tu.get("boss", false):
						blog("%s takes the shield and doesn't so much as blink." % tu["name"])
					else:
						tu["stun"] = true
						blog("%s reels, dazed." % tu["name"])
						_float(tu, "dazed", Color("#e8c073"))
				else:
					await _drive(u, tu)
		"sharper":
			_use_item("sharper")
			await _throw(u, t, "sharper")
		"burner":
			_use_item("burner")
			await _throw(u, t, "burner")
		"cusser":
			_use_item("cusser")
			await _throw(u, t, "cusser")
		"phantom":
			u["strain"] = int(u["strain"]) + 2
			Sfx.play("shadow")
			u["fig"].act("cast", 0.7)
			await _bolt(u, tu, Color("#9a86e0"))
			tu["blind"] = 2
			_float(tu, "blinded", Color("#b8a8f0"))
			blog("%s pulls Meanas down over %s's eyes. For its next two turns it will be fighting phantoms." % [u["name"], tu["name"]])
		"mockra":
			u["strain"] = int(u["strain"]) + 2
			Sfx.play("shadow", 0.0, 1.3)
			u["fig"].act("cast", 0.7)
			await _bolt(u, tu, Color("#c8a8ff"))
			if tu.get("boss", false):
				blog("%s whispers into the Stonebound, and the stone has nothing in it to hear." % u["name"])
				_float(tu, "no mind", Color("#a99a88"))
			else:
				tu["fear"] = 1
				_float(tu, "afraid", Color("#c8a8ff"))
				blog("%s whispers something in %s's head that it would rather not have heard." % [u["name"], tu["name"]])
		"mend":
			u["strain"] = int(u["strain"]) + 3
			Sfx.play("heal")
			u["fig"].act("cast", 0.8)
			var n := maxi(1, int(round(_roll([2, 6, 3]) * float(warren.get("denul", 1.0)))))
			_heal(tu, n)
			blog("%s %s%s." % [u["name"], "tends his own wounds" if tu == u else "lays hands on " + str(tu["name"]), ". Denul comes thin and grudging" if float(warren.get("denul", 1.0)) < 1.0 else ""])
			await _wait(0.5)
		"wash":
			u["strain"] = int(u["strain"]) + 2
			Sfx.play("heal", 0.0, 0.8)
			u["fig"].act("cast", 0.8)
			for p in units:
				if p["side"] == "p" and cheb(u, p) <= 2:
					_heal(p, maxi(1, int(round(_roll([1, 6, 1]) * float(warren.get("denul", 1.0))))))
					p["stun"] = false
			blog("%s lets Denul run out of him like water." % u["name"])
			await _wait(0.5)
		"salve":
			_use_item("salve")
			Sfx.play("heal")
			u["fig"].act("talk", 0.6)
			_heal(tu, _roll([2, 4, 4]))
			blog("%s slaps salve on %s." % [u["name"], "their own wounds" if tu == u else tu["name"]])
			await _wait(0.4)

func _use_item(it: String) -> void:
	Game.S["inv"][it] = maxi(0, int(Game.S["inv"][it]) - 1)

func _roll(d: Array) -> int:
	var n := int(d[2])
	for i in range(int(d[0])):
		n += randi_range(1, int(d[1]))
	return n

func _hit_bonus(a: Dictionary, t: Dictionary) -> int:
	var b := int(a["atk"])
	if a["side"] == "p":
		if str(Game.S.get("card", "")) == "oponn":
			b += 1
		if int(a.get("rally_until", -1)) >= round_n:
			b += 2
		b += int(boons.get("atk", 0))
	else:
		if str(Game.S.get("card", "")) == "knight":
			b -= 1
		b -= int(boons.get("foe_atk", 0))
	if _flanked(a, t):
		b += 2
	return b

func _flanked(a: Dictionary, t: Dictionary) -> bool:
	if cheb(a, t) != 1:
		return false
	var da := Vector2i(int(a["x"]) - int(t["x"]), int(a["y"]) - int(t["y"]))
	for o in units:
		if o == a or o["side"] != a["side"] or o["hp"] <= 0 or cheb(o, t) != 1:
			continue
		var do_ := Vector2i(int(o["x"]) - int(t["x"]), int(o["y"]) - int(t["y"]))
		if da.x * do_.x + da.y * do_.y < 0:
			return true
	return false

func _ac(t: Dictionary) -> int:
	return int(t["ac"]) + (int(boons.get("ac", 0)) if t["side"] == "p" else 0)

func _hit_chance(a: Dictionary, t: Dictionary) -> int:
	var b := _hit_bonus(a, t)
	var n := 0
	for r in range(1, 21):
		if r == 20 or (r != 1 and r + b >= _ac(t)):
			n += 1
	var p := n / 20.0
	if int(a.get("blind", 0)) > 0:
		p *= 0.5
	return int(round(p * 100))

func _attack(a: Dictionary, t: Dictionary, o: Dictionary) -> Dictionary:
	a["fig"].face(t["fig"].position)
	var ranged := cheb(a, t) > 1
	var magic := bool(a.get("magic", false)) and str(a["key"]) == "tuft"
	if ranged:
		a["fig"].act("cast" if magic else "shoot", 0.55)
		Sfx.play("magic" if magic else "bolt")
		await _wait(0.18)
		await _bolt(a, t, Color("#9a86e0") if magic else Color("#d8c8a8"))
	else:
		a["fig"].act(str(o.get("anim", "thrust" if str(a["key"]) in ["brisk", "xbow", "kettle"] else "strike")), 0.5)
		Sfx.play("swing")
		await _wait(0.25)
	var nat := randi_range(1, 20)
	var b := _hit_bonus(a, t)
	var crit_on := 19 if a["side"] == "p" and str(Game.S.get("card", "")) == "assassin" else 20
	var hit := nat >= crit_on or (nat != 1 and nat + b >= _ac(t))
	if hit and int(a.get("blind", 0)) > 0 and randf() < 0.5:
		hit = false
		blog("%s swings at a phantom." % a["name"])
	var verb := str(o.get("verb", a.get("verb", "hits" if not ranged else "shoots at")))
	if a["side"] == "p" and not o.has("verb"):
		verb = "lashes" if magic else ("shoots" if ranged else "hits")
	if not hit:
		Sfx.play("miss")
		_float(t, "miss", Color("#a89c88"))
		blog("%s %s %s, and misses." % [a["name"], verb if a["side"] == "e" else "goes for", t["name"]])
		await _wait(0.35)
		return {"hit": false}
	var d: Array = o.get("dmg", a["dmg"])
	var dmg := _roll(d)
	var crit := nat >= crit_on
	if crit:
		dmg += _roll([d[0], d[1], 0])
	if a["side"] == "p" and int(a.get("rally_until", -1)) >= round_n:
		dmg += 2
	if a["side"] == "p":
		dmg += int(boons.get("dmg", 0))
	if magic:
		dmg = maxi(1, int(round(dmg * float(warren.get("meanas", 1.0)))))
	Sfx.play("clash" if t.get("boss", false) or str(t["key"]) in ["brisk", "sgt", "moreau"] else "hit")
	blog("%s %s %s for %d%s." % [a["name"], verb, t["name"], dmg, ", a critical" if crit else ""])
	await _hurt(t, dmg, "crit" if crit else "")
	return {"hit": true, "dmg": dmg}

func _hurt(t: Dictionary, n: int, why := "") -> void:
	t["hp"] = int(t["hp"]) - n
	_float(t, ("%d!" % n) if why == "crit" else str(n), Color("#ff6a4a") if t["side"] == "p" else Color("#ffd27a"))
	t["fig"].flinch()
	if why == "crit":
		arena.shake(0.35)
	if t["hp"] <= 0:
		t["hp"] = 0
		if t["side"] == "p":
			t["fig"].set_down(true)
			Sfx.play("fall")
			blog("[color=#e08a7a]%s goes down.[/color]" % t["name"])
		else:
			t["fig"].set_down(true)
			Sfx.play("fall")
			blog("[color=#9fd3a8]%s falls.[/color]" % t["name"])
			var f: Fig = t["fig"]
			var tw := create_tween()
			tw.tween_interval(1.2)
			tw.tween_property(f, "scale", Vector3(1, 0.01, 1), 0.6)
			tw.tween_callback(f.hide)
	_hpbar(t)
	await _wait(0.25)

func _heal(t: Dictionary, n: int) -> void:
	var was_down := int(t["hp"]) <= 0
	t["hp"] = mini(int(t["mhp"]), int(t["hp"]) + n)
	if was_down and t["hp"] > 0:
		t["fig"].set_down(false)
		blog("%s gets back up." % t["name"])
	_float(t, "+%d" % n, Color("#9fe0b8"))
	_hpbar(t)

func _drive(u: Dictionary, t: Dictionary) -> void:
	if t.get("boss", false):
		blog("%s takes the shield and doesn't give a step." % t["name"])
		_float(t, "too heavy", Color("#a99a88"))
		return
	var dx := signi(int(t["x"]) - int(u["x"]))
	var dy := signi(int(t["y"]) - int(u["y"]))
	var n := Vector2i(int(t["x"]) + dx, int(t["y"]) + dy)
	if not open_tile(n.x, n.y):
		blog("%s goes back into what's behind it, hard." % t["name"])
		await _hurt(t, _roll([1, 6, 0]))
		return
	blog("%s drives %s back." % [u["name"], t["name"]])
	t["x"] = n.x
	t["y"] = n.y
	var tw := create_tween()
	tw.tween_property(t["fig"], "position", Arena.tile_pos(n.x, n.y), 0.2)
	await tw.finished

# munitions

func _throw(u: Dictionary, t: Vector2i, kind: String) -> void:
	u["fig"].face(Arena.tile_pos(t.x, t.y))
	u["fig"].act("shoot" if kind == "cusser" else "throw", 0.6)
	var nat := randi_range(1, 20)
	if nat == 1 or (kind == "cusser" and nat == 2):
		var d: Vector2i = DIRS[randi() % DIRS.size()] * (1 + (1 if kind == "cusser" and randf() < 0.5 else 0))
		var n := t + d
		if not arena.solid(n.x, n.y) and n.x >= 0 and n.y >= 0 and n.x < Arena.W and n.y < Arena.H:
			t = n
			blog("The %s goes wide." % kind)
	blog({"sharper": "%s lobs a sharper.", "burner": "%s throws a burner.", "cusser": "%s cradles a cusser on the crossbow and looses it. The ceiling thinks about it."}[kind] % u["name"])
	Sfx.play("swing", -4.0, 0.7)
	await _arc(u["fig"].position + Vector3(0, 1.6, 0), Arena.tile_pos(t.x, t.y), kind)
	match kind:
		"sharper":
			await _sharper_blast(t, u)
		"burner":
			Sfx.play("burner")
			_boom(t, Color(1.0, 0.5, 0.2), 1.0)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var x := t.x + dx
					var y := t.y + dy
					if arena.solid(x, y):
						continue
					fires.append({"x": x, "y": y, "until": round_n + 2})
					var o = unit_at(x, y)
					if o != null and o["hp"] > 0:
						await _blast_hit(o, _blast_dmg(o, [1, 6, 0], 0.1))
			_draw_fires()
		"cusser":
			Sfx.play("cusser")
			_boom(t, Color(1.0, 0.95, 0.75), 2.0)
			arena.shake(1.0)
			for o in units.duplicate():
				if o["hp"] <= 0:
					continue
				var d := maxi(absi(int(o["x"]) - t.x), absi(int(o["y"]) - t.y))
				if d <= 1:
					await _blast_hit(o, _blast_dmg(o, [3, 8, 0], 0.5))
				elif d == 2:
					await _blast_hit(o, _blast_dmg(o, [1, 8, 0], 1.0 / 7.0))

func _sharper_blast(t: Vector2i, _u) -> void:
	Sfx.play("sharper")
	_boom(t, Color(1.0, 0.8, 0.4), 1.2)
	arena.shake(0.6)
	for o in units.duplicate():
		if o["hp"] <= 0:
			continue
		var d := maxi(absi(int(o["x"]) - t.x), absi(int(o["y"]) - t.y))
		if d == 0:
			await _blast_hit(o, _blast_dmg(o, [1, 10, 2], 0.25))
		elif d == 1:
			await _blast_hit(o, _blast_dmg(o, [1, 6, 0], 0.1))

func _blast_hit(o: Dictionary, n: int) -> void:
	blog("%s takes %d." % [o["name"], n])
	await _hurt(o, n)

## a munition's share: an enemy loses at least a part of its full health (a leader or the Stonebound half that)
func _blast_dmg(o: Dictionary, d: Array, share: float) -> int:
	var n := _roll(d)
	if str(Game.S.get("card", "")) == "oponn":
		n += 1
	if o["side"] == "e":
		var s := share * (0.5 if o.get("leader", false) or o.get("boss", false) else 1.0)
		n = maxi(n, int(ceil(int(o["mhp"]) * s)))
	return n

# ---------------------------------------------------------------- walking, with free swings

func _walk(u: Dictionary, path: Array) -> void:
	var f: Fig = u["fig"]
	f.moving = true
	f.speed = 4.0
	for i in range(1, path.size()):
		var from: Vector2i = path[i - 1]
		var to: Vector2i = path[i]
		# leaving someone's reach: they get a swing
		for e in units:
			if e["side"] == u["side"] or e["hp"] <= 0 or e.get("stun", false) or int(e.get("aoo", -1)) == round_n:
				continue
			if int(e["rng"]) > 1:
				continue  # a crossbow or a warren doesn't get a swing at someone walking past
			var was := maxi(absi(int(e["x"]) - from.x), absi(int(e["y"]) - from.y)) == 1
			var will := maxi(absi(int(e["x"]) - to.x), absi(int(e["y"]) - to.y)) == 1
			if was and not will:
				e["aoo"] = round_n
				f.moving = false
				blog("%s gets a free swing as %s goes past." % [e["name"], u["name"]])
				await _attack(e, u, {"verb": "swings at"})
				if u["hp"] <= 0:
					return
				f.moving = true
		f.face(Arena.tile_pos(to.x, to.y))
		var tw := create_tween()
		tw.tween_property(f, "position", Arena.tile_pos(to.x, to.y), 0.26 if not Game.selftest else 0.01)
		Sfx.play("step_stone", -10.0)
		await tw.finished
		u["x"] = to.x
		u["y"] = to.y
		_focus(f.position)
		for fi in fires:
			if int(fi["x"]) == to.x and int(fi["y"]) == to.y:
				blog("%s walks through the fire." % u["name"])
				await _hurt(u, _roll([1, 4, 0]), "fire")
				if u["hp"] <= 0:
					f.moving = false
					return
	f.moving = false

# ---------------------------------------------------------------- the enemy's hand

func _ai(u: Dictionary) -> void:
	if int(u.get("blind", 0)) > 0:
		u["blind"] = int(u["blind"]) - 1
	if int(u.get("fear", 0)) > 0:
		u["fear"] = 0
		blog("%s backs away from the squad, shaking its head." % u["name"])
		var r := reach(u)
		var best = null
		var bs := -1.0
		for k in r:
			var s := 0.0
			for p in party():
				s += maxi(absi(k.x - int(p["x"])), absi(k.y - int(p["y"])))
			if s > bs:
				bs = s
				best = k
		if best != null:
			await _walk(u, r[best])
		return
	var ps := party()
	if ps.is_empty():
		return
	# pick a target: the nearest, or the weakest for a shade
	ps.sort_custom(func(a, b): return _score(u, a) < _score(u, b))
	var t: Dictionary = ps[0]
	if int(u["rng"]) > 1:
		await _ai_ranged(u, ps)
		return
	if cheb(u, t) > 1:
		var r := reach(u)
		var best = null
		var bd := 999
		for k in r:
			var d := maxi(absi(k.x - int(t["x"])), absi(k.y - int(t["y"])))
			var steps: int = r[k].size()
			if d < bd or (d == bd and best != null and steps < r[best].size()):
				bd = d
				best = k
		if best != null and bd < cheb(u, t):
			await _walk(u, r[best])
		if u["hp"] <= 0:
			return
		# anyone in reach now?
		for p in party():
			if cheb(u, p) == 1:
				t = p
				break
	if cheb(u, t) == 1 and t["hp"] > 0:
		await _attack(u, t, {})

func _score(u: Dictionary, p: Dictionary) -> float:
	var d := float(cheb(u, p))
	if str(u["key"]) == "shade":
		return d * 0.6 + float(p["hp"]) * 0.4
	return d + float(p["hp"]) * 0.05

func _ai_ranged(u: Dictionary, ps: Array) -> void:
	var adj := false
	for p in ps:
		if cheb(u, p) == 1:
			adj = true
	var shot = _best_shot(u, ps)
	if adj or shot == null:
		var r := reach(u)
		var best = null
		var bs := -999.0
		for k in r:
			var pos := {"x": k.x, "y": k.y, "rng": u["rng"]}
			var s := 0.0
			var near := 99
			var can := false
			for p in ps:
				var d := maxi(absi(k.x - int(p["x"])), absi(k.y - int(p["y"])))
				near = mini(near, d)
				if d <= int(u["rng"]) and d > 1 and sees(pos, p):
					can = true
			s = (10.0 if can else 0.0) + minf(near, 3) - r[k].size() * 0.1
			if s > bs:
				bs = s
				best = k
		if best != null:
			await _walk(u, r[best])
		if u["hp"] <= 0:
			return
		shot = _best_shot(u, party())
	if shot != null and dust_round != round_n:
		await _attack(u, shot, {})
	elif dust_round == round_n:
		blog("%s can't see to shoot through the dust." % u["name"])

func _best_shot(u: Dictionary, ps: Array) -> Variant:
	var best = null
	for p in ps:
		if p["hp"] > 0 and _in_range(u, p) and (best == null or int(p["hp"]) < int(best["hp"])):
			best = p
	return best

## the squad, playing itself (the self-test)
func _auto(u: Dictionary) -> void:
	await _wait(0.05)
	if "mend" in u["ab"]:
		for p in units:
			if p["side"] == "p" and p["hp"] < int(p["mhp"]) / 2 and _can(u, "mend") and Vector2i(p["x"], p["y"]) in _targets(u, "mend"):
				await _run(u, "mend", Vector2i(p["x"], p["y"]))
				return
	if "sharper" in u["ab"] and _can(u, "sharper") and foes().size() >= 2:
		var c := _foe_centre()
		if Vector2i(c.x, c.y) in _targets(u, "sharper") and cheb(u, {"x": c.x, "y": c.y}) >= 2:
			await _run(u, "sharper", c)
			return
	var ts := _targets(u, "attack")
	if ts.is_empty():
		var fs := foes()
		if fs.is_empty():
			return
		fs.sort_custom(func(a, b): return cheb(u, a) < cheb(u, b))
		var t: Dictionary = fs[0]
		var r := reach(u)
		var best = null
		var bd := 999
		for k in r:
			var d := maxi(absi(k.x - int(t["x"])), absi(k.y - int(t["y"])))
			if d < bd:
				bd = d
				best = k
		if best != null:
			await _walk(u, r[best])
		ts = _targets(u, "attack")
	if not ts.is_empty() and u["hp"] > 0:
		await _run(u, "attack", ts[0])

# ---------------------------------------------------------------- the end of it

func _check_end() -> bool:
	if ended:
		return true
	if foes().is_empty() and waves.filter(func(w): return int(w["round"]) > round_n).is_empty():
		var xp := int((def if stage == 1 else def["stage2"]).get("xp", 0))
		if xp > 0:
			if Game.gain_xp(xp):
				Sfx.play("level")
			Game.note("+%d experience." % xp, "good")
			blog("[color=#9fd3a8]+%d experience.[/color]" % xp)
		if stage == 1 and def.has("stage2"):
			await _wait(1.0)
			await _begin_stage(def["stage2"], 2)
			return true
		ended = true
		await _victory()
		return true
	if foes().is_empty():
		# the wave is still coming: the next round brings it
		return false
	if party().is_empty():
		if await _god():
			return false
		ended = true
		await _defeat()
		return true
	return false

func _god() -> bool:
	var best := ""
	var bl := 0
	for id in Game.S["squad"]:
		if id == "sgt":
			continue
		var l := int(Game.S["loy"].get(id, 0))
		if l > bl:
			bl = l
			best = id
	var god := str(DB.TPL[best]["god"]) if best != "" else str(DB.TPL["sgt"]["god"])
	var gu: Array = Game.S.get("gods_used", [])
	if god in gu:
		return false
	gu.append(god)
	Game.S["gods_used"] = gu
	var G: Dictionary = DB.GODS[god]
	Sfx.play("bell")
	await _banner_show(god + " answers")
	blog("[color=#e8c073]%s[/color]" % UI.story(str(G["line"])))
	blog("[color=#e8c073]%s[/color]" % str(G["boon"]))
	match god:
		"Hood":
			boons["ac"] = 2
		"Oponn":
			boons["atk"] = 2
		"Shadowthrone":
			boons["foe_atk"] = 2
		"Fener":
			boons["dmg"] = 2
	for p in units:
		if p["side"] == "p":
			p["hp"] = int(p["mhp"]) if god == "Soliel" else maxi(1, int(p["mhp"]) / 2)
			p["fig"].set_down(false)
			_hpbar(p)
	Game.note("%s answered. %s" % [god, str(G["boon"])], "good")
	return true

func _victory() -> void:
	Sfx.play("level")
	Sfx.music("")
	await _banner_show("The ground is yours")
	await _wait(0.6)
	_cleanup()
	finished.emit("won")

func _defeat() -> void:
	Sfx.music("")
	await _banner_show("The squad falls")
	await _wait(0.4)
	_cleanup()
	finished.emit("lost")

func restore_snapshot() -> void:
	var d = JSON.parse_string(_snapshot)
	if typeof(d) == TYPE_DICTIONARY:
		Game.S = d
		Game.normalise()

func _cleanup() -> void:
	_player_turn = false
	if ui and is_instance_valid(ui):
		ui.queue_free()

# ---------------------------------------------------------------- effects

func _wait(s: float) -> void:
	if Game.selftest:
		s = minf(s, 0.01)
	await get_tree().create_timer(s).timeout

var _floats: Array = []  # [label, time spawned, where it started] for the words still rising

func _float(u: Dictionary, text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UI.font("sans_b")
	l.font_size = 64
	l.pixel_size = 0.006
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	arena.add_child(l)
	# the word sits at the height of the name tag and is pushed up the screen from there, so it reads above the tag
	# whatever the camera's angle; words that pop close together (a steady and a miss on neighbours) stack upward
	var fg: Fig = u["fig"]
	var tag := fg.get_node_or_null("tag") as Node3D
	# the name tag rides on the figure, scaled with it: start from where it really is
	var pos := (tag.global_position if tag and tag.is_inside_tree() else fg.position + Vector3(0, 2.45 * fg.scale.y, 0)) + Vector3(randf_range(-0.2, 0.2), 0.25, 0)
	var now := Time.get_ticks_msec()
	_floats = _floats.filter(func(f): return is_instance_valid(f[0]) and now - int(f[1]) < 900)
	_floats.sort_custom(func(a, b): return float(a[3]) < float(b[3]))
	var lift := 0.0
	for f in _floats:
		var fp: Vector3 = f[2]
		if Vector2(fp.x - pos.x, fp.z - pos.z).length() < 2.4 and absf(float(f[3]) - lift) < 64.0:
			lift = float(f[3]) + 72.0
	_floats.append([l, now, pos, lift])
	l.position = pos
	l.offset = Vector2(0, 60.0 + lift)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "offset:y", 60.0 + lift + 170.0, 1.1)
	tw.tween_property(l, "modulate:a", 0.0, 1.1).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)

func _bolt(a: Dictionary, t: Dictionary, col: Color) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 3.0
	var s := SphereMesh.new()
	s.radius = 0.08
	s.height = 0.16
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = m
	mi.scale = Vector3(1, 1, 3)
	arena.add_child(mi)
	var from: Vector3 = (a["fig"] as Fig).position + Vector3(0, 1.4, 0)
	var to: Vector3 = (t["fig"] as Fig).position + Vector3(0, 1.2, 0)
	mi.position = from
	mi.look_at_from_position(from, to, Vector3.UP)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.5
	l.omni_range = 3.0
	mi.add_child(l)
	# a fading streak behind it, so the shot reads as flying, not as a bead
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.albedo_color = Color(col, 0.55)
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tc := CylinderMesh.new()
	tc.top_radius = 0.0
	tc.bottom_radius = 0.055
	tc.height = 0.45
	tc.radial_segments = 8
	tc.rings = 1
	var tail := MeshInstance3D.new()
	tail.mesh = tc
	tail.material_override = tm
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.rotation.x = PI / 2
	tail.position = Vector3(0, 0, 0.24)
	mi.add_child(tail)
	var tw := create_tween()
	tw.tween_property(mi, "position", to, clampf(from.distance_to(to) / 28.0, 0.08, 0.3) if not Game.selftest else 0.01)
	await tw.finished
	mi.queue_free()

func _arc(from: Vector3, to: Vector3, kind: String) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = {"sharper": Color("#c9a36b"), "burner": Color("#c0502a"), "cusser": Color("#e8e0c8")}[kind]
	var s := SphereMesh.new()
	s.radius = 0.12 if kind != "cusser" else 0.2
	s.height = s.radius * 2
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = m
	arena.add_child(mi)
	var dur := 0.55 if not Game.selftest else 0.01
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var p := from.lerp(to, k)
		p.y += sin(k * PI) * (2.5 + from.distance_to(to) * 0.15)
		mi.position = p, 0.0, 1.0, dur)
	await tw.finished
	mi.queue_free()

func _boom(t: Vector2i, col: Color, size: float) -> void:
	var at := Arena.tile_pos(t.x, t.y)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 8.0 * size
	l.omni_range = 8.0 * size
	l.position = at + Vector3(0, 1.0, 0)
	arena.add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.7)
	tw.tween_callback(l.queue_free)
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(60 * size)
	p.lifetime = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 80
	pm.initial_velocity_min = 3.0 * size
	pm.initial_velocity_max = 7.0 * size
	pm.gravity = Vector3(0, -6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var cr := Gradient.new()
	cr.set_color(0, col)
	cr.set_color(1, Color(0.2, 0.15, 0.1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = cr
	pm.color_ramp = gt
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.4, 0.4)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = Fig._soft_dot_add()
	qm.material = fm
	p.draw_pass_1 = qm
	p.position = at + Vector3(0, 0.4, 0)
	arena.add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- the screen

func _build_ui(layer: Control) -> void:
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	var top := VBoxContainer.new()
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -500
	top.offset_right = 500
	top.offset_top = 18
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(top)
	_title = UI.label("", 34, UI.BRASS, "sc")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_title)
	_sub = UI.label("", 20, UI.DIM, "fell_i")
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_sub)
	# the order of the round
	var op := PanelContainer.new()
	op.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 1, 4, 14, 0.86))
	op.position = Vector2(20, 110)
	op.custom_minimum_size = Vector2(300, 0)
	op.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(op)
	_order = VBoxContainer.new()
	_order.add_theme_constant_override("separation", 4)
	op.add_child(_order)
	# the log
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 1, 4, 14, 0.82))
	lp.anchor_left = 1.0
	lp.anchor_right = 1.0
	lp.offset_left = -470
	lp.offset_right = -20
	lp.offset_top = 110
	lp.offset_bottom = 640
	lp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(lp)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.add_theme_font_override("normal_font", UI.font("sans"))
	_log.add_theme_font_override("italics_font", UI.font("fell_i"))
	_log.add_theme_font_override("bold_font", UI.font("sans_b"))
	_log.add_theme_font_size_override("normal_font_size", 19)
	_log.add_theme_font_size_override("bold_font_size", 19)
	_log.add_theme_font_size_override("italics_font_size", 20)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lp.add_child(_log)
	# the hand
	var bp := PanelContainer.new()
	bp.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BRASS_DIM, 1, 4, 16, 0.92))
	bp.anchor_left = 0.5
	bp.anchor_right = 0.5
	bp.anchor_top = 1.0
	bp.anchor_bottom = 1.0
	bp.offset_left = -720
	bp.offset_right = 720
	bp.offset_top = -170
	bp.offset_bottom = -20
	ui.add_child(bp)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	bp.add_child(bv)
	_who = RichTextLabel.new()
	_who.bbcode_enabled = true
	_who.fit_content = true
	_who.scroll_active = false
	_who.add_theme_font_override("normal_font", UI.font("sans"))
	_who.add_theme_font_override("bold_font", UI.font("sc"))
	_who.add_theme_font_size_override("normal_font_size", 20)
	_who.add_theme_font_size_override("bold_font_size", 26)
	bv.add_child(_who)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 8)
	bv.add_child(_bar)
	_tip = UI.label("", 22, UI.INK, "sans_b")
	_tip.anchor_left = 0.5
	_tip.anchor_right = 0.5
	_tip.anchor_top = 1.0
	_tip.anchor_bottom = 1.0
	_tip.offset_left = -500
	_tip.offset_right = 500
	_tip.offset_top = -214
	_tip.offset_bottom = -180
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_theme_constant_override("outline_size", 8)
	_tip.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(_tip)
	_banner = UI.label("", 64, UI.BRASS, "sc")
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.offset_left = -800
	_banner.offset_right = 800
	_banner.offset_top = -120
	_banner.offset_bottom = -20
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 14)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_banner.modulate.a = 0.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_banner)

func _banner_show(text: String) -> void:
	_banner.text = text
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.35)
	tw.tween_interval(1.1 if not Game.selftest else 0.01)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.45)
	await tw.finished

func blog(text: String) -> void:
	_lines.append(text)
	if _lines.size() > 60:
		_lines.pop_front()
	_log.text = "\n".join(_lines)
	if Game.selftest:
		print("  battle: ", text)

func _show_order(order: Array) -> void:
	for c in _order.get_children():
		c.queue_free()
	_order.add_child(UI.label("Round %d" % round_n, 22, UI.BRASS, "sc"))
	for u in order:
		if u["hp"] <= 0 and u["side"] == "e":
			continue
		var col: Color = (u["col"] as Color) if u["side"] == "p" else Color("#d89080")
		var l := UI.label(("▸ " if u == cur else "   ") + "%s   %d/%d" % [u["name"], maxi(0, u["hp"]), u["mhp"]], 20, col.lerp(UI.INK, 0.3) if u["hp"] > 0 else Color("#6a6052"), "sans_b" if u == cur else "sans")
		_order.add_child(l)

func _show_bar() -> void:
	for c in _bar.get_children():
		c.queue_free()
	var u := cur
	var hpk := "%d / %d" % [u["hp"], u["mhp"]]
	var extra := ""
	if u.get("magic", false):
		extra += "   ·   strain %d / 6" % int(u.get("strain", 0))
	if int(u.get("rally_until", -1)) >= round_n:
		extra += "   ·   rallied"
	var state := []
	if not u["moved"]:
		state.append("move")
	if not u["acted"]:
		state.append("act")
	_who.text = "[b]%s[/b]   [color=#a89c88]%s   ·   health %s%s   ·   %s left. Click a blue tile to move, an enemy to attack. Space ends the turn.[/color]" % [u["name"], DB.TPL[u["key"]]["role"], hpk, extra, " and ".join(state) if state.size() > 0 else "nothing"]
	var i := 0
	for a in _actions(u):
		i += 1
		var A: Dictionary = AB[a]
		var nm := str(A["name"])
		if a == "attack" and str(u["key"]) == "tuft":
			nm = "Shadow lash"
		if A.has("item"):
			nm += " ×%d" % int(Game.S["inv"].get(A["item"], 0))
		var b := UI.button("%d  %s" % [i, nm], _pick_action.bind(a), 21)
		b.tooltip_text = str(A["desc"])
		b.disabled = not _can(u, a)
		if a == mode and not u["acted"]:
			b.add_theme_stylebox_override("normal", UI.box(Color("#4a361e"), UI.BRASS, 2, 3, 14, 1.0))
		_bar.add_child(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.add_child(sp)
	_bar.add_child(UI.button("End turn", _end_turn, 21))
