extends SceneTree
## headless check of the JS interpreter: godot --headless --path . -s res://scripts/js/test_js.gd
func _init() -> void:
	var I := JSInterp.new()
	var t0 := Time.get_ticks_msec()
	var files = JSON.parse_string(FileAccess.get_file_as_string("res://data/js/manifest.json"))
	for f in files:
		var t1 := Time.get_ticks_msec()
		I.load_file("res://data/js/" + f)
		var dt := Time.get_ticks_msec() - t1
		if dt > 20:
			print(f, " ", dt, " ms")
	for n in range(1, 8):
		I.call_global("registerChapter", [n, I.get_global("CH%d" % n)])
	print("loaded in ", Time.get_ticks_msec() - t0, " ms; static mem ", OS.get_static_memory_usage() / 1048576, " MB")
	var S = I.call_global("newState", ["Hask"])
	I.set_global("S", S)
	var DLG = I.get_global("DLG")
	print("DLG nodes: ", DLG.size(), " AREAS ", I.get_global("AREAS").size(), " BATTLES ", I.get_global("BATTLES").size())
	for id in ["c1_start", "c2_start", "c4_start", "c7_start"]:
		if not DLG.has(id):
			print("no node ", id)
			continue
		var n = I.call_value(DLG[id], null, [])
		print("--- ", id, " sp=", I.prop(n, "sp"))
		print(I.js_str(I.prop(n, "txt")).substr(0, 200))
		for c in I.prop(n, "ch"):
			var req = I.prop(c, "req")
			var ok = req == null or I.truthy(I.call_value(req, null, []))
			print("  > ", I.js_str(I.prop(c, "t")), " | go=", I.js_str(I.prop(c, "go")), " check=", I.js_str(I.prop(c, "check")), " ok=", ok)
	# every node of every chapter: build it under a fresh state, count failures
	var t2 := Time.get_ticks_msec()
	var built := 0
	for id in DLG:
		I.call_value(DLG[id], null, [])
		built += 1
	print("built ", built, " nodes in ", Time.get_ticks_msec() - t2, " ms")
	var w: Dictionary = I.warns
	var ks := w.keys()
	print("distinct warnings: ", ks.size())
	for k in ks.slice(0, 60):
		print("  ", w[k], "x ", k)
	quit()
