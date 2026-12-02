extends SceneTree
## renders one board with a decor: FTR_DECOR, FTR_ROWS (rows joined by |), FTR_OUT
var w: TileWorld
var n := 0
func _init() -> void:
	w = TileWorld.new(StoryHost.new())
	root.add_child(w)
	var rows: Array = OS.get_environment("FTR_ROWS").split("|")
	w.low = OS.get_environment("FTR_LOW") != ""
	w.dock = OS.get_environment("FTR_DOCK") != ""
	w.build(rows, OS.get_environment("FTR_DECOR"), "t")
	w.cam.make_current()
func _process(_d: float) -> bool:
	n += 1
	if n == 30:
		w.set_process(false)
		var z := float(OS.get_environment("FTR_CAMZ")) if OS.get_environment("FTR_CAMZ") != "" else 14.0
		w.cam.position = Vector3(0, z, z * 0.9)
		w.cam.look_at(Vector3(0, 0, 0))
	if n == 40:
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("FTR_OUT"))
		quit()
	return false
