extends SceneTree
## the self-test: plays Book One with no window, picking choices, walking to whoever is waiting, and fighting with the
## squad's own AI. godot --headless --path . -s res://scripts/js/play_js.gd -- [steps] [seed] [from_chapter]
var st: StoryHost
var ap: AutoPlay
var rng := RandomNumberGenerator.new()

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var steps := int(args[0]) if args.size() > 0 else 3000
	rng.seed = int(args[1]) if args.size() > 1 else 7
	seed(rng.seed)
	var from := int(args[2]) if args.size() > 2 else 0
	st = StoryHost.new()
	print("loaded in ", st.load_ms, " ms")
	ap = AutoPlay.new(st, rng.seed)
	st.run("__setFightLog", [true])
	st.run("__newGame", ["Hask", OS.get_environment("FTR_DIFF") if OS.get_environment("FTR_DIFF") != "" else "soldier"])
	if from > 0:
		st.run("startChapter", [from])
	var last := ""
	var same := 0
	var t0 := Time.get_ticks_msec()
	for i in steps:
		st.tick(1500)
		var S = st.S()
		if S == null:
			print("step ", i, ": no game (title)")
			break
		var v := st.view()
		if OS.get_environment("SNAP") != "" and i < int(OS.get_environment("SNAPN") if OS.get_environment("SNAPN") != "" else "80"):
			_snap(OS.get_environment("SNAP"), i, v)
		var did := _act(v)
		var key := "%s|%s|%s|%s|%s" % [v, st.I.prop(S, "chapter"), st.I.prop(S, "area"), st.I.prop(S, "node"), did]
		if key == last:
			same += 1
			if same == 12:
				print("STALL at step ", i, ": ", key)
				_dump()
				break
		else:
			same = 0
		last = key
		if i % 25 == 0 or did.begins_with("chapter"):
			print("step ", i, " ", key)
		if v == "finale" or st.I.prop(S, "scene") == "finale":
			print("FINALE reached at step ", i)
			break
	print("ran in ", Time.get_ticks_msec() - t0, " ms")
	var ws: Array = st.I.warns.keys()
	print(ws.size(), " distinct warnings")
	for w in ws:
		print("  ", st.I.warns[w], "x ", w)
	quit()

func _act(v: String) -> String:
	return ap.act(v)

func _dump() -> void:
	print("--- #app ---\n", st.dom.serialize(st.el("#app")).left(3000))
	print("--- #sheet ---\n", st.dom.serialize(st.el("#sheet")).left(3000))

func _snap(dir: String, i: int, v: String) -> void:
	var out := "<!-- step %d view %s -->\n" % [i, v]
	for sel in ["#app", "#sheet", "#modal", "#chars", "#cardfx", "#mg", "#settings"]:
		var e = st.el(sel)
		if e != null and (sel == "#app" or st.shown(sel)):
			out += "<!-- " + sel + " -->\n" + st.dom.serialize(e, true) + "\n"
	var f := FileAccess.open(dir + "/s%03d.html" % i, FileAccess.WRITE)
	f.store_string(out)
