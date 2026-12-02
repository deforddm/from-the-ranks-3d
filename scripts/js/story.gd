class_name StoryHost
extends RefCounted
## Runs the original game's code (compiled to data/js) on a small page. The game draws that page and the
## story's state in 3D; the self-test plays it with no window at all.

signal sound(key: String, arg)
signal music(key: String)
signal fx(kind: String, a, b)       # shake, flash, card, retile, settings, full
signal to_title
signal beat                          # an await in the story's code: a step in a walk, a pause in a fight

const SKELETON := """<div id="app"></div><div id="sheet" hidden></div><div id="modal" hidden></div><div id="settings" hidden></div><div id="chars" hidden></div><div id="cardfx" hidden></div><div id="mg" hidden></div><div id="fly" hidden></div><div class="flash" id="flash"></div><div class="red" id="red"></div>"""

var I: JSInterp
var dom: JSDom
var load_ms := 0

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	I = JSInterp.new()
	dom = I.dom
	dom.set_html(dom.body, SKELETON)
	_natives()
	for f in JSON.parse_string(FileAccess.get_file_as_string("res://data/js/manifest.json")):
		I.load_file("res://data/js/" + f)
	run("__boot")
	load_ms = Time.get_ticks_msec() - t0
	I.on_await = func(_p): beat.emit()

func _natives() -> void:
	var G := I.G
	G["AUDIO"] = {
		"play": func(_t, a): sound.emit(I.js_str(a[0]) if a.size() else "", a[1] if a.size() > 1 else null),
		"setScene": func(_t, a): music.emit(I.js_str(a[0]) if a.size() else ""),
		"revoice": func(_t, _a): pass,
		"applyVolumes": func(_t, _a): pass,
		"blow": func(_t, _a): pass,
		"ctx": null,
	}
	G["HOST"] = {
		"card": func(_t, a): fx.emit("card", a[0] if a.size() else null, a[1] if a.size() > 1 else false),
		"shake": func(_t, _a): fx.emit("shake", null, null),
		"flash": func(_t, a): fx.emit("flash", a[0] if a.size() else "", null),
		"retile": func(_t, _a): fx.emit("retile", null, null),
		"settings": func(_t, _a): fx.emit("settings", null, null),
		"full": func(_t, _a): fx.emit("full", null, null),
		"title": func(_t, _a): to_title.emit(),
	}

## call a global function of the story's code
func run(fn: String, args: Array = []):
	return I.call_global(fn, args)

func g(name: String):
	return I.get_global(name)

func view() -> String:
	var v = I.get_global("view")
	return v if v is String else ""

func S():
	return I.get_global("S")

## move the story's clock on (its fights and walks run on setTimeout)
func tick(ms: float) -> void:
	I.B.advance(ms)

func el(sel: String):
	return dom.query(dom.doc, sel, false)

func shown(sel: String) -> bool:
	var e = el(sel)
	return e != null and not e.attrs.has("hidden")

func click(e) -> void:
	if e != null:
		dom.click(e)

func key(k: String, code := "", shift := false) -> void:
	dom.key(k, code if code != "" else k, shift)

## a plain copy of a story value (Dictionary/Array, getters run) for the host to read without surprises
func plain(v, depth := 6):
	if depth <= 0:
		return null
	if v is Dictionary:
		var out := {}
		for k in v:
			var x = I.prop(v, k)
			if x is JSInterp.Fn or x is Callable:
				continue
			out[k] = plain(x, depth - 1)
		return out
	if v is Array:
		var a := []
		for x in v:
			a.append(plain(x, depth - 1))
		return a
	return v
