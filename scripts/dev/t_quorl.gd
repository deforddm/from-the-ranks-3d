extends SceneTree
var w: TileWorld
var n := 0
func _init() -> void:
	w = TileWorld.new(StoryHost.new())
	root.add_child(w)
	var rows: Array = []
	for y in 12:
		rows.append(".".repeat(16))
	w.build(rows, "quorl_hill", "t")
	w.cam.make_current()
func _process(_d: float) -> bool:
	n += 1
	if n == 30:
		w.set_process(false)
		w.cam.position = Vector3(0, 26, 26)
		w.cam.look_at(Vector3(0, 0, -6))
	if n == 40:
		root.get_viewport().get_texture().get_image().save_png("/tmp/quorl.png")
		quit()
	return false
