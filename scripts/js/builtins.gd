extends RefCounted
## The JavaScript built-ins the story code uses: Array, String, Number, Math, Object, JSON, Set, Map, RegExp, Date, console,
## timers and localStorage, plus harmless stand-ins for the browser (window, document, navigator, location).

const LS_PATH := "user://js_local_storage.json"
var clock := 0.0          # the story's own clock in ms: the host moves it on each frame (advance), tests move it on faster

var I: JSInterp  # the interpreter
var timers: Array = []     # [id, due_msec, fn, args]
var timer_seq := 0
var ls: Dictionary = {}
var ls_loaded := false
var rng := RandomNumberGenerator.new()

const ARRAY_METHODS := ["push", "pop", "shift", "unshift", "slice", "splice", "concat", "join", "includes", "indexOf", "lastIndexOf",
	"find", "findIndex", "findLast", "findLastIndex", "filter", "map", "forEach", "some", "every", "reduce", "reduceRight", "sort",
	"reverse", "flat", "flatMap", "fill", "keys", "values", "entries", "at", "toString", "toSorted", "toReversed"]
const STRING_METHODS := ["includes", "startsWith", "endsWith", "indexOf", "lastIndexOf", "slice", "substring", "substr",
	"toUpperCase", "toLowerCase", "trim", "trimStart", "trimEnd", "split", "replace", "replaceAll", "charAt", "charCodeAt",
	"codePointAt", "padStart", "padEnd", "repeat", "match", "matchAll", "search", "at", "concat", "localeCompare", "normalize",
	"toString", "toLocaleLowerCase", "toLocaleUpperCase", "valueOf"]

func _init(interp) -> void:
	I = interp
	rng.randomize()

func _f(c: Callable) -> Callable:
	return c

func _arg(a: Array, i: int):
	return a[i] if i < a.size() else null

# ------------------------------------------------------------------ install

func install() -> void:
	var G: Dictionary = I.G
	G["window"] = G
	G["globalThis"] = G
	G["self"] = G
	G["undefined"] = null
	G["NaN"] = NAN
	G["Infinity"] = INF
	G["Math"] = _math()
	G["JSON"] = {"stringify": func(_t, a): return stringify(_arg(a, 0), _arg(a, 2)),
		"parse": func(_t, a): return parse_json(I.js_str(_arg(a, 0)))}
	G["Object"] = _object()
	G["Array"] = {"isArray": func(_t, a): return _arg(a, 0) is Array,
		"from": func(_t, a): return array_from(_arg(a, 0), _arg(a, 1)),
		"of": func(_t, a): return a.duplicate()}
	G["String"] = func(_t, a): return "" if a.is_empty() else I.js_str(a[0])
	G["Number"] = func(_t, a): return 0 if a.is_empty() else I.to_number(a[0])
	G["Boolean"] = func(_t, a): return I.truthy(_arg(a, 0))
	G["parseInt"] = func(_t, a): return parse_int(I.js_str(_arg(a, 0)), _arg(a, 1))
	G["parseFloat"] = func(_t, a): return parse_float(I.js_str(_arg(a, 0)))
	G["isNaN"] = func(_t, a):
		var n = I.to_number(_arg(a, 0))
		return typeof(n) == TYPE_FLOAT and is_nan(n)
	G["isFinite"] = func(_t, a):
		var n = I.to_number(_arg(a, 0))
		return not (typeof(n) == TYPE_FLOAT and (is_nan(n) or is_inf(n)))
	G["Set"] = func(_t, _a): return null
	G["Map"] = func(_t, _a): return null
	G["Error"] = func(_t, a): return {"name": "Error", "message": I.js_str(_arg(a, 0)) if a.size() else ""}
	G["TypeError"] = G["Error"]
	G["RegExp"] = func(_t, a): return make_regex(I.js_str(_arg(a, 0)), I.js_str(_arg(a, 1)) if a.size() > 1 else "")
	G["Date"] = {"now": func(_t, _a): return int(Time.get_unix_time_from_system() * 1000.0)}
	G["Promise"] = {"resolve": func(_t, a):
			var pr := JSPromise.new(I)
			pr.settle(true, _arg(a, 0))
			return pr,
		"all": func(_t, a):
			var pr := JSPromise.new(I)
			pr.settle(true, _arg(a, 0))
			return pr}
	G["console"] = {"log": func(_t, a): _console("log", a),
		"warn": func(_t, a): _console("warn", a),
		"error": func(_t, a): _console("error", a),
		"info": func(_t, a): _console("info", a),
		"debug": func(_t, _a): pass}
	G["setTimeout"] = func(_t, a): return add_timer(_arg(a, 0), I.to_number(_arg(a, 1)) if a.size() > 1 else 0, a.slice(2))
	G["setInterval"] = func(_t, _a): return 0
	G["clearTimeout"] = func(_t, a): clear_timer(_arg(a, 0))
	G["clearInterval"] = func(_t, _a): pass
	G["requestAnimationFrame"] = func(_t, a): return add_timer(_arg(a, 0), 16, [Time.get_ticks_msec()])
	G["cancelAnimationFrame"] = func(_t, a): clear_timer(_arg(a, 0))
	G["queueMicrotask"] = func(_t, a): return add_timer(_arg(a, 0), 0, [])
	G["performance"] = {"now": func(_t, _a): return clock}
	G["structuredClone"] = func(_t, a): return deep_copy(_arg(a, 0))
	G["localStorage"] = {"getItem": func(_t, a): return ls_get(I.js_str(_arg(a, 0))),
		"setItem": func(_t, a): ls_set(I.js_str(_arg(a, 0)), I.js_str(_arg(a, 1))),
		"removeItem": func(_t, a): ls_remove(I.js_str(_arg(a, 0))),
		"key": func(_t, a): return ls_key(int(I.to_number(_arg(a, 0)))),
		"clear": func(_t, _a): ls_clear()}
	G["sessionStorage"] = {"getItem": func(_t, _a): return null, "setItem": func(_t, _a): pass, "removeItem": func(_t, _a): pass}
	G["location"] = {"search": "", "hash": "", "hostname": "", "href": "", "protocol": "file:", "pathname": "/", "reload": func(_t, _a): pass}
	G["navigator"] = {"userAgent": "FromTheRanks3D", "webdriver": false, "standalone": false, "language": "en",
		"sendBeacon": func(_t, _a): return true, "getGamepads": func(_t, _a): return []}
	I.stub_doc = JSInterp.Stub.new("document")
	I.dom = JSDom.new(I)
	G["document"] = JSDom.Doc.new(I.dom)
	G["__docListeners"] = {}
	G["__winListeners"] = {}
	G["matchMedia"] = func(_t, _a): return {"matches": false, "addEventListener": func(_t2, _a2): pass, "addListener": func(_t2, _a2): pass}
	G["addEventListener"] = func(_t, a):
		var wl: Dictionary = G["__winListeners"]
		var ty := I.js_str(_arg(a, 0))
		if not wl.has(ty):
			wl[ty] = []
		wl[ty].append(_arg(a, 1))
	G["removeEventListener"] = func(_t, a):
		var wl: Dictionary = G["__winListeners"]
		var ty := I.js_str(_arg(a, 0))
		if wl.has(ty):
			wl[ty].erase(_arg(a, 1))
	G["dispatchEvent"] = func(_t, _a): return true
	G["scrollTo"] = func(_t, _a): pass
	G["devicePixelRatio"] = 1
	G["innerWidth"] = 1920
	G["innerHeight"] = 1080
	G["alert"] = func(_t, a): _console("alert", a)
	G["confirm"] = func(_t, _a): return true
	G["fetch"] = func(_t, _a): return JSInterp.Stub.new("fetch")

func _console(kind: String, a: Array) -> void:
	var parts: PackedStringArray = []
	for x in a:
		parts.append(I.js_str(x) if not (x is Dictionary) else stringify(x, null))
	var msg := " ".join(parts)
	if kind == "log" or kind == "info":
		print("[js:", kind, "] ", msg)
	else:
		I.warn(kind + ": " + msg)

# ------------------------------------------------------------------ Math

func _math() -> Dictionary:
	return {
		"PI": PI, "E": exp(1.0), "LN2": log(2.0), "LN10": log(10.0), "SQRT2": sqrt(2.0),
		"max": func(_t, a):
			if a.is_empty():
				return -INF
			var m = I.to_number(a[0])
			for i in range(1, a.size()):
				var x = I.to_number(a[i])
				if typeof(x) == TYPE_FLOAT and is_nan(x):
					return NAN
				if x > m:
					m = x
			return m,
		"min": func(_t, a):
			if a.is_empty():
				return INF
			var m = I.to_number(a[0])
			for i in range(1, a.size()):
				var x = I.to_number(a[i])
				if typeof(x) == TYPE_FLOAT and is_nan(x):
					return NAN
				if x < m:
					m = x
			return m,
		"abs": func(_t, a): return absi(I.to_number(_arg(a, 0))) if typeof(I.to_number(_arg(a, 0))) == TYPE_INT else absf(I.to_number(_arg(a, 0))),
		"floor": func(_t, a): return _whole(floor(float(I.to_number(_arg(a, 0))))),
		"ceil": func(_t, a): return _whole(ceil(float(I.to_number(_arg(a, 0))))),
		"round": func(_t, a): return _whole(floor(float(I.to_number(_arg(a, 0))) + 0.5)),
		"trunc": func(_t, a):
			var x := float(I.to_number(_arg(a, 0)))
			return _whole(floor(x) if x >= 0 else ceil(x)),
		"sign": func(_t, a):
			var x := float(I.to_number(_arg(a, 0)))
			return 1 if x > 0 else (-1 if x < 0 else 0),
		"random": func(_t, _a): return rng.randf(),
		"pow": func(_t, a): return I._norm(pow(float(I.to_number(_arg(a, 0))), float(I.to_number(_arg(a, 1))))),
		"sqrt": func(_t, a): return I._norm(sqrt(float(I.to_number(_arg(a, 0))))),
		"sin": func(_t, a): return sin(float(I.to_number(_arg(a, 0)))),
		"cos": func(_t, a): return cos(float(I.to_number(_arg(a, 0)))),
		"tan": func(_t, a): return tan(float(I.to_number(_arg(a, 0)))),
		"atan2": func(_t, a): return atan2(float(I.to_number(_arg(a, 0))), float(I.to_number(_arg(a, 1)))),
		"atan": func(_t, a): return atan(float(I.to_number(_arg(a, 0)))),
		"log": func(_t, a): return log(float(I.to_number(_arg(a, 0)))),
		"exp": func(_t, a): return exp(float(I.to_number(_arg(a, 0)))),
		"hypot": func(_t, a):
			var s := 0.0
			for x in a:
				s += float(I.to_number(x)) * float(I.to_number(x))
			return I._norm(sqrt(s)),
		"imul": func(_t, a): return I.to_int32(I.to_int32(_arg(a, 0)) * I.to_int32(_arg(a, 1))),
	}

func _whole(f: float):
	if is_nan(f) or is_inf(f):
		return f
	return int(f)

# ------------------------------------------------------------------ Object

func _object() -> Dictionary:
	return {
		"keys": func(_t, a): return I.keys_of_value(_arg(a, 0)) if not (_arg(a, 0) is String) else _str_keys(_arg(a, 0)),
		"values": func(_t, a):
			var o = _arg(a, 0)
			var out: Array = []
			if o is Dictionary:
				for k in o:
					out.append(I.read_slot(o, k))
			elif o is Array:
				out = o.duplicate()
			return out,
		"entries": func(_t, a):
			var o = _arg(a, 0)
			var out: Array = []
			if o is Dictionary:
				for k in o:
					out.append([k, I.read_slot(o, k)])
			elif o is Array:
				for i in o.size():
					out.append([str(i), o[i]])
			return out,
		"assign": func(_t, a):
			var t = _arg(a, 0)
			for i in range(1, a.size()):
				var s = a[i]
				if s is Dictionary and t is Dictionary:
					for k in s:
						I.set_member(t, k, I.read_slot(s, k))
			return t,
		"fromEntries": func(_t, a):
			var o := {}
			for e in I.iter_values(_arg(a, 0)):
				if e is Array and e.size() >= 1:
					o[I.js_key(e[0])] = e[1] if e.size() > 1 else null
			return o,
		"freeze": func(_t, a): return _arg(a, 0),
		"seal": func(_t, a): return _arg(a, 0),
		"isFrozen": func(_t, _a): return false,
		"create": func(_t, a):
			var p = _arg(a, 0)
			return p.duplicate() if p is Dictionary else {},
		"hasOwn": func(_t, a):
			var o = _arg(a, 0)
			return o is Dictionary and o.has(I.js_key(_arg(a, 1))),
		"getOwnPropertyDescriptor": func(_t, a):
			var o = _arg(a, 0)
			var k := I.js_key(_arg(a, 1))
			if o is Dictionary and o.has(k):
				var v = o[k]
				if v is JSInterp.Getter:
					return {"get": v.fn, "set": v.setter, "configurable": true, "enumerable": true}
				return {"value": v, "__raw": v, "writable": true, "configurable": true, "enumerable": true}
			return null,
		"getOwnPropertyDescriptors": func(_t, a):
			var o = _arg(a, 0)
			var out := {}
			if o is Dictionary:
				for k in o:
					out[k] = {"__raw": o[k]}
			return out,
		"defineProperties": func(_t, a):
			var o = _arg(a, 0)
			var ds = _arg(a, 1)
			if o is Dictionary and ds is Dictionary:
				for k in ds:
					o[k] = _from_descriptor(ds[k])
			return o,
		"defineProperty": func(_t, a):
			var o = _arg(a, 0)
			if o is Dictionary:
				o[I.js_key(_arg(a, 1))] = _from_descriptor(_arg(a, 2))
			return o,
		"getPrototypeOf": func(_t, _a): return null,
		"is": func(_t, a): return I.strict_eq(_arg(a, 0), _arg(a, 1)),
	}

func _from_descriptor(d):
	if not (d is Dictionary):
		return null
	if d.has("__raw"):
		return d.__raw
	if d.has("get") or d.has("set"):
		return JSInterp.Getter.new(d.get("get"), d.get("set"))
	return d.get("value")

func _str_keys(s: String) -> Array:
	var out: Array = []
	for i in s.length():
		out.append(str(i))
	return out

# ------------------------------------------------------------------ constructors

func construct(c, args: Array, what: String):
	var nm := what.get_slice(".", what.get_slice_count(".") - 1)
	match nm:
		"Set":
			var s = JSInterp.JSSet.new()
			if args.size() and args[0] != null:
				for v in I.iter_values(args[0]):
					s.d[_setkey(v)] = true
			return s
		"Map":
			var m = JSInterp.JSMap.new()
			if args.size() and args[0] != null:
				for e in I.iter_values(args[0]):
					m.d[_setkey(e[0])] = e[1]
			return m
		"Date":
			var ms := int(Time.get_unix_time_from_system() * 1000.0)
			if args.size() == 1 and I._isnum(args[0]):
				ms = int(args[0])
			elif args.size() == 1 and args[0] is String:
				ms = int(Time.get_unix_time_from_datetime_string(args[0]) * 1000)
			return {"__date": ms}
		"Error", "TypeError", "RangeError":
			return {"name": nm, "message": I.js_str(_arg(args, 0)) if args.size() else ""}
		"RegExp":
			var src = _arg(args, 0)
			if src is JSInterp.JSRegex:
				return make_regex(src.source, I.js_str(_arg(args, 1)) if args.size() > 1 else src.flags)
			return make_regex(I.js_str(src), I.js_str(_arg(args, 1)) if args.size() > 1 else "")
		"Array":
			var a: Array = []
			if args.size() == 1 and I._isnum(args[0]):
				a.resize(int(args[0]))
				return a
			return args.duplicate()
		"Object":
			return {}
		"Promise":
			var pr := JSPromise.new(I)
			var ex = _arg(args, 0)
			if ex != null:
				I.call_value(ex, null, [func(_t, a): pr.settle(true, _arg(a, 0)), func(_t, a): pr.settle(false, _arg(a, 0))])
			return pr
	if c is JSInterp.Fn:
		var o := {}
		if c.props.has("prototype") and c.props.prototype is Dictionary:
			for k in c.props.prototype:
				o[k] = c.props.prototype[k]
		var r = I.call_fn(c, o, args)
		return r if r is Dictionary else o
	I.warn("new " + what + " (not supported)")
	return JSInterp.Stub.new(what)

func instance_of(a, b) -> bool:
	if b is Dictionary and b == I.G.get("Array"):
		return a is Array
	if b is Callable:
		if b == I.G.get("Set"):
			return a is JSInterp.JSSet
		if b == I.G.get("Map"):
			return a is JSInterp.JSMap
		if b == I.G.get("Error"):
			return a is Dictionary and a.has("message") and a.has("name")
		if b == I.G.get("RegExp"):
			return a is JSInterp.JSRegex
	return false

func _setkey(v):
	# numbers are kept as numbers so a Set of ints matches ints, and 3.0 matches 3
	if typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) < 9.0e15:
		return int(v)
	return v

# ------------------------------------------------------------------ prototype reads (a method named without calling it)

func proto_member(o, k: String):
	if o is Array:
		if k in ARRAY_METHODS:
			return _bound(o, k)
		return null
	if o is String:
		if k in STRING_METHODS:
			return _bound(o, k)
		return null
	if o is JSInterp.JSSet or o is JSInterp.JSMap:
		if k == "size":
			return o.d.size()
		return _bound(o, k)
	if o is JSInterp.JSRegex:
		match k:
			"lastIndex":
				return o.last_index
			"source":
				return o.source
			"flags":
				return o.flags
			"global":
				return o.global
		return _bound(o, k)
	if o is JSInterp.Fn:
		if k in ["call", "apply", "bind"]:
			return _bound(o, k)
		return null
	if o is Dictionary:
		if k in ["hasOwnProperty", "toString", "valueOf", "isPrototypeOf", "propertyIsEnumerable"]:
			return _bound(o, k)
		if o.has("__date"):
			return _bound(o, k)
		return null
	if o is Callable:
		if k in ["call", "apply", "bind"]:
			return _bound(o, k)
		return null
	if I._isnum(o):
		if k in ["toFixed", "toString", "toPrecision", "valueOf", "toLocaleString"]:
			return _bound(o, k)
		return null
	if typeof(o) == TYPE_BOOL:
		if k == "toString":
			return _bound(o, k)
	return null

func _bound(o, k: String) -> Callable:
	return func(_t, a): return call_method(o, k, a, k)

# ------------------------------------------------------------------ method calls

func call_method(o, k, args: Array, what: String):
	var ks: String = I.js_key(k)
	if o is Array:
		return array_method(o, ks, args, what)
	if o is String:
		return string_method(o, ks, args, what)
	if I._isnum(o):
		return number_method(o, ks, args, what)
	if o is JSInterp.JSSet:
		return set_method(o, ks, args)
	if o is JSInterp.JSMap:
		return map_method(o, ks, args)
	if o is JSInterp.JSRegex:
		return regex_method(o, ks, args)
	if o is JSInterp.Fn or o is Callable:
		match ks:
			"call":
				return I.call_fn(o, _arg(args, 0), args.slice(1))
			"apply":
				var aa = _arg(args, 1)
				return I.call_fn(o, _arg(args, 0), aa if aa is Array else [])
			"bind":
				var th = _arg(args, 0)
				var pre := args.slice(1)
				var f = o
				return func(_t, a): return I.call_fn(f, th, pre + a)
	if o is JSInterp.Stub:
		return o
	if o is Dictionary:
		match ks:
			"hasOwnProperty":
				return o.has(I.js_key(_arg(args, 0)))
			"toString":
				return I.js_str(o)
			"valueOf":
				return o
		if o.has("__date"):
			return date_method(o, ks, args)
	if typeof(o) == TYPE_BOOL and ks == "toString":
		return "true" if o else "false"
	I.warn("not a function: " + what + " (" + ks + " on " + I.type_of(o) + ")")
	return null

func _cb(f, args: Array):
	return I.call_fn(f, null, args)

func array_method(a: Array, k: String, args: Array, what: String):
	match k:
		"push":
			a.append_array(args)
			return a.size()
		"pop":
			return a.pop_back()
		"shift":
			return a.pop_front()
		"unshift":
			for i in range(args.size() - 1, -1, -1):
				a.push_front(args[i])
			return a.size()
		"slice":
			var n := a.size()
			var s := _rel(_arg(args, 0), n, 0)
			var e := _rel(_arg(args, 1), n, n)
			return a.slice(s, e) if e > s else []
		"splice":
			var n := a.size()
			var s := _rel(_arg(args, 0), n, 0)
			var dc := n - s if args.size() < 2 else clampi(int(I.to_number(args[1])), 0, n - s)
			var removed := a.slice(s, s + dc)
			for i in dc:
				a.remove_at(s)
			var ins := args.slice(2)
			for i in ins.size():
				a.insert(s + i, ins[i])
			return removed
		"concat":
			var out := a.duplicate()
			for x in args:
				if x is Array:
					out.append_array(x)
				else:
					out.append(x)
			return out
		"join":
			var sep := "," if args.is_empty() or args[0] == null else I.js_str(args[0])
			var parts: PackedStringArray = []
			for x in a:
				parts.append("" if x == null else I.js_str(x))
			return sep.join(parts)
		"includes":
			var v = _arg(args, 0)
			for x in a:
				if I.strict_eq(x, v) or (typeof(x) == TYPE_FLOAT and typeof(v) == TYPE_FLOAT and is_nan(x) and is_nan(v)):
					return true
			return false
		"indexOf":
			var v = _arg(args, 0)
			for i in a.size():
				if I.strict_eq(a[i], v):
					return i
			return -1
		"lastIndexOf":
			var v = _arg(args, 0)
			for i in range(a.size() - 1, -1, -1):
				if I.strict_eq(a[i], v):
					return i
			return -1
		"find":
			for i in a.size():
				if I.truthy(_cb(args[0], [a[i], i, a])):
					return a[i]
			return null
		"findIndex":
			for i in a.size():
				if I.truthy(_cb(args[0], [a[i], i, a])):
					return i
			return -1
		"findLast":
			for i in range(a.size() - 1, -1, -1):
				if I.truthy(_cb(args[0], [a[i], i, a])):
					return a[i]
			return null
		"findLastIndex":
			for i in range(a.size() - 1, -1, -1):
				if I.truthy(_cb(args[0], [a[i], i, a])):
					return i
			return -1
		"filter":
			var out: Array = []
			var src := a.duplicate()
			for i in src.size():
				if I.truthy(_cb(args[0], [src[i], i, a])):
					out.append(src[i])
			return out
		"map":
			var out: Array = []
			var src := a.duplicate()
			out.resize(src.size())
			for i in src.size():
				out[i] = _cb(args[0], [src[i], i, a])
			return out
		"flatMap":
			var out: Array = []
			var src := a.duplicate()
			for i in src.size():
				var r = _cb(args[0], [src[i], i, a])
				if r is Array:
					out.append_array(r)
				else:
					out.append(r)
			return out
		"forEach":
			var src := a.duplicate()
			for i in src.size():
				_cb(args[0], [src[i], i, a])
				if I.throwing:
					break
			return null
		"some":
			for i in a.size():
				if I.truthy(_cb(args[0], [a[i], i, a])):
					return true
			return false
		"every":
			for i in a.size():
				if not I.truthy(_cb(args[0], [a[i], i, a])):
					return false
			return true
		"reduce":
			var i0 := 0
			var acc = null
			if args.size() > 1:
				acc = args[1]
			else:
				if a.is_empty():
					I.warn("reduce of empty array with no initial value: " + what)
					return null
				acc = a[0]
				i0 = 1
			for i in range(i0, a.size()):
				acc = _cb(args[0], [acc, a[i], i, a])
			return acc
		"reduceRight":
			var i0 := a.size() - 1
			var acc = null
			if args.size() > 1:
				acc = args[1]
			else:
				if a.is_empty():
					return null
				acc = a[i0]
				i0 -= 1
			for i in range(i0, -1, -1):
				acc = _cb(args[0], [acc, a[i], i, a])
			return acc
		"sort":
			var sorted := stable_sort(a, _arg(args, 0))
			for i in sorted.size():
				a[i] = sorted[i]
			return a
		"toSorted":
			return stable_sort(a, _arg(args, 0))
		"reverse":
			a.reverse()
			return a
		"toReversed":
			var r := a.duplicate()
			r.reverse()
			return r
		"flat":
			var depth := 1 if args.is_empty() else int(I.to_number(args[0]))
			return _flat(a, depth)
		"fill":
			var n := a.size()
			var s := _rel(_arg(args, 1), n, 0)
			var e := _rel(_arg(args, 2), n, n)
			for i in range(s, e):
				a[i] = _arg(args, 0)
			return a
		"keys":
			var out: Array = []
			for i in a.size():
				out.append(i)
			return out
		"values":
			return a.duplicate()
		"entries":
			var out: Array = []
			for i in a.size():
				out.append([i, a[i]])
			return out
		"at":
			var i := int(I.to_number(_arg(args, 0)))
			if i < 0:
				i += a.size()
			return a[i] if i >= 0 and i < a.size() else null
		"toString":
			return I.js_str(a)
	I.warn("not a function: " + what + " (array ." + k + ")")
	return null

func _flat(a: Array, depth: int) -> Array:
	var out: Array = []
	for x in a:
		if x is Array and depth > 0:
			out.append_array(_flat(x, depth - 1))
		else:
			out.append(x)
	return out

func _rel(v, n: int, dflt: int) -> int:
	if v == null:
		return dflt
	var x = I.to_number(v)
	if typeof(x) == TYPE_FLOAT and is_nan(x):
		return 0
	var i := int(x) if not (typeof(x) == TYPE_FLOAT and is_inf(x)) else (n if x > 0 else -n)
	if i < 0:
		i = maxi(n + i, 0)
	return mini(i, n)

## a stable merge sort with the JS comparator contract (or string order with none)
func stable_sort(a: Array, cmp) -> Array:
	var arr := a.duplicate()
	var undef: Array = []
	var vals: Array = []
	for x in arr:
		if x == null:
			undef.append(x)
		else:
			vals.append(x)
	vals = _msort(vals, cmp)
	vals.append_array(undef)
	return vals

func _msort(a: Array, cmp) -> Array:
	if a.size() <= 1:
		return a
	var mid := a.size() / 2
	var l := _msort(a.slice(0, mid), cmp)
	var r := _msort(a.slice(mid), cmp)
	var out: Array = []
	var i := 0
	var j := 0
	while i < l.size() and j < r.size():
		var take_r := false
		if cmp == null:
			take_r = I.js_str(r[j]) < I.js_str(l[i])
		else:
			var c = I.to_number(I.call_fn(cmp, null, [l[i], r[j]]))
			take_r = typeof(c) != TYPE_NIL and not (typeof(c) == TYPE_FLOAT and is_nan(c)) and c > 0
		if take_r:
			out.append(r[j])
			j += 1
		else:
			out.append(l[i])
			i += 1
	while i < l.size():
		out.append(l[i])
		i += 1
	while j < r.size():
		out.append(r[j])
		j += 1
	return out

func array_from(src, mapfn) -> Array:
	var out: Array = []
	if src is Dictionary and src.has("length"):
		var n := int(I.to_number(src.length))
		out.resize(n)
	else:
		out = I.iter_values(src).duplicate()
	if mapfn != null:
		for i in out.size():
			out[i] = I.call_fn(mapfn, null, [out[i], i])
	return out

# ------------------------------------------------------------------ strings

func string_method(s: String, k: String, args: Array, what: String):
	match k:
		"includes":
			return s.find(I.js_str(_arg(args, 0)), int(I.to_number(_arg(args, 1))) if args.size() > 1 else 0) >= 0
		"startsWith":
			var p := 0 if args.size() < 2 else int(I.to_number(args[1]))
			return s.substr(p).begins_with(I.js_str(_arg(args, 0)))
		"endsWith":
			return s.ends_with(I.js_str(_arg(args, 0)))
		"indexOf":
			return s.find(I.js_str(_arg(args, 0)), 0 if args.size() < 2 else int(I.to_number(args[1])))
		"lastIndexOf":
			return s.rfind(I.js_str(_arg(args, 0)))
		"slice":
			var n := s.length()
			var b := _rel(_arg(args, 0), n, 0)
			var e := _rel(_arg(args, 1), n, n)
			return s.substr(b, e - b) if e > b else ""
		"substring":
			var n := s.length()
			var b := clampi(_num_or(_arg(args, 0), 0), 0, n)
			var e := clampi(_num_or(_arg(args, 1), n), 0, n)
			if b > e:
				var t := b
				b = e
				e = t
			return s.substr(b, e - b)
		"substr":
			var n := s.length()
			var b := _rel(_arg(args, 0), n, 0)
			var l := n - b if args.size() < 2 or args[1] == null else maxi(int(I.to_number(args[1])), 0)
			return s.substr(b, l)
		"toUpperCase", "toLocaleUpperCase":
			return s.to_upper()
		"toLowerCase", "toLocaleLowerCase":
			return s.to_lower()
		"trim":
			return s.strip_edges()
		"trimStart":
			return s.strip_edges(true, false)
		"trimEnd":
			return s.strip_edges(false, true)
		"charAt":
			var i := int(I.to_number(_arg(args, 0))) if args.size() else 0
			return s[i] if i >= 0 and i < s.length() else ""
		"charCodeAt", "codePointAt":
			var i := int(I.to_number(_arg(args, 0))) if args.size() else 0
			return s.unicode_at(i) if i >= 0 and i < s.length() else NAN
		"at":
			var i := int(I.to_number(_arg(args, 0)))
			if i < 0:
				i += s.length()
			return s[i] if i >= 0 and i < s.length() else null
		"padStart", "padEnd":
			var w := int(I.to_number(_arg(args, 0)))
			var pad := " " if args.size() < 2 else I.js_str(args[1])
			if pad == "" or s.length() >= w:
				return s
			var fill := ""
			while fill.length() < w - s.length():
				fill += pad
			fill = fill.substr(0, w - s.length())
			return fill + s if k == "padStart" else s + fill
		"repeat":
			return s.repeat(maxi(int(I.to_number(_arg(args, 0))), 0))
		"concat":
			var out := s
			for x in args:
				out += I.js_str(x)
			return out
		"localeCompare":
			var o := I.js_str(_arg(args, 0))
			var c := s.naturalnocasecmp_to(o)
			if c == 0:
				c = s.casecmp_to(o)
			return c
		"normalize", "toString", "valueOf":
			return s
		"split":
			return split(s, _arg(args, 0), _arg(args, 1))
		"replace":
			return replace(s, _arg(args, 0), _arg(args, 1), false)
		"replaceAll":
			return replace(s, _arg(args, 0), _arg(args, 1), true)
		"match":
			var re = _arg(args, 0)
			if not (re is JSInterp.JSRegex):
				re = make_regex(I.js_str(re), "")
			if re.global:
				var out: Array = []
				for m in re.re.search_all(s):
					out.append(m.get_string())
				return out if out.size() else null
			return _exec_at(re, s, 0)
		"matchAll":
			var re = _arg(args, 0)
			var out: Array = []
			for m in re.re.search_all(s):
				out.append(_match_arr(m))
			return out
		"search":
			var re = _arg(args, 0)
			if not (re is JSInterp.JSRegex):
				re = make_regex(I.js_str(re), "")
			var m: RegExMatch = re.re.search(s)
			return m.get_start() if m else -1
	I.warn("not a function: " + what + " (string ." + k + ")")
	return null

func _num_or(v, d: int) -> int:
	if v == null:
		return d
	var x = I.to_number(v)
	if typeof(x) == TYPE_FLOAT and is_nan(x):
		return 0
	return int(x)

func split(s: String, sep, limit) -> Array:
	var out: Array = []
	if sep == null:
		out = [s]
	elif sep is JSInterp.JSRegex:
		var pos := 0
		for m in sep.re.search_all(s):
			if m.get_end() == m.get_start():
				if m.get_start() == 0 or m.get_start() >= s.length():
					continue
			out.append(s.substr(pos, m.get_start() - pos))
			for gi in range(1, m.get_group_count() + 1):
				var gs: String = m.get_string(gi)
				out.append(gs if m.get_start(gi) >= 0 else null)
			pos = m.get_end()
		out.append(s.substr(pos))
	else:
		var sp := I.js_str(sep)
		if sp == "":
			for c in s:
				out.append(c)
		else:
			for part in s.split(sp, true):
				out.append(part)
	if limit != null:
		out = out.slice(0, int(I.to_number(limit)))
	return out

func replace(s: String, pat, rep, all: bool) -> String:
	if pat is JSInterp.JSRegex:
		var matches: Array = []
		if pat.global or all:
			matches = pat.re.search_all(s)
		else:
			var m: RegExMatch = pat.re.search(s)
			if m:
				matches = [m]
		if matches.is_empty():
			return s
		var out := ""
		var pos := 0
		for m in matches:
			out += s.substr(pos, m.get_start() - pos)
			out += _replacement(m, s, rep)
			pos = m.get_end()
		out += s.substr(pos)
		return out
	var p := I.js_str(pat)
	var out2 := ""
	var start := 0
	while true:
		var i := s.find(p, start)
		if i < 0:
			break
		out2 += s.substr(start, i - start)
		if rep is JSInterp.Fn or rep is Callable:
			out2 += I.js_str(I.call_fn(rep, null, [p, i, s]))
		else:
			out2 += _expand(I.js_str(rep), p, [], i, s, {})
		start = i + p.length()
		if not all:
			break
		if p == "":
			if start < s.length():
				out2 += s[start]
			start += 1
			if start > s.length():
				break
	out2 += s.substr(start) if start <= s.length() else ""
	return out2

func _replacement(m: RegExMatch, s: String, rep) -> String:
	var groups: Array = []
	for gi in range(1, m.get_group_count() + 1):
		groups.append(m.get_string(gi) if m.get_start(gi) >= 0 else null)
	if rep is JSInterp.Fn or rep is Callable:
		var a: Array = [m.get_string()]
		a.append_array(groups)
		a.append(m.get_start())
		a.append(s)
		return I.js_str(I.call_fn(rep, null, a))
	return _expand(I.js_str(rep), m.get_string(), groups, m.get_start(), s, m.names)

func _expand(rep: String, matched: String, groups: Array, at: int, s: String, names: Dictionary) -> String:
	if rep.find("$") < 0:
		return rep
	var out := ""
	var i := 0
	while i < rep.length():
		var c := rep[i]
		if c == "$" and i + 1 < rep.length():
			var n := rep[i + 1]
			if n == "$":
				out += "$"
				i += 2
				continue
			if n == "&":
				out += matched
				i += 2
				continue
			if n == "`":
				out += s.substr(0, at)
				i += 2
				continue
			if n == "'":
				out += s.substr(at + matched.length())
				i += 2
				continue
			if n.is_valid_int():
				var num := n.to_int()
				var used := 2
				if i + 2 < rep.length() and rep[i + 2].is_valid_int() and (num * 10 + rep[i + 2].to_int()) <= groups.size():
					num = num * 10 + rep[i + 2].to_int()
					used = 3
				if num >= 1 and num <= groups.size():
					out += "" if groups[num - 1] == null else str(groups[num - 1])
					i += used
					continue
			if n == "<":
				var e := rep.find(">", i)
				if e > 0:
					var gname := rep.substr(i + 2, e - i - 2)
					if names.has(gname):
						var gi: int = names[gname]
						out += groups[gi - 1] if gi - 1 < groups.size() and groups[gi - 1] != null else ""
					i = e + 1
					continue
		out += c
		i += 1
	return out

# ------------------------------------------------------------------ regex

func make_regex(pattern: String, flags: String):
	var r = JSInterp.JSRegex.new()
	r.source = pattern
	r.flags = flags
	r.global = flags.contains("g")
	r.sticky = flags.contains("y")
	var pre := ""
	if flags.contains("i"):
		pre += "(?i)"
	if flags.contains("s"):
		pre += "(?s)"
	if flags.contains("m"):
		pre += "(?m)"
	var p := pattern.replace("[^]", "[\\s\\S]")
	# JS $ (no m flag) means the very end; PCRE also matches before a final newline
	p = _fix_dollar(p) if not flags.contains("m") else p
	r.re = RegEx.new()
	var err: int = r.re.compile(pre + p)
	if err != OK:
		I.warn("bad regex /" + pattern + "/" + flags)
		r.re.compile("(?!)")
	return r

func _fix_dollar(p: String) -> String:
	# replace an unescaped $ outside a character class with \z
	var out := ""
	var i := 0
	var in_class := false
	while i < p.length():
		var c := p[i]
		if c == "\\" and i + 1 < p.length():
			out += c + p[i + 1]
			i += 2
			continue
		if c == "[":
			in_class = true
		elif c == "]":
			in_class = false
		elif c == "$" and not in_class:
			out += "\\z"
			i += 1
			continue
		out += c
		i += 1
	return out

func _match_arr(m: RegExMatch) -> Array:
	var a: Array = [m.get_string()]
	for gi in range(1, m.get_group_count() + 1):
		a.append(m.get_string(gi) if m.get_start(gi) >= 0 else null)
	return a

func _exec_at(re, s: String, from: int):
	var m: RegExMatch = re.re.search(s, from)
	if m == null:
		return null
	if re.sticky and m.get_start() != from:
		return null
	return _match_arr(m)

func regex_method(re, k: String, args: Array):
	var s := I.js_str(_arg(args, 0))
	match k:
		"test":
			if re.global or re.sticky:
				if re.last_index > s.length():
					re.last_index = 0
					return false
				var m: RegExMatch = re.re.search(s, re.last_index)
				if m == null or (re.sticky and m.get_start() != re.last_index):
					re.last_index = 0
					return false
				re.last_index = m.get_end() if m.get_end() > m.get_start() else m.get_end() + 1
				return true
			return re.re.search(s) != null
		"exec":
			if re.global or re.sticky:
				if re.last_index > s.length():
					re.last_index = 0
					return null
				var m: RegExMatch = re.re.search(s, re.last_index)
				if m == null or (re.sticky and m.get_start() != re.last_index):
					re.last_index = 0
					return null
				re.last_index = m.get_end() if m.get_end() > m.get_start() else m.get_end() + 1
				return _match_arr(m)
			return _exec_at(re, s, 0)
		"toString":
			return "/" + re.source + "/" + re.flags
	I.warn("regex ." + k)
	return null

# ------------------------------------------------------------------ numbers

func number_method(x, k: String, args: Array, what: String):
	match k:
		"toFixed":
			var d := int(I.to_number(_arg(args, 0))) if args.size() else 0
			var f := float(x)
			var s := ("%." + str(d) + "f") % f
			return s
		"toString":
			if args.size() and args[0] != null:
				var radix := int(I.to_number(args[0]))
				if radix != 10:
					return _radix(int(x), radix)
			return I.num_str(x)
		"toPrecision":
			return I.num_str(x)
		"toLocaleString":
			return _thousands(x)
		"valueOf":
			return x
	I.warn("not a function: " + what + " (number ." + k + ")")
	return null

func _radix(n: int, r: int) -> String:
	if n == 0:
		return "0"
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz"
	var neg := n < 0
	n = absi(n)
	var out := ""
	while n > 0:
		out = digits[n % r] + out
		n /= r
	return ("-" if neg else "") + out

func _thousands(x) -> String:
	var s := I.num_str(x)
	var neg := s.begins_with("-")
	if neg:
		s = s.substr(1)
	var whole := s.get_slice(".", 0)
	var frac := s.substr(whole.length())
	var out := ""
	while whole.length() > 3:
		out = "," + whole.substr(whole.length() - 3) + out
		whole = whole.substr(0, whole.length() - 3)
	return ("-" if neg else "") + whole + out + frac

func parse_int(s: String, radix) -> Variant:
	s = s.strip_edges()
	var r := 10 if radix == null else int(I.to_number(radix))
	var neg := false
	if s.begins_with("-"):
		neg = true
		s = s.substr(1)
	elif s.begins_with("+"):
		s = s.substr(1)
	if (r == 16 or radix == null) and (s.begins_with("0x") or s.begins_with("0X")):
		s = s.substr(2)
		r = 16
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz".substr(0, r)
	var n := 0
	var any := false
	for c in s.to_lower():
		var d := digits.find(c)
		if d < 0:
			break
		n = n * r + d
		any = true
	if not any:
		return NAN
	return -n if neg else n

func parse_float(s: String) -> Variant:
	s = s.strip_edges()
	var re := RegEx.new()
	re.compile("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?")
	var m := re.search(s)
	if m == null:
		if s.begins_with("Infinity"):
			return INF
		return NAN
	return I._norm(m.get_string().to_float())

# ------------------------------------------------------------------ Set / Map / Date

func set_method(st, k: String, args: Array):
	match k:
		"has":
			return st.d.has(_setkey(_arg(args, 0)))
		"add":
			st.d[_setkey(_arg(args, 0))] = true
			return st
		"delete":
			return st.d.erase(_setkey(_arg(args, 0)))
		"clear":
			st.d.clear()
			return null
		"forEach":
			for v in st.d.keys():
				I.call_fn(args[0], null, [v, v, st])
			return null
		"values", "keys":
			return st.d.keys()
		"entries":
			var out: Array = []
			for v in st.d.keys():
				out.append([v, v])
			return out
	I.warn("Set ." + k)
	return null

func map_method(mp, k: String, args: Array):
	match k:
		"has":
			return mp.d.has(_setkey(_arg(args, 0)))
		"get":
			return mp.d.get(_setkey(_arg(args, 0)))
		"set":
			mp.d[_setkey(_arg(args, 0))] = _arg(args, 1)
			return mp
		"delete":
			return mp.d.erase(_setkey(_arg(args, 0)))
		"clear":
			mp.d.clear()
			return null
		"forEach":
			for key in mp.d.keys():
				I.call_fn(args[0], null, [mp.d[key], key, mp])
			return null
		"keys":
			return mp.d.keys()
		"values":
			return mp.d.values()
		"entries":
			var out: Array = []
			for key in mp.d.keys():
				out.append([key, mp.d[key]])
			return out
	I.warn("Map ." + k)
	return null

func date_method(o: Dictionary, k: String, _args: Array):
	var ms: int = o.__date
	var dt := Time.get_datetime_dict_from_unix_time(int(ms / 1000) - _tz_bias())
	match k:
		"getTime", "valueOf":
			return ms
		"getFullYear":
			return dt.year
		"getMonth":
			return dt.month - 1
		"getDate":
			return dt.day
		"getDay":
			return dt.weekday
		"getHours":
			return dt.hour
		"getMinutes":
			return dt.minute
		"getSeconds":
			return dt.second
		"toISOString", "toJSON":
			return Time.get_datetime_string_from_unix_time(int(ms / 1000)) + "Z"
		"toLocaleDateString", "toDateString":
			return "%d/%d/%d" % [dt.month, dt.day, dt.year]
		"toLocaleTimeString":
			return "%d:%02d" % [dt.hour, dt.minute]
		"toLocaleString", "toString":
			return "%d/%d/%d %d:%02d" % [dt.month, dt.day, dt.year, dt.hour, dt.minute]
	I.warn("Date ." + k)
	return null

func _tz_bias() -> int:
	var tz := Time.get_time_zone_from_system()
	return -int(tz.get("bias", 0)) * 60

# ------------------------------------------------------------------ JSON

func stringify(v, indent) -> Variant:
	if v == null:
		return null
	var ind := ""
	if indent != null:
		ind = " ".repeat(int(I.to_number(indent))) if I._isnum(indent) else I.js_str(indent)
	return _stringify(v, ind, "")

func _stringify(v, ind: String, cur: String) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			if is_nan(v) or is_inf(v):
				return "null"
			return I.num_str(v)
		TYPE_STRING:
			return JSON.stringify(v)
		TYPE_ARRAY:
			if v.is_empty():
				return "[]"
			var parts: PackedStringArray = []
			var nxt := cur + ind
			for x in v:
				if x is JSInterp.Fn or x is Callable:
					parts.append("null")
				else:
					parts.append(_stringify(x, ind, nxt))
			if ind == "":
				return "[" + ",".join(parts) + "]"
			return "[\n" + nxt + (",\n" + nxt).join(parts) + "\n" + cur + "]"
		TYPE_DICTIONARY:
			var parts: PackedStringArray = []
			var nxt := cur + ind
			for k in v:
				var x = I.read_slot(v, k)
				if x is JSInterp.Fn or x is Callable:
					continue
				parts.append(JSON.stringify(str(k)) + (": " if ind != "" else ":") + _stringify(x, ind, nxt))
			if parts.is_empty():
				return "{}"
			if ind == "":
				return "{" + ",".join(parts) + "}"
			return "{\n" + nxt + (",\n" + nxt).join(parts) + "\n" + cur + "}"
	if v is JSInterp.JSSet or v is JSInterp.JSMap:
		return "{}"
	return "null"

func parse_json(s: String):
	var j := JSON.new()
	if j.parse(s) != OK:
		I.throwing = true
		I.thrown = {"name": "SyntaxError", "message": "JSON.parse: " + j.get_error_message()}
		return null
	return normalize(j.data)

## whole floats from Godot's JSON become ints, as the interpreter keeps them
func normalize(v):
	match typeof(v):
		TYPE_FLOAT:
			return I._norm(v)
		TYPE_ARRAY:
			for i in v.size():
				v[i] = normalize(v[i])
			return v
		TYPE_DICTIONARY:
			for k in v.keys():
				v[k] = normalize(v[k])
			return v
	return v

func deep_copy(v):
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(deep_copy(x))
		return out
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = deep_copy(I.read_slot(v, k))
		return o
	return v

# ------------------------------------------------------------------ timers

func add_timer(fn, ms, args: Array) -> int:
	timer_seq += 1
	var d = ms
	if typeof(d) == TYPE_FLOAT and is_nan(d):
		d = 0
	timers.append([timer_seq, clock + I.to_number(d), fn, args])
	return timer_seq

func clear_timer(id) -> void:
	if id == null:
		return
	var n := int(I.to_number(id))
	for i in range(timers.size() - 1, -1, -1):
		if timers[i][0] == n:
			timers.remove_at(i)

## run the timers that are due (the host calls this every frame); returns how many ran
## move the story's clock on by ms, running each timer in the order it falls due (one that sets another runs that too if it falls inside)
func advance(ms: float) -> int:
	var target := clock + ms
	var ran := 0
	while true:
		var best := -1
		for k in timers.size():
			if timers[k][1] <= target and (best < 0 or timers[k][1] < timers[best][1] or (timers[k][1] == timers[best][1] and timers[k][0] < timers[best][0])):
				best = k
		if best < 0:
			break
		var t: Array = timers[best]
		timers.remove_at(best)
		clock = maxf(clock, t[1])
		I.call_value(t[2], null, t[3])
		ran += 1
		if ran > 5000:
			break
	clock = target
	return ran

func run_timers(all: bool = false) -> int:
	return advance(1e9 if all else 0.0)

# ------------------------------------------------------------------ localStorage

func _ls_load() -> void:
	if ls_loaded:
		return
	ls_loaded = true
	if FileAccess.file_exists(LS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(LS_PATH))
		if d is Dictionary:
			ls = d

## while someone only watches the AI play, nothing it does may touch the real saves
var ls_frozen := false

func ls_freeze(on: bool) -> void:
	_ls_load()
	ls_frozen = on
	if not on:
		# forget whatever the watched run wrote and read the real saves back
		ls = {}
		ls_loaded = false
		_ls_load()

func _ls_save() -> void:
	if ls_frozen:
		return
	var f := FileAccess.open(LS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ls))

func ls_get(k: String):
	_ls_load()
	return ls.get(k)

func ls_set(k: String, v: String) -> void:
	_ls_load()
	ls[k] = v
	_ls_save()

func ls_remove(k: String) -> void:
	_ls_load()
	ls.erase(k)
	_ls_save()

func ls_key(i: int):
	_ls_load()
	var ks := ls.keys()
	return ks[i] if i >= 0 and i < ks.size() else null

func ls_clear() -> void:
	ls = {}
	_ls_save()


## a promise that settles now or when a timer calls back; then() runs at once if it already has
class JSPromise:
	var I
	var done := false
	var ok := true
	var val = null
	var waiting: Array = []   # [on_ok, on_fail, next]
	func _init(i) -> void:
		I = i
	func settle(good: bool, v) -> void:
		if done:
			return
		if v is JSPromise:
			v.waiting.append([func(_t, a): settle(true, a[0] if a.size() else null), func(_t, a): settle(false, a[0] if a.size() else null), null])
			if v.done:
				v._flush()
			return
		done = true
		ok = good
		val = v
		_flush()
	func _flush() -> void:
		var w := waiting
		waiting = []
		for e in w:
			var f = e[0] if ok else e[1]
			var nxt: JSPromise = e[2]
			if f == null:
				if nxt:
					nxt.settle(ok, val)
				continue
			var r = I.call_value(f, null, [val])
			if nxt:
				nxt.settle(true, r)
	func js_get(_k: String):
		return null
	func js_set(_k: String, _v) -> void:
		pass
	func js_call(k: String, args: Array):
		var nxt := JSPromise.new(I)
		match k:
			"then":
				waiting.append([args[0] if args.size() else null, args[1] if args.size() > 1 else null, nxt])
			"catch":
				waiting.append([null, args[0] if args.size() else null, nxt])
			"finally":
				var f = args[0] if args.size() else null
				waiting.append([f, f, nxt])
			_:
				return null
		if done:
			_flush()
		return nxt
