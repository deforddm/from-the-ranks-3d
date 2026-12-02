class_name JSDom
extends RefCounted
## A small document for the original game's code to write into. innerHTML is parsed into elements, selectors find them,
## onclick handlers are kept on them, and the host draws what is there (ui/page.gd) and clicks on it (click()).

const VOID := ["br", "img", "input", "hr", "meta", "link", "source", "wbr", "col", "area", "base", "embed", "track", "param"]
const RAW := ["script", "style"]
const ENT := {"amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "mdash": "—", "ndash": "–",
	"hellip": "…", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "middot": "·", "times": "×", "minus": "−",
	"rarr": "→", "larr": "←", "uarr": "↑", "darr": "↓", "harr": "↔", "deg": "°", "bull": "•", "copy": "©", "frac12": "½",
	"thinsp": " ", "ensp": " ", "emsp": " ", "hearts": "♥", "diams": "♦", "star": "★", "check": "✓", "plusmn": "±"}

var I                       # JSInterp
var doc: El                 # the document node (its children: html)
var body: El
var html: El
var head: El
var dirty := true           # anything changed since the host last drew
var gen := 0                # bumps on every change
var active: El = null

class El:
	var dom                  # JSDom
	var tag := ""
	var text := ""           # a text node's text
	var attrs := {}
	var children: Array = []
	var parent: El = null
	var props := {}          # what the code set on it that is not an attribute: onclick, value, scrollTop...
	var listeners := {}      # type -> [fn]
	var style = null
	var _cl = null
	var _ds = null
	func _init(d, t: String) -> void:
		dom = d
		tag = t
	func is_text() -> bool:
		return tag == "#text"
	func js_get(k: String):
		return dom.el_get(self, k)
	func js_set(k: String, v) -> void:
		dom.el_set(self, k, v)
	func js_call(k: String, args: Array):
		return dom.el_call(self, k, args)

class ClassList:
	var el: El
	func _init(e: El) -> void:
		el = e
	func list() -> PackedStringArray:
		var out: PackedStringArray = []
		for c in String(el.attrs.get("class", "")).split(" ", false):
			out.append(c)
		return out
	func put(l: PackedStringArray) -> void:
		el.attrs["class"] = " ".join(l)
		el.dom.touch()
	func js_get(k: String):
		if k == "length":
			return list().size()
		if k.is_valid_int():
			var l := list()
			var i := k.to_int()
			return l[i] if i < l.size() else null
		return null
	func js_set(_k: String, _v) -> void:
		pass
	func js_call(k: String, args: Array):
		var l := list()
		match k:
			"add":
				for a in args:
					if not l.has(str(a)):
						l.append(str(a))
				put(l)
			"remove":
				for a in args:
					var i := l.find(str(a))
					while i >= 0:
						l.remove_at(i)
						i = l.find(str(a))
				put(l)
			"toggle":
				var c: String = str(args[0])
				var on: bool = not l.has(c)
				if args.size() > 1 and args[1] != null:
					on = el.dom.I.truthy(args[1])
				if on and not l.has(c):
					l.append(c)
				elif not on and l.has(c):
					l.remove_at(l.find(c))
				put(l)
				return on
			"contains":
				return l.has(str(args[0]))
			"replace":
				var i := l.find(str(args[0]))
				if i >= 0:
					l[i] = str(args[1])
					put(l)
					return true
				return false
			"forEach":
				for c in l:
					el.dom.I.call_fn(args[0], null, [c])
		return null

class DataSet:
	var el: El
	func _init(e: El) -> void:
		el = e
	static func kebab(k: String) -> String:
		var out := ""
		for ch in k:
			if ch != ch.to_lower():
				out += "-" + ch.to_lower()
			else:
				out += ch
		return out
	func js_get(k: String):
		var a := "data-" + kebab(k)
		return el.attrs[a] if el.attrs.has(a) else null
	func js_set(k: String, v) -> void:
		el.attrs["data-" + kebab(k)] = el.dom.I.js_str(v)
		el.dom.touch()
	func js_call(_k: String, _a: Array):
		return null
	func keys() -> Array:
		var out := []
		for a in el.attrs:
			if String(a).begins_with("data-"):
				var parts := String(a).substr(5).split("-")
				var k := parts[0]
				for i in range(1, parts.size()):
					k += parts[i].capitalize().replace(" ", "")
				out.append(k)
		return out

class Style:
	var d := {}
	func js_get(k: String):
		return d.get(k, "")
	func js_set(k: String, v) -> void:
		d[k] = v
	func js_call(k: String, args: Array):
		match k:
			"setProperty":
				d[str(args[0])] = args[1] if args.size() > 1 else ""
			"removeProperty":
				d.erase(str(args[0]))
			"getPropertyValue":
				return d.get(str(args[0]), "")
		return null

func _init(interp) -> void:
	I = interp
	doc = El.new(self, "#document")
	html = El.new(self, "html")
	head = El.new(self, "head")
	body = El.new(self, "body")
	_append(doc, html)
	_append(html, head)
	_append(html, body)

func touch() -> void:
	dirty = true
	gen += 1

# ------------------------------------------------------------------ tree

func make(tag: String) -> El:
	var e := El.new(self, tag.to_lower())
	return e

func _append(p: El, c: El) -> void:
	if c.parent != null:
		c.parent.children.erase(c)
	c.parent = p
	p.children.append(c)

func detach(c: El) -> void:
	if c.parent != null:
		c.parent.children.erase(c)
		c.parent = null
		touch()

func connected(e: El) -> bool:
	while e != null:
		if e == doc:
			return true
		e = e.parent
	return false

func elements(e: El) -> Array:
	var out := []
	for c in e.children:
		if not c.is_text():
			out.append(c)
	return out

func text_of(e: El) -> String:
	if e.is_text():
		return e.text
	if e.tag == "br":
		return "\n"
	if e.tag in RAW:
		return ""
	var s := ""
	for c in e.children:
		s += text_of(c)
	return s

func by_id(id: String, from: El = null) -> El:
	var root := from if from != null else doc
	var st: Array = [root]
	while st.size():
		var e: El = st.pop_back()
		if e.attrs.get("id", "") == id and e != root:
			return e
		for i in range(e.children.size() - 1, -1, -1):
			var c: El = e.children[i]
			if not c.is_text():
				st.append(c)
	return null

# ------------------------------------------------------------------ HTML

static func decode(s: String) -> String:
	if s.find("&") < 0:
		return s
	var out := ""
	var i := 0
	var n := s.length()
	while i < n:
		var c := s[i]
		if c == "&":
			var j := s.find(";", i)
			if j > i and j - i < 12:
				var nm := s.substr(i + 1, j - i - 1)
				if nm.begins_with("#x") or nm.begins_with("#X"):
					out += String.chr(nm.substr(2).hex_to_int())
					i = j + 1
					continue
				if nm.begins_with("#") and nm.substr(1).is_valid_int():
					out += String.chr(nm.substr(1).to_int())
					i = j + 1
					continue
				if ENT.has(nm):
					out += ENT[nm]
					i = j + 1
					continue
		out += c
		i += 1
	return out

static func encode(s: String, attr := false) -> String:
	s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
	if attr:
		s = s.replace("\"", "&quot;")
	return s

## parse an HTML fragment into the children of p
func parse_into(p: El, src: String) -> void:
	var stack: Array = [p]
	var i := 0
	var n := src.length()
	while i < n:
		var lt := src.find("<", i)
		if lt < 0:
			_text(stack.back(), src.substr(i))
			break
		if lt > i:
			_text(stack.back(), src.substr(i, lt - i))
		i = lt
		if src.substr(i, 4) == "<!--":
			var e := src.find("-->", i + 4)
			i = n if e < 0 else e + 3
			continue
		if i + 1 < n and src[i + 1] == "/":
			var gt := src.find(">", i)
			if gt < 0:
				break
			var nm := src.substr(i + 2, gt - i - 2).strip_edges().to_lower()
			for k in range(stack.size() - 1, 0, -1):
				if stack[k].tag == nm:
					stack.resize(k)
					break
			i = gt + 1
			continue
		if i + 1 < n and src[i + 1] == "!":
			var gt2 := src.find(">", i)
			i = n if gt2 < 0 else gt2 + 1
			continue
		# a start tag
		var j := i + 1
		while j < n and not (src[j] in " \t\n\r/>"):
			j += 1
		var tag := src.substr(i + 1, j - i - 1).to_lower()
		if tag == "" or not (tag[0] >= "a" and tag[0] <= "z"):
			_text(stack.back(), "<")
			i += 1
			continue
		var el := El.new(self, tag)
		var self_close := false
		# attributes
		while j < n:
			while j < n and src[j] in " \t\n\r":
				j += 1
			if j >= n:
				break
			if src[j] == ">":
				j += 1
				break
			if src[j] == "/":
				self_close = true
				j += 1
				continue
			var a0 := j
			while j < n and not (src[j] in " \t\n\r=/>"):
				j += 1
			var an := src.substr(a0, j - a0).to_lower()
			while j < n and src[j] in " \t\n\r":
				j += 1
			var av := ""
			if j < n and src[j] == "=":
				j += 1
				while j < n and src[j] in " \t\n\r":
					j += 1
				if j < n and (src[j] == "\"" or src[j] == "'"):
					var q := src[j]
					var e2 := src.find(q, j + 1)
					if e2 < 0:
						e2 = n
					av = decode(src.substr(j + 1, e2 - j - 1))
					j = e2 + 1
				else:
					var v0 := j
					while j < n and not (src[j] in " \t\n\r>"):
						j += 1
					av = decode(src.substr(v0, j - v0))
			if an != "":
				el.attrs[an] = av
		i = j
		_append(stack.back(), el)
		if tag in RAW:
			var close := src.findn("</" + tag, i)
			if close < 0:
				close = n
			if close > i:
				var t := El.new(self, "#text")
				t.text = src.substr(i, close - i)
				_append(el, t)
			var gt3 := src.find(">", close)
			i = n if gt3 < 0 else gt3 + 1
			continue
		if not self_close and not (tag in VOID):
			stack.append(el)

func _text(p: El, s: String) -> void:
	if s == "":
		return
	var t := El.new(self, "#text")
	t.text = decode(s)
	_append(p, t)

func serialize(e: El, outer := false) -> String:
	if e.is_text():
		return e.text if (e.parent != null and e.parent.tag in RAW) else encode(e.text)
	var inner := ""
	for c in e.children:
		inner += serialize(c, true)
	if not outer:
		return inner
	var a := ""
	for k in e.attrs:
		a += " " + k + ("" if e.attrs[k] == "" and k in ["hidden", "disabled", "checked", "selected", "readonly"] else "=\"" + encode(str(e.attrs[k]), true) + "\"")
	if e.tag in VOID:
		return "<" + e.tag + a + ">"
	return "<" + e.tag + a + ">" + inner + "</" + e.tag + ">"

func set_html(e: El, src: String) -> void:
	for c in e.children:
		c.parent = null
	e.children.clear()
	parse_into(e, src)
	touch()

func frag(src: String) -> Array:
	var tmp := El.new(self, "#frag")
	parse_into(tmp, src)
	var out := tmp.children.duplicate()
	for c in out:
		c.parent = null
	return out

# ------------------------------------------------------------------ selectors
# a selector: [group] ; group: [[combinator, compound]] ; compound: {tag, id, cls:[], attr:[[n, op, v]], not:[compound], pseudo:[]}

var _sel_cache := {}

func parse_sel(s: String) -> Array:
	if _sel_cache.has(s):
		return _sel_cache[s]
	var groups := []
	for part in _split_top(s, ","):
		var seq := []
		var comb := " "
		var i := 0
		var p: String = part.strip_edges()
		var n := p.length()
		while i < n:
			var c := p[i]
			if c == " " or c == ">" or c == "+" or c == "~":
				if c != " ":
					comb = c
				elif comb == "":
					comb = " "
				i += 1
				continue
			var r := _compound(p, i)
			seq.append([comb if seq.size() else "", r[0]])
			comb = ""
			i = r[1]
		groups.append(seq)
	_sel_cache[s] = groups
	return groups

func _split_top(s: String, sep: String) -> Array:
	var out := []
	var depth := 0
	var cur := ""
	var q := ""
	for ch in s:
		if q != "":
			cur += ch
			if ch == q:
				q = ""
			continue
		if ch == "\"" or ch == "'":
			q = ch
		elif ch == "(" or ch == "[":
			depth += 1
		elif ch == ")" or ch == "]":
			depth -= 1
		if ch == sep and depth == 0:
			out.append(cur)
			cur = ""
		else:
			cur += ch
	out.append(cur)
	return out

func _compound(p: String, i: int) -> Array:
	var c := {"tag": "", "id": "", "cls": [], "attr": [], "not": [], "pseudo": []}
	var n := p.length()
	while i < n:
		var ch := p[i]
		if ch in " >+~,":
			break
		if ch == "#" or ch == ".":
			var j := i + 1
			while j < n and not (p[j] in " >+~,.#[:"):
				j += 1
			var v := p.substr(i + 1, j - i - 1)
			if ch == "#":
				c.id = v
			else:
				c.cls.append(v)
			i = j
		elif ch == "[":
			var j2 := p.find("]", i)
			if j2 < 0:
				j2 = n
			var body := p.substr(i + 1, j2 - i - 1)
			var ops := ["~=", "^=", "$=", "*=", "|=", "="]
			var done := false
			for op in ops:
				var k := body.find(op)
				if k > 0:
					var v2 := body.substr(k + op.length()).strip_edges()
					if v2.length() >= 2 and (v2[0] == "\"" or v2[0] == "'"):
						v2 = v2.substr(1, v2.length() - 2)
					c.attr.append([body.substr(0, k).strip_edges().to_lower(), op, v2])
					done = true
					break
			if not done:
				c.attr.append([body.strip_edges().to_lower(), "", ""])
			i = j2 + 1
		elif ch == ":":
			var j3 := i + 1
			while j3 < n and not (p[j3] in " >+~,.#[:("):
				j3 += 1
			var nm := p.substr(i + 1, j3 - i - 1)
			if j3 < n and p[j3] == "(":
				var depth := 1
				var k2 := j3 + 1
				while k2 < n and depth > 0:
					if p[k2] == "(":
						depth += 1
					elif p[k2] == ")":
						depth -= 1
					k2 += 1
				var arg := p.substr(j3 + 1, k2 - j3 - 2)
				if nm == "not":
					for g in _split_top(arg, ","):
						c.not.append(_compound(String(g).strip_edges(), 0)[0])
				else:
					c.pseudo.append([nm, arg])
				i = k2
			else:
				c.pseudo.append([nm, ""])
				i = j3
		elif ch == "*":
			i += 1
		else:
			var j4 := i
			while j4 < n and not (p[j4] in " >+~,.#[:"):
				j4 += 1
			c.tag = p.substr(i, j4 - i).to_lower()
			i = j4
	return [c, i]

func match_compound(e: El, c: Dictionary) -> bool:
	if e.is_text() or e.tag.begins_with("#"):
		return false
	if c.tag != "" and e.tag != c.tag:
		return false
	if c.id != "" and e.attrs.get("id", "") != c.id:
		return false
	if c.cls.size():
		var mine := String(e.attrs.get("class", "")).split(" ", false)
		for k in c.cls:
			if not mine.has(k):
				return false
	for a in c.attr:
		if not e.attrs.has(a[0]):
			return false
		var v := String(e.attrs[a[0]])
		match a[1]:
			"=":
				if v != a[2]:
					return false
			"~=":
				if not v.split(" ", false).has(a[2]):
					return false
			"^=":
				if not v.begins_with(a[2]):
					return false
			"$=":
				if not v.ends_with(a[2]):
					return false
			"*=":
				if v.find(a[2]) < 0:
					return false
			"|=":
				if v != a[2] and not v.begins_with(a[2] + "-"):
					return false
	for nc in c.not:
		if match_compound(e, nc):
			return false
	for ps in c.pseudo:
		match ps[0]:
			"disabled":
				if not e.attrs.has("disabled"):
					return false
			"checked":
				if not e.props.get("checked", e.attrs.has("checked")):
					return false
			"first-child":
				if e.parent == null or elements(e.parent).front() != e:
					return false
			"last-child":
				if e.parent == null or elements(e.parent).back() != e:
					return false
			"not-hidden", "visible":
				if e.attrs.has("hidden"):
					return false
	return true

func match_seq(e: El, seq: Array, k: int) -> bool:
	if not match_compound(e, seq[k][1]):
		return false
	if k == 0:
		return true
	var comb: String = seq[k][0]
	if comb == ">":
		return e.parent != null and match_seq(e.parent, seq, k - 1)
	if comb == "+" or comb == "~":
		if e.parent == null:
			return false
		var sib := elements(e.parent)
		var at := sib.find(e)
		if comb == "+":
			return at > 0 and match_seq(sib[at - 1], seq, k - 1)
		for j in range(at - 1, -1, -1):
			if match_seq(sib[j], seq, k - 1):
				return true
		return false
	var a := e.parent
	while a != null:
		if match_seq(a, seq, k - 1):
			return true
		a = a.parent
	return false

func matches(e: El, sel: String) -> bool:
	for g in parse_sel(sel):
		if g.size() and match_seq(e, g, g.size() - 1):
			return true
	return false

func query(root: El, sel: String, all: bool):
	var groups := parse_sel(sel)
	# fast path: '#id'
	if groups.size() == 1 and groups[0].size() == 1:
		var c: Dictionary = groups[0][0][1]
		if c.id != "" and c.tag == "" and c.cls.is_empty() and c.attr.is_empty() and c.not.is_empty() and c.pseudo.is_empty():
			var f := by_id(c.id, root)
			return ([f] if f else []) if all else f
	var out := []
	var st: Array = []
	for i in range(root.children.size() - 1, -1, -1):
		st.append(root.children[i])
	while st.size():
		var e: El = st.pop_back()
		if e.is_text():
			continue
		for g in groups:
			if g.size() and match_seq(e, g, g.size() - 1):
				if not all:
					return e
				out.append(e)
				break
		for i in range(e.children.size() - 1, -1, -1):
			st.append(e.children[i])
	return out if all else null

# ------------------------------------------------------------------ the element as the code sees it

func el_get(e: El, k: String):
	match k:
		"innerHTML":
			return serialize(e)
		"outerHTML":
			return serialize(e, true)
		"textContent", "innerText":
			return text_of(e)
		"nodeValue", "data":
			return e.text if e.is_text() else null
		"id":
			return e.attrs.get("id", "")
		"className":
			return e.attrs.get("class", "")
		"classList":
			if e._cl == null:
				e._cl = ClassList.new(e)
			return e._cl
		"dataset":
			if e._ds == null:
				e._ds = DataSet.new(e)
			return e._ds
		"style":
			if e.style == null:
				e.style = Style.new()
			return e.style
		"hidden":
			return e.attrs.has("hidden")
		"disabled":
			return e.attrs.has("disabled")
		"checked":
			return e.props.get("checked", e.attrs.has("checked"))
		"selected":
			return e.props.get("selected", e.attrs.has("selected"))
		"readOnly":
			return e.attrs.has("readonly")
		"value":
			if e.props.has("value"):
				return e.props.value
			if e.tag == "select":
				var opts = query(e, "option", true)
				for o in opts:
					if o.props.get("selected", o.attrs.has("selected")):
						return o.attrs.get("value", text_of(o))
				return opts[0].attrs.get("value", text_of(opts[0])) if opts.size() else ""
			if e.tag == "textarea":
				return text_of(e)
			return e.attrs.get("value", "")
		"selectedIndex":
			var opts2 = query(e, "option", true)
			var v = el_get(e, "value")
			for i in opts2.size():
				if opts2[i].attrs.get("value", text_of(opts2[i])) == v:
					return i
			return -1
		"options":
			return query(e, "option", true)
		"tagName", "nodeName":
			return "#text" if e.is_text() else e.tag.to_upper()
		"nodeType":
			return 3 if e.is_text() else 1
		"children":
			return elements(e)
		"childNodes":
			return e.children.duplicate()
		"childElementCount":
			return elements(e).size()
		"firstChild":
			return e.children[0] if e.children.size() else null
		"lastChild":
			return e.children.back() if e.children.size() else null
		"firstElementChild":
			var l := elements(e)
			return l[0] if l.size() else null
		"lastElementChild":
			var l2 := elements(e)
			return l2.back() if l2.size() else null
		"parentNode", "parentElement":
			return e.parent if e.parent != null and e.parent != doc else null
		"nextElementSibling", "previousElementSibling", "nextSibling", "previousSibling":
			if e.parent == null:
				return null
			var sib := e.parent.children if k.ends_with("Sibling") and not k.contains("Element") else elements(e.parent)
			var at := sib.find(e)
			var j := at + (1 if k.begins_with("next") else -1)
			return sib[j] if j >= 0 and j < sib.size() else null
		"isConnected":
			return connected(e)
		"ownerDocument":
			return I.G.get("document")
		"offsetWidth", "clientWidth", "scrollWidth":
			return 0 if e.attrs.has("hidden") else 320
		"offsetHeight", "clientHeight", "scrollHeight":
			return 0 if e.attrs.has("hidden") else 40
		"offsetTop", "offsetLeft", "scrollTop", "scrollLeft":
			return e.props.get(k, 0)
		"width", "height":
			if e.props.has(k):
				return e.props[k]
			return int(e.attrs.get(k, "300" if k == "width" else "150"))
		"src", "href", "title", "type", "name", "placeholder", "alt", "role":
			return e.attrs.get(k, "")
		"length":
			return null
	if e.props.has(k):
		return e.props[k]
	return null

func el_set(e: El, k: String, v) -> void:
	match k:
		"innerHTML":
			set_html(e, I.js_str(v) if v != null else "")
			return
		"outerHTML":
			if e.parent:
				var p := e.parent
				var at := p.children.find(e)
				var nodes := frag(I.js_str(v))
				p.children.remove_at(at)
				e.parent = null
				for c in nodes:
					c.parent = p
					p.children.insert(at, c)
					at += 1
				touch()
			return
		"textContent", "innerText":
			for c in e.children:
				c.parent = null
			e.children.clear()
			var s: String = I.js_str(v) if v != null else ""
			if s != "":
				var t := El.new(self, "#text")
				t.text = s
				_append(e, t)
			touch()
			return
		"nodeValue", "data":
			e.text = I.js_str(v)
			touch()
			return
		"id":
			e.attrs["id"] = I.js_str(v)
		"className":
			e.attrs["class"] = I.js_str(v)
		"hidden", "disabled", "readOnly":
			var an := k.to_lower()
			if I.truthy(v):
				e.attrs[an] = ""
			else:
				e.attrs.erase(an)
		"checked", "selected":
			e.props[k] = I.truthy(v)
		"value":
			e.props["value"] = I.js_str(v) if v != null else ""
			if e.tag == "select":
				for o in query(e, "option", true):
					o.props["selected"] = o.attrs.get("value", text_of(o)) == e.props.value
		"src", "href", "title", "type", "name", "placeholder", "alt", "role":
			e.attrs[k] = I.js_str(v)
		"style":
			pass
		_:
			e.props[k] = v
			if not k.begins_with("on"):
				return
	touch()

func el_call(e: El, k: String, args: Array):
	var a0 = args[0] if args.size() else null
	match k:
		"querySelector":
			return query(e, I.js_str(a0), false)
		"querySelectorAll":
			return query(e, I.js_str(a0), true)
		"getElementsByClassName":
			return query(e, "." + I.js_str(a0), true)
		"getElementsByTagName":
			return query(e, I.js_str(a0), true)
		"closest":
			var s: String = I.js_str(a0)
			var x := e
			while x != null and x != doc:
				if not x.is_text() and matches(x, s):
					return x
				x = x.parent
			return null
		"matches":
			return matches(e, I.js_str(a0))
		"contains":
			var x2 = a0
			while x2 != null:
				if x2 == e:
					return true
				x2 = x2.parent
			return false
		"appendChild", "append":
			for a in args:
				if a is El:
					_append(e, a)
				elif a != null:
					_text(e, I.js_str(a))
			touch()
			return a0
		"prepend":
			for idx in range(args.size() - 1, -1, -1):
				var a = args[idx]
				var node: El = a if a is El else null
				if node == null:
					node = El.new(self, "#text")
					node.text = I.js_str(a)
				if node.parent:
					node.parent.children.erase(node)
				node.parent = e
				e.children.insert(0, node)
			touch()
			return null
		"insertBefore":
			var node2: El = a0
			var ref = args[1] if args.size() > 1 else null
			if node2.parent:
				node2.parent.children.erase(node2)
			node2.parent = e
			var at := e.children.find(ref) if ref != null else -1
			if at < 0:
				e.children.append(node2)
			else:
				e.children.insert(at, node2)
			touch()
			return node2
		"removeChild":
			if a0 is El:
				detach(a0)
			return a0
		"remove":
			detach(e)
			return null
		"replaceWith":
			if e.parent:
				var p := e.parent
				var at2 := p.children.find(e)
				p.children.remove_at(at2)
				e.parent = null
				for a in args:
					var nd: El = a if a is El else null
					if nd == null:
						nd = El.new(self, "#text")
						nd.text = I.js_str(a)
					if nd.parent:
						nd.parent.children.erase(nd)
					nd.parent = p
					p.children.insert(at2, nd)
					at2 += 1
				touch()
			return null
		"replaceChildren":
			for c in e.children:
				c.parent = null
			e.children.clear()
			for a in args:
				if a is El:
					_append(e, a)
			touch()
			return null
		"insertAdjacentHTML", "insertAdjacentElement", "insertAdjacentText":
			var pos: String = I.js_str(a0).to_lower()
			var nodes: Array
			if k == "insertAdjacentElement":
				nodes = [args[1]]
			elif k == "insertAdjacentText":
				var tn := El.new(self, "#text")
				tn.text = I.js_str(args[1])
				nodes = [tn]
			else:
				nodes = frag(I.js_str(args[1]))
			for nd in nodes:
				if nd.parent:
					nd.parent.children.erase(nd)
			match pos:
				"beforeend":
					for nd in nodes:
						nd.parent = e
						e.children.append(nd)
				"afterbegin":
					for idx in range(nodes.size() - 1, -1, -1):
						nodes[idx].parent = e
						e.children.insert(0, nodes[idx])
				"beforebegin", "afterend":
					if e.parent:
						var p2 := e.parent
						var at3 := p2.children.find(e) + (1 if pos == "afterend" else 0)
						for nd in nodes:
							nd.parent = p2
							p2.children.insert(at3, nd)
							at3 += 1
			touch()
			return nodes[0] if nodes.size() else null
		"setAttribute":
			e.attrs[I.js_str(a0).to_lower()] = I.js_str(args[1]) if args.size() > 1 else ""
			touch()
			return null
		"getAttribute":
			var an: String = I.js_str(a0).to_lower()
			return e.attrs[an] if e.attrs.has(an) else null
		"hasAttribute":
			return e.attrs.has(I.js_str(a0).to_lower())
		"removeAttribute":
			e.attrs.erase(I.js_str(a0).to_lower())
			touch()
			return null
		"toggleAttribute":
			var an2: String = I.js_str(a0).to_lower()
			var on: bool = not e.attrs.has(an2) if args.size() < 2 else I.truthy(args[1])
			if on:
				e.attrs[an2] = ""
			else:
				e.attrs.erase(an2)
			touch()
			return on
		"addEventListener":
			var ty: String = I.js_str(a0)
			if not e.listeners.has(ty):
				e.listeners[ty] = []
			if not e.listeners[ty].has(args[1]):
				e.listeners[ty].append(args[1])
			return null
		"removeEventListener":
			var ty2: String = I.js_str(a0)
			if e.listeners.has(ty2):
				e.listeners[ty2].erase(args[1])
			return null
		"dispatchEvent":
			if a0 is Dictionary:
				fire(e, I.js_str(a0.get("type", "")), a0)
			return true
		"click":
			click(e)
			return null
		"focus":
			active = e
			return null
		"blur":
			if active == e:
				active = null
			return null
		"getBoundingClientRect":
			return {"left": 0, "top": 0, "right": 320, "bottom": 40, "width": 320, "height": 40, "x": 0, "y": 0}
		"getContext":
			return JSInterp.Stub.new("ctx")
		"cloneNode":
			var c := frag(serialize(e, true))
			return c[0] if c.size() else null
		"hasChildNodes":
			return e.children.size() > 0
		"select", "scrollIntoView", "scrollTo", "scrollBy", "setPointerCapture", "releasePointerCapture", "requestFullscreen", "showModal", "close", "play", "pause", "load", "reset", "submit", "setSelectionRange":
			return null
		"animate", "getAnimations":
			return JSInterp.Stub.new("anim")
		"toString":
			return "[object HTMLElement]"
	var f = e.props.get(k)
	if f != null:
		return I.call_fn(f, e, args)
	I.warn("element method: " + k)
	return null

# ------------------------------------------------------------------ events

func make_event(type: String, target: El, extra := {}) -> Dictionary:
	var ev := {"type": type, "target": target, "currentTarget": target, "_stop": false, "defaultPrevented": false,
		"key": "", "code": "", "button": 0, "clientX": 0, "clientY": 0, "shiftKey": false, "ctrlKey": false, "altKey": false, "metaKey": false, "detail": 1, "isTrusted": true}
	for k in extra:
		ev[k] = extra[k]
	ev["stopPropagation"] = func(t, _a): t["_stop"] = true
	ev["stopImmediatePropagation"] = func(t, _a): t["_stop"] = true
	ev["preventDefault"] = func(t, _a): t["defaultPrevented"] = true
	return ev

## bubble an event from e up to the document, calling on<type> and listeners on the way
func fire(e: El, type: String, ev: Dictionary) -> void:
	var x := e
	while x != null:
		ev["currentTarget"] = x
		var h = x.props.get("on" + type)
		if h != null:
			I.call_value(h, x, [ev])
			if ev._stop:
				return
		if x.listeners.has(type):
			for f in x.listeners[type].duplicate():
				I.call_value(f, x, [ev])
			if ev._stop:
				return
		x = x.parent
	var dobj = I.G.get("document")
	var dl: Dictionary = I.G.get("__docListeners", {}) if I.G.get("__docListeners") is Dictionary else {}
	if dl.has(type):
		for f in dl[type].duplicate():
			I.call_value(f, dobj, [ev])
	var wl: Dictionary = I.G.get("__winListeners", {}) if I.G.get("__winListeners") is Dictionary else {}
	if wl.has(type):
		for f in wl[type].duplicate():
			I.call_value(f, I.G, [ev])

func click(e: El) -> void:
	if e.attrs.has("disabled"):
		return
	if e.tag == "input" and (e.attrs.get("type", "") == "checkbox" or e.attrs.get("type", "") == "radio"):
		e.props["checked"] = not el_get(e, "checked") if e.attrs.get("type", "") == "checkbox" else true
		fire(e, "change", make_event("change", e))
		fire(e, "input", make_event("input", e))
	fire(e, "click", make_event("click", e))
	touch()

func input(e: El, value: String) -> void:
	e.props["value"] = value
	fire(e, "input", make_event("input", e))
	fire(e, "change", make_event("change", e))
	touch()

## a key the player pressed, sent to whatever listens on the document (the original game's keyboard handling)
func key(k: String, code: String, shift := false) -> bool:
	var ev := make_event("keydown", active if active != null else body, {"key": k, "code": code, "shiftKey": shift})
	fire(ev.target, "keydown", ev)
	return ev.defaultPrevented

# ------------------------------------------------------------------ the document object

class Doc:
	var dom
	var listeners := {}
	func _init(d) -> void:
		dom = d
	func js_get(k: String):
		match k:
			"body":
				return dom.body
			"documentElement", "scrollingElement":
				return dom.html
			"head":
				return dom.head
			"activeElement":
				return dom.active if dom.active != null else dom.body
			"readyState":
				return "complete"
			"hidden":
				return false
			"visibilityState":
				return "visible"
			"fonts":
				return JSInterp.Stub.new("fonts")
			"title", "cookie", "referrer":
				return ""
			"fullscreenElement", "webkitFullscreenElement":
				return null
			"fullscreenEnabled", "webkitFullscreenEnabled":
				return false
		return null
	func js_set(_k: String, _v) -> void:
		pass
	func js_call(k: String, args: Array):
		var a0 = args[0] if args.size() else null
		match k:
			"querySelector":
				return dom.query(dom.doc, dom.I.js_str(a0), false)
			"querySelectorAll":
				return dom.query(dom.doc, dom.I.js_str(a0), true)
			"getElementById":
				return dom.by_id(dom.I.js_str(a0))
			"getElementsByClassName":
				return dom.query(dom.doc, "." + dom.I.js_str(a0), true)
			"getElementsByTagName":
				return dom.query(dom.doc, dom.I.js_str(a0), true)
			"createElement", "createElementNS":
				return dom.make(dom.I.js_str(args.back() if k == "createElementNS" else a0))
			"createTextNode":
				var t = dom.make("#text")
				t.text = dom.I.js_str(a0)
				return t
			"createDocumentFragment":
				return dom.make("#frag")
			"addEventListener":
				var ty: String = str(a0)
				var dl: Dictionary = dom.I.G.get("__docListeners", {})
				if not dl.has(ty):
					dl[ty] = []
				dl[ty].append(args[1])
				dom.I.G["__docListeners"] = dl
				return null
			"removeEventListener":
				var dl2: Dictionary = dom.I.G.get("__docListeners", {})
				if dl2.has(str(a0)):
					dl2[str(a0)].erase(args[1])
				return null
			"elementFromPoint":
				return null
			"execCommand", "hasFocus":
				return false
		return null
