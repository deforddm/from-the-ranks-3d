class_name JSInterp
extends RefCounted
## A small JavaScript interpreter: it walks the ESTree that jsbuild/compile.mjs writes (data/js/*.json) and runs the original
## From the Ranks story code (state, checks, chapters) as it is, so the 3D game tells the same story the web game does.
##
## Values: null stands for both undefined and null; numbers are int when whole, float otherwise; strings are String; objects are
## Dictionary (insertion order kept, keys always String); arrays are Array; functions are JSInterp.Fn (code) or Callable (native,
## called as f.call(this, args)). Getters on object literals are stored as JSInterp.Getter and run on read.
## It is lenient where the browser would throw on a bug (reading a property of undefined, calling a missing function): it logs the
## first few and carries on with undefined, so one broken line in a story node never stops the game.

const T = preload("res://scripts/js/types.gd")

enum { NORMAL, RETURN, BREAK, CONTINUE, THROW }

class Env:
	var vars: Dictionary
	var parent: Env
	func _init(p: Env = null) -> void:
		parent = p
		vars = {}

class Fn:
	var node: Dictionary
	var env: Env
	var arrow: bool
	var name: String
	var props: Dictionary = {}
	func _init(n: Dictionary, e: Env, nm: String = "") -> void:
		node = n
		env = e
		arrow = n.type == 26
		name = nm

class Getter:
	var fn
	var setter
	func _init(f = null, s = null) -> void:
		fn = f
		setter = s

class JSSet:
	var d: Dictionary = {}

class JSMap:
	var d: Dictionary = {}

class JSRegex:
	var re: RegEx
	var source: String
	var flags: String
	var global: bool
	var sticky: bool
	var last_index: int = 0

class Stub:
	var name: String
	func _init(n: String) -> void:
		name = n

var G: Dictionary = {}          # the global object (window, globalThis)
var genv: Env                    # the global scope, whose vars ARE G
var ret_val = null
var throwing := false
var thrown = null
var brk_label := ""
var warns := {}                  # message -> count, so a bug logs a few times, not every frame
var B                            # builtins (builtins.gd)
var stub_doc: Stub
var dom: JSDom
var on_await := Callable()    # the host hears each await (a beat in a walk or a fight, for pacing what it shows)
var call_depth := 0

func _init() -> void:
	genv = Env.new()
	genv.vars = G
	G["this"] = G
	B = preload("res://scripts/js/builtins.gd").new(self)
	B.install()

# ------------------------------------------------------------------ loading

func load_program(ast: Dictionary) -> void:
	hoist(ast.body, genv, true)
	var c := exec_list(ast.body, genv)
	if c == THROW:
		warn("uncaught at load: " + js_str(err_message(thrown)))
		throwing = false

func load_file(path: String) -> bool:
	var txt := FileAccess.get_file_as_string(path)
	if txt == "":
		push_error("js: cannot read " + path)
		return false
	var ast = JSON.parse_string(txt)
	if typeof(ast) != TYPE_DICTIONARY:
		push_error("js: bad json " + path)
		return false
	load_program(ast)
	return true

func warn(msg: String) -> void:
	var n: int = warns.get(msg, 0)
	warns[msg] = n + 1
	if n < 3:
		print("[js] ", msg)

# ------------------------------------------------------------------ host api

func get_global(name: String):
	return G.get(name)

func set_global(name: String, v) -> void:
	G[name] = v

## call a global function by name (or any callable value) from GDScript
func call_global(name: String, args: Array = []):
	var f = G.get(name)
	if f == null:
		warn("no global function " + name)
		return null
	return call_value(f, null, args)

func call_value(f, this_v, args: Array = []):
	var r = call_fn(f, this_v, args)
	if throwing:
		warn("uncaught: " + js_str(err_message(thrown)))
		throwing = false
		thrown = null
	return r

## read a property, running getters (host side)
func prop(o, k):
	return get_member(o, k)

# ------------------------------------------------------------------ hoisting

## declare function declarations (and, at function level, var names) before a body runs
func hoist(body: Array, env: Env, fn_level: bool) -> void:
	for s in body:
		var t: int = s.type
		if t == T.FUNCTION_DECLARATION:
			env.vars[s.id.name] = Fn.new(s, env, s.id.name)
	if fn_level:
		var names = _var_names(body)
		for nm in names:
			if not env.vars.has(nm):
				env.vars[nm] = null

func _var_names(body: Array) -> Array:
	# cached on the first statement list's owner via a side table keyed by the array id would be cleaner; the arrays are stable,
	# so we cache on the array's first element
	if body.is_empty():
		return []
	var first: Dictionary = body[0]
	if first.has("_vn"):
		return first._vn
	var out: Array = []
	for s in body:
		_collect_vars(s, out)
	first["_vn"] = out
	return out

func _collect_vars(s, out: Array) -> void:
	if typeof(s) != TYPE_DICTIONARY:
		return
	match int(s.type):
		T.VARIABLE_DECLARATION:
			if s.kind == "var":
				for d in s.declarations:
					_pattern_names(d.id, out)
		T.BLOCK_STATEMENT:
			for x in s.body:
				_collect_vars(x, out)
		T.IF_STATEMENT:
			_collect_vars(s.consequent, out)
			_collect_vars(s.get("alternate"), out)
		T.FOR_STATEMENT:
			_collect_vars(s.get("init"), out)
			_collect_vars(s.body, out)
		T.FOR_OF_STATEMENT, T.FOR_IN_STATEMENT:
			_collect_vars(s.left, out)
			_collect_vars(s.body, out)
		T.WHILE_STATEMENT, T.DO_WHILE_STATEMENT, T.LABELED_STATEMENT:
			_collect_vars(s.body, out)
		T.TRY_STATEMENT:
			_collect_vars(s.block, out)
			if s.has("handler"):
				_collect_vars(s.handler.body, out)
			_collect_vars(s.get("finalizer"), out)
		T.SWITCH_STATEMENT:
			for cs in s.cases:
				for x in cs.consequent:
					_collect_vars(x, out)

func _pattern_names(p, out: Array) -> void:
	match int(p.type):
		T.IDENTIFIER:
			out.append(p.name)
		T.OBJECT_PATTERN:
			for pr in p.properties:
				_pattern_names(pr.value if pr.type == T.PROPERTY else pr.argument, out)
		T.ARRAY_PATTERN:
			for e in p.elements:
				if e != null:
					_pattern_names(e, out)
		T.ASSIGNMENT_PATTERN:
			_pattern_names(p.left, out)
		T.REST_ELEMENT:
			_pattern_names(p.argument, out)

func _block_scoped(body: Array) -> bool:
	if body.is_empty():
		return false
	var first: Dictionary = body[0]
	if first.has("_bs"):
		return first._bs
	var r := false
	for s in body:
		if s.type == T.FUNCTION_DECLARATION or (s.type == T.VARIABLE_DECLARATION and s.kind != "var"):
			r = true
			break
	first["_bs"] = r
	return r

# ------------------------------------------------------------------ statements

func exec_list(body: Array, env: Env) -> int:
	for s in body:
		var c := exec(s, env)
		if c != NORMAL:
			return c
	return NORMAL

func exec_block(body: Array, env: Env) -> int:
	if _block_scoped(body):
		var e := Env.new(env)
		hoist(body, e, false)
		return exec_list(body, e)
	return exec_list(body, env)

func exec(s: Dictionary, env: Env) -> int:
	match int(s.type):
		T.EXPRESSION_STATEMENT:
			eval(s.expression, env)
			return THROW if throwing else NORMAL
		T.VARIABLE_DECLARATION:
			var kind: String = s.kind
			for d in s.declarations:
				var v = null
				if d.has("init"):
					v = eval(d.init, env)
					if throwing:
						return THROW
					if v is Fn and v.name == "" and d.id.type == T.IDENTIFIER:
						v.name = d.id.name
				elif kind == "var":
					continue
				bind_pattern(d.id, v, env, kind)
				if throwing:
					return THROW
			return NORMAL
		T.RETURN_STATEMENT:
			ret_val = eval(s.argument, env) if s.has("argument") else null
			return THROW if throwing else RETURN
		T.IF_STATEMENT:
			var cv = eval(s.test, env)
			if throwing:
				return THROW
			if truthy(cv):
				return exec(s.consequent, env)
			elif s.has("alternate"):
				return exec(s.alternate, env)
			return NORMAL
		T.BLOCK_STATEMENT:
			return exec_block(s.body, env)
		T.FUNCTION_DECLARATION, T.EMPTY_STATEMENT, T.DEBUGGER_STATEMENT:
			return NORMAL
		T.FOR_STATEMENT:
			return _exec_for(s, env)
		T.FOR_OF_STATEMENT:
			return _exec_for_of(s, env, false)
		T.FOR_IN_STATEMENT:
			return _exec_for_of(s, env, true)
		T.WHILE_STATEMENT:
			var guard := 0
			while true:
				var tv = eval(s.test, env)
				if throwing:
					return THROW
				if not truthy(tv):
					break
				var c := exec(s.body, env)
				if c == BREAK:
					if brk_label == "":
						break
					return c
				if c == CONTINUE:
					if brk_label == "":
						continue
					return c
				if c != NORMAL:
					return c
				guard += 1
				if guard > 1000000:
					warn("while loop ran away")
					break
			return NORMAL
		T.DO_WHILE_STATEMENT:
			while true:
				var c := exec(s.body, env)
				if c == BREAK:
					if brk_label == "":
						break
					return c
				if c != NORMAL and c != CONTINUE:
					return c
				if c == CONTINUE and brk_label != "":
					return c
				var tv = eval(s.test, env)
				if throwing:
					return THROW
				if not truthy(tv):
					break
			return NORMAL
		T.BREAK_STATEMENT:
			brk_label = s.label.name if s.has("label") else ""
			return BREAK
		T.CONTINUE_STATEMENT:
			brk_label = s.label.name if s.has("label") else ""
			return CONTINUE
		T.THROW_STATEMENT:
			var tv = eval(s.argument, env)
			if not throwing:
				throwing = true
				thrown = tv
			return THROW
		T.TRY_STATEMENT:
			var c := exec(s.block, env)
			if c == THROW and s.has("handler"):
				var err = thrown
				throwing = false
				thrown = null
				var he := Env.new(env)
				if s.handler.has("param"):
					bind_pattern(s.handler.param, err, he, "let")
				c = exec(s.handler.body, he)
			if s.has("finalizer"):
				var keep_t := throwing
				var keep_v = thrown
				var keep_r = ret_val
				throwing = false
				var fc := exec(s.finalizer, env)
				if fc != NORMAL:
					return fc
				throwing = keep_t
				thrown = keep_v
				ret_val = keep_r
			return c
		T.LABELED_STATEMENT:
			var c := exec(s.body, env)
			if (c == BREAK or c == CONTINUE) and brk_label == s.label.name:
				brk_label = ""
				return NORMAL
			return c
		T.SWITCH_STATEMENT:
			return _exec_switch(s, env)
	warn("unsupported statement type %d" % int(s.type))
	return NORMAL

func _exec_for(s: Dictionary, env: Env) -> int:
	var le := Env.new(env)
	var per_iter := false
	if s.has("init"):
		var ini: Dictionary = s.init
		if ini.type == T.VARIABLE_DECLARATION:
			exec(ini, le)
			per_iter = ini.kind != "var"
		else:
			eval(ini, le)
		if throwing:
			return THROW
	var guard := 0
	while true:
		if s.has("test"):
			var tv = eval(s.test, le)
			if throwing:
				return THROW
			if not truthy(tv):
				break
		var c := exec(s.body, le)
		if c == BREAK:
			if brk_label == "":
				break
			return c
		if c == CONTINUE and brk_label != "":
			return c
		if c != NORMAL and c != CONTINUE:
			return c
		if per_iter:
			var ne := Env.new(env)
			ne.vars = le.vars.duplicate()
			le = ne
		if s.has("update"):
			eval(s.update, le)
			if throwing:
				return THROW
		guard += 1
		if guard > 1000000:
			warn("for loop ran away")
			break
	return NORMAL

func _exec_for_of(s: Dictionary, env: Env, keys_of: bool) -> int:
	var src = eval(s.right, env)
	if throwing:
		return THROW
	var items: Array = keys_of_value(src) if keys_of else iter_values(src)
	var left: Dictionary = s.left
	for v in items:
		var ie := Env.new(env)
		if left.type == T.VARIABLE_DECLARATION:
			bind_pattern(left.declarations[0].id, v, ie, left.kind)
		else:
			assign_to(left, v, ie)
		var c := exec(s.body, ie)
		if c == BREAK:
			if brk_label == "":
				break
			return c
		if c == CONTINUE and brk_label != "":
			return c
		if c != NORMAL and c != CONTINUE:
			return c
	return NORMAL

func _exec_switch(s: Dictionary, env: Env) -> int:
	var d = eval(s.discriminant, env)
	var se := Env.new(env)
	var matched := false
	var cases: Array = s.cases
	var start := -1
	for i in cases.size():
		if cases[i].has("test") and strict_eq(d, eval(cases[i].test, se)):
			start = i
			break
	if start < 0:
		for i in cases.size():
			if not cases[i].has("test"):
				start = i
				break
	if start < 0:
		return NORMAL
	for i in range(start, cases.size()):
		var c := exec_list(cases[i].consequent, se)
		if c == BREAK and brk_label == "":
			return NORMAL
		if c != NORMAL:
			return c
	return NORMAL

# ------------------------------------------------------------------ binding

func declare(env: Env, name: String, v) -> void:
	env.vars[name] = v

func set_var(env: Env, name: String, v) -> void:
	var e := env
	while e != null:
		if e.vars.has(name):
			e.vars[name] = v
			return
		e = e.parent
	G[name] = v

func lookup(env: Env, name: String):
	var e := env
	while e != null:
		var vs: Dictionary = e.vars
		if vs.has(name):
			return vs[name]
		e = e.parent
	if name == "undefined":
		return null
	warn("not defined: " + name)
	return null

func has_var(env: Env, name: String) -> bool:
	var e := env
	while e != null:
		if e.vars.has(name):
			return true
		e = e.parent
	return false

func bind_pattern(p: Dictionary, v, env: Env, kind: String) -> void:
	match int(p.type):
		T.IDENTIFIER:
			if kind == "var" or kind == "":
				set_var(env, p.name, v)
			else:
				env.vars[p.name] = v
		T.ASSIGNMENT_PATTERN:
			if v == null:
				v = eval(p.right, env)
			bind_pattern(p.left, v, env, kind)
		T.OBJECT_PATTERN:
			var used := {}
			for pr in p.properties:
				if pr.type == T.REST_ELEMENT:
					var rest := {}
					if v is Dictionary:
						for k in v:
							if not used.has(k):
								rest[k] = read_slot(v, k)
					bind_pattern(pr.argument, rest, env, kind)
				else:
					var k := prop_key(pr, env)
					used[k] = true
					bind_pattern(pr.value, get_member(v, k), env, kind)
		T.ARRAY_PATTERN:
			var arr: Array = iter_values(v)
			var els: Array = p.elements
			for i in els.size():
				var e = els[i]
				if e == null:
					continue
				if e.type == T.REST_ELEMENT:
					bind_pattern(e.argument, arr.slice(i), env, kind)
					break
				bind_pattern(e, arr[i] if i < arr.size() else null, env, kind)
		T.MEMBER_EXPRESSION:
			assign_to(p, v, env)
		_:
			warn("bad pattern %d" % int(p.type))

func prop_key(pr: Dictionary, env: Env) -> String:
	var k: Dictionary = pr.key
	if pr.get("computed", false):
		return js_key(eval(k, env))
	if k.type == T.IDENTIFIER:
		return k.name
	return js_key(lit_value(k))

## assignment target: identifier, member, or a pattern
func assign_to(target: Dictionary, v, env: Env) -> void:
	match int(target.type):
		T.IDENTIFIER:
			set_var(env, target.name, v)
		T.MEMBER_EXPRESSION:
			var o = eval(target.object, env)
			var k = member_key(target, env)
			set_member(o, k, v)
		T.OBJECT_PATTERN, T.ARRAY_PATTERN, T.ASSIGNMENT_PATTERN:
			bind_pattern(target, v, env, "")
		_:
			warn("bad assignment target %d" % int(target.type))

func member_key(m: Dictionary, env: Env):
	if m.get("computed", false):
		return eval(m.property, env)
	return m.property.name

# ------------------------------------------------------------------ expressions

func lit_value(n: Dictionary):
	if n.has("_c"):
		return n._c
	var v = n.get("value")
	if n.has("regex"):
		n["_c"] = null
		return null
	if typeof(v) == TYPE_FLOAT and v == floor(v) and absf(v) < 9.0e15:
		v = int(v)
	n["_c"] = v
	return v

func eval(n: Dictionary, env: Env):
	match int(n.type):
		T.IDENTIFIER:
			var nm: String = n.name
			var e := env
			while e != null:
				var vs: Dictionary = e.vars
				if vs.has(nm):
					return vs[nm]
				e = e.parent
			if nm == "undefined":
				return null
			if nm == "NaN":
				return NAN
			if nm == "Infinity":
				return INF
			warn("not defined: " + nm)
			return null
		T.LITERAL:
			if n.has("regex"):
				return B.make_regex(n.regex.pattern, n.regex.flags)
			return lit_value(n)
		T.TEMPLATE_LITERAL:
			var qs: Array = n.quasis
			var ex: Array = n.expressions
			var out := ""
			for i in qs.size():
				var ck = qs[i].get("cooked")
				if ck != null:
					out += ck
				if i < ex.size():
					out += js_str(eval(ex[i], env))
			return out
		T.MEMBER_EXPRESSION:
			var o = eval(n.object, env)
			if o == null:
				if n.get("optional", false):
					return null
				warn("read of a property of undefined: " + _describe(n))
				return null
			return get_member(o, member_key(n, env))
		T.CALL_EXPRESSION:
			return _eval_call(n, env)
		T.CONDITIONAL_EXPRESSION:
			if truthy(eval(n.test, env)):
				return eval(n.consequent, env)
			return eval(n.alternate, env)
		T.LOGICAL_EXPRESSION:
			var l = eval(n.left, env)
			match n.operator:
				"&&":
					return eval(n.right, env) if truthy(l) else l
				"||":
					return l if truthy(l) else eval(n.right, env)
				"??":
					return eval(n.right, env) if l == null else l
			return null
		T.BINARY_EXPRESSION:
			var a = eval(n.left, env)
			var b = eval(n.right, env)
			return binop(n.operator, a, b)
		T.UNARY_EXPRESSION:
			return _eval_unary(n, env)
		T.ARROW_FUNCTION_EXPRESSION, T.FUNCTION_EXPRESSION:
			var nm := ""
			if n.has("id"):
				nm = n.id.name
			var f := Fn.new(n, env, nm)
			if nm != "" and n.type == T.FUNCTION_EXPRESSION:
				var fe := Env.new(env)
				fe.vars[nm] = f
				f.env = fe
			return f
		T.OBJECT_EXPRESSION:
			var o := {}
			for pr in n.properties:
				if pr.type == T.SPREAD_ELEMENT:
					var src = eval(pr.argument, env)
					if src is Dictionary:
						for k in src:
							o[k] = read_slot(src, k)
					elif src is Array:
						for i in src.size():
							o[str(i)] = src[i]
					continue
				var k := prop_key(pr, env)
				var kind: String = pr.get("kind", "init")
				if kind == "get" or kind == "set":
					var fv = eval(pr.value, env)
					var g = o.get(k)
					if not (g is Getter):
						g = Getter.new()
						o[k] = g
					if kind == "get":
						g.fn = fv
					else:
						g.setter = fv
					continue
				var v = eval(pr.value, env)
				if v is Fn and v.name == "":
					v.name = k
				o[k] = v
			return o
		T.ARRAY_EXPRESSION:
			var a: Array = []
			for e in n.elements:
				if e == null:
					a.append(null)
				elif e.type == T.SPREAD_ELEMENT:
					a.append_array(iter_values(eval(e.argument, env)))
				else:
					a.append(eval(e, env))
			return a
		T.ASSIGNMENT_EXPRESSION:
			return _eval_assign(n, env)
		T.UPDATE_EXPRESSION:
			var arg: Dictionary = n.argument
			var old = to_number(eval(arg, env))
			var nv = old + 1 if n.operator == "++" else old - 1
			assign_to(arg, nv, env)
			return nv if n.get("prefix", false) else old
		T.CHAIN_EXPRESSION:
			return eval(n.expression, env)
		T.SEQUENCE_EXPRESSION:
			var r = null
			for e in n.expressions:
				r = eval(e, env)
			return r
		T.THIS_EXPRESSION:
			return lookup(env, "this")
		T.NEW_EXPRESSION:
			var c = eval(n.callee, env)
			var args := _eval_args(n.arguments, env)
			return B.construct(c, args, _describe(n.callee))
		T.TAGGED_TEMPLATE_EXPRESSION:
			var f = eval(n.tag, env)
			var strs: Array = []
			var vals: Array = []
			for q in n.quasi.quasis:
				strs.append(q.get("cooked", ""))
			for e in n.quasi.expressions:
				vals.append(eval(e, env))
			return call_fn(f, null, [strs] + vals)
		T.SPREAD_ELEMENT:
			return eval(n.argument, env) if n.has("argument") else null
		T.AWAIT_EXPRESSION:
			var av = eval(n.argument, env) if n.has("argument") else null
			if av is Object and av.has_method("settle"):
				if on_await.is_valid():
					on_await.call(av)
				return av.val if av.done else null
			return av
	warn("unsupported expression type %d" % int(n.type))
	return null

func _describe(n) -> String:
	if typeof(n) != TYPE_DICTIONARY:
		return "?"
	match int(n.type):
		T.IDENTIFIER:
			return n.name
		T.MEMBER_EXPRESSION:
			var p = n.property
			return _describe(n.object) + ("[" + (str(lit_value(p)) if p.type == T.LITERAL else "…") + "]" if n.get("computed", false) else "." + p.name)
		T.CALL_EXPRESSION:
			return _describe(n.callee) + "()"
		T.THIS_EXPRESSION:
			return "this"
	return "expr"

func _eval_args(args: Array, env: Env) -> Array:
	var out: Array = []
	for a in args:
		if a.type == T.SPREAD_ELEMENT:
			out.append_array(iter_values(eval(a.argument, env)))
		else:
			out.append(eval(a, env))
	return out

func _eval_call(n: Dictionary, env: Env):
	var callee: Dictionary = n.callee
	var this_v = null
	var f = null
	if callee.type == T.MEMBER_EXPRESSION:
		var o = eval(callee.object, env)
		if o == null:
			if callee.get("optional", false) or n.get("optional", false):
				return null
			warn("method call on undefined: " + _describe(callee))
			return null
		var k = member_key(callee, env)
		var args := _eval_args(n.arguments, env)
		if throwing:
			return null
		if o is Dictionary:
			var ks := js_key(k)
			if o.has(ks):
				f = read_slot(o, ks)
				if f == null and n.get("optional", false):
					return null
				return call_fn(f, o, args, _describe(callee))
			return B.call_method(o, ks, args, _describe(callee))
		if o is Fn and o.props.has(js_key(k)):
			return call_fn(o.props[js_key(k)], o, args, _describe(callee))
		if o is Object and o.has_method("js_call"):
			return o.js_call(js_key(k), args)
		return B.call_method(o, k, args, _describe(callee))
	f = eval(callee, env)
	if f == null and n.get("optional", false):
		return null
	var args2 := _eval_args(n.arguments, env)
	if throwing:
		return null
	return call_fn(f, this_v, args2, _describe(callee))

func _eval_unary(n: Dictionary, env: Env):
	var op: String = n.operator
	if op == "typeof":
		var arg: Dictionary = n.argument
		if arg.type == T.IDENTIFIER and not has_var(env, arg.name):
			return "undefined"
		return type_of(eval(arg, env))
	if op == "delete":
		var arg: Dictionary = n.argument
		if arg.type == T.MEMBER_EXPRESSION:
			var o = eval(arg.object, env)
			var k = member_key(arg, env)
			if o is Dictionary:
				o.erase(js_key(k))
			elif o is Array:
				var i := int(to_number(k))
				if i >= 0 and i < o.size():
					o[i] = null
		return true
	var v = eval(n.argument, env)
	match op:
		"!":
			return not truthy(v)
		"-":
			return -to_number(v)
		"+":
			return to_number(v)
		"~":
			return to_int32(~to_int32(v))
		"void":
			return null
	warn("unary " + op)
	return null

func _eval_assign(n: Dictionary, env: Env):
	var op: String = n.operator
	var left: Dictionary = n.left
	if op == "=":
		var v = eval(n.right, env)
		if throwing:
			return null
		if v is Fn and v.name == "" and left.type == T.IDENTIFIER:
			v.name = left.name
		assign_to(left, v, env)
		return v
	# compound: read the target once (object and key evaluated once)
	var obj = null
	var key = null
	var cur = null
	if left.type == T.MEMBER_EXPRESSION:
		obj = eval(left.object, env)
		key = member_key(left, env)
		if obj == null:
			warn("assignment to a property of undefined: " + _describe(left))
			return null
		cur = get_member(obj, key)
	else:
		cur = eval(left, env)
	var nv = null
	match op:
		"??=":
			if cur != null:
				return cur
			nv = eval(n.right, env)
		"||=":
			if truthy(cur):
				return cur
			nv = eval(n.right, env)
		"&&=":
			if not truthy(cur):
				return cur
			nv = eval(n.right, env)
		_:
			nv = binop(op.substr(0, op.length() - 1), cur, eval(n.right, env))
	if left.type == T.MEMBER_EXPRESSION:
		set_member(obj, key, nv)
	else:
		assign_to(left, nv, env)
	return nv

# ------------------------------------------------------------------ calls

func call_fn(f, this_v, args: Array, what: String = ""):
	if f is Fn:
		var n: Dictionary = f.node
		var env := Env.new(f.env)
		if not f.arrow:
			env.vars["this"] = this_v
			env.vars["arguments"] = args
		var params: Array = n.params
		for i in params.size():
			var p: Dictionary = params[i]
			if p.type == T.IDENTIFIER:
				env.vars[p.name] = args[i] if i < args.size() else null
			elif p.type == T.REST_ELEMENT:
				bind_pattern(p.argument, args.slice(i), env, "let")
			else:
				bind_pattern(p, args[i] if i < args.size() else null, env, "let")
		call_depth += 1
		if call_depth > 400:
			call_depth -= 1
			warn("call stack too deep at " + f.name)
			return null
		var body: Dictionary = n.body
		var r = null
		if body.type != T.BLOCK_STATEMENT:
			r = eval(body, env)
		else:
			var stmts: Array = body.body
			hoist(stmts, env, true)
			var c := exec_list(stmts, env)
			if c == RETURN:
				r = ret_val
			ret_val = null
		call_depth -= 1
		return r
	if f is Callable:
		return f.call(this_v, args)
	if f is Stub:
		return f
	if f is Getter:
		return call_fn(f.fn, this_v, args, what)
	warn("not a function: " + (what if what != "" else type_of(f)))
	return null

# ------------------------------------------------------------------ members

## an own slot, with getters run
func read_slot(o: Dictionary, k: String):
	var v = o.get(k)
	if v is Getter:
		return call_fn(v.fn, o, []) if v.fn != null else null
	return v

func get_member(o, k):
	if o is Dictionary:
		var ks := js_key(k)
		if o.has(ks):
			var v = o[ks]
			if v is Getter:
				return call_fn(v.fn, o, []) if v.fn != null else null
			return v
		return B.proto_member(o, ks)
	if o is Array:
		if typeof(k) == TYPE_INT or typeof(k) == TYPE_FLOAT:
			var i := int(k)
			return o[i] if i >= 0 and i < o.size() else null
		if k == "length":
			return o.size()
		if typeof(k) == TYPE_STRING and k.is_valid_int():
			var i2: int = k.to_int()
			return o[i2] if i2 >= 0 and i2 < o.size() else null
		return B.proto_member(o, js_key(k))
	if o is String:
		if typeof(k) == TYPE_INT or typeof(k) == TYPE_FLOAT:
			var i := int(k)
			return o[i] if i >= 0 and i < o.length() else null
		if k == "length":
			return o.length()
		return B.proto_member(o, js_key(k))
	if o is Fn:
		var ks2 := js_key(k)
		if o.props.has(ks2):
			return o.props[ks2]
		if ks2 == "name":
			return o.name
		if ks2 == "length":
			return o.node.params.size()
		return B.proto_member(o, ks2)
	if o is Stub:
		return o
	if o == null:
		return null
	if o is Object and o.has_method("js_get"):
		return o.js_get(js_key(k))
	return B.proto_member(o, js_key(k))

func set_member(o, k, v) -> void:
	if o is Dictionary:
		var ks := js_key(k)
		var cur = o.get(ks)
		if cur is Getter:
			if cur.setter != null:
				call_fn(cur.setter, o, [v])
			return
		o[ks] = v
	elif o is Array:
		if typeof(k) == TYPE_STRING and k == "length":
			o.resize(int(to_number(v)))
			return
		var i := int(to_number(k))
		if i < 0:
			return
		if i >= o.size():
			o.resize(i + 1)
		o[i] = v
	elif o is Fn:
		o.props[js_key(k)] = v
	elif o is JSRegex and js_key(k) == "lastIndex":
		o.last_index = int(to_number(v))
	elif o is Stub:
		pass
	elif o is Object and o.has_method("js_set"):
		o.js_set(js_key(k), v)
	elif o == null:
		warn("write to a property of undefined (" + js_key(k) + ")")

# ------------------------------------------------------------------ conversions

func truthy(v) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0 and not is_nan(v)
		TYPE_STRING:
			return v != ""
	return true

func type_of(v) -> String:
	match typeof(v):
		TYPE_NIL:
			return "undefined"
		TYPE_BOOL:
			return "boolean"
		TYPE_INT, TYPE_FLOAT:
			return "number"
		TYPE_STRING:
			return "string"
		TYPE_CALLABLE:
			return "function"
	if v is Fn:
		return "function"
	return "object"

func to_number(v) -> Variant:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return v
		TYPE_NIL:
			return NAN
		TYPE_BOOL:
			return 1 if v else 0
		TYPE_STRING:
			var s: String = v.strip_edges()
			if s == "":
				return 0
			if s.is_valid_int():
				return s.to_int()
			if s.is_valid_float():
				return s.to_float()
			if s.begins_with("0x") and s.substr(2).is_valid_hex_number():
				return s.substr(2).hex_to_int()
			return NAN
		TYPE_ARRAY:
			if v.is_empty():
				return 0
			if v.size() == 1:
				return to_number(v[0])
			return NAN
	return NAN

func to_int32(v) -> int:
	var x = to_number(v)
	if typeof(x) == TYPE_FLOAT:
		if is_nan(x) or is_inf(x):
			return 0
		x = int(x)
	var u: int = x & 0xFFFFFFFF
	if u >= 0x80000000:
		u -= 0x100000000
	return u

func to_uint32(v) -> int:
	return to_int32(v) & 0xFFFFFFFF

func num_str(x) -> String:
	if typeof(x) == TYPE_INT:
		return str(x)
	var f: float = x
	if is_nan(f):
		return "NaN"
	if is_inf(f):
		return "Infinity" if f > 0 else "-Infinity"
	if f == floor(f) and absf(f) < 1.0e21:
		return str(int(f))
	var s := str(f)
	return s

func js_str(v) -> String:
	match typeof(v):
		TYPE_NIL:
			return "undefined"
		TYPE_STRING:
			return v
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT, TYPE_FLOAT:
			return num_str(v)
		TYPE_ARRAY:
			var parts: PackedStringArray = []
			for x in v:
				parts.append("" if x == null else js_str(x))
			return ",".join(parts)
		TYPE_DICTIONARY:
			if v.has("message") and v.has("name"):
				return js_str(v.name) + ": " + js_str(v.message)
			return "[object Object]"
	if v is Fn or v is Callable:
		return "function"
	if v is JSRegex:
		return "/" + v.source + "/" + v.flags
	return "[object Object]"

func js_key(k) -> String:
	match typeof(k):
		TYPE_STRING:
			return k
		TYPE_INT:
			return str(k)
		TYPE_FLOAT:
			return num_str(k)
	return js_str(k)

func err_message(e) -> String:
	if e is Dictionary and e.has("message"):
		return js_str(e.message)
	return js_str(e)

func strict_eq(a, b) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		return float(a) == float(b)
	if ta != tb:
		return false
	match ta:
		TYPE_NIL:
			return true
		TYPE_DICTIONARY, TYPE_ARRAY, TYPE_OBJECT:
			return is_same(a, b)
	return a == b

func loose_eq(a, b) -> bool:
	if a == null or b == null:
		return a == null and b == null
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == tb or ((ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT)):
		return strict_eq(a, b)
	if ta == TYPE_BOOL:
		return loose_eq(1 if a else 0, b)
	if tb == TYPE_BOOL:
		return loose_eq(a, 1 if b else 0)
	if (ta == TYPE_STRING and (tb == TYPE_INT or tb == TYPE_FLOAT)) or (tb == TYPE_STRING and (ta == TYPE_INT or ta == TYPE_FLOAT)):
		return float(to_number(a)) == float(to_number(b))
	if ta == TYPE_ARRAY and tb == TYPE_STRING:
		return js_str(a) == b
	if tb == TYPE_ARRAY and ta == TYPE_STRING:
		return js_str(b) == a
	return false

func _isnum(v) -> bool:
	var t := typeof(v)
	return t == TYPE_INT or t == TYPE_FLOAT

func binop(op: String, a, b):
	match op:
		"===":
			return strict_eq(a, b)
		"!==":
			return not strict_eq(a, b)
		"+":
			if typeof(a) == TYPE_INT and typeof(b) == TYPE_INT:
				return a + b
			if _isnum(a) and _isnum(b):
				return _norm(float(a) + float(b))
			var ta := typeof(a)
			var tb := typeof(b)
			if ta == TYPE_STRING or tb == TYPE_STRING or ta == TYPE_ARRAY or tb == TYPE_ARRAY or ta == TYPE_DICTIONARY or tb == TYPE_DICTIONARY:
				return js_str(a) + js_str(b)
			return _arith(to_number(a), to_number(b), "+")
		"-", "*", "/", "%", "**":
			return _arith(to_number(a), to_number(b), op)
		"<", ">", "<=", ">=":
			if typeof(a) == TYPE_STRING and typeof(b) == TYPE_STRING:
				match op:
					"<":
						return a < b
					">":
						return a > b
					"<=":
						return a <= b
					_:
						return a >= b
			var x = to_number(a)
			var y = to_number(b)
			if (typeof(x) == TYPE_FLOAT and is_nan(x)) or (typeof(y) == TYPE_FLOAT and is_nan(y)):
				return false
			match op:
				"<":
					return x < y
				">":
					return x > y
				"<=":
					return x <= y
				_:
					return x >= y
		"==":
			return loose_eq(a, b)
		"!=":
			return not loose_eq(a, b)
		"|":
			return to_int32(to_int32(a) | to_int32(b))
		"&":
			return to_int32(to_int32(a) & to_int32(b))
		"^":
			return to_int32(to_int32(a) ^ to_int32(b))
		"<<":
			return to_int32(to_int32(a) << (to_uint32(b) & 31))
		">>":
			return to_int32(a) >> (to_uint32(b) & 31)
		">>>":
			return to_uint32(a) >> (to_uint32(b) & 31)
		"in":
			if b is Dictionary:
				return b.has(js_key(a))
			if b is Array:
				var i = to_number(a)
				return _isnum(i) and int(i) >= 0 and int(i) < b.size()
			if b is Fn:
				return b.props.has(js_key(a))
			return false
		"instanceof":
			return B.instance_of(a, b)
	warn("binary op " + op)
	return null

func _norm(f: float):
	if f == floor(f) and absf(f) < 9.0e15:
		return int(f)
	return f

func _arith(x, y, op: String):
	if typeof(x) == TYPE_INT and typeof(y) == TYPE_INT:
		match op:
			"+":
				return x + y
			"-":
				return x - y
			"*":
				return x * y
			"%":
				if y == 0:
					return NAN
				return x % y
			"/":
				if y == 0:
					return NAN if x == 0 else (INF if x > 0 else -INF)
				if x % y == 0:
					return x / y
				return float(x) / float(y)
			"**":
				return _norm(pow(float(x), float(y)))
	var fx := float(x)
	var fy := float(y)
	match op:
		"+":
			return _norm(fx + fy)
		"-":
			return _norm(fx - fy)
		"*":
			return _norm(fx * fy)
		"/":
			if fy == 0.0:
				return NAN if fx == 0.0 or is_nan(fx) else (INF if fx > 0 else -INF)
			return _norm(fx / fy)
		"%":
			if fy == 0.0:
				return NAN
			return _norm(fmod(fx, fy))
		"**":
			return _norm(pow(fx, fy))
	return NAN

## the values a for…of, spread or Array.from walks
func iter_values(v) -> Array:
	if v is Array:
		return v
	if v is String:
		var out: Array = []
		for c in v:
			out.append(c)
		return out
	if v is JSSet:
		return v.d.keys()
	if v is JSMap:
		var out2: Array = []
		for k in v.d:
			out2.append([k, v.d[k]])
		return out2
	if v is Dictionary and v.has("__iter"):
		return v.__iter
	if v == null:
		warn("iterating undefined")
		return []
	return []

func keys_of_value(v) -> Array:
	if v is Dictionary:
		return v.keys()
	if v is Array:
		var out: Array = []
		for i in v.size():
			out.append(str(i))
		return out
	return []
