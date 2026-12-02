class_name Looks
extends RefCounted
## How each of Book One's people looks in 3D: the squad from the prologue's own kits, everyone else from the
## original game's figure drawings (018b's specs), read through the story host and turned into a figure kit.

static var _cache := {}

static func col(v, fallback: Color) -> Color:
	if v is String and v != "":
		var s: String = v
		if s.begins_with("rgba") or s.begins_with("rgb"):
			var nums := s.substr(s.find("(") + 1).trim_suffix(")").split(",")
			if nums.size() >= 3:
				return Color(float(nums[0]) / 255.0, float(nums[1]) / 255.0, float(nums[2]) / 255.0)
			return fallback
		if Color.html_is_valid(s):
			return Color.html(s)
	return fallback

static func _item(v) -> String:
	var k := ""
	if v is Array and v.size():
		k = str(v[0])
	elif v is String:
		k = v
	match k:
		"sword", "rapier", "long":
			return "sword"
		"knife":
			return "knife"
		"halberd", "spear":
			return "spear"
		"club", "mace":
			return "club"
		"xbow":
			return "crossbow"
		"bow":
			return "crossbow"
		"staff":
			return "staff"
		"ledger":
			return "ledger"
	return "none"

static func kit(st: StoryHost, kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var k := {}
	if DB.TPL.has(kind) and DB.TPL[kind].has("kit"):
		k = DB.TPL[kind]["kit"].duplicate()
	elif DB.FOES.has(kind) and DB.FOES[kind].has("kit") and kind != "assassin":
		k = DB.FOES[kind]["kit"].duplicate()
	else:
		var s = st.plain(st.run("__figSpec", [kind])) if st != null else null
		if s is Dictionary:
			k = from_spec(s)
		else:
			k = _guess(kind)
	_cache[kind] = k
	return k

static func from_spec(s: Dictionary) -> Dictionary:
	var top = s.get("top", ["#5a4632", "#33251a"])
	var cloth := col(top[0] if top is Array and top.size() else "", Color("#5a4632"))
	var k := {
		"skin": col(s.get("sk"), Color("#b08c76")),
		"cloth": cloth,
		"armour": col(top[1] if top is Array and top.size() > 1 else "", cloth.darkened(0.4)).lerp(cloth, 0.35),
		"trim": col(s.get("trim", s.get("belt", s.get("sash"))), cloth.lightened(0.25)),
		"robe": bool(s.get("robe", false)) or (s.get("gown") != null and float(s.get("gown") if s.get("gown") is float or s.get("gown") is int else 0) > 0),
		"build": 1.0,
	}
	if bool(s.get("mail", false)):
		k["armour"] = Color("#77746c")
	var sc = s.get("sc")
	if sc is Array and sc.size() >= 2:
		k["build"] = clampf((float(sc[0]) + float(sc[1])) / 2.0, 0.75, 1.4)
	var hair = s.get("hair")
	if hair is Array and hair.size() >= 2:
		k["hair"] = col(hair[1], Color("#3a2a1e"))
		if str(hair[0]) == "long":
			k["long_hair"] = true
		if str(hair[0]) == "bald":
			k["hair"] = k["skin"].darkened(0.08)
	elif s.get("hairB") is String:
		k["hair"] = col(s.get("hairB"), Color("#3a2a1e"))
	if s.get("beard") is String:
		k["beard"] = true
	var helm = s.get("helm")
	if helm is Array and helm.size():
		k["helm"] = "full" if str(helm[0]) in ["nasal", "cheek", "full"] else "cap"
	elif s.get("hood") is String:
		k["helm"] = "hood"
		k["cloth"] = col(s.get("hood"), cloth) if not k["robe"] else cloth
	if s.get("cloak") is String:
		k["cloak"] = true
		k["cloak_col"] = col(s.get("cloak"), cloth.darkened(0.3))
	var fr = s.get("fr")
	if fr is Dictionary:
		k["weapon"] = _item(fr.get("item"))
	var bk = s.get("bk")
	if bk is Dictionary:
		var it = bk.get("item")
		if it is Array and it.size() and str(it[0]) == "round":
			k["shield"] = true
	if s.get("hip") is Array or s.get("slung") is Array:
		k["satchel"] = true
	return k

static func _guess(kind: String) -> Dictionary:
	# the few without a drawing of their own: a plain soldier, coloured from the name so they differ
	var h := hash(kind)
	var hue := float(h % 360) / 360.0
	var k := {"skin": Color.from_hsv(0.07, 0.3 + float(h % 20) / 100.0, 0.55 + float(h % 30) / 100.0),
		"cloth": Color.from_hsv(hue, 0.25, 0.32), "trim": Color.from_hsv(hue, 0.35, 0.6), "hair": Color("#2e241c"), "helm": "cap", "weapon": "sword", "build": 1.0}
	if kind.contains("bow"):
		k["weapon"] = "crossbow"
	elif kind.contains("mage") or kind.contains("crone"):
		k["weapon"] = "staff"
		k["robe"] = true
		k["helm"] = "hood"
	elif kind.contains("knife") or kind.contains("cutpurse"):
		k["weapon"] = "knife"
		k["helm"] = "hood"
	elif kind.contains("soldier") or kind.contains("guard"):
		k["weapon"] = "spear"
		k["helm"] = "full"
	elif kind.contains("rider") or kind.contains("rhivi"):
		k["weapon"] = "spear"
		k["helm"] = "none"
	return k

## what sort of figure a kind is: a person, a shade, a hound, the Stonebound
static func body(kind: String) -> String:
	if kind in ["shade", "warrenspawn", "rime"]:
		return "shade"
	if kind in ["stone", "ward"]:
		return "stone"
	if kind.begins_with("hound"):
		return "hound"
	return "person"
