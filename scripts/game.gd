extends Node
## Autoload: the running game's state, its saves and its settings.

const VERSION := "0.59"
const SAVE_DIR := "user://saves"
const SETTINGS := "user://settings.cfg"

var S: Dictionary = {}           # the state of the playthrough (saved)
var settings := {"master": 0.8, "music": 0.6, "fullscreen": true, "auto_update": true, "shake": true}
var mode := "menu"               # menu, play, updating
var last_roll: Dictionary = {}   # who rolled the last check, and how it went
var selftest := false
var autoplay := false
var spectate := false            # the player is watching the AI play, not playing
var shots_dir := ""

signal log_line(text: String)
signal state_changed

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--selftest":
			selftest = true
		elif a == "--autoplay":
			autoplay = true
		elif a.begins_with("--shots="):
			shots_dir = a.substr(8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	load_settings()
	apply_window()

# ---------------------------------------------------------------- settings

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		for k in settings:
			settings[k] = cf.get_value("s", k, settings[k])

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS)

func apply_window() -> void:
	if selftest or shots_dir != "" or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings["fullscreen"] else DisplayServer.WINDOW_MODE_MAXIMIZED)

# ---------------------------------------------------------------- a new playthrough

func new_game(sgt_name: String, diff: String) -> void:
	S = {
		"v": 1, "book": "gotm", "chapter": 0, "name": sgt_name if sgt_name.strip_edges() != "" else "Hask", "diff": diff,
		"squad": DB.SQUAD_ORDER.duplicate(), "loy": {"brisk": 0, "kettle": 0, "tuft": 0, "ohl": 0},
		"f": {}, "inv": {"sharper": 2, "burner": 1, "cusser": 1, "salve": 2}, "silver": 0, "xp": 0, "lvl": 1,
		"card": "", "ending": "", "rattled": {}, "tricks": {}, "log": [], "area": "camp", "pos": [], "gods_used": [],
		"started": Time.get_datetime_string_from_system(), "slot": _slot_for(sgt_name)}
	elog("[i]Ohl:[/i] \"Nobody's good at tunnels. Some of us just come out of them.\"")

func _slot_for(nm: String) -> String:
	var base := nm.strip_edges().to_lower().replace(" ", "_")
	var clean := ""
	for c in base:
		if c in "abcdefghijklmnopqrstuvwxyz0123456789_":
			clean += c
	if clean == "":
		clean = "sergeant"
	return clean

func f(k: String) -> Variant:
	return S["f"].get(k, 0)

func fset(k: String, v: Variant = 1) -> void:
	S["f"][k] = v

func sgt_name() -> String:
	return str(S.get("name", "Hask"))

func name_of(id: String) -> String:
	if id == "" or id == "sgt":
		return sgt_name()
	if DB.TPL.has(id):
		return str(DB.TPL[id]["name"])
	return id.capitalize()

func in_squad(id: String) -> bool:
	return S.has("squad") and id in S["squad"]

func loy(id: String, n: int) -> void:
	if not S["loy"].has(id):
		return
	S["loy"][id] = clampi(int(S["loy"][id]) + n, -3, 3)
	if n > 0:
		note("%s approves." % name_of(id), "good")
	elif n < 0:
		note("%s won't forget that." % name_of(id), "bad")

func diff() -> Dictionary:
	return DB.DIFFS.get(str(S.get("diff", "soldier")), DB.DIFFS["soldier"])

func stat(id: String, st: String) -> int:
	var t: Dictionary = DB.TPL.get(id, {})
	var v := int(t.get("st", {}).get(st, 0))
	if int(S.get("lvl", 1)) >= 4:
		v += 1
	return v

func gain_xp(n: int) -> bool:
	var before := int(S["lvl"])
	S["xp"] = int(S["xp"]) + n
	while int(S["lvl"]) < DB.LEVELS.size() and int(S["xp"]) >= int(DB.LEVELS[int(S["lvl"])]):
		S["lvl"] = int(S["lvl"]) + 1
	if int(S["lvl"]) > before:
		note("The Fourth reach level %d. Everyone is a little harder to kill." % int(S["lvl"]), "good")
		return true
	return false

func max_hp(id: String) -> int:
	var t: Dictionary = DB.TPL[id]
	var h := int(t["hp"]) + (int(S.get("lvl", 1)) - 1) * 3
	if str(S.get("card", "")) == "obelisk":
		h += 4
	return h

# ---------------------------------------------------------------- the log

func note(text: String, kind := "") -> void:
	if not S.is_empty():
		S["log"].append({"t": text, "k": kind})
		if S["log"].size() > 120:
			S["log"].pop_front()
	log_line.emit(("[color=#9fd3a8]" if kind == "good" else "[color=#e08a7a]" if kind == "bad" else "[color=#e6dac2]") + text + "[/color]")

func elog(text: String) -> void:
	note(text, "")

# ---------------------------------------------------------------- saves

func save_path(slot := "") -> String:
	return SAVE_DIR.path_join((slot if slot != "" else str(S.get("slot", "sergeant"))) + ".json")

func save() -> void:
	if S.is_empty():
		return
	S["saved"] = Time.get_datetime_string_from_system()
	S["version"] = VERSION
	var fa := FileAccess.open(save_path(), FileAccess.WRITE)
	if fa == null:
		note("The game couldn't be saved (error %d)." % FileAccess.get_open_error(), "bad")
		return
	fa.store_string(JSON.stringify(S, "\t"))
	fa.close()
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("last", "slot", S["slot"])
	for k in settings:
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS)

func list_saves() -> Array:
	var out: Array = []
	for fn in DirAccess.get_files_at(ProjectSettings.globalize_path(SAVE_DIR)):
		if not fn.ends_with(".json"):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR.path_join(fn)))
		if typeof(d) == TYPE_DICTIONARY:
			out.append(d)
	out.sort_custom(func(a, b): return str(a.get("saved", "")) > str(b.get("saved", "")))
	return out

func load_slot(slot: String) -> bool:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path(slot)))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	S = d
	normalise()
	return true

## JSON gives every number back as a float: put the counts back to whole numbers
func normalise() -> void:
	for k in ["xp", "lvl", "silver", "chapter"]:
		S[k] = int(S.get(k, 0))
	for k in S["inv"]:
		S["inv"][k] = int(S["inv"][k])
	for k in S["loy"]:
		S["loy"][k] = int(S["loy"][k])

func delete_slot(slot: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path(slot)))
