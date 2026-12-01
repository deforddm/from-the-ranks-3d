class_name Checks
extends RefCounted
## Skill checks, as From the Ranks rolls them (src/016_skill_checks.js). A check names a stat and a DC;
## the player picks who handles it; every bonus has a name. A roll lands in one of six places: a natural
## 20, clean (made it by 5 or more), made it, "yes, but" (missed by 1 or 2: it goes through, at a cost),
## failed, a natural 1.

const STATN := {"might": "Might", "wits": "Wits", "guile": "Guile"}
const TIERW := {"crit": "a natural 20", "clean": "clean", "ok": "success", "near": "yes, but…", "fail": "failure", "fumble": "a natural 1"}
const TRICKS := {"fold": {"name": "Tattersail's Fold", "fx": "Once a chapter, when Tuft turns the chapter's card, draw again and keep either."}}

static func checkers(c: Dictionary) -> Array:
	var chk: Array = c["check"]
	if chk.size() > 2 and str(chk[2]) != "":
		var only := str(chk[2])
		return [only if Game.in_squad(only) else "sgt"]
	var out: Array = []
	for id in Game.S["squad"]:
		out.append(id)
	return out if out.size() > 0 else ["sgt"]

static func edges_for(c: Dictionary, id: String) -> Array:
	var out: Array = []
	var loy := int(Game.S["loy"].get(id, 0))
	if id != "sgt" and loy >= 2:
		out.append(["%s trusts you" % Game.name_of(id), 1])
	if id != "sgt" and loy <= -2:
		out.append(["%s is sore at you" % Game.name_of(id), -1])
	if Game.S["rattled"].get(id, 0):
		out.append(["rattled", -1])
	if str(Game.S.get("card", "")) == "oponn":
		out.append(["Oponn", 1])
	if c.has("edges"):
		var es = (c["edges"] as Callable).call(id)
		for e in es:
			if e is Array and e.size() >= 2 and int(e[1]) != 0:
				out.append([str(e[0]), int(e[1])])
	return out

static func sum_edges(es: Array) -> int:
	var n := 0
	for e in es:
		n += int(e[1])
	return n

static func mod_for(c: Dictionary, id: String) -> int:
	return Game.stat(id, str(c["check"][0])) + sum_edges(edges_for(c, id))

static func dc_of(c: Dictionary) -> int:
	return int(c["check"][1]) + int(Game.diff()["dc"])

static func odds_of(c: Dictionary, id: String) -> int:
	var dc := dc_of(c)
	var m := mod_for(c, id)
	var n := 0
	for r in range(1, 21):
		if r == 20 or (r != 1 and r + m >= dc):
			n += 1
	return int(round(n / 20.0 * 100.0))

static func odds_word(p: int) -> String:
	if p >= 85:
		return "near certain"
	if p >= 65:
		return "likely"
	if p >= 45:
		return "even odds"
	if p >= 25:
		return "long odds"
	return "a prayer"

static func best(c: Dictionary) -> String:
	var ids := checkers(c)
	var b: String = ids[0]
	for id in ids:
		if mod_for(c, id) > mod_for(c, b):
			b = id
	return b

## one roll: spends a rattle. Returns everything the dice panel needs to show it.
static func roll(c: Dictionary, id: String) -> Dictionary:
	var st := str(c["check"][0])
	var dc := dc_of(c)
	var edges := edges_for(c, id)
	var base := Game.stat(id, st)
	var mod := base + sum_edges(edges)
	Game.S["rattled"].erase(id)
	var nat := randi_range(1, 20)
	if Game.selftest and Game.autoplay:
		nat = 12
	var tot := nat + mod
	var margin := tot - dc
	var ok := nat == 20 or (nat != 1 and tot >= dc)
	var near_ok: bool = not c.has("trick") and c.get("near_ok", true)
	var tier := ""
	if nat == 20:
		tier = "crit"
	elif nat == 1:
		tier = "fumble"
	elif ok:
		tier = "clean" if margin >= 5 else "ok"
	else:
		tier = "near" if margin >= -2 and near_ok else "fail"
	return {"who": id, "stat": st, "label": STATN.get(st, st), "dc": dc, "base": base, "edges": edges, "mod": mod,
		"nat": nat, "tot": tot, "margin": margin, "ok": ok, "tier": tier, "pass": ok or tier == "near", "trick": c.get("trick", "")}

## what the dice mean once they stop: xp for clean work, the cost of a "yes, but", a rattle for a natural 1, a trick for a hard one
static func settle(r: Dictionary, c: Dictionary) -> void:
	Game.last_roll = {"who": r["who"], "stat": r["stat"], "tier": r["tier"], "ok": r["ok"], "pass": r["pass"], "margin": r["margin"], "nat": r["nat"]}
	var nm := Game.name_of(str(r["who"]))
	match str(r["tier"]):
		"crit":
			Game.gain_xp(20)
			Game.note("A natural 20 for %s. Oponn smiles, for now. +20 xp." % nm, "good")
			_extra(c.get("crit", c.get("clean", {})), "good")
		"clean":
			Game.gain_xp(10)
			Game.note("Clean work from %s. +10 xp." % nm, "good")
			_extra(c.get("clean", {}), "good")
		"near":
			if c.has("near"):
				_extra(c["near"], "bad")
			elif r["stat"] == "might":
				Game.S["bruised"] = Game.S.get("bruised", {})
				Game.S["bruised"][r["who"]] = int(Game.S["bruised"].get(r["who"], 0)) + 3
				Game.note("Yes, but %s pays for it in skin: 3 health down at the start of the next fight." % nm, "bad")
			else:
				Game.S["rattled"][r["who"]] = 1
				Game.note("Yes, but it takes it out of %s: rattled, −1 on their next check." % nm, "bad")
		"fumble":
			Game.S["rattled"][r["who"]] = 1
			Game.note("A natural 1. %s is rattled: −1 on their next check." % nm, "bad")
			_extra(c.get("fumble", {}), "bad")
	if r["ok"] and str(r.get("trick", "")) != "":
		Game.S["tricks"][r["trick"]] = r["who"]
		Game.note("✦ %s learns %s." % [nm, TRICKS[r["trick"]]["name"]], "good")
	Game.save()

static func _extra(x: Dictionary, kind: String) -> void:
	if x.is_empty():
		return
	if x.has("fx"):
		(x["fx"] as Callable).call()
	if x.has("t"):
		var t = x["t"]
		Game.note(str((t as Callable).call()) if t is Callable else str(t), kind)
