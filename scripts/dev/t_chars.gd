extends SceneTree
## opens the squad sheet and each of its tabs, and prints what shows
func _init() -> void:
	var st := StoryHost.new()
	st.run("__newGame", ["Hask", "soldier"])
	st.tick(500)
	st.run("openChars", [0])
	st.tick(200)
	var c = st.el("#chars")
	var txt := str(st.dom.text_of(c)) if c != null else "<none>"
	print("CHARS hidden=", c.attrs.has("hidden") if c != null else true, " len=", txt.length(), " :: ", txt.substr(0, 160).replace("\n", " "))
	for tab in st.dom.query(c, ".tab", true):
		print("TAB ", st.dom.text_of(tab), " data-t=", tab.attrs.get("data-t", ""))
	for t in ["pack", "journal", "deeds"]:
		st.run("openModal", [t])
		st.tick(200)
		var m = st.el("#modal")
		print("MODAL ", t, " hidden=", m.attrs.has("hidden"), " len=", str(st.dom.text_of(m)).length())
		st.run("closeModal")
	quit()
