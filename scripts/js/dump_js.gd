extends SceneTree
## dump areas / battles as the interpreter sees them: godot --headless --path . -s res://scripts/js/dump_js.gd -- areas|battles
func _init() -> void:
	var I := JSInterp.new()
	for f in JSON.parse_string(FileAccess.get_file_as_string("res://data/js/manifest.json")):
		I.load_file("res://data/js/" + f)
	for n in range(1, 8):
		I.call_global("registerChapter", [n, I.get_global("CH%d" % n)])
	var what := "areas"
	for a in OS.get_cmdline_user_args():
		what = a
	if what == "areas":
		var A: Dictionary = I.get_global("AREAS")
		for id in A:
			var a = A[id]
			var chars := {}
			for r in a.map:
				for c in r:
					chars[c] = 1
			var npcs: PackedStringArray = []
			for n in I.prop(a, "npcs") if I.prop(a, "npcs") else []:
				npcs.append(I.js_str(I.prop(n, "kind")))
			var folk: PackedStringArray = []
			for n in I.prop(a, "folk") if I.prop(a, "folk") else []:
				folk.append(I.js_str(I.prop(n, "kind")))
			print(id, " decor=", I.prop(a, "decor"), " ", a.map[0].length(), "x", a.map.size(), " walk='", I.prop(a, "walk"), "' chars='", "".join(chars.keys()), "' trig=", I.B.stringify(I.prop(a, "triggers"), null), " npcs=", ",".join(npcs), " folk=", ",".join(folk))
	elif what == "battles":
		var Bt: Dictionary = I.get_global("BATTLES")
		for id in Bt:
			var b = Bt[id]
			var chars := {}
			for r in (I.prop(b, "map") if I.prop(b, "map") else []):
				for c in r:
					chars[c] = 1
			var foes: PackedStringArray = []
			for f in (I.prop(b, "foes") if I.prop(b, "foes") is Array else []):
				foes.append(I.js_str(f[0]))
			print(id, " '", I.prop(b, "title"), "' chars='", "".join(chars.keys()), "' foes=", ",".join(foes), " keys=", ",".join(b.keys()))
	else:
		var v = I.get_global(what)
		print(I.B.stringify(v, 1).substr(0, 20000))
	quit()
