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
	w.build(rows, OS.get_environment("FTR_DECOR"), OS.get_environment("FTR_SEED") if OS.get_environment("FTR_SEED") != "" else "t")
	w.cam.make_current()
	if OS.get_environment("FTR_NOSH") != "":
		w.sun.shadow_enabled = false
	if OS.get_environment("FTR_LAMP") != "":
		var at := OS.get_environment("FTR_LAMP").split(",")
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.72, 0.42)
		lamp.light_energy = 1.8
		lamp.omni_range = 9.0
		lamp.shadow_enabled = true
		lamp.position = w.tile_pos(int(at[0]), int(at[1])) + Vector3(0.4, 2.4, 0.6)
		w.add_child(lamp)
	if OS.get_environment("FTR_FILL") != "":
		var fill := OmniLight3D.new()
		var tun := OS.get_environment("FTR_DECOR") == "tunnel"
		fill.light_color = Color(1.0, 0.82, 0.6) if tun else Color(0.75, 0.82, 1.0)
		fill.light_energy = 1.6 if tun else 1.0
		fill.omni_range = maxf(w.W, w.H) * TileWorld.T * 0.95 + 6.0
		fill.omni_attenuation = 0.6
		fill.position = Vector3(0, 9.0, 0)
		w.add_child(fill)
		var key := DirectionalLight3D.new()
		key.light_color = fill.light_color
		key.light_energy = 0.42
		key.rotation_degrees = Vector3(-52, 0, 0)
		w.add_child(key)
		w.env.ambient_light_energy += 0.12
func _process(_d: float) -> bool:
	n += 1
	if n == 2 and OS.get_environment("FTR_ENV") != "":
		w.get_viewport().find_world_3d().environment = w.env
		var e := w.env
		if OS.get_environment("FTR_AMB") != "": e.ambient_light_energy = float(OS.get_environment("FTR_AMB"))
		if OS.get_environment("FTR_EXP") != "": e.tonemap_exposure = float(OS.get_environment("FTR_EXP"))
		if OS.get_environment("FTR_VF") != "": e.volumetric_fog_density = float(OS.get_environment("FTR_VF"))
		if OS.get_environment("FTR_FD") != "": e.fog_density = float(OS.get_environment("FTR_FD"))
		if OS.get_environment("FTR_GLOW") != "": e.glow_enabled = false
	if n == 30:
		w.set_process(false)
		var z := float(OS.get_environment("FTR_CAMZ")) if OS.get_environment("FTR_CAMZ") != "" else 14.0
		w.cam.position = Vector3(0, z, z * 0.9)
		w.cam.look_at(Vector3(0, 0, 0))
		if OS.get_environment("FTR_CAMPOS") != "":
			var cp := OS.get_environment("FTR_CAMPOS").split(",")
			var lk := OS.get_environment("FTR_LOOK").split(",")
			w.cam.position = Vector3(float(cp[0]), float(cp[1]), float(cp[2]))
			w.cam.look_at(Vector3(float(lk[0]), float(lk[1]), float(lk[2])))
	if n == 39:
		var E: Environment = w.get_viewport().find_world_3d().environment
		if E: print("ENV tm=", E.tonemap_mode, " ex=", E.tonemap_exposure, " glow=", E.glow_enabled, " amb=", E.ambient_light_source, "/", E.ambient_light_energy, " vf=", E.volumetric_fog_enabled, "/", E.volumetric_fog_density, " ssil=", E.ssil_enabled, " sdfgi=", E.sdfgi_enabled)
		else: print("ENV null in dev")
	if n == (int(OS.get_environment("FTR_FRAMES")) if OS.get_environment("FTR_FRAMES") != "" else 40):
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("FTR_OUT"))
		quit()
	return false
