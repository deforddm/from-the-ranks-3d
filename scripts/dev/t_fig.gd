extends SceneTree
func _init() -> void:
	var st := StoryHost.new()
	for k in ["tat", "guard", "wight", "reveller", "nope"]:
		print(k, " ", JSON.stringify(st.plain(st.run("__figSpec", [k]))))
	print(st.I.warns.keys())
	quit()
