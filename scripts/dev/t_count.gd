extends SceneTree
## counts the mesh nodes a board builds: FTR_DECOR, FTR_ROWS, FTR_LOW
func _init() -> void:
	var w := TileWorld.new(StoryHost.new())
	root.add_child(w)
	w.low = OS.get_environment("FTR_LOW") != ""
	w.build(OS.get_environment("FTR_ROWS").split("|"), OS.get_environment("FTR_DECOR"), "t")
	var c := [0, 0, 0]
	var by := {}
	var stack: Array = [w]
	while stack.size():
		var nd: Node = stack.pop_back()
		if nd is MultiMeshInstance3D: c[1] += 1
		elif nd is MeshInstance3D:
			c[0] += 1
			var mk := "?"
			for k in w._mats:
				if w._mats[k] == (nd as MeshInstance3D).material_override: mk = k
			if mk == "?":
				var mo = (nd as MeshInstance3D).material_override
				var col := ""
				if mo is StandardMaterial3D: col = (mo as StandardMaterial3D).albedo_color.to_html(false) + ("E" if (mo as StandardMaterial3D).emission_enabled else "")
				elif mo == null: col = "null"
				mk = "?" + (nd as MeshInstance3D).mesh.get_class() + ":" + col
			by[mk] = by.get(mk, 0) + 1
		if nd is Light3D:
			c[2] += 1
			if (nd as Light3D).shadow_enabled: by["SHADOWLIGHT " + nd.get_class()] = by.get("SHADOWLIGHT " + nd.get_class(), 0) + 1
		stack.append_array(nd.get_children())
	print("COUNT %s meshes=%d multimesh=%d lights=%d" % [OS.get_environment("FTR_DECOR"), c[0], c[1], c[2]])
	var ks := by.keys()
	ks.sort_custom(func(a, b): return by[a] > by[b])
	for k in ks.slice(0, 14): print("  ", k, " ", by[k])
	quit(0)
