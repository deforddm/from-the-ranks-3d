class_name AutoPlay
extends RefCounted
## Plays the story on its own: picks choices, walks to whoever is waiting, fights with the squad's own AI.
## The headless self-test and the windowed photo run both use it.

var st: StoryHost
var seen := {}
var rng := RandomNumberGenerator.new()

func _init(story: StoryHost, seed_ := 7) -> void:
	st = story
	rng.seed = seed_

func _buttons(root) -> Array:
	if root == null:
		return []
	var out := []
	for e in st.dom.query(root, "button, [data-way], .choice, [data-who], [data-k]", true):
		if not e.attrs.has("disabled") and not _hidden(e):
			out.append(e)
	return out

func _hidden(e) -> bool:
	while e != null:
		if e.attrs.has("hidden"):
			return true
		e = e.parent
	return false

func act(v: String) -> String:
	for ov in ["#cardfx", "#mg", "#chars", "#modal", "#settings"]:
		if st.shown(ov):
			var bs := _buttons(st.el(ov))
			var pick = null
			# the Deck: always take a draw that's offered (Tattersail's Fold included)
			for b in bs:
				if _is_draw(st.dom.text_of(b)):
					pick = b
					break
			for b in bs:
				if pick != null:
					break
				var t: String = st.dom.text_of(b).to_lower()
				if b.attrs.get("class", "").contains("primary") or t.contains("continue") or t.contains("close") or t.contains("done") or t.contains("go on"):
					pick = b
					break
			if pick == null and bs.size():
				pick = bs[rng.randi() % bs.size()]
			if pick == null:
				st.click(st.el(ov))
				return "overlay-click:" + ov
			st.click(pick)
			return "overlay:" + ov + ":" + st.dom.text_of(pick).strip_edges().left(30)
	if st.shown("#sheet"):
		var sh = st.el("#sheet")
		var d = st.el("#dice")
		if d != null:
			var stand = st.el("#dStand")
			st.click(stand if stand != null else d)
			return "dice"
		var bs2 := _buttons(sh)
		var ch := []
		for b in bs2:
			if b.attrs.get("class", "").contains("choice") or b.attrs.has("data-who"):
				ch.append(b)
		if ch.is_empty():
			ch = bs2
		if ch.is_empty():
			st.click(sh)
			return "sheet-click"
		# Leaning forward: a choice that backs out ("Not yet.", "Leave him.") is taken only now and then when
		# something else is on offer, so a watched run keeps moving instead of pacing at the same door.
		var fwd := []
		for b in ch:
			var tl: String = st.dom.text_of(b).strip_edges().to_lower()
			if not (tl.begins_with("not yet") or tl.begins_with("leave")):
				fwd.append(b)
		if fwd.size() and fwd.size() < ch.size() and rng.randf() < 0.9:
			ch = fwd
		# never turn down a recruit, and keep the squad together when there's another way
		var join := []
		var prep := []
		var keep := []
		for b in ch:
			var tag := str(st.run("__choiceTag", [b.attrs.get("data-i", "-1")])) if b.attrs.has("data-i") else ""
			if tag == "join":
				join.append(b)
			elif tag == "prep":
				prep.append(b)
				keep.append(b)
			elif tag != "lose":
				keep.append(b)
		var draws := []
		for b in ch:
			if _is_draw(st.dom.text_of(b)):
				draws.append(b)
		if draws.size():
			# always let the Deck be drawn
			ch = draws
		elif join.size():
			ch = join
		elif prep.size():
			ch = prep
		elif keep.size() and keep.size() < ch.size():
			ch = keep
		var b2 = ch[rng.randi() % ch.size()]
		st.click(b2)
		return "choose:" + st.dom.text_of(b2).strip_edges().left(40)
	if v == "explore":
		return "explore:" + str(st.run("__autoExplore", [seen]))
	if v == "battle":
		var r = st.run("__autoBattle")
		return "battle:" + str(r) if r else "battle-wait"
	var bs3 := _buttons(st.el("#app"))
	var pick2 = null
	for b in bs3:
		if b.attrs.get("class", "").contains("primary"):
			pick2 = b
			break
	if pick2 == null:
		for b in bs3:
			var id: String = b.attrs.get("id", "")
			if not (id in ["bSquad", "bTitle", "bSet", "bFull", "bSq", "bMap", "bRoster"]):
				pick2 = b
				break
	if pick2 != null:
		st.click(pick2)
		return "chapter-btn:" + st.dom.text_of(pick2).strip_edges().left(30)
	return "nothing"

## a choice that draws from the Deck of Dragons ("Let her draw.", "Draw again"), not one that refuses it
func _is_draw(txt: String) -> bool:
	var t := txt.strip_edges().to_lower()
	if not t.contains("draw"):
		return false
	for no in ["don't", "do not", "not now", "no draw", "won't", "refuse", "put it away", "not today"]:
		if t.contains(no):
			return false
	return true
