class_name Arena
extends Node3D
## A battle ground under Pale, built from one of From the Ranks' 8×10 maps: rock where the map has '#',
## shoring, lamps, and the dark when Kurald Galain has leaked in.

const T := 2.0
const W := 8
const H := 10

var env: Environment
var cam: Camera3D
var map: Array = []
var dark := false
var key := ""
var _props: Node3D
var _hl: Node3D
var _hl_mats := {}
var _t := 0.0
var cam_yaw := 0.0
var cam_dist := 20.0
var cam_pitch := 1.08
var cam_focus := Vector3.ZERO
var _shake := 0.0

static func tile_pos(x: int, y: int) -> Vector3:
	return Vector3((x - (W - 1) / 2.0) * T, 0, (y - (H - 1) / 2.0) * T)

static func pos_tile(p: Vector3) -> Vector2i:
	return Vector2i(int(round(p.x / T + (W - 1) / 2.0)), int(round(p.z / T + (H - 1) / 2.0)))

func build(def: Dictionary, bkey: String, is_dark: bool) -> void:
	key = bkey
	dark = is_dark
	map = def["map"]
	for c in get_children():
		c.queue_free()
	env = Build.environment("dark" if dark else "tunnel")
	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)
	_props = Node3D.new()
	add_child(_props)
	_hl = Node3D.new()
	add_child(_hl)
	var r := RandomNumberGenerator.new()
	r.seed = hash(bkey + str(def.get("title", "")))
	# the floor
	var fl := Build.box(_props, Vector3(W * T + 6, 0.2, H * T + 6), Build.mat("floor"), Vector3(0, -0.1, 0))
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_lines()
	# rock where the map says rock
	for y in range(H):
		for x in range(W):
			if solid(x, y):
				var p := tile_pos(x, y)
				var m := Build.mat("stone_dark" if dark else "stone")
				Build.rock(_props, p + Vector3(r.randf_range(-0.2, 0.2), 0.5, r.randf_range(-0.2, 0.2)), 1.25, int(r.randi() % 9000), m, r.randf_range(0.85, 1.2))
				if r.randf() < 0.5:
					Build.rock(_props, p + Vector3(r.randf_range(-0.6, 0.6), 0.2, r.randf_range(-0.6, 0.6)), 0.6, int(r.randi() % 9000), m, 0.7)
	# the tunnel walls round the ground, and the shoring along them
	for side in [-1, 1]:
		var x: float = side * (W * T / 2.0 + 2.2)
		for i in range(H + 2):
			var z := (i - (H + 1) / 2.0) * T
			Build.rock(_props, Vector3(x + side * r.randf_range(0, 0.8), 1.0, z), 1.8, 4000 + i * 7 + (side + 1) * 50, Build.mat("stone_dark" if dark else "stone"), 1.25)
		for i in range(0, H + 1, 2):
			var z := (i - H / 2.0) * T
			Build.box(_props, Vector3(0.28, 4.2, 0.28), Build.mat("wood"), Vector3(side * (W * T / 2.0 + 0.4), 2.1, z), Vector3(0, 0, side * -0.04))
	if bkey.begins_with("set_"):
		# crossbeams overhead, only where the camera stays low enough to look under them
		for i in range(2, H, 3):
			var z := (i - H / 2.0) * T
			Build.box(_props, Vector3(W * T + 1.4, 0.3, 0.3), Build.mat("wood"), Vector3(0, 4.25, z))
	for y in [-1, H]:
		for x in range(-1, W + 1):
			var p := tile_pos(x, y) + Vector3(0, 0, -0.8 if y < 0 else 0.8)
			if y == H and x >= 2 and x <= 5:
				continue  # the way back up stays open behind the squad
			Build.rock(_props, p + Vector3(0, 0.8, 0), 1.6, 7000 + x * 13 + y, Build.mat("stone_dark" if dark else "stone"), 1.1)
	# rubble and spoil scattered on open ground, off the tiles people stand on
	for i in range(18):
		var p := Vector3(r.randf_range(-W, W), 0, r.randf_range(-H, H))
		Build.rock(_props, p, r.randf_range(0.08, 0.2), 8000 + i, Build.mat("stone_dark"), 0.6)
	# light
	if dark:
		var l := OmniLight3D.new()
		l.light_color = Color(0.45, 0.35, 0.9)
		l.light_energy = 1.2
		l.omni_range = 16
		l.position = Vector3(0, 5, -6)
		_props.add_child(l)
		for p in [Vector3(-4, 3.2, 6), Vector3(5, 3.0, 2)]:
			Build.lantern(_props, p, 0.9, 7.0, Color(0.9, 0.65, 0.45))
		var fog := FogVolume.new()
		fog.size = Vector3(W * T, 2.5, H * T * 0.6)
		fog.position = Vector3(0, 0.6, -4)
		var fm := FogMaterial.new()
		fm.density = 0.35
		fm.albedo = Color(0.08, 0.06, 0.16)
		fm.emission = Color(0.06, 0.03, 0.14)
		fog.material = fm
		_props.add_child(fog)
	else:
		for p in [Vector3(-W * T / 2.0 + 0.9, 2.6, -6), Vector3(W * T / 2.0 - 0.9, 2.6, 0), Vector3(-W * T / 2.0 + 0.9, 2.6, 6)]:
			Build.lantern(_props, p, 2.0, 11.0)
		var top := DirectionalLight3D.new()
		top.light_color = Color(0.7, 0.62, 0.55)
		top.light_energy = 0.22
		top.rotation = Vector3(-1.2, 0.4, 0)
		_props.add_child(top)
	_dressing(def, bkey, r)
	cam_focus = Vector3(0, 0, 1.0)
	cam_yaw = 0.0
	cam_dist = 20.0
	cam_pitch = 1.08
	_place_cam(1.0)

func _dressing(def: Dictionary, bkey: String, r: RandomNumberGenerator) -> void:
	var title := str(def.get("title", ""))
	if title == "North sapper tunnel":
		# the collapsed timber the deserters were prying at
		Build.beam(_props, tile_pos(2, 2) + Vector3(0, 0.3, 0), tile_pos(5, 3) + Vector3(0, 1.4, 0), 0.32)
		Build.beam(_props, tile_pos(3, 1) + Vector3(0, 0.1, 0), tile_pos(4, 3) + Vector3(0, 0.25, 0), 0.26)
		Build.rubble(_props, tile_pos(4, 2), 0.9, 5, 91)
	elif title == "The officers' gallery":
		for y in [2, 4, 6]:
			for x in [2, 5]:
				Build.cyl(_props, 0.35, 0.45, 4.0, Build.mat("pale_stone"), tile_pos(x, y) + Vector3(0, 2.0, 0), Vector3.ZERO, 10)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#4a2a22")
		Build.box(_props, Vector3(3.0, 0.02, 1.4), m, tile_pos(3, 4) + Vector3(1, 0.02, 0))
	elif title == "Collapsed junction":
		# Varrow, under his beam, one hand in the satchel strap
		var v := Fig.new().setup({"skin": Color("#a89888"), "hair": Color("#3a2a20"), "cloth": Color("#2f2b3c"), "trim": Color("#9a86e0"), "robe": true, "helm": "none", "weapon": "none", "shield": false, "satchel": true}, "")
		v.position = tile_pos(4, 0) + Vector3(0.4, 0, -0.6)
		v.rotation.y = 0.6
		_props.add_child(v)
		v.set_down(true)
		Build.beam(_props, tile_pos(2, 0) + Vector3(0, 0.25, -0.5), tile_pos(6, 0) + Vector3(0, 0.9, -0.2), 0.34)
	elif title == "The drowned stretch":
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.03, 0.03, 0.05, 0.85)
		wm.metallic = 0.6
		wm.roughness = 0.05
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		Build.box(_props, Vector3(W * T - 2, 0.05, 6), wm, Vector3(0, 0.03, -2))

func solid(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= W or y >= H:
		return true
	return str(map[y])[x] == "#"

func _grid_lines() -> void:
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.9, 0.8, 0.6, 0.07)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_begin(Mesh.PRIMITIVE_LINES, m)
	for x in range(W + 1):
		var px := (x - W / 2.0) * T
		im.surface_add_vertex(Vector3(px, 0.02, -H * T / 2.0))
		im.surface_add_vertex(Vector3(px, 0.02, H * T / 2.0))
	for y in range(H + 1):
		var pz := (y - H / 2.0) * T
		im.surface_add_vertex(Vector3(-W * T / 2.0, 0.02, pz))
		im.surface_add_vertex(Vector3(W * T / 2.0, 0.02, pz))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props.add_child(mi)

# ---------------------------------------------------------------- tile highlights

func _hmat(col: Color) -> StandardMaterial3D:
	var k := col.to_html()
	if not _hl_mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = false
		_hl_mats[k] = m
	return _hl_mats[k]

func clear_marks(group := "") -> void:
	for c in _hl.get_children():
		if group == "" or c.has_meta(group):
			c.queue_free()

func mark(x: int, y: int, col: Color, group := "m", inset := 0.1) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(T - inset * 2, T - inset * 2)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _hmat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = tile_pos(x, y) + Vector3(0, 0.04 + (0.01 if group == "hover" else 0.0), 0)
	mi.set_meta(group, true)
	_hl.add_child(mi)

# ---------------------------------------------------------------- the camera

func set_active(on: bool) -> void:
	visible = on
	if on and cam:
		cam.make_current()

func shake(n := 0.4) -> void:
	if bool(Game.settings.get("shake", true)):
		_shake = maxf(_shake, n)

func _place_cam(k: float) -> void:
	var want := cam_focus + Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	cam.position = cam.position.lerp(want, k)
	cam.look_at(cam_focus + Vector3(0, 0.5, 0))
	if _shake > 0.0:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.3

func _process(delta: float) -> void:
	if not visible or cam == null:
		return
	_t += delta
	_shake = maxf(0.0, _shake - delta * 1.6)
	_place_cam(clampf(delta * 4.0, 0, 1))

func pick_tile(sp: Vector2) -> Vector2i:
	var from := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	if absf(dir.y) < 0.001:
		return Vector2i(-1, -1)
	var t := -from.y / dir.y
	var p := from + dir * t
	var g := pos_tile(p)
	if g.x < 0 or g.y < 0 or g.x >= W or g.y >= H:
		return Vector2i(-1, -1)
	return g
