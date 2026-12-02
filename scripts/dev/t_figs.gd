extends SceneTree
## renders a line of figures on a plain board: FTR_KINDS (comma list), FTR_OUT, FTR_DECOR
var w: TileWorld
var n := 0
func _init() -> void:
	w = TileWorld.new(StoryHost.new())
	root.add_child(w)
	var rows := ["##########", "#........#", "#........#", "#........#", "#........#", "##########"]
	w.low = true
	w.build(rows, OS.get_environment("FTR_DECOR") if OS.get_environment("FTR_DECOR") != "" else "plain", "f")
	w.cam.make_current()
	var kinds: Array = OS.get_environment("FTR_KINDS").split(",")
	for i in kinds.size():
		var at := w.tile_pos(1 + i, 3)
		w.add_fig("k%d" % i, kinds[i], kinds[i], at)
func _process(_d: float) -> bool:
	n += 1
	if n == 2:
		w.get_viewport().find_world_3d().environment = w.env
	if n == 30:
		w.set_process(false)
		var cp := OS.get_environment("FTR_CAMPOS").split(",")
		var lk := OS.get_environment("FTR_LOOK").split(",")
		w.cam.position = Vector3(float(cp[0]), float(cp[1]), float(cp[2]))
		w.cam.look_at(Vector3(float(lk[0]), float(lk[1]), float(lk[2])))
	if n == 60:
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("FTR_OUT"))
		quit()
	return false
