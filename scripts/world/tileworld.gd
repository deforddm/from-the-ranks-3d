class_name TileWorld
extends Node3D
## A place of Book One, built in 3D from the original game's tile map: the camp on the Pale, the Rhivi Plain,
## Darujhistan's streets and roofs, the barrow hills, the estate, the lakefront, and the boards the fights are
## played on. Every character of the map becomes ground, a wall, a wagon, a fire; the story says who stands where.

signal clicked_tile(x: int, y: int)
signal clicked_fig(key: String)
signal hover_tile(x: int, y: int)

const T := 2.0

const DECOR := {
	"pale": {"ground": "ash", "time": "grey", "wall": "rubble"},
	"camp_night": {"ground": "mud", "time": "night", "wall": "palisade"},
	"plain": {"ground": "grass", "time": "day", "wall": "scrub"},
	"plain_road": {"ground": "grass", "time": "day", "wall": "scrub"},
	"plain_dusk": {"ground": "grass", "time": "dusk", "wall": "scrub"},
	"plain_night": {"ground": "grass", "time": "night", "wall": "scrub"},
	"city_dusk": {"ground": "cobble", "time": "dusk", "wall": "house"},
	"city_night": {"ground": "cobble", "time": "night", "wall": "house"},
	"roof_night": {"ground": "roof", "time": "night", "wall": "void"},
	"roof_dawn": {"ground": "roof", "time": "dawn", "wall": "void"},
	"city_day": {"ground": "cobble", "time": "day", "wall": "house"},
	"hills": {"ground": "heath", "time": "day", "wall": "crag"},
	"hills_dusk": {"ground": "heath", "time": "dusk", "wall": "crag"},
	"hills_night": {"ground": "heath", "time": "night", "wall": "crag"},
	"estate_terrace": {"ground": "flag", "time": "night", "wall": "estate"},
	"estate_night": {"ground": "lawn", "time": "night", "wall": "hedge"},
	"estate_storm": {"ground": "lawn", "time": "night", "wall": "hedge"},
	"lakefront": {"ground": "plank", "time": "night", "wall": "house"},
	"estate_dawn": {"ground": "lawn", "time": "dawn", "wall": "hedge"},
	"lakefront_dawn": {"ground": "plank", "time": "dawn", "wall": "house"},
	"city_dawn": {"ground": "cobble", "time": "dawn", "wall": "house"},
	"plain_dawn": {"ground": "grass", "time": "dawn", "wall": "scrub"},
	"hills_dawn": {"ground": "heath", "time": "dawn", "wall": "crag"},
	"quorl_hill": {"ground": "heath", "time": "day", "wall": "crag"},
	"tunnel": {"ground": "floor", "time": "under", "wall": "rock"},
	"vault": {"ground": "flag", "time": "under", "wall": "ashlar"},
	"barrow": {"ground": "floor", "time": "under", "wall": "drystone"},
	"inn": {"ground": "plank", "time": "under", "wall": "plaster"},
	"room": {"ground": "plank", "time": "under", "wall": "plaster"},
	"dark": {"ground": "floor", "time": "dark", "wall": "rock"},
}

var st: StoryHost
var map: Array = []
var W := 16
var H := 12
var decor := "pale"
var look := {}
var env: Environment
var cam: Camera3D
var sun: DirectionalLight3D
var props: Node3D
var marks: Node3D
var figs := {}                # key -> Node3D (Fig or beast)
var blocked := {}             # Vector2i -> true
var rng := RandomNumberGenerator.new()
var _mats := {}
var cam_focus := Vector3.ZERO
var cam_yaw := 0.0
var cam_pitch := 0.95
var cam_dist := 16.0
var orbit := false            # a backdrop: the camera turns slowly round the place
var _drag := false
var _shake := 0.0
var _t := 0.0
var _hover := Vector2i(-1, -1)
var _flames: Array = []
## grass blades gathered while the board is built, drawn at the end as one batch per material
var _blades := {}

func _init(story: StoryHost) -> void:
	st = story

# ---------------------------------------------------------------- building

var low := false  # set for fight boards: keeps walls inside the grid short
var dock := false  # a fight on the quay: the map's walls are open water, its commas are pier planks
var _lamps := 0
var _area := ""  # the area's id, for the few touches that belong to one place (the Fete's bunting)
var _posts: Array = []
var _hearth_at := Vector3.INF  # the inn hearth's front, once built, for the rug before it
var _bank_top := {}
var _tunnel_lamps := 0
var _shore := -1  # on the Lakefront: the first row of dry quay below the water, or -1  # the tops of the lantern posts, for the bunting strung between them
var _houses: Array = []  # each house, so the ones between the camera and the squad can duck out of the way

func build(rows: Array, decor_key: String, seed_key: String, dark := false) -> void:
	for c in get_children():
		c.queue_free()
	figs.clear()
	_hearth_at = Vector3.INF
	blocked.clear()
	_flames.clear()
	_blades.clear()
	map = rows
	H = rows.size()
	W = str(rows[0]).length() if H else 0
	decor = decor_key if DECOR.has(decor_key) else "pale"
	look = DECOR[decor].duplicate()
	if dark and look["time"] in ["night", "dusk", "day", "grey", "dawn"]:
		look["time"] = "night"
	rng.seed = hash(seed_key)
	# some materials depend on the place (marble flags on the terrace, frozen grass in the storm), so each map
	# makes its own and none carries over to the next
	_mats.clear()
	_lamps = 0
	_houses.clear()
	_posts.clear()
	_area = seed_key
	_shore = -1
	_bank_top = {}
	_tunnel_lamps = 0
	if decor.begins_with("lakefront") and H > 0 and str(rows[0]).contains("~"):
		_shore = 0
		while _shore < H and str(rows[_shore]).contains("~"):
			_shore += 1
	props = Node3D.new()
	add_child(props)
	marks = Node3D.new()
	add_child(marks)
	cam = Camera3D.new()
	cam.fov = 48
	cam.far = 400
	add_child(cam)
	_light()
	_ground()
	for y in H:
		for x in W:
			_tile(x, y, str(rows[y])[x])
	_edges()
	_crater()
	_pale_smoke()
	_meadow_grass()
	if _area.begins_with("fete"):
		_bunting()
	_flush_blades()
	_cap_shadows()
	cam_focus = center()

func center() -> Vector3:
	return Vector3(0, 0, 0)

## the map's character at a tile, or a space off the edge
func _cell(x: int, y: int) -> String:
	if y < 0 or y >= H or x < 0 or x >= W:
		return " "
	return str(map[y])[x]

func tile_pos(x: float, y: float) -> Vector3:
	return Vector3((x - (W - 1) / 2.0) * T, 0, (y - (H - 1) / 2.0) * T)

func pos_tile(p: Vector3) -> Vector2i:
	return Vector2i(int(round(p.x / T + (W - 1) / 2.0)), int(round(p.z / T + (H - 1) / 2.0)))

func ch(x: int, y: int) -> String:
	if y < 0 or y >= H or x < 0 or x >= W:
		return "#"
	return str(map[y])[x]

func _m(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	var m := StandardMaterial3D.new()
	m.roughness = 0.92
	match nm:
		"ash":
			m.albedo_texture = Build.noise_tex(31, 0.02, Color("#2e2925"), Color("#55493c"))
			m.uv1_scale = Vector3(8, 8, 1)
		"grass", "heath":
			# open ground, laid to the world so it doesn't stretch with the map: patches of greener and drier grass,
			# bare earth where the ground is worn, and a little relief so the sun has something to catch
			var heath := nm == "heath"
			var cols := [Color("#34301e"), Color("#403c24"), Color("#4c4628"), Color("#5a502e"), Color("#665a38")] if heath \
				else [Color("#30381e"), Color("#3a4624"), Color("#445028"), Color("#50582e"), Color("#5c6034")]
			m.albedo_texture = _meadow(32 if not heath else 33, cols)
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(36 if not heath else 37, 0.1, Color.BLACK, Color.WHITE, true, 512, 4)
			m.normal_scale = 0.3
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE / 20.0
			m.roughness = 1.0
		"cobble":
			# the city's setts: rounded stones in rough courses, each its own shade, dark joints between, laid to the world
			# so a stone is the same size on every street and every board
			var st := _setts()
			m.albedo_texture = st[0]
			m.normal_enabled = true
			m.normal_texture = st[1]
			m.normal_scale = 0.8
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.2
			m.roughness = 0.75
		"roof":
			m.albedo_texture = Build.noise_tex(36, 0.05, Color("#3a2620"), Color("#5c3a2c"), false, 256, 3)
			m.uv1_scale = Vector3(1, 1, 1)
			m.uv1_triplanar = true
		"tallgrass":
			# a stand of tall grass on a fight board: greener and more golden than the plain round it, so the square reads
			m.albedo_texture = Build.noise_tex(38, 0.09, Color("#7a7034"), Color("#b0a050"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.5
		"roof_slate":
			# slate and old lead: some of the city's roofs are grey, so a street of houses isn't one tile-red mass
			m.albedo_texture = Build.noise_tex(37, 0.05, Color("#26272a"), Color("#43403e"), false, 256, 3)
			m.uv1_scale = Vector3(1, 1, 1)
			m.uv1_triplanar = true
		"flag":
			if decor == "vault":
				# old flags under the city, worn and grimed
				m.albedo_texture = _flags()
				m.albedo_color = Color("#7a7062")
				m.uv1_scale = Vector3(W / 1.5, H / 1.5, 1)
				m.roughness = 0.85
			elif decor == "estate_terrace":
				# the upper terrace: pale marble flags, laid in courses, each a little different, a vein here and there
				m.albedo_texture = _flags()
				m.uv1_scale = Vector3(W / 2.0, H / 2.0, 1)
				m.roughness = 0.35
			else:
				m.albedo_texture = Build.noise_tex(37, 0.06, Color("#6a645a"), Color("#8c857a"), false, 512, 2)
				m.uv1_scale = Vector3(8, 8, 1)
		"ice":
			# solid, so it stands on the ground with its shadow, glassy at the edges
			m.albedo_texture = Build.noise_tex(48, 0.06, Color("#5e8aa4"), Color("#b4d8ec"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.6, 0.6, 0.6)
			m.roughness = 0.08
			m.metallic = 0.2
			m.rim_enabled = true
			m.rim = 0.6
		"rime":
			m.albedo_color = Color("#d8ecf6")
			m.roughness = 0.7
		"marble", "marble_dark":
			m.albedo_texture = Build.noise_tex(46, 0.05, Color("#8a8e96") if nm == "marble" else Color("#5a5e66"), Color("#b4b8c0") if nm == "marble" else Color("#70747c"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.roughness = 0.3
		"mosaic":
			m.albedo_texture = _mosaic()
			m.roughness = 0.5
		"lawn":
			if decor == "estate_storm":
				# the tyrant's garden: grass frozen stiff, grey-blue with hoarfrost
				m.albedo_texture = Build.noise_tex(38, 0.05, Color("#22303a"), Color("#5a6e7a"))
				m.roughness = 0.6
			else:
				m.albedo_texture = Build.noise_tex(38, 0.03, Color("#24361e"), Color("#3a5230"))
			m.uv1_scale = Vector3(8, 8, 1)
		"plank":
			if decor == "inn" or decor == "room":
				m.albedo_texture = _boards()
				m.uv1_scale = Vector3(W / 0.9, H / 1.6, 1)
				m.albedo_color = Color("#c8b8a8")
				m.roughness = 0.7
			else:
				# the dock: the same boards, wider, grey with weather and damp from the lake
				m.albedo_texture = _boards()
				m.uv1_scale = Vector3(W / 1.2, H / 2.2, 1)
				m.albedo_color = Color("#9a958f")
				m.roughness = 0.5
		"water":
			if decor == "estate_storm":
				# frozen solid, pale and cracked-looking under the lightning
				m.albedo_texture = Build.noise_tex(47, 0.04, Color("#8aa8b8"), Color("#cfe4f0"))
				m.roughness = 0.15
			else:
				m.albedo_color = Color(0.08, 0.12, 0.16, 0.92)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.roughness = 0.08
				m.metallic = 0.4
		"bar_top":
			m.albedo_color = Color("#8a5e38")
			m.roughness = 0.35
		"bottle_g", "bottle_b", "bottle_r":
			m.albedo_color = {"bottle_g": Color("#2e5a2a"), "bottle_b": Color("#2a3e6a"), "bottle_r": Color("#6a2a24")}[nm]
			m.roughness = 0.12
			m.metallic = 0.2
		"plaster":
			m.albedo_texture = Build.noise_tex(40, 0.04, Color("#6a5e4c"), Color("#8a7c64"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.3, 0.3, 0.3)
		"brick":
			m.albedo_texture = Build.noise_tex(41, 0.06, Color("#4a2e24"), Color("#6a4232"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
		"scrub", "scrub2":
			# hill scrub: gorse and heather, dark olive and brown, flecked
			var two2 := nm == "scrub2"
			m.albedo_texture = Build.noise_tex(63 if two2 else 64, 0.11, Color("#2a2a18") if not two2 else Color("#2e2416"), Color("#4c4a26") if not two2 else Color("#5a4428"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.6
			m.roughness = 1.0
		"leaf", "leaf2":
			# dappled leaf: a fine noise of darker and lighter green laid to the world, two shades for the masses
			var two := nm == "leaf2"
			m.albedo_texture = Build.noise_tex(61 if two else 62, 0.09, Color("#1c2c16") if not two else Color("#22321a"), Color("#3a5026") if not two else Color("#465a2c"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.6
			m.roughness = 1.0
		"hedge", "hedge_top":
			# small dark leaves, lighter on top where the shears have opened the hedge to the sky
			var top := nm == "hedge_top"
			if decor == "estate_storm":
				# rimed over, white on the crown
				m.albedo_texture = Build.noise_tex(42, 0.5, Color("#1a2a2e") if not top else Color("#6a8494"), Color("#3a5058") if not top else Color("#d8ecf6"), false, 256, 2)
			else:
				m.albedo_texture = Build.noise_tex(42, 0.5, Color("#14241a") if not top else Color("#1e3420"), Color("#36542c") if not top else Color("#4a6c34"), false, 256, 2)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.8, 0.8, 0.8)
		"dry":
			m.albedo_color = Color("#6a5e3a")
		"barrow_stone":
			# old grey stone, lichened in patches
			m.albedo_texture = Build.noise_tex(73, 0.07, Color("#5a5a52"), Color("#8e8c7c"), false, 256, 4)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.7
			m.roughness = 0.95
		"barrow_earth":
			# old earth heaped over stone, grey-brown and bare, a few pale stones showing through
			m.albedo_texture = Build.noise_tex(71, 0.06, Color("#3a3128"), Color("#6a5c4a"), false, 256, 4)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.5
			m.roughness = 1.0
		"void_black":
			m.albedo_color = Color(0.01, 0.01, 0.012)
			m.roughness = 1.0
			m.metallic_specular = 0.0
		"clay":
			m.albedo_color = Color("#5e3e2a")
			m.roughness = 0.95
		"bone":
			m.albedo_color = Color("#cfc6ae")
		"ashlar":
			m.albedo_texture = Build.noise_tex(41, 0.05, Color("#4a443c"), Color("#6e665a"), false, 512, 3)
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(42, 0.09, Color.BLACK, Color.WHITE, true)
			m.normal_scale = 0.6
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.roughness = 0.9
		"pipe":
			m.albedo_color = Color("#5a4a3a")
			m.metallic = 0.7
			m.roughness = 0.45
		"plaster":
			m.albedo_texture = Build.noise_tex(43, 0.04, Color("#a8987a"), Color("#c8b898"), false, 256, 3)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.4, 0.4, 0.4)
			m.roughness = 0.95
		"blanket":
			m.albedo_color = Color("#6a2a22")
		"linen":
			m.albedo_color = Color("#cfc4a8")
		"gravel":
			# raked gravel: pale pebbles of a few shades over darker grit, combed into shallow furrows
			var gv := _gravel()
			m.albedo_texture = gv[0]
			m.normal_enabled = true
			m.normal_texture = gv[1]
			m.normal_scale = 1.0
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.4
			m.roughness = 1.0
			if decor == "estate_storm":
				m.albedo_texture = Build.noise_tex(63, 0.35, Color("#8a9098"), Color("#c8ccd2"), false, 256, 2)
		"puddle":
			# see-through, so the setts show under it, and glassy, so the lamps glint in it
			m.albedo_color = Color(0.1, 0.12, 0.17, 0.6)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.04
			m.specular = 1.0
		"lily":
			m.albedo_color = Color("#2c4a24")
			m.roughness = 0.5
		"reed":
			m.albedo_color = Color("#5a6236")
			m.roughness = 0.9
		"blossom":
			m.albedo_color = Color("#e8dce0")
			m.emission_enabled = true
			m.emission = Color("#3a3438")
		"shroud":
			m.albedo_texture = Build.noise_tex(91, 0.08, Color("#7a7264"), Color("#a29a88"), false, 128, 3)
			m.roughness = 1.0
		"charred":
			m.albedo_texture = Build.noise_tex(93, 0.25, Color("#0e0b09"), Color("#2e241c"), false, 128, 3)
			m.roughness = 1.0
		"hole":
			# the inside of a hole in the ground: no light reaches it, whatever burns at its mouth
			m.albedo_color = Color("#050404")
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"mud":
			# trodden camp mud, laid to the world: dull, churned, a little wet in the low places
			m.albedo_texture = Build.noise_tex(5, 0.02, Color("#1f1a15"), Color("#3a3026"), false, 256, 4)
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(6, 0.06, Color.BLACK, Color.WHITE, true, 256, 4)
			m.normal_scale = 0.45
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE / 6.0
			m.roughness = 0.85
		"lime":
			m.albedo_color = Color("#d8d4c6")
			m.roughness = 1.0
		"hay":
			m.albedo_color = Color("#6e5c36")
			m.roughness = 1.0
		"blaze":
			m.albedo_color = Color("#a49c90")
			m.roughness = 0.8
		"straw":
			m.albedo_color = Color("#b89a52")
			m.roughness = 1.0
		"brass":
			m.albedo_color = Color("#a8823a")
			m.metallic = 0.75
			m.roughness = 0.35
		"candle":
			m.albedo_color = Color("#e8dcc0")
			m.roughness = 0.6
		"flame":
			m.albedo_color = Color(1.0, 0.8, 0.45)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.7, 0.35)
			m.emission_energy_multiplier = 4.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"wine":
			m.albedo_color = Color("#4a0e14")
			m.roughness = 0.2
		"cloth_cream":
			m.albedo_color = Color("#b4a27e")
		"cloth_blue":
			m.albedo_color = Color("#2c3e62")
		"rope":
			m.albedo_color = Color("#6e5a36")
			m.roughness = 0.95
		"seal":
			m.albedo_color = Color("#7a1e16")
			m.roughness = 0.5
		"coal":
			m.albedo_color = Color("#1a1412")
			m.roughness = 0.95
			m.emission_enabled = true
			m.emission = Color("#6a1a06")
			m.emission_energy_multiplier = 0.9
		"ember":
			m.albedo_color = Color("#ff8a3a")
			m.emission_enabled = true
			m.emission = Color("#ff5a12")
			m.emission_energy_multiplier = 3.0
		"glow":
			m.albedo_color = Color("#e8c073")
			m.emission_enabled = true
			m.emission = Color("#e8a040")
			m.emission_energy_multiplier = 2.2
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"pit":
			m.albedo_color = Color("#0a0807")
		"lichen_stone":
			m.albedo_texture = Build.noise_tex(81, 0.06, Color("#3e3c2c"), Color("#7a7656"), false, 256, 4)
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(8, 0.05, Color.BLACK, Color.WHITE, true)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.35
			m.roughness = 0.95
		"brown_stone":
			m.albedo_texture = Build.noise_tex(82, 0.03, Color("#2e2824"), Color("#544a40"))
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(10, 0.05, Color.BLACK, Color.WHITE, true)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.35
		"turf":
			if look.get("ground", "") == "heath":
				m.albedo_texture = Build.noise_tex(43, 0.05, Color("#3a3824"), Color("#625c38"))
			else:
				m.albedo_texture = Build.noise_tex(43, 0.04, Color("#2e3a20"), Color("#4a5230"))
			m.uv1_world_triplanar = true
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.3, 0.3, 0.3)
		"horse":
			m.albedo_color = Color("#4a3424")
		"quay":
			# the street's cobbles, blue-grey and wet with lake mist
			# the city's setts carried out onto the quay, cooled to the lake's grey-blue and wet with mist
			var qs := _setts()
			m.albedo_texture = qs[0]
			m.albedo_color = Color(0.5, 0.56, 0.66)
			m.normal_enabled = true
			m.normal_texture = qs[1]
			m.normal_scale = 0.8
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.2
			m.roughness = 0.45
		"pier":
			m.albedo_texture = _planks()
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.roughness = 0.38
		"rooftiles", "slates":
			m.albedo_texture = _courses(nm == "slates")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.28, 0.28, 0.28)
			m.roughness = 0.7 if nm == "slates" else 0.85
		"road":
			m.albedo_texture = Build.noise_tex(71, 0.5, Color("#2e2419"), Color("#54412e"), false, 256, 2)
			m.normal_enabled = true
			m.normal_texture = Build.noise_tex(72, 0.6, Color.BLACK, Color.WHITE, true, 256, 2)
			m.normal_scale = 1.2
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.4
			m.roughness = 1.0
		"tuft_night":
			m.albedo_color = Color("#6a705a")
			m.roughness = 1.0
		"rut":
			m.albedo_color = Color(0.13, 0.1, 0.07, 0.55)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.8
		"scuff":
			var gr := Gradient.new()
			gr.set_color(0, Color(0.17, 0.13, 0.09, 0.7))
			gr.set_color(1, Color(0.17, 0.13, 0.09, 0.0))
			gr.add_point(0.55, Color(0.17, 0.13, 0.09, 0.45))
			var gt := GradientTexture2D.new()
			gt.gradient = gr
			gt.fill = GradientTexture2D.FILL_RADIAL
			gt.fill_from = Vector2(0.5, 0.5)
			gt.fill_to = Vector2(1.0, 0.5)
			gt.width = 128
			gt.height = 128
			m.albedo_texture = gt
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 1.0
		"track":
			m.albedo_color = Color(0.2, 0.16, 0.12, 0.55)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_:
			return Build.mat(nm)
	_mats[nm] = m
	return m

## open ground: fractal noise through five shades, darkest (worn earth) to lightest (dry grass), with the middle
## shades given most of the range so the ground reads as grass with patches, not as a spatter
func _meadow(sd: int, cols: Array) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = 0.012
	n.fractal_octaves = 6
	n.fractal_gain = 0.55
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var t := NoiseTexture2D.new()
	t.width = 1024
	t.height = 1024
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.5, 0.7, 1.0])
	g.colors = PackedColorArray(cols)
	t.color_ramp = g
	return t

## setts, eight courses to the texture, each course offset, the stones a little uneven in size and colour;
## returns [albedo, normal]
static var _tramp_mat: ShaderMaterial
## trodden ground: bare earth showing through the grass in broken patches, thickest at the middle
static func _tramp() -> ShaderMaterial:
	if _tramp_mat != null:
		return _tramp_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D msk : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(tex, wp.xz * 0.4).rgb;
	ALBEDO = c * 0.95;
	ROUGHNESS = 1.0;
	float r = length(UV - vec2(0.5)) * 2.0;
	float n = texture(msk, wp.xz * 0.23 + vec2(0.5, 0.17)).r;
	float n2 = texture(msk, wp.xz * 0.61 + vec2(0.13, 0.9)).r;
	float patch = smoothstep(0.22, 0.42, n * 0.7 + n2 * 0.5 - r * 0.38);
	ALPHA = patch * (1.0 - smoothstep(0.55, 1.0, r)) * 0.85;
}
"""
	_tramp_mat = ShaderMaterial.new()
	_tramp_mat.shader = sh
	_tramp_mat.set_shader_parameter("tex", Build.noise_tex(71, 0.5, Color("#3a2e20"), Color("#5e4c36"), false, 256, 2))
	_tramp_mat.set_shader_parameter("msk", Build.noise_tex(73, 0.5, Color.BLACK, Color.WHITE, false, 256, 2))
	return _tramp_mat

static var _road_mat: ShaderMaterial
## the cart road's bed: packed earth whose two edges fray into the grass, the fray wandering along its length
static func _road_soft() -> ShaderMaterial:
	if _road_mat != null:
		return _road_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = wp.xz * 0.4;
	ALBEDO = texture(tex, q).rgb;
	NORMAL_MAP = texture(nrm, q).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 1.0;
	float wob = texture(tex, wp.xz * 0.09 + vec2(0.31, 0.7)).r * 3.0 - 0.75;
	float wob2 = texture(tex, wp.xz * 0.09 + vec2(0.77, 0.12)).r * 3.0 - 0.75;
	float v = UV.y;
	float lo = clamp(0.2 + wob * 0.18, 0.04, 0.42);
	float hi = clamp(0.2 + wob2 * 0.18, 0.04, 0.42);
	ALPHA = smoothstep(0.0, lo, v) * smoothstep(1.0, 1.0 - hi, v);
}
"""
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = sh
	_road_mat.set_shader_parameter("tex", Build.noise_tex(71, 0.5, Color("#2e2419"), Color("#54412e"), false, 256, 2))
	_road_mat.set_shader_parameter("nrm", Build.noise_tex(72, 0.6, Color.BLACK, Color.WHITE, true, 256, 2))
	return _road_mat

static var _setts_cache: Array = []
static var _gravel_cache: Array = []

func _setts() -> Array:
	# made once per run: the street is the same street on every board
	if not _setts_cache.is_empty():
		return _setts_cache
	var N := 512
	var col := Image.create(N, N, false, Image.FORMAT_RGB8)
	var bump := Image.create(N, N, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 61
	var n := FastNoiseLite.new()
	n.seed = 62
	n.frequency = 0.08
	# a slow wash of grime and wear over the whole repeat, so the street isn't one stone printed over and over
	var rows := 16
	var rh := N / rows
	for ry in rows:
		# stones along this course: start offset and widths that wrap exactly
		var cuts: Array[int] = []
		var xx := int(r.randi() % 20)
		var start := xx
		while xx < start + N - 22:
			cuts.append(xx)
			xx += r.randi_range(26, 38)
		cuts.append(start + N)
		for k in cuts.size() - 1:
			var a := cuts[k]
			var b := cuts[k + 1]
			var c := Color("#3e3a35").lerp(Color("#6a6259"), r.randf()).lerp(Color("#4a4438"), r.randf() * 0.3)
			var cx := (a + b) / 2.0
			var cy := ry * rh + rh / 2.0
			var hw := (b - a) / 2.0
			var hh := rh / 2.0
			for py in range(ry * rh, ry * rh + rh):
				for px in range(a, b):
					var u := absf(px - cx) / hw
					var v := absf(py - cy) / hh
					var d := maxf(u, v) * 0.6 + sqrt(u * u + v * v) * 0.4
					var wx := px % N
					var hgt := clampf((1.0 - d) * 5.0, 0.0, 1.0)
					var e := n.get_noise_2d(wx, py) * 0.08
					# periodic in the repeat, so the wash wraps without a seam
					var tx := TAU * wx / N
					var ty := TAU * py / N
					var w := (sin(tx + 1.3) * sin(ty * 2.0 + 0.4) * 0.5 + sin(tx * 3.0 + ty + 2.1) * 0.3 + sin(ty * 3.0 - tx * 2.0) * 0.25) * 0.55
					var cc := c.darkened(0.15 - hgt * 0.15 + e)
					cc = cc.lerp(Color("#2e2a22"), clampf(w * 0.9, 0.0, 0.45)).lerp(Color("#7a7064"), clampf(-w * 0.5, 0.0, 0.18))
					if hgt <= 0.02:
						cc = Color("#241f19")
					col.set_pixel(wx, py, cc)
					var g := sqrt(hgt) * 0.85 + e
					bump.set_pixel(wx, py, Color(g, g, g))
	bump.bump_map_to_normal_map(6.0)
	bump.generate_mipmaps()
	col.generate_mipmaps()
	_setts_cache = [ImageTexture.create_from_image(col), ImageTexture.create_from_image(bump)]
	return _setts_cache

## gravel for the garden paths: grit, a few hundred pebbles, and rake lines that wrap with the repeat
func _gravel() -> Array:
	if not _gravel_cache.is_empty():
		return _gravel_cache
	var N := 256
	var col := Image.create(N, N, false, Image.FORMAT_RGB8)
	var bump := Image.create(N, N, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 71
	for py in N:
		for px in N:
			var g := r.randf()
			var rake := 0.5 + 0.5 * sin(TAU * py * 12.0 / N)
			col.set_pixel(px, py, Color("#3a362e").lerp(Color("#5a5448"), g * 0.6 + rake * 0.25))
			var b := 0.3 + rake * 0.35 + g * 0.1
			bump.set_pixel(px, py, Color(b, b, b))
	for k in 900:
		var cx := r.randi() % N
		var cy := r.randi() % N
		var rr := r.randf_range(1.5, 3.6)
		var c := Color("#6e685c").lerp(Color("#a49c8a"), r.randf()).lerp(Color("#7a6650"), r.randf() * 0.3)
		for oy in range(-4, 5):
			for ox in range(-4, 5):
				var dd := sqrt(ox * ox + oy * oy) / rr
				if dd > 1.0:
					continue
				var wx := (cx + ox + N) % N
				var wy := (cy + oy + N) % N
				col.set_pixel(wx, wy, c.darkened(dd * 0.35))
				var h := 0.6 + (1.0 - dd * dd) * 0.4
				bump.set_pixel(wx, wy, Color(h, h, h))
	bump.bump_map_to_normal_map(4.0)
	bump.generate_mipmaps()
	col.generate_mipmaps()
	_gravel_cache = [ImageTexture.create_from_image(col), ImageTexture.create_from_image(bump)]
	return _gravel_cache

## the terrace's marble: long flags laid in courses, each course shifted so no joint runs on with the next,
## every flag its own shade, a joint between each and a faint vein (one repeat is two tiles a side)
func _flags() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 55
	var n := FastNoiseLite.new()
	n.seed = 56
	n.frequency = 0.03
	var ch := 64
	for cy in 256 / ch:
		var off := (cy % 2) * 64 + r.randi_range(-12, 12)
		var cuts: Array[int] = []
		var x := off
		while x < off + 256:
			cuts.append(x)
			x += 96 + r.randi_range(0, 2) * 32
		var shades: Array[Color] = []
		for k in cuts.size() + 1:
			shades.append(Color("#5a5f6a").lightened(r.randf_range(-0.07, 0.11)))
		for xx in 256:
			# which flag of this course: count the cuts at or left of this column, wrapping round the repeat
			var k := 0
			var joint := false
			for ci in cuts.size():
				var cx: int = cuts[ci] % 256
				if posmod(xx - cx, 256) < 2:
					joint = true
				if posmod(xx - off, 256) >= posmod(cx - off, 256):
					k = ci
			var c: Color = shades[k]
			for yy in ch:
				var py := cy * ch + yy
				var v := absf(n.get_noise_2d(xx, py * 0.6))
				var cc := c.lerp(Color("#8a8e9a"), clampf(0.25 - v * 2.0, 0.0, 0.25))
				if joint or yy < 2:
					cc = Color("#1a1c22")
				img.set_pixel(xx, py, cc)
	return ImageTexture.create_from_image(img)

## floorboards: long boards side by side, each its own shade, with grain along it, dark seams and the odd butt joint
func _boards() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 61
	var n := FastNoiseLite.new()
	n.seed = 62
	n.frequency = 0.05
	var bw := 32
	for b in 256 / bw:
		var c := Color("#5a3e26").lightened(r.randf_range(-0.12, 0.1))
		var joint := r.randi_range(20, 236)
		for xx in bw:
			for yy in 256:
				var px := b * bw + xx
				var g := n.get_noise_2d(px * 3.0, yy * 0.15)
				var cc := c.darkened(clampf(g * 0.35, -0.1, 0.3))
				if xx < 2 or absi(yy - joint) < 1:
					cc = Color("#1c130c")
				img.set_pixel(px, yy, cc)
	return ImageTexture.create_from_image(img)

## the mosaic runner down the terrace: oxblood, a band of blue at each edge with a gold line, and diamonds
func _mosaic() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 57
	for yy in 128:
		for xx in 128:
			var c := Color("#4a1a1e").darkened(r.randf_range(0.0, 0.15))
			if yy < 18 or yy > 110:
				c = Color("#22346e").darkened(r.randf_range(0.0, 0.15))
			if yy == 18 or yy == 19 or yy == 109 or yy == 110:
				c = Color("#c9a44a")
			for k in 2:
				var cx := 32 + k * 64
				var d := absf(xx - cx) / 22.0 + absf(yy - 64) / 28.0
				if d < 1.0:
					c = (Color("#2e4a9a") if k == 1 else Color("#7a2228")).darkened(r.randf_range(0.0, 0.12))
				if d < 0.45:
					c = Color("#c9a44a").darkened(r.randf_range(0.0, 0.1))
			img.set_pixel(xx, yy, c)
	return ImageTexture.create_from_image(img)

## a pier from above: wet boards side by side, a dark gap between each, the nail-heads at the joists
func _planks() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 91
	var boards := 5
	var bw := 128 / boards
	for b in boards:
		var c := Color("#3e2e1e").lightened(r.randf_range(-0.12, 0.12))
		for xx in bw:
			for yy in 128:
				var cc := c.darkened(0.08 * sin(yy * 0.21 + b * 3.0) + 0.05 * r.randf())
				if xx >= bw - 2:
					cc = Color("#0a0c10")
				elif (yy == 10 or yy == 74) and (xx == 3 or xx == bw - 6):
					cc = Color("#121010")
				img.set_pixel(b * bw + xx, yy, cc)
	return ImageTexture.create_from_image(img)

## a roof seen from above: courses of tiles or slates, each a little different, with a dark seam under each course
func _courses(slate: bool) -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 77 if slate else 78
	var base := Color("#4a5260") if slate else Color("#7a4632")
	var rows := 8
	var cols := 6
	var rh := 256 / rows
	var cw := 256.0 / cols
	for row in rows:
		var off := (cw / 2.0) if row % 2 else 0.0
		for k in cols + 1:
			var c := base.lightened(r.randf_range(-0.08, 0.14)) if r.randf() < 0.5 else base.darkened(r.randf_range(0.0, 0.18))
			var x0 := int(k * cw - off)
			for yy in rh:
				var shade := 1.0 - 0.35 * float(yy) / rh  # each course lighter at its lower lip
				var cc := (c * shade) if slate else c.darkened(0.25 * float(yy) / rh)
				if yy >= rh - 3:
					cc = base.darkened(0.6)
				for xx in int(cw):
					var px := x0 + xx
					if px < 0 or px >= 256:
						continue
					var edge := xx < 2
					img.set_pixel(px, row * rh + yy, base.darkened(0.55) if edge else cc)
	return ImageTexture.create_from_image(img)

func _light() -> void:
	var t: String = look["time"]
	if t == "under" or t == "dark":
		env = Build.environment("dark" if t == "dark" else "tunnel")
	else:
		env = Build.environment("camp")
		var sm: ProceduralSkyMaterial = env.sky.sky_material
		match t:
			"day":
				sm.sky_top_color = Color("#4a6a8a")
				sm.sky_horizon_color = Color("#b8b4a0")
				sm.ground_horizon_color = Color("#6a6250")
				env.ambient_light_energy = 0.9
				# a light haze only: the fog is pale on a clear day, and any thicker it laid a milky film over the whole board
				env.fog_light_color = Color("#9a9a8a")
				env.fog_density = 0.0022
				env.volumetric_fog_density = 0.004
			"grey":
				sm.sky_top_color = Color("#3a3c42")
				sm.sky_horizon_color = Color("#7a7268")
				env.ambient_light_energy = 0.5
				env.fog_light_color = Color("#4e4a44")
				env.fog_density = 0.01
			"dusk":
				sm.sky_top_color = Color("#2a2a48")
				sm.sky_horizon_color = Color("#b87050")
				sm.ground_horizon_color = Color("#3a3440")
				env.ambient_light_energy = 0.55
				# thin and cool: the camp default fog, lit by the salmon horizon, washed a city at dusk
				# into one flat pink, roofs and street alike
				env.fog_light_color = Color("#3e3a4a")
				env.fog_density = 0.005
				env.volumetric_fog_density = 0.006
			"dawn":
				sm.sky_top_color = Color("#34405e")
				sm.sky_horizon_color = Color("#e0a27c")
				sm.ground_horizon_color = Color("#4a4048")
				env.ambient_light_energy = 0.62
				env.fog_light_color = Color("#7a6268")
				# thin, like the day's: any thicker and the pink haze washes the whole board pale
				env.fog_density = 0.005
			"night":
				sm.sky_top_color = Color("#06080f")
				sm.sky_horizon_color = Color("#1e2232")
				sm.ground_horizon_color = Color("#0c0c10")
				# the night sky is near black, so sky light left every wall turned from the moon a flat black
				# shape; a moonlit blue ambient keeps the faces of houses and tents readable
				env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
				env.ambient_light_color = Color("#34405e")
				env.ambient_light_energy = 0.75
				env.fog_light_color = Color("#161c2c")
				env.fog_density = 0.014
				env.volumetric_fog_albedo = Color("#3a4058")
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80
	match t:
		"day":
			sun.light_color = Color("#fff0d8")
			sun.light_energy = 1.35
			sun.rotation_degrees = Vector3(-52, 35, 0)
		"grey":
			sun.light_color = Color("#d8ccbc")
			sun.light_energy = 0.85
			sun.rotation_degrees = Vector3(-60, 20, 0)
		"dusk":
			sun.light_color = Color("#ffc29c")
			sun.light_energy = 0.9
			sun.rotation_degrees = Vector3(-19, -60, 0)
		"dawn":
			sun.light_color = Color("#ffc8a0")
			sun.light_energy = 0.9
			sun.rotation_degrees = Vector3(-16, 70, 0)
		"night":
			sun.light_color = Color("#8aa0d8")
			sun.light_energy = 0.5
			sun.rotation_degrees = Vector3(-48, 140, 0)
		_:
			sun.light_color = Color("#8a7a6a")
			sun.light_energy = 0.2
			sun.rotation_degrees = Vector3(-70, 30, 0)
			sun.shadow_enabled = false
	add_child(sun)

func _ground() -> void:
	var g: String = look["ground"]
	var w := W * T
	var h := H * T
	if look["wall"] == "void":
		# the roofs: the city falls away below, lit here and there from windows
		var below := Build.box(props, Vector3(w + 80, 0.2, h + 80), _m("black"), Vector3(0, -9, 0))
		below.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in 26:
			var p := Vector3(rng.randf_range(-w, w), -8.5, rng.randf_range(-h, h))
			if absf(p.x) < w / 2 + 2 and absf(p.z) < h / 2 + 2:
				continue
			_far_house(p + Vector3(0, -0.4, 0), rng.randf_range(3, 6), rng.randf_range(3.5, 7.0), rng.randf_range(3, 6))
			# lit windows below are a night thing: at dawn the city under the roofs is grey and waking
			if look["time"] == "night" and rng.randf() < 0.5:
				var l := OmniLight3D.new()
				l.light_color = Color("#ffb060")
				l.light_energy = 1.4
				l.omni_range = 7
				l.position = p + Vector3(0, 5, 0)
				props.add_child(l)
		if look["time"] != "night":
			return
		# the blue haze: gas-lit streets glow up between the roofs
		for i in 8:
			var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
			var hz := OmniLight3D.new()
			hz.light_color = Color(0.42, 0.62, 1.0)
			hz.light_energy = 2.2
			hz.omni_range = 16
			hz.position = Vector3(cos(a) * (w / 2 + 3), -4.0, sin(a) * (h / 2 + 3))
			props.add_child(hz)
		env.fog_light_color = Color("#1c2a48")
		return
	var gm := _m(g)
	if not gm.uv1_triplanar:
		# map the ground in world space so the board and the land past it meet without a seam
		var wm: StandardMaterial3D = gm.duplicate()
		var d := gm.uv1_scale.x / (16.0 * T)
		wm.uv1_triplanar = true
		wm.uv1_world_triplanar = true
		wm.uv1_scale = Vector3(d, d, d)
		gm = wm
	if _shore >= 0:
		# the Lakefront: the lake fills the north of the map up to a stone quay; the quay runs on east, west and
		# south into the city, a good step above the water, its edge dressed with a kerb
		var zn := -h / 2.0 + _shore * T
		var far := 80.0
		var qy := Build.box(props, Vector3(w + 160, 1.0, far + h / 2.0 - zn), _m("cobble"), Vector3(0, -0.5, (zn + h / 2.0 + far) / 2.0))
		qy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var kerb := Build.box(props, Vector3(w + 160, 0.14, 0.45), _m("stone_dark"), Vector3(0, 0.07, zn + 0.22))
		kerb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the quay wall below the kerb, its stones dark with the wet
		for i in range(-int(w / 2) - 10, int(w / 2) + 11, 3):
			Build.box(props, Vector3(0.12, 0.6, 0.06), _m("wood_dark"), Vector3(float(i) + 0.5, -0.4, zn - 0.02))
		return
	if not dock:
		var fl := Build.box(props, Vector3(w, 0.2, h), gm, Vector3(0, -0.1, 0))
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the land goes on past the map's edge
	if decor.begins_with("lakefront"):
		# the quay runs back into the city to the north; the lake takes the rest
		var quay := Build.box(props, Vector3(w + 160, 0.2, 80), _m("cobble"), Vector3(0, -0.14, -h / 2 - 40))
		quay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# pilings where the quay meets the water
		for i in range(-int(h / 2), int(h / 2) + 1, 2):
			for side in [-1.0, 1.0]:
				Build.cyl(props, 0.18, 0.2, 1.4, _m("wood_dark"), Vector3(side * (w / 2 + 0.3), -0.3, float(i)), Vector3.ZERO, 8)
		for i in range(-int(w / 2), int(w / 2) + 1, 2):
			Build.cyl(props, 0.18, 0.2, 1.4, _m("wood_dark"), Vector3(float(i), -0.3, h / 2 + 0.3), Vector3.ZERO, 8)
		# boatmen's lanterns on posts along the water, so the quay reads at night
		var posts: Array = []
		for i in range(-int(w / 2) + 3, int(w / 2) - 1, 7):
			posts.append(Vector3(float(i), 0, h / 2 + 0.45))
		for i in range(-int(h / 2) + 3, int(h / 2) - 1, 7):
			posts.append(Vector3(-w / 2 - 0.45, 0, float(i)))
			posts.append(Vector3(w / 2 + 0.45, 0, float(i)))
		for pp in posts:
			Build.box(props, Vector3(0.12, 1.9, 0.12), _m("wood_dark"), pp + Vector3(0, 0.95, 0))
			Build.lantern(props, pp + Vector3(0, 2.0, 0), 1.5 if low else 2.0, 7.5, Color(1.0, 0.72, 0.42))
	elif look["time"] != "under" and look["time"] != "dark":
		var out := Build.box(props, Vector3(w + 160, 0.2, h + 160), gm, Vector3(0, -0.14, 0))
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var out2 := Build.box(props, Vector3(w + 160, 0.2, h + 160), _m("stone_dark"), Vector3(0, -0.14, 0))
		out2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _edges() -> void:
	var t: String = look["time"]
	if decor == "vault":
		_vault_pipes()
		return
	if decor == "barrow":
		_barrow_dress()
		return
	if decor == "inn" or decor == "room":
		_indoor_lights()
		return
	if t == "under" or t == "dark":
		# the tunnel's walls round the board, and the dark beyond them
		for side in [-1, 1]:
			for i in range(-1, H + 1):
				var p := tile_pos(-1 if side < 0 else W, i) + Vector3(side * 0.6, 0, 0)
				Build.rock(props, p + Vector3(0, 1.2, 0), 1.9, 5000 + i * 7 + side, _m("stone_dark" if t == "dark" else "stone"), 1.3)
		for side2 in [-1, 1]:
			for i in range(-1, W + 1):
				var p2 := tile_pos(i, -1 if side2 < 0 else H) + Vector3(0, 0, side2 * 0.6)
				Build.rock(props, p2 + Vector3(0, 1.2, 0), 1.9, 6000 + i * 7 + side2, _m("stone_dark" if t == "dark" else "stone"), 1.3)
		for i in range(0, H, 3):
			Build.lantern(props, tile_pos(-0.6, i) + Vector3(0, 2.3, 0), 1.1 if t == "under" else 0.4, 7.0, Color(1.0, 0.7, 0.4) if t == "under" else Color(0.55, 0.45, 0.9))
		return
	if look["wall"] == "house" or look["wall"] == "estate":
		# the city goes on beyond the street: a ring of roofs
		var lake := decor.begins_with("lakefront")
		if low and decor.begins_with("city"):
			# a fight in the city is a fight in a street: house fronts shoulder to shoulder down both sides and across
			# the far end, low enough to see over, the near end left open to the camera
			for i in range(-1, H - 1):
				for sx in [-1, W]:
					if rng.randf() < 0.12:
						continue
					_house(tile_pos(sx, i), rng.randf_range(4.0, 6.5))
			for i in range(0, W):
				if rng.randf() < 0.15:
					continue
				_house(tile_pos(i, -1), rng.randf_range(4.0, 6.5))
		if low and lake and _shore < 0:
			# a fight on the quay: a row of warehouse fronts across the far side, a tile back from the board, so the
			# quay reads as a waterfront under lit windows and not as an empty paved field running into the dark
			for i in range(0, W):
				if rng.randf() < 0.1:
					continue
				_house(tile_pos(i, -2), rng.randf_range(4.0, 6.0))
		if lake:
			# open water on three sides: the lake, dark and still, a little below the quay
			var water := Build.box(props, Vector3(W * T + 160, 0.1, H * T + 160), _lake(), Vector3(0, -0.7, 0))
			water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in 22:
			var a := float(i) / 22.0 * TAU
			if lake and _shore < 0 and sin(a) > -0.35:
				continue
			if lake and _shore >= 0 and sin(a) < 0.05:
				continue
			if sin(a) > 0.25 or (low and sin(a) > -0.2):
				# the side nearest the camera stays open, so nothing walls off the street; a fight board keeps only a few low roofs far off
				continue
			var p := Vector3(cos(a) * (W * T / 2 + 11 + rng.randf_range(0, 6)), 0, sin(a) * (H * T / 2 + 11 + rng.randf_range(0, 6)))
			var hh := rng.randf_range(3.5, 7.0)
			var bw := rng.randf_range(4, 6.5)
			var bd := rng.randf_range(4, 6.5)
			if low:
				hh = rng.randf_range(2.0, 2.8)
				bw = rng.randf_range(2.6, 3.6)
				bd = rng.randf_range(2.6, 3.6)
			Build.box(props, Vector3(bw, hh, bd), _m("brick" if i % 3 else "plaster"), p + Vector3(0, hh / 2, 0))
			# a pitched roof, so the city around reads as houses and not as blocks
			var pr := PrismMesh.new()
			var rh := 1.0 if low else 1.6
			pr.size = Vector3(bw + 0.4, rh, bd + 0.4)
			Build.mesh(props, pr, _m("roof"), p + Vector3(0, hh + rh / 2, 0), Vector3(0, PI / 2 if i % 2 else 0.0, 0))
		if low and decor.begins_with("city") and not lake:
			# behind the house fronts the city goes on: back-to-back roofs filling the ground either side and beyond the far
			# end, so the street sits in a town and not on an empty paved field. Low, and never on the camera's side.
			var x0 := W * T / 2 + T + 1.9
			var zf := -H * T / 2 - T - 1.9
			var spots: Array = []
			for col in 3:
				var z := zf - col * 3.6
				while z < H * T / 2 - 1.0:
					for sx2 in [-1.0, 1.0]:
						spots.append(Vector3(sx2 * (x0 + col * 3.6), 0, z))
					z += 3.5
			for col2 in 3:
				var xx := -x0 - 3.6
				while xx < x0 + 3.6:
					spots.append(Vector3(xx, 0, zf - col2 * 3.6))
					xx += 3.5
			for sp0 in spots:
				if rng.randf() < 0.12:
					continue
				var q: Vector3 = sp0 + Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
				var bh := rng.randf_range(2.2, 3.4)
				var bs := Vector3(rng.randf_range(2.8, 3.4), bh, rng.randf_range(2.8, 3.4))
				var bx := Build.box(props, bs, _m("brick" if rng.randf() < 0.6 else "plaster"), q + Vector3(0, bh / 2, 0))
				bx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var pr2 := PrismMesh.new()
				pr2.size = Vector3(bs.x + 0.3, 1.0, bs.z + 0.3)
				var rm := Build.mesh(props, pr2, _m("roof_slate" if rng.randf() < 0.4 else "roof"), q + Vector3(0, bh + 0.5, 0), Vector3(0, PI / 2 if rng.randf() < 0.5 else 0.0, 0))
				if rm is GeometryInstance3D:
					(rm as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif look["ground"] in ["grass", "heath"]:
		for i in 40:
			var a := rng.randf() * TAU
			var r := rng.randf_range(W * T / 2 + 6, W * T / 2 + 40)
			var p := Vector3(cos(a) * r, 0, sin(a) * r * 0.8)
			if rng.randf() < 0.5:
				Build.rock(props, p + Vector3(0, 0.3, 0), rng.randf_range(0.8, 2.4), rng.randi() % 9000, _m("stone"), 0.6)
			else:
				_bush(p, rng.randf_range(0.8, 1.6))
		# far hills
		for i in 9:
			var a := float(i) / 9.0 * TAU + rng.randf() * 0.3
			var p := Vector3(cos(a) * 110, -6, sin(a) * 110)
			var hill := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = rng.randf_range(30, 55)
			sm.height = sm.radius * 0.7
			hill.mesh = sm
			hill.material_override = _m(look["ground"])
			hill.position = p
			hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			props.add_child(hill)
	if decor == "quorl_hill":
		# the Black Moranth's quorls folded down on the brown grass round the hill, long and lacquered, wings like oiled paper
		var spots := 0
		for i in 60:
			if spots >= 11:
				break
			var a := rng.randf() * TAU
			if sin(a) > 0.3:
				continue
			var p := Vector3(cos(a) * (W * T / 2.0 + rng.randf_range(2.5, 14.0)), 0, sin(a) * (H * T / 2.0 + rng.randf_range(2.5, 12.0)))
			_quorl(p, rng.randf() * TAU)
			spots += 1
	if decor == "camp_night" and low:
		# the tent lines go on past the fight: rows of canvas and a few fires round the board, so a night fight in camp
		# stands in the camp, warm-lit, and not on an empty blue field
		var hw := W * T / 2.0
		var hh2 := H * T / 2.0
		var slots: Array = []
		for gx in range(-7, 8):
			for gz in range(-6, 4):
				var sp := Vector3(gx * 3.2 + rng.randf_range(-0.5, 0.5), 0, gz * 3.4 + rng.randf_range(-0.5, 0.5))
				# outside the board and its palisade, and never on the camera's side
				if absf(sp.x) < hw + 3.0 and absf(sp.z) < hh2 + 3.0:
					continue
				if sp.z > hh2 - 1.0:
					continue
				slots.append(sp)
		var fires: Array = []
		for k in 3:
			var fa := PI * (0.15 + 0.35 * k)
			fires.append(Vector3(cos(fa) * (hw + 4.5), 0, -sin(fa) * (hh2 + 3.5)))
		for sp in slots:
			if rng.randf() < 0.45:
				continue
			var clear := true
			for fp in fires:
				if (fp as Vector3).distance_to(sp) < 2.8:
					clear = false
			if clear:
				_tent(sp, rng.randf() < 0.3)
		for fp in fires:
			_flames.append(Build.fire(props, fp, 1.1))
	if decor == "pale" or decor == "camp_night":
		# the ruined city of Pale up the slope
		for i in 14:
			var p := Vector3(rng.randf_range(-W * T, W * T), 0, -H * T / 2 - rng.randf_range(10, 34))
			var hh := rng.randf_range(3, 11)
			Build.box(props, Vector3(rng.randf_range(3, 6), hh, rng.randf_range(3, 6)), _m("pale_stone"), p + Vector3(0, hh / 2 - 0.5, 0), Vector3(0, rng.randf(), rng.randf_range(-0.08, 0.08)))

# ---------------------------------------------------------------- one tile

func _tile(x: int, y: int, c: String) -> void:
	var p := tile_pos(x, y)
	var j := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
	var wall: String = look["wall"]
	if dock:
		if c == "#":
			# open water: the lake shows through, with a mooring post now and then at the quay's edge
			if rng.randf() < 0.3:
				var mp := p + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
				Build.cyl(props, 0.16, 0.19, 1.3, _m("wood_dark"), mp + Vector3(0, -0.1, 0), Vector3.ZERO, 8)
			return
		# the quay: stone set over the lake, or a pier of wet planks where the map has them
		var q := Build.box(props, Vector3(T, 0.8, T), _m("pier" if c == "," else "quay"), p + Vector3(0, -0.4, 0))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if c == ",":
			for sx in [-0.45, 0.45]:
				Build.cyl(props, 0.12, 0.12, 1.1, _m("wood_dark"), p + Vector3(sx * T, -0.6, T * 0.45), Vector3.ZERO, 6)
	match c:
		"#":
			_wall(x, y, p, wall)
		"1":
			# a bank of turf: a rounded hummock of earth and grass, not a block
			var b := Build.mesh(props, Build.rock_mesh(rng.randi() % 9999, 1.2, 0.08, 0.6), _m("turf"), p + Vector3(0, 0.0, 0), Vector3(0, rng.randf() * TAU, 0))
			b.scale = Vector3(rng.randf_range(1.15, 1.4), rng.randf_range(0.8, 1.15), rng.randf_range(1.15, 1.4))
			# keep the bank's surface as world points so the meadow grass can stand on it
			var verts: PackedVector3Array = b.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var wv := PackedVector3Array()
			for v in verts:
				wv.append(b.transform * v)
			_bank_top[Vector2i(x, y)] = wv
			# the meadow grass grows over the bank (see _meadow_grass), and now and then a grey stone heaving out of it
			if rng.randf() < 0.3:
				Build.rock(props, p + Vector3(rng.randf_range(-0.5, 0.5), 0.45, rng.randf_range(-0.5, 0.5)), 0.32, rng.randi() % 9999, _m("lichen_stone"), 0.6)
			if rng.randf() < 0.5:
				_bush(p + j * 0.5 + Vector3(0, 0.55, 0), 0.6)
		"2":
			for i in 3:
				_bush(p + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.6, 1.0))
		"3":
			Build.rubble(props, p, 0.9, 7, rng.randi() % 9999, _m("pale_stone" if decor == "pale" else "stone"))
		"4", "r":
			Build.rock(props, p + j + Vector3(0, 0.45, 0), rng.randf_range(0.7, 1.05) if c == "4" else 0.55, rng.randi() % 9999, _m("stone"), 0.75)
		"5":
			_tree(p + j, true)
		"6", "=":
			_tent(p, c == "6")
		"C":
			if wall == "void":
				_chimney(p)
			else:
				_tent(p, true, 1.35)
		"7", "W":
			_wagon(p, y % 2 == 0)
		"8":
			_crates(x, p)
		"9":
			_stall(p)
		"0", "F":
			_flames.append(Build.fire(props, p, 1.0))
		"B":
			if wall == "palisade" or decor == "pale":
				_flames.append(Build.fire(props, p, 0.8))
			else:
				_brazier(p)
		"@":
			# horses on a picket line stand side by side, near enough the same way
			var ha := rng.randf() * TAU
			var side := Vector3(cos(ha), 0, -sin(ha)) * 0.5
			if rng.randf() < 0.5:
				_horse(p - side, ha)
				_horse(p + side, ha + rng.randf_range(-0.3, 0.3))
			else:
				_horse(p + j * 0.3, ha)
		"%":
			Build.box(props, Vector3(1.6, 0.1, 0.1), _m("wood"), p + Vector3(0, 1.3, 0))
			for i in 5:
				Build.cyl(props, 0.025, 0.025, 2.0, _m("wood"), p + Vector3(-0.7 + i * 0.35, 1.0, 0.1), Vector3(-0.2, 0, 0), 6)
		"$":
			for i in 5:
				Build.cyl(props, 0.05, 0.05, rng.randf_range(0.3, 0.6), _m("bone"), p + Vector3(rng.randf_range(-0.7, 0.7), 0.06, rng.randf_range(-0.7, 0.7)), Vector3(PI / 2, rng.randf() * TAU, 0), 6)
		"&":
			Build.cyl(props, 0.8, 0.85, 0.8, _m("stone"), p + Vector3(0, 0.4, 0), Vector3.ZERO, 16)
			Build.cyl(props, 0.6, 0.6, 0.82, _m("black"), p + Vector3(0, 0.42, 0), Vector3.ZERO, 16)
			Build.box(props, Vector3(0.1, 1.8, 0.1), _m("wood"), p + Vector3(-0.7, 0.9, 0))
			Build.box(props, Vector3(0.1, 1.8, 0.1), _m("wood"), p + Vector3(0.7, 0.9, 0))
			Build.box(props, Vector3(1.6, 0.1, 0.1), _m("wood"), p + Vector3(0, 1.8, 0))
		"!", "L", "l":
			if c == "L" and _daru():
				_gaslamp(p)
				return
			_lamp_post(p, c == "l")
		"_":
			_road(p, x, y)
		":":
			# trampled ground: a couple of soft overlapping scuffs of bare earth, never a square
			for k in 1:
				var pm := PlaneMesh.new()
				pm.size = Vector2(2.9, 2.9)
				var tp := Build.mesh(props, pm, _tramp(), p + Vector3(rng.randf_range(-0.25, 0.25), 0.012, rng.randf_range(-0.25, 0.25)), Vector3(0, rng.randf() * TAU, 0), Vector3(rng.randf_range(0.95, 1.25), 1.0, rng.randf_range(0.75, 1.0)), false)
			if rng.randf() < 0.6:
				Build.rock(props, p + j * 0.6 + Vector3(0, 0.02, 0), rng.randf_range(0.08, 0.14), rng.randi() % 9999, _m("stone_dark"), 0.4)
		"*":
			for i in 4:
				_tuft(p + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8)))
		"T":
			if decor == "pale":
				# the tunnel mouth: a black opening into the rubble, a timber frame with braces holding it, cribbing
				# stacked either side, the spoil they've dug heaped by it, and a lantern hung at the lintel
				Build.rock(props, p + Vector3(0, 0.8, -1.75), 1.2, 9001, _m("pale_stone"), 0.85)
				Build.box(props, Vector3(1.3, 1.75, 0.9), _m("hole"), p + Vector3(0, 0.87, -0.55))
				var mouth := Build.cyl(props, 1.0, 1.0, 0.01, _m("scuff"), p + Vector3(0, 0.012, 0.35), Vector3.ZERO, 16)
				mouth.scale = Vector3(1.0, 1.0, 0.7)
				mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for sx in [-0.75, 0.75]:
					Build.box(props, Vector3(0.2, 1.85, 0.2), _m("wood"), p + Vector3(sx, 0.92, -0.08))
					# a brace from post to ground
					Build.box(props, Vector3(0.1, 1.0, 0.1), _m("wood_dark"), p + Vector3(sx * 1.25, 0.45, -0.05), Vector3(0, 0, sx * 0.75))
					# cribbing: short logs laid crosswise, three high
					for k in 3:
						Build.cyl(props, 0.09, 0.09, 0.7, _m("wood_dark"), p + Vector3(sx * 1.35, 0.1 + k * 0.18, -0.45 + (k % 2) * 0.05), Vector3(PI / 2, 0, 0), 6)
				Build.box(props, Vector3(1.9, 0.22, 0.24), _m("wood"), p + Vector3(0, 1.93, -0.08))
				Build.box(props, Vector3(0.12, 0.18, 0.3), _m("wood_dark"), p + Vector3(0.45, 1.75, -0.08))
				Build.cyl(props, 0.012, 0.012, 0.3, _m("rope"), p + Vector3(-0.5, 1.67, 0.08), Vector3.ZERO, 4)
				Build.lantern(props, p + Vector3(-0.5, 1.45, 0.08), 1.0, 5.5, Color(1.0, 0.7, 0.4))
				var heap := Build.mesh(props, Build.rock_mesh(9002, 0.7, 0.15, 0.45), _m("mud"), p + Vector3(1.15, 0.05, 0.75), Vector3(0, 0.4, 0))
				heap.scale = Vector3(1.0, 0.8, 0.8)
			else:
				_tree(p + j, false)
				if decor == "estate_night":
					# the Fete's lanterns hung in the trees, like little lit rooms
					for k in 2:
						var a := rng.randf() * TAU
						var lp := p + j + Vector3(cos(a) * 1.45, 1.9 + k * 0.3, sin(a) * 1.45)
						# the cord runs up into the crown, so the lantern hangs from a bough and doesn't float
						var cl := 3.0 - (lp.y - (p + j).y) - 0.1
						Build.box(props, Vector3(0.02, cl, 0.02), _m("rope"), lp + Vector3(0, 0.1 + cl / 2, 0))
						Build.lantern(props, lp, 0.9, 5.0, Color(1.0, 0.72, 0.42) if k == 0 else Color(1.0, 0.55, 0.35))
		"A":
			if wall == "hedge" or decor.begins_with("estate"):
				_tree(p + j, false, 0.7)
			else:
				_house(p, 3.5)
		"R":
			# what's left of a house: dressed blocks thrown down and broken, a burnt roof beam across them,
			# chips and grit round the foot of the heap
			for i in rng.randi_range(3, 5):
				var bs := Vector3(rng.randf_range(0.45, 1.0), rng.randf_range(0.3, 0.6), rng.randf_range(0.4, 0.7))
				var bp := p + Vector3(rng.randf_range(-0.55, 0.55), bs.y / 2.0 - 0.05 + (0.3 if i > 2 else 0.0), rng.randf_range(-0.55, 0.55))
				var bl := Build.box(props, bs, _m("pale_stone"), bp, Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
				# a broken corner knocked off, so the block isn't a clean cube
				if rng.randf() < 0.6:
					Build.rock(props, bp + Vector3(rng.randf_range(-0.3, 0.3), bs.y * 0.5, rng.randf_range(-0.2, 0.2)), 0.16, rng.randi() % 9999, _m("pale_stone"), 0.7)
			if rng.randf() < 0.55:
				var ba := rng.randf() * TAU
				var beam := Build.box(props, Vector3(0.22, 0.2, rng.randf_range(1.4, 2.0)), _m("charred"), p + Vector3(0, 0.45, 0), Vector3(rng.randf_range(0.15, 0.35), ba, 0.1))
				beam.position.y = 0.4
			for k in 5:
				Build.box(props, Vector3(0.12, 0.06, 0.1), _m("pale_stone"), p + Vector3(rng.randf_range(-0.9, 0.9), 0.03, rng.randf_range(-0.9, 0.9)), Vector3(0, rng.randf() * TAU, 0))
		"P", "o", "H":
			if c == "H" and decor.begins_with("city"):
				_street_hole(p)
				return
			if c == "P" and (decor == "pale" or decor == "camp_night"):
				_burial_pit(p, x, y)
				return
			if c == "o" and decor.begins_with("city"):
				_tan_pit(p)
				return
			Build.box(props, Vector3(T * 0.86, 0.04, T * 0.86), _m("pit"), p + Vector3(0, 0.02, 0))
			for k in 4:
				Build.rock(props, p + Vector3(cos(k * 1.6) * 0.9, 0.15, sin(k * 1.6) * 0.9), 0.45, rng.randi() % 9999, _m("mud" if c != "o" else "stone"), 0.4)
		"~":
			if _shore >= 0:
				return
			if decor.begins_with("lakefront"):
				var wa := Build.box(props, Vector3(T, 0.05, T), _m("water"), p + Vector3(0, -0.05, 0))
				wa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif decor == "pale" or decor == "camp_night":
				return  # the crater is built whole, over all its tiles
			else:
				var cr := Build.box(props, Vector3(T, 0.03, T), _m("pit"), p + Vector3(0, 0.0, 0))
				cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				Build.rock(props, p + j + Vector3(0, 0.1, 0), 0.5, rng.randi() % 9999, _m("stone_dark"), 0.3)
		"x":
			if wall == "void":
				_barrel(p + j * 0.6)
			elif decor.begins_with("city") or decor.begins_with("roof"):
				_cordon_post(p, x, y)
			else:
				_stake(p + j * 0.4)
		"M":
			if _cell(x + 1, y) == "M" and _cell(x, y + 1) == "M" and _cell(x + 1, y + 1) == "M":
				if _cell(x - 1, y) != "M" and _cell(x, y - 1) != "M":
					_barrow(p + Vector3(T / 2, 0, T / 2))
				return
			if (_cell(x - 1, y) == "M" and _cell(x - 1, y + 1) == "M" and _cell(x, y + 1) == "M") \
					or (_cell(x, y - 1) == "M" and _cell(x + 1, y - 1) == "M" and _cell(x + 1, y) == "M") \
					or (_cell(x - 1, y - 1) == "M" and _cell(x, y - 1) == "M" and _cell(x - 1, y) == "M"):
				return
			# a barrow stone: a rough grey standing stone, weathered round, each a different height and lean,
			# a little bank of turf at its foot and lichen on its weather side
			var sh := rng.randf_range(2.0, 3.2)
			var rs := Build.rock(props, p + j * 0.3 + Vector3(0, 0.0, 0), rng.randf_range(0.42, 0.55), rng.randi() % 9999, _m("barrow_stone"), 1.0)
			rs.scale = Vector3(1.0, sh, rng.randf_range(0.55, 0.75))
			rs.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
			var bank := Build.rock(props, p + j * 0.3 + Vector3(0, -0.1, 0), 0.6, rng.randi() % 9999, _m("turf"), 0.35)
			bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"D":
			_wall(x, y, p, wall if wall in ["house", "estate"] else "house")
			Build.box(props, Vector3(1.0, 1.9, 0.1), _m("wood_dark"), p + Vector3(0, 0.95, T / 2 + 0.02))
			Build.lantern(props, p + Vector3(0.75, 2.3, T / 2 + 0.2), 1.0, 5.0)
		"g":
			for sx in [-0.85, 0.85]:
				Build.box(props, Vector3(0.4, 2.8, 0.4), _m("stone"), p + Vector3(sx, 1.4, 0))
			for i in 6:
				Build.box(props, Vector3(0.05, 2.2, 0.05), _m("iron"), p + Vector3(-0.55 + i * 0.22, 1.1, 0))
			blocked[Vector2i(x, y)] = false
		"b":
			Build.box(props, Vector3(1.5, 0.1, 0.45), _m("wood"), p + Vector3(0, 0.45, 0))
			Build.box(props, Vector3(0.1, 0.45, 0.4), _m("iron"), p + Vector3(-0.6, 0.22, 0))
			Build.box(props, Vector3(0.1, 0.45, 0.4), _m("iron"), p + Vector3(0.6, 0.22, 0))
		"s":
			# a statue of a soldier on a moulded plinth, the whole figure one carved stone
			var stone := "marble" if decor.begins_with("estate") else "pale_stone"
			Build.box(props, Vector3(1.0, 0.14, 1.0), _m(stone), p + Vector3(0, 0.07, 0))
			Build.box(props, Vector3(0.82, 0.56, 0.82), _m(stone), p + Vector3(0, 0.42, 0))
			Build.box(props, Vector3(0.96, 0.12, 0.96), _m(stone), p + Vector3(0, 0.76, 0))
			var f := Fig.new().setup({"skin": Color("#a8a49a"), "cloth": Color("#9a968c"), "trim": Color("#8a867c"), "hair": Color("#9a968c"), "armour": Color("#9a968c"), "helm": "full", "weapon": "spear", "build": 1.1}, "")
			f.position = p + Vector3(0, 0.82, 0)
			f.rotation.y = PI if y < H / 2 else 0.0
			props.add_child(f)
			f.set_process(false)
			_carve(f, _m(stone))
		"t":
			# cover that blocks a step and not a shot: a table where people eat, a drying frame in a tannery,
			# and anywhere else in the city, on a quay or in a yard, crates and a barrel stacked against a wall
			if decor.begins_with("estate") or decor in ["inn", "room"]:
				Build.box(props, Vector3(1.5, 0.08, 0.9), _m("wood"), p + Vector3(0, 0.8, 0))
				for sx in [-0.6, 0.6]:
					for sz in [-0.35, 0.35]:
						Build.box(props, Vector3(0.08, 0.8, 0.08), _m("wood"), p + Vector3(sx, 0.4, sz))
				_table_set(p, decor.begins_with("estate"))
			elif _area.begins_with("The tanners"):
				_drying_frame(p)
			else:
				_crates(x, p)
				if rng.randf() < 0.7:
					_barrel(p + Vector3(0.45, 0, -0.45))
		"h":
			var hn := Node3D.new()
			hn.position = p
			props.add_child(hn)
			_hedge(hn, 1.4, 0.8)
		"f":
			# a block of fountain tiles is one fountain: built once, from its top-left tile, across the whole block
			if _cell(x - 1, y) == "f" or _cell(x, y - 1) == "f":
				return
			var fw := 1
			while _cell(x + fw, y) == "f":
				fw += 1
			var fh := 1
			while _cell(x, y + fh) == "f":
				fh += 1
			var fc := p + Vector3((fw - 1) * T / 2.0, 0, (fh - 1) * T / 2.0)
			var fr := minf(fw, fh) * T * 0.47
			if fr < T * 0.6:
				Build.cyl(props, 0.95, 1.0, 0.5, _m("flag"), p + Vector3(0, 0.25, 0), Vector3.ZERO, 20)
				Build.cyl(props, 0.85, 0.85, 0.52, _pool_m(), p + Vector3(0, 0.27, 0), Vector3.ZERO, 20)
				Build.cyl(props, 0.12, 0.16, 1.4, _m("flag"), p + Vector3(0, 0.7, 0), Vector3.ZERO, 10)
				return
			# a wide basin with a lip, a stem, an upper bowl, and a little spire the water falls from
			Build.cyl(props, fr, fr + 0.08, 0.55, _m("flag"), fc + Vector3(0, 0.275, 0), Vector3.ZERO, 32)
			Build.cyl(props, fr - 0.16, fr - 0.16, 0.5, _pool_m(), fc + Vector3(0, 0.25, 0), Vector3.ZERO, 32)
			Build.cyl(props, 0.28, 0.4, 1.3, _m("flag"), fc + Vector3(0, 0.95, 0), Vector3.ZERO, 14)
			Build.cyl(props, 0.95, 0.35, 0.3, _m("flag"), fc + Vector3(0, 1.7, 0), Vector3.ZERO, 24)
			Build.cyl(props, 0.82, 0.82, 0.32, _pool_m(), fc + Vector3(0, 1.72, 0), Vector3.ZERO, 24)
			Build.cyl(props, 0.06, 0.14, 0.9, _m("flag"), fc + Vector3(0, 2.2, 0), Vector3.ZERO, 10)
			if decor != "estate_storm":
				_spray(fc)
		"w":
			var po := Build.box(props, Vector3(T, 0.05, T), _pool_m() if decor.begins_with("estate") else _m("water"), p + Vector3(0, -0.01, 0))
			po.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if decor.begins_with("estate"):
				# an ornamental pond: a dressed stone kerb round its edge
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if _cell(x + d.x, y + d.y) != "w":
						var along: bool = d.y != 0
						Build.box(props, Vector3(T + 0.3 if along else 0.3, 0.22, 0.3 if along else T + 0.3), _m("flag"), p + Vector3(d.x * (T / 2.0), 0.11, d.y * (T / 2.0)))
						# reeds standing in the shallows along the kerb
						if rng.randf() < 0.5:
							var rb := p + Vector3(d.x * (T / 2.0 - 0.3), 0, d.y * (T / 2.0 - 0.3)) + Vector3(0 if not along else rng.randf_range(-0.5, 0.5), 0, 0 if along else rng.randf_range(-0.5, 0.5))
							for k in rng.randi_range(5, 8):
								var rh := rng.randf_range(0.5, 0.95)
								Build.cyl(props, 0.008, 0.016, rh, _m("reed"), rb + Vector3(rng.randf_range(-0.18, 0.18), rh / 2.0, rng.randf_range(-0.18, 0.18)), Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15)), 4)
				# lily pads afloat, now and then a pale flower among them
				for k in rng.randi_range(2, 5):
					var lp := p + Vector3(rng.randf_range(-0.75, 0.75), 0.022, rng.randf_range(-0.75, 0.75))
					var pad := Build.cyl(props, 1.0, 1.0, 0.01, _m("lily"), lp, Vector3(0, rng.randf() * TAU, 0), 12)
					var r0 := rng.randf_range(0.1, 0.19)
					pad.scale = Vector3(r0, 1.0, r0)
					pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if rng.randf() < 0.25:
						for q in 5:
							var a := q * TAU / 5.0
							Build.box(props, Vector3(0.05, 0.02, 0.025), _m("blossom"), lp + Vector3(cos(a) * 0.03, 0.03, sin(a) * 0.03), Vector3(0.4, -a, 0))
		"p":
			if _shore >= 0 and y < _shore:
				# a jetty out over the lake: planks on a frame, piles going down into the water
				Build.box(props, Vector3(T * 0.7, 0.12, T + 0.02), _m("pier"), p + Vector3(0, -0.06, 0))
				for sx in [-0.62, 0.62]:
					Build.cyl(props, 0.1, 0.11, 1.0, _m("wood_dark"), p + Vector3(sx, -0.55, -0.6), Vector3.ZERO, 6)
				if _cell(x, y - 1) != "p":
					# the jetty's end: two tall mooring posts
					for sx in [-0.62, 0.62]:
						Build.cyl(props, 0.1, 0.11, 1.9, _m("wood_dark"), p + Vector3(sx, -0.1, -T / 2 + 0.1), Vector3.ZERO, 6)
				return
			var pl := Build.box(props, Vector3(T * 0.95, 0.12, T * 0.7), _m("plank"), p + Vector3(0, 0.06 if wall != "void" else -0.02, 0), Vector3(0, rng.randf_range(-0.05, 0.05), 0))
			pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		"S":
			Build.box(props, Vector3(1.2, 0.3, 1.2), _m("wood_dark"), p + Vector3(0, 0.15, 0))
			var gl := Build.box(props, Vector3(1.0, 0.32, 1.0), _m("glow"), p + Vector3(0, 0.16, 0))
			gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"n":
			if _shore >= 0:
				# boats two tiles long are one longer boat, built from the first tile
				if _cell(x, y - 1) == "n":
					return
				var two := _cell(x, y + 1) == "n"
				_boat(p + Vector3(rng.randf_range(-0.12, 0.12), -0.62, T / 2.0 if two else 0.0), rng.randf_range(-0.1, 0.1), 1.9 if two else 1.0)
				return
			var boat := Build.box(props, Vector3(1.0, 0.45, 2.6), _m("wood"), p + Vector3(0, 0.05, 0), Vector3(0, 0.3, 0))
			boat.scale = Vector3(1, 1, 1)
		"k":
			Build.cyl(props, 0.18, 0.22, 0.8, _m("iron"), p + Vector3(0, 0.4, 0))
		"Z":
			# the barrow's slab: one block of stone, built once from the first tile of the run
			if _cell(x - 1, y) == "Z":
				return
			var zl := 1
			while _cell(x + zl, y) == "Z":
				zl += 1
			var zc := p + Vector3((zl - 1) * T / 2.0, 0, 0)
			Build.box(props, Vector3(zl * T - 0.5, 0.55, T * 0.62), _m("stone_dark"), zc + Vector3(0, 0.275, 0))
			var top := Build.box(props, Vector3(zl * T - 0.25, 0.22, T * 0.78), _m("stone"), zc + Vector3(0, 0.66, 0))
			top.rotation.y = rng.randf_range(-0.03, 0.03)
			if decor == "barrow":
				_bier(zc + Vector3(0, 0.77, 0), zl * T - 0.25)
				# a capstone has slipped, and a thin grey shaft of daylight comes down through the gap onto the dead
				var shaft := SpotLight3D.new()
				shaft.light_color = Color(0.78, 0.84, 1.0)
				shaft.light_energy = 3.2
				shaft.spot_range = 9.0
				shaft.spot_angle = 16.0
				shaft.spot_attenuation = 0.6
				shaft.shadow_enabled = true
				shaft.shadow_bias = 0.12
				shaft.shadow_normal_bias = 2.0
				shaft.position = zc + Vector3(0.3, 6.5, -0.4)
				props.add_child(shaft)
				shaft.look_at_from_position(shaft.position, zc + Vector3(0, 0.7, 0), Vector3.FORWARD)
				_smoke_col(zc + Vector3(0, 1.2, 0), 1.0, 0.02, 0.04, 30, 7.0, Color(0.85, 0.9, 1.0, 0.45))
		"Q":
			# a run of the bar: a solid counter with a dark top, and a mug or two left on it
			Build.box(props, Vector3(T, 1.05, 0.8), _m("wood_dark"), p + Vector3(0, 0.525, 0.3))
			Build.box(props, Vector3(T + 0.02, 0.08, 0.95), _m("bar_top"), p + Vector3(0, 1.09, 0.3))
			for i in rng.randi_range(1, 2):
				Build.cyl(props, 0.08, 0.07, 0.18, _m("pipe"), p + Vector3(rng.randf_range(-0.7, 0.7), 1.22, 0.3 + rng.randf_range(-0.2, 0.2)), Vector3.ZERO, 8)
			# the shelf on the wall behind the bar, bottles of every colour on it
			Build.box(props, Vector3(T, 0.06, 0.32), _m("wood_dark"), p + Vector3(0, 1.75, -T / 2 + 0.16))
			for i in 5:
				var bm := _m(["bottle_g", "bottle_b", "bottle_r"][rng.randi() % 3])
				var bh := rng.randf_range(0.26, 0.38)
				Build.cyl(props, 0.06, 0.07, bh, bm, p + Vector3(-0.8 + i * 0.4 + rng.randf_range(-0.05, 0.05), 1.78 + bh / 2, -T / 2 + 0.16), Vector3.ZERO, 8).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if x == 3:
				Build.lantern(props, p + Vector3(0, 2.5, 0.3), 1.6, 6.5, Color(1.0, 0.72, 0.42))
		"K":
			# the hearth: built into the wall, a stone surround and mantel, the fire in its mouth
			_wall(x, y, p, wall)
			var face := p + Vector3(0, 0, T / 2 + 0.05)
			_hearth_at = face
			# jambs and a lintel round an open mouth, a sooty firebox behind it, logs on the fire-dogs, a
			# hearthstone on the floor in front; the fire burns inside, not in front of the stone
			var ow := T * 0.6
			var jw := (T * 0.95 - ow) / 2.0
			for side in [-1, 1]:
				Build.box(props, Vector3(jw, 1.5, 0.5), _m("stone"), face + Vector3(side * (ow + jw) / 2.0, 0.75, 0.15))
				Build.box(props, Vector3(0.05, 0.95, 0.42), _m("black"), face + Vector3(side * (ow / 2.0 - 0.025), 0.475, 0.12))
			Build.box(props, Vector3(T * 0.95, 0.55, 0.5), _m("stone"), face + Vector3(0, 1.225, 0.15))
			Build.box(props, Vector3(T * 1.1, 0.16, 0.7), _m("stone_dark"), face + Vector3(0, 1.55, 0.2))
			Build.box(props, Vector3(ow, 0.95, 0.08), _m("black"), face + Vector3(0, 0.475, -0.06)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Build.box(props, Vector3(ow, 0.03, 0.42), _m("black"), face + Vector3(0, 0.015, 0.12))
			Build.box(props, Vector3(T * 1.15, 0.05, 0.62), _m("stone_dark"), face + Vector3(0, 0.025, 0.66))
			for i in 3:
				var lg := Build.cyl(props, 0.065, 0.075, 0.95, _m("wood_dark"), face + Vector3(-0.08 + i * 0.08, 0.1 + (0.08 if i == 1 else 0.0), 0.16 + (i - 1) * 0.06), Vector3(0, 0, PI / 2), 8)
				lg.rotation.y = (i - 1) * 0.35
			var coal := StandardMaterial3D.new()
			coal.albedo_color = Color(0.25, 0.08, 0.02)
			coal.emission_enabled = true
			coal.emission = Color(1.0, 0.35, 0.08)
			coal.emission_energy_multiplier = 1.6
			Build.box(props, Vector3(0.7, 0.05, 0.28), coal, face + Vector3(0, 0.045, 0.15)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hl := Build.fire(props, face + Vector3(0, 0.12, 0.17), 0.72, false)
			for ch in hl.get_parent().get_children():
				if ch is GPUParticles3D: (ch as GPUParticles3D).lifetime = 0.6  # flames stay under the lintel
			_flames.append(hl)
		"U":
			for i in rng.randi_range(1, 2):
				var bp := p + Vector3(rng.randf_range(-0.45, 0.45), 0.5, rng.randf_range(-0.45, 0.45))
				Build.cyl(props, 0.34, 0.34, 1.0, _m("wood"), bp, Vector3.ZERO, 14)
				for hy in [-0.32, 0.32]:
					Build.cyl(props, 0.36, 0.36, 0.06, _m("iron"), bp + Vector3(0, hy, 0), Vector3.ZERO, 14)
		"Y":
			# a narrow bed: a frame, a straw mattress, a red blanket half off it
			Build.box(props, Vector3(1.0, 0.4, 1.9), _m("wood_dark"), p + Vector3(0, 0.2, 0))
			Build.box(props, Vector3(0.9, 0.16, 1.8), _m("linen"), p + Vector3(0, 0.46, 0))
			Build.box(props, Vector3(0.94, 0.06, 1.1), _m("blanket"), p + Vector3(0.02, 0.56, 0.3), Vector3(0, 0.05, 0.04))
			Build.box(props, Vector3(0.6, 0.12, 0.3), _m("linen"), p + Vector3(0, 0.58, -0.7))
			# a nightstand at the bed's head with a candle burning on it
			var ns := p + Vector3(0.78, 0, -0.62)
			Build.box(props, Vector3(0.42, 0.55, 0.4), _m("wood_dark"), ns + Vector3(0, 0.275, 0))
			Build.box(props, Vector3(0.46, 0.04, 0.44), _m("wood"), ns + Vector3(0, 0.57, 0))
			_candle(ns + Vector3(0.04, 0.59, 0.02))
		"<", ">", "^", "v":
			_exit_mark(p, c)
	if wall == "void" and c in [".", ",", "<", ">", "*", "x", "4", "&", "8", "C", "S"]:
		# a roof under each walkable tile: clay tiles, or slates where the map says slate
		var slate := c == ","
		if c != ".":
			# a chimney, a skylight or a post takes the roof it stands on
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if ch(x + d.x, y + d.y) == ",":
					slate = true
		var rf := Build.box(props, Vector3(T, 0.3, T), _m("slates" if slate else "rooftiles"), p + Vector3(0, -0.15, 0))
		rf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_roof_edges(x, y, p)
	if c == "," and decor == "estate_terrace":
		var mo := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(T, T)
		mo.mesh = pm
		mo.material_override = _m("mosaic")
		mo.position = p + Vector3(0, 0.012, 0)
		mo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		props.add_child(mo)
	if c == "," and look["ground"] == "lawn":
		# a raked gravel path through the lawn
		var gp := Build.box(props, Vector3(T, 0.03, T), _m("gravel"), p + Vector3(0, 0.012, 0))
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a low edging of dark stone where the path meets the lawn
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _cell(x + d.x, y + d.y) in [".", "*", "1", "2", "T", "h", "A", "l"]:
				var along: bool = d.y != 0
				var ed := Build.box(props, Vector3(T if along else 0.1, 0.07, 0.1 if along else T), _m("stone_dark"), p + Vector3(d.x * (T / 2.0 - 0.05), 0.035, d.y * (T / 2.0 - 0.05)))
				ed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if c == "," and look["ground"] in ["cobble", "mud"] and not low and rng.randf() < 0.6:
		# a puddle between the setts: still, dark water that takes the lamps' light, in two or three lobes so it lies
		# the way rain lies, not as a coin
		var rot := rng.randf() * TAU
		var ax := Vector3(cos(rot), 0, sin(rot))
		for k in rng.randi_range(2, 3):
			var pd := Build.cyl(props, 1.0, 1.0, 0.012, _m("puddle"), p + j + ax * (k - 1) * 0.28 + Vector3(0, 0.008 + k * 0.001, 0), Vector3.ZERO, 16)
			pd.scale = Vector3(rng.randf_range(0.22, 0.4), 1.0, rng.randf_range(0.14, 0.26))
			pd.rotation.y = rot + rng.randf_range(-0.5, 0.5)
			pd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if c == "." and decor == "tunnel":
		_tunnel_floor(p)
	if c in [".", ","] and look["ground"] == "cobble" and not low and wall != "void" and rng.randf() < 0.1:
		# what a street gathers: a scatter of straw off a cart, a lost sett, a rag
		var sp := p + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
		for k in rng.randi_range(5, 9):
			_straw(Vector3(rng.randf_range(0.18, 0.34), 0.012, 0.014), sp + Vector3(rng.randf_range(-0.25, 0.25), 0.01 + k * 0.003, rng.randf_range(-0.25, 0.25)), Vector3(0, rng.randf() * TAU, 0))
		if rng.randf() < 0.4:
			Build.box(props, Vector3(0.16, 0.09, 0.12), _m("stone"), sp + Vector3(0.35, 0.045, -0.2), Vector3(0.2, rng.randf() * TAU, 0.1))
	if c == "," and look["ground"] in ["grass", "heath"] and low:
		# on a fight board a marked square is tall grass the fight can see: a stand of clumps over the whole square,
		# taller than the plain's tufts, still well below a man's knee so no one is hidden in it
		for k in 9:
			var gp := p + Vector3((float(k % 3) - 1.0) * 0.6 + rng.randf_range(-0.18, 0.18), 0, (float(k / 3) - 1.0) * 0.6 + rng.randf_range(-0.18, 0.18))
			_tuft(gp, 2.0, "tallgrass", 2.6)
	elif c == "," and look["ground"] in ["grass", "heath"] and rng.randf() < 0.6:
		_tuft(p + j)
	if c == "," and look["ground"] == "cobble" and low and not dock:
		# on a city board a marked square is spilled straw, swept into a loose bed, and in a stable yard a trough
		for k in rng.randi_range(80, 110):
			var sp2 := p + Vector3(rng.randf_range(-0.85, 0.85), 0.012 + rng.randf() * 0.02, rng.randf_range(-0.85, 0.85))
			_straw(Vector3(rng.randf_range(0.2, 0.4), 0.018, 0.024), sp2, Vector3(0, rng.randf() * TAU, 0))
		if _area.contains("stable") and ch(x + 1, y) == ",":
			var tp := p + Vector3(T / 2, 0, -0.55)
			Build.box(props, Vector3(1.6, 0.5, 0.5), _m("wood_dark"), tp + Vector3(0, 0.25, 0))
			var wat := Build.box(props, Vector3(1.44, 0.012, 0.36), _m("water"), tp + Vector3(0, 0.506, 0))
			wat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## where a roof meets the open air: a stone coping along the edge, and the house's own wall dropping away below it,
## a lit window here and there, so the drops read as the streets between houses
func _roof_edges(x: int, y: int, p: Vector3) -> void:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := ch(x + d.x, y + d.y)
		if n != "#":
			continue
		var along := Vector3(absf(float(d.y)), 0, absf(float(d.x)))
		var out := Vector3(d.x, 0, d.y)
		var size := along * T + Vector3(absf(float(d.x)), 0, absf(float(d.y))) * 0.18
		var cp := Build.box(props, size + Vector3(0, 0.16, 0), _m("stone_dark"), p + out * (T / 2 - 0.09) + Vector3(0, 0.06, 0))
		cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var drop := 7.0
		var wl := Build.box(props, along * T + Vector3(absf(float(d.x)), 0, absf(float(d.y))) * 0.3 + Vector3(0, drop, 0), _m("brick" if (x + y) % 3 else "plaster"), p + out * (T / 2 - 0.15) + Vector3(0, -0.3 - drop / 2, 0))
		wl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if rng.randf() < 0.35:
			var wy := -rng.randf_range(1.4, 4.5)
			var win := Build.box(props, along * 0.5 + Vector3(absf(float(d.x)), 0, absf(float(d.y))) * 0.04 + Vector3(0, 0.7, 0), _m("glow"), p + out * (T / 2) + along * rng.randf_range(-0.4, 0.4) + Vector3(0, wy, 0))
			win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## a clipped hedge: a leafy core with a soft, uneven crown of leaf over it and a few lumps along the sides,
## so it reads as a growing thing and not a block
func _hedge(hg: Node3D, hh: float, depth: float) -> void:
	Build.box(hg, Vector3(T * 0.9, hh - 0.2, T * 0.9 * depth), _m("hedge"), Vector3(0, (hh - 0.2) / 2.0, 0))
	var sd := rng.randi() % 9999
	var crown := Build.mesh(hg, Build.rock_mesh(sd, T * 0.6, 0.12, 0.42), _m("hedge_top"), Vector3(0, hh - 0.3, 0), Vector3(0, rng.randf() * TAU, 0))
	crown.scale = Vector3(1, 1, depth)
	for k in 3:
		var a := rng.randf() * TAU
		Build.mesh(hg, Build.rock_mesh(sd + k + 1, T * 0.3, 0.18, 1.0), _m("hedge"), Vector3(cos(a) * T * 0.38, rng.randf_range(0.45, hh - 0.5), sin(a) * T * 0.38 * depth))

## on the upper terrace a fight's walls are the colonnade: a fluted marble pillar on a square plinth
func _pillar(p: Vector3) -> void:
	var pn := Node3D.new()
	pn.position = p
	props.add_child(pn)
	Build.box(pn, Vector3(T * 0.78, 0.3, T * 0.78), _m("marble"), Vector3(0, 0.15, 0))
	Build.box(pn, Vector3(T * 0.62, 0.18, T * 0.62), _m("marble"), Vector3(0, 0.39, 0))
	Build.cyl(pn, 0.3, 0.34, 2.3, _m("marble"), Vector3(0, 1.6, 0), Vector3.ZERO, 16)
	for k in 8:
		# the flutes, a little darker, running up the shaft
		var a := TAU * k / 8.0
		Build.box(pn, Vector3(0.05, 2.2, 0.05), _m("marble_dark"), Vector3(cos(a) * 0.315, 1.6, sin(a) * 0.315))
	Build.cyl(pn, 0.42, 0.32, 0.22, _m("marble"), Vector3(0, 2.86, 0), Vector3.ZERO, 16)
	Build.box(pn, Vector3(T * 0.6, 0.14, T * 0.6), _m("marble"), Vector3(0, 3.04, 0))
	_houses.append(pn)

## the tyrant's garden in the storm: where the hedges stood there are blocks of ice now, or a broken statue, rimed
func _frozen(p: Vector3, x: int, y: int) -> void:
	var fn := Node3D.new()
	fn.position = p
	props.add_child(fn)
	var h := float(hash(Vector2i(x, y)) % 1000) / 1000.0
	if h > 0.45:
		var ice := Build.mesh(fn, Build.rock_mesh(hash(Vector2i(y, x)) % 9999, T * 0.42, 0.22, 1.0), _m("ice"), Vector3(0, T * 0.42 * 1.5, 0), Vector3(0, h * TAU, 0))
		ice.scale = Vector3(1.0, 1.9, 0.9)
		var cap := Build.mesh(fn, Build.rock_mesh(hash(Vector2i(x + 7, y)) % 9999, T * 0.2, 0.3, 0.5), _m("rime"), Vector3(T * 0.08, T * 0.42 * 3.1, -T * 0.05))
		cap.scale = Vector3(1.2, 0.5, 1.0)
	else:
		Build.box(fn, Vector3(T * 0.76, 0.5, T * 0.76), _m("marble_dark"), Vector3(0, 0.25, 0))
		Build.box(fn, Vector3(T * 0.78, 0.06, T * 0.78), _m("rime"), Vector3(0, 0.52, 0))
		# what is left of the figure: legs and a torso snapped off at the chest, leaning
		var fig := Node3D.new()
		fig.position = Vector3(0, 0.5, 0)
		fig.rotation = Vector3(0.12, h * TAU, -0.08)
		fig.scale = Vector3.ONE * 1.7
		fn.add_child(fig)
		Build.box(fig, Vector3(0.22, 0.9, 0.22), _m("marble"), Vector3(-0.15, 0.45, 0))
		Build.box(fig, Vector3(0.22, 0.9, 0.22), _m("marble"), Vector3(0.15, 0.45, 0))
		Build.mesh(fig, Build.rock_mesh(hash(Vector2i(x, y + 3)) % 9999, 0.36, 0.25, 1.0), _m("marble"), Vector3(0, 1.25, 0))
		Build.box(fig, Vector3(0.4, 0.05, 0.3), _m("rime"), Vector3(0, 1.55, 0))
		Build.mesh(fn, Build.rock_mesh(hash(Vector2i(x + 3, y)) % 9999, 0.22, 0.3, 0.7), _m("marble"), Vector3(T * 0.32, 0.12, T * 0.3))
	_houses.append(fn)

## on a fight in the hills a wall is a grassed mound, the way the original draws it, and in the Gadrobi Hills
## a mound is a barrow: turf over it, and now and then a kerb-stone standing at its foot or a clump of gorse
func _mound(p: Vector3, x: int, y: int) -> void:
	var mn := Node3D.new()
	mn.position = p
	props.add_child(mn)
	var sd := hash(Vector2i(x, y)) % 9999
	# wide enough that neighbouring mounds run together into one long barrow
	Build.mesh(mn, Build.rock_mesh(sd, T * 0.8, 0.07, 0.72), _m("heath"), Vector3(0, 0.0, 0), Vector3(0, float(sd % 7), 0))
	var h := float(hash(Vector2i(y, x)) % 1000) / 1000.0
	if h < 0.3:
		var a := h * 20.0
		Build.box(mn, Vector3(0.32, 1.1, 0.2), _m("stone"), Vector3(cos(a) * T * 0.52, 0.45, sin(a) * T * 0.52), Vector3(0.08, a, -0.06))
	elif h < 0.55:
		_bush(p + Vector3(T * 0.3, 0.35, -T * 0.25), 0.55)
	_houses.append(mn)

func _wall(x: int, y: int, p: Vector3, wall: String) -> void:
	match wall:
		"rubble":
			Build.rock(props, p + Vector3(0, 0.7, 0), 1.25, rng.randi() % 9999, _m("pale_stone"), rng.randf_range(0.9, 1.5))
			if rng.randf() < 0.4:
				Build.box(props, Vector3(0.6, rng.randf_range(1.5, 3.2), 0.6), _m("pale_stone"), p + Vector3(rng.randf_range(-0.5, 0.5), 1.0, 0), Vector3(0, 0, rng.randf_range(-0.2, 0.2)))
		"palisade":
			# the stakes join the cutaway like houses, so the near stretch of fence sinks out of the camera's way
			var pg := Node3D.new()
			pg.position = p
			props.add_child(pg)
			for i in 4:
				var h := rng.randf_range(2.4, 3.0)
				Build.cyl(pg, 0.16, 0.16, h, _m("wood"), Vector3(-0.75 + i * 0.5, h / 2, rng.randf_range(-0.1, 0.1)), Vector3.ZERO, 7)
				Build.cyl(pg, 0.0, 0.16, 0.35, _m("wood"), Vector3(-0.75 + i * 0.5, h + 0.17, 0), Vector3.ZERO, 7)
			_houses.append(pg)
		"scrub":
			for i in 3:
				_bush(p + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.8, 1.3))
			if rng.randf() < 0.3:
				Build.rock(props, p + Vector3(0, 0.3, 0), 0.7, rng.randi() % 9999, _m("stone"), 0.6)
		"crag":
			if low and decor.begins_with("hills"):
				_mound(p, x, y)
				return
			# crag: weathered outcrops, not a row of matched boulders: some lichened, some dark with damp,
			# leaning and of all sizes, scree at their feet and heather in the cracks
			var roll := rng.randf()
			var cm := "stone" if roll < 0.45 else ("lichen_stone" if roll < 0.75 else "brown_stone")
			var ck := Build.rock(props, p + Vector3(rng.randf_range(-0.3, 0.3), 0.8, rng.randf_range(-0.3, 0.3)), 1.3, rng.randi() % 9999, _m(cm), rng.randf_range(1.0, 1.8))
			ck.scale = Vector3(rng.randf_range(0.8, 1.15), rng.randf_range(0.7, 1.3), rng.randf_range(0.8, 1.15))
			ck.rotation.z = rng.randf_range(-0.15, 0.15)
			if rng.randf() < 0.35:
				var cap := Build.rock(props, p + Vector3(rng.randf_range(-0.4, 0.4), 1.9 * ck.scale.y, rng.randf_range(-0.4, 0.4)), rng.randf_range(0.5, 0.8), rng.randi() % 9999, _m("lichen_stone" if cm == "stone" else "stone"), 0.7)
				cap.rotation.x = rng.randf_range(-0.3, 0.3)
			for k in rng.randi_range(1, 3):
				var a := rng.randf() * TAU
				Build.rock(props, p + Vector3(cos(a) * 1.25, 0.05, sin(a) * 1.25), rng.randf_range(0.14, 0.3), rng.randi() % 9999, _m("stone_dark" if k % 2 else "stone"), 0.55)
			if rng.randf() < 0.4:
				_bush(p + Vector3(0.6, 0, 0.6), 0.8)
		"house", "estate":
			if wall == "estate" and low:
				_pillar(p)
				return
			_house(p, 5.0 + float(hash(Vector2i(x, y)) % 300) / 100.0 if wall == "house" else 3.4)
		"hedge":
			if decor == "estate_storm" and low:
				_frozen(p, x, y)
				return
			# hedges join the cutaway like houses, and stay low on the camera's side
			var hh := 1.3 if p.z > H * T / 2.0 - T * 2.6 else 2.2
			var hg := Node3D.new()
			hg.position = p
			props.add_child(hg)
			# a clipped hedge: a leafy core with a soft, uneven crown of leaf over it and a few lumps along the sides,
			# so it reads as a growing thing and not a block
			_hedge(hg, hh, 1.0)
			_houses.append(hg)
		"void":
			pass
		"plaster":
			# limewashed walls between dark timbers, a beam along the top and a skirting board along the foot
			var wh := 2.7
			Build.box(props, Vector3(T, wh, T), _m("plaster"), p + Vector3(0, wh / 2, 0))
			Build.box(props, Vector3(T + 0.04, 0.22, T + 0.04), _m("wood_dark"), p + Vector3(0, wh - 0.11, 0))
			Build.box(props, Vector3(T + 0.03, 0.18, T + 0.03), _m("wood_dark"), p + Vector3(0, 0.09, 0))
			if (x + y) % 2 == 0:
				Build.box(props, Vector3(0.2, wh, T + 0.05), _m("wood_dark"), p + Vector3(T / 2 - 0.1, wh / 2, 0))
				Build.box(props, Vector3(T + 0.05, wh, 0.2), _m("wood_dark"), p + Vector3(0, wh / 2, T / 2 - 0.1))
			_houses.append(props.get_child(props.get_child_count() - 1))
		"drystone":
			# flat field stones laid dry, no mortar, each course a little in or out of the one under it
			var dg := Node3D.new()
			dg.position = p
			props.add_child(dg)
			var yy := 0.0
			var top_h := 0.9 if p.z > H * T / 2.0 - T * 1.2 else 2.0
			while yy < top_h:
				var sh := rng.randf_range(0.16, 0.3)
				var n := 2 if rng.randf() < 0.6 else 3
				for k in n:
					var sw := T / n + rng.randf_range(0.0, 0.12)
					var sx := -T / 2 + (k + 0.5) * T / n + rng.randf_range(-0.05, 0.05)
					var s := Build.box(dg, Vector3(sw, sh - 0.025, T + rng.randf_range(-0.08, 0.06)), _m("stone"), Vector3(sx, yy + sh / 2, rng.randf_range(-0.05, 0.05)))
					s.rotation = Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.08, 0.08), rng.randf_range(-0.05, 0.05))
				yy += sh
			_houses.append(dg)
		"ashlar":
			# cut stone laid in courses, each block a little proud or shy of the next
			for k in 4:
				var bh := 0.62
				var off := (rng.randf_range(-0.06, 0.06))
				var blk := Build.box(props, Vector3(T + 0.02 - absf(off), bh - 0.03, T + 0.02 - absf(off)), _m("ashlar"), p + Vector3(off, bh * 0.5 + k * bh, -off))
				blk.rotation.y = rng.randf_range(-0.01, 0.01)
			_houses.append(props.get_child(props.get_child_count() - 1))
		"rock":
			# on a fight board the rocks inside the grid sit lower, so no one hides behind them from the camera
			var inside := low and absf(p.x) < W * T / 2.0 and absf(p.z) < H * T / 2.0
			if inside and decor == "tunnel" and absf(p.x) < W * T / 2.0 - T and absf(p.z) < H * T / 2.0 - T:
				_tunnel_fall(p)
				return
			Build.rock(props, p + Vector3(0, 0.45 if inside else 0.6, 0), 1.25, rng.randi() % 9999, _m("stone_dark" if look["time"] == "dark" else "stone"), rng.randf_range(0.55, 0.75) if inside else rng.randf_range(0.9, 1.3))

## inside a sapper gallery a blocked square is where the roof came down: a heap of spoil and broken rock, and the
## shoring the sappers put up after, a squared post with a cap board, wedged tight
func _tunnel_fall(p: Vector3) -> void:
	var j := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
	var mound := Build.mesh(props, Build.rock_mesh(rng.randi() % 9999, 1.0, 0.12, 0.45), _m("floor"), p + j + Vector3(0, 0.05, 0), Vector3(0, rng.randf() * TAU, 0))
	mound.scale = Vector3(0.9, 1.0, 0.9)
	# and one big slab that came down with it
	Build.rock(props, p - j * 0.5 + Vector3(0, 0.35, 0), 0.6, rng.randi() % 9999, _m("stone"), 0.6)
	for k in rng.randi_range(2, 4):
		var rp := p + j + Vector3(rng.randf_range(-0.55, 0.55), 0.2, rng.randf_range(-0.55, 0.55))
		Build.rock(props, rp, rng.randf_range(0.22, 0.42), rng.randi() % 9999, _m("stone_dark"), rng.randf_range(0.5, 0.8))
	# the prop: a post on a sole plate, a cap board over it, a wedge driven in at the top
	var side := Vector3(1 if rng.randf() < 0.5 else -1, 0, 0) * 0.55
	var pp := p + side + Vector3(0, 0, rng.randf_range(-0.3, 0.3))
	Build.box(props, Vector3(0.5, 0.08, 0.3), _m("wood_dark"), pp + Vector3(0, 0.04, 0))
	Build.box(props, Vector3(0.2, 1.5, 0.2), _m("wood"), pp + Vector3(0, 0.83, 0), Vector3(0, 0, rng.randf_range(-0.05, 0.05)))
	Build.box(props, Vector3(0.7, 0.1, 0.3), _m("wood_dark"), pp + Vector3(0, 1.63, 0), Vector3(0, rng.randf_range(-0.3, 0.3), 0))
	Build.box(props, Vector3(0.06, 0.12, 0.22), _m("wood"), pp + Vector3(0.12, 1.52, 0), Vector3(0, 0, 0.4))

## what lies about a gallery floor: spoil, a dropped pick, a sapper's lamp
func _tunnel_floor(p: Vector3) -> void:
	var roll := rng.randf()
	var j := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
	if roll < 0.12:
		var sp := Build.mesh(props, Build.rock_mesh(rng.randi() % 9999, 0.4, 0.15, 0.4), _m("floor"), p + j, Vector3(0, rng.randf() * TAU, 0))
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in 3:
			Build.box(props, Vector3(0.1, 0.07, 0.09), _m("stone"), p + j + Vector3(rng.randf_range(-0.45, 0.45), 0.035, rng.randf_range(-0.45, 0.45)), Vector3(0, rng.randf() * TAU, 0))
	elif roll < 0.18:
		# a pick left where it was dropped
		var rot := rng.randf() * TAU
		var tool := Node3D.new()
		tool.position = p + j + Vector3(0, 0.04, 0)
		tool.rotation.y = rot
		props.add_child(tool)
		Build.cyl(tool, 0.025, 0.03, 0.9, _m("wood"), Vector3(0, 0, 0), Vector3(PI / 2, 0, 0), 6)
		Build.box(tool, Vector3(0.6, 0.05, 0.06), _m("iron"), Vector3(0, 0.02, 0.43), Vector3(0, 0, 0.12))
	elif roll < 0.23 and _tunnel_lamps < 2:
		# a sapper's lamp set down on the floor, still burning
		_tunnel_lamps += 1
		var lp := p + j
		Build.box(props, Vector3(0.18, 0.03, 0.18), _m("iron"), lp + Vector3(0, 0.015, 0))
		var gl := Build.box(props, Vector3(0.13, 0.18, 0.13), _m("glow"), lp + Vector3(0, 0.12, 0))
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Build.box(props, Vector3(0.18, 0.03, 0.18), _m("iron"), lp + Vector3(0, 0.225, 0))
		Build.cyl(props, 0.01, 0.01, 0.12, _m("iron"), lp + Vector3(0, 0.3, 0), Vector3.ZERO, 4)
		var li := OmniLight3D.new()
		li.light_color = Color(1.0, 0.7, 0.38)
		li.light_energy = 1.3
		li.omni_range = 4.5
		li.position = lp + Vector3(0, 0.4, 0)
		props.add_child(li)

## the crater at the heart of the Pale, one bowl over all its tiles: a rim of thrown earth, glassed and cracked
## stone going down into the dark, and shards in it that still hold a sorcery's violet light
func _crater() -> void:
	if not (decor == "pale" or decor == "camp_night") or _shore >= 0:
		return
	var x0 := 99
	var y0 := 99
	var x1 := -1
	var y1 := -1
	for y in H:
		for x in W:
			if _cell(x, y) == "~":
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	if x1 < 0:
		return
	var c := (tile_pos(x0, y0) + tile_pos(x1, y1)) / 2.0
	var rx := (x1 - x0 + 1) * T / 2.0 * 1.04
	var rz := (y1 - y0 + 1) * T / 2.0 * 1.12
	var r := RandomNumberGenerator.new()
	r.seed = 4471
	# the bowl: dark at the heart, a cold violet in the deepest of it, earth-brown toward the lip
	var gr := Gradient.new()
	gr.set_color(0, Color("#1c1430"))
	gr.set_color(1, Color(0.16, 0.13, 0.1, 0.0))
	gr.add_point(0.5, Color("#0d0a14"))
	gr.add_point(0.82, Color("#16120f"))
	gr.add_point(0.93, Color(0.16, 0.13, 0.1, 0.8))
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = gt
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.roughness = 0.6
	var bowl := Build.cyl(props, 1.0, 1.0, 0.02, bm, c + Vector3(0, 0.012, 0), Vector3.ZERO, 40)
	bowl.scale = Vector3(rx * 1.12, 1.0, rz * 1.12)
	bowl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the thrown earth round the lip, heaped higher on the near side
	for i in 48:
		var a := i / 48.0 * TAU
		var rr := 1.0 + r.randf() * 0.28
		var ep := c + Vector3(cos(a) * rx * rr, 0.05, sin(a) * rz * rr)
		var big := 0.2 + r.randf() * 0.45
		Build.rock(props, ep, big, r.randi() % 9999, _m("mud") if i % 3 else _m("stone_dark"), 0.25 + r.randf() * 0.25)
		# and further out, the smaller stuff the blast threw furthest
		if r.randf() < 0.6:
			var fp := c + Vector3(cos(a + 0.05) * rx * (1.35 + r.randf() * 0.35), 0.03, sin(a + 0.05) * rz * (1.35 + r.randf() * 0.35))
			Build.rock(props, fp, 0.08 + r.randf() * 0.14, r.randi() % 9999, _m("stone_dark"), 0.5)
	# cracks running out from the heart
	var crack := _m("pit")
	for i in 16:
		var a := i / 16.0 * TAU + r.randf() * 0.4
		var prev := c
		for q in range(1, 6):
			var aa := a + (r.randf() - 0.5) * 0.6
			var nx := c + Vector3(cos(aa) * rx * q / 5.5, 0, sin(aa) * rz * q / 5.5)
			var mid := (prev + nx) / 2.0
			var ln := prev.distance_to(nx)
			var seg := Build.box(props, Vector3(0.05, 0.01, ln), crack, mid + Vector3(0, 0.026, 0))
			seg.look_at_from_position(mid + Vector3(0, 0.026, 0), nx + Vector3(0, 0.026, 0), Vector3.UP)
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			prev = nx
	# glassed shards, catching and holding the warren's light
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.55, 0.45, 0.85, 0.75)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.emission_enabled = true
	sm.emission = Color(0.42, 0.3, 0.9)
	sm.emission_energy_multiplier = 1.4
	sm.roughness = 0.1
	for i in 26:
		var sp := c + Vector3((r.randf() - 0.5) * rx * 1.6, 0.05, (r.randf() - 0.5) * rz * 1.5)
		var pr := PrismMesh.new()
		var ss := 0.06 + r.randf() * 0.1
		pr.size = Vector3(ss, ss * 2.0, ss * 0.5)
		var sh := Build.mesh(props, pr, sm, sp, Vector3(r.randf_range(-0.6, 0.6), r.randf() * TAU, r.randf_range(-0.6, 0.6)))
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.55, 0.42, 1.0)
	glow.light_energy = 0.9
	glow.omni_range = maxf(rx, rz) * 1.4
	glow.position = c + Vector3(0, 0.6, 0)
	props.add_child(glow)

## the city still burning beyond the board: dark columns going up behind the far rubble, and a thin smoulder off
## one or two of the wrecked houses
func _pale_smoke() -> void:
	if decor != "pale":
		return
	var r := RandomNumberGenerator.new()
	r.seed = 4480
	for i in 3:
		_smoke_col(Vector3(r.randf_range(-W * T * 0.45, W * T * 0.45), 2.0, -H * T / 2.0 - r.randf_range(6.0, 14.0)), 2.5, 5.0, 10.0, 26, 11.0, Color(0.12, 0.1, 0.1, 0.32))
	var n := 0
	for y in H:
		for x in W:
			if _cell(x, y) == "R" and n < 2 and r.randf() < 0.25:
				n += 1
				_smoke_col(tile_pos(x, y) + Vector3(0, 0.6, 0), 0.25, 0.5, 1.4, 14, 5.0, Color(0.3, 0.28, 0.26, 0.25))

func _smoke_col(at: Vector3, radius: float, s0: float, s1: float, amount: int, life: float, col: Color) -> void:
	var s := GPUParticles3D.new()
	s.amount = amount
	s.lifetime = life
	s.preprocess = life
	s.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 60, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0.15, 1, 0)
	pm.spread = 10
	pm.initial_velocity_min = 0.25 * s1
	pm.initial_velocity_max = 0.4 * s1
	pm.gravity = Vector3(0.12, 0, 0)
	pm.scale_min = s0
	pm.scale_max = s1
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.6, Color(1, 1, 1, 0.7))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	pm.color = col
	s.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = Fig._soft_dot()
	qm.material = sm
	s.draw_pass_1 = qm
	s.position = at
	props.add_child(s)

## a burial pit: dark turned earth, a lip of spoil where it meets open ground, lime scattered, and the dead in
## their shrouds laid in rows
func _burial_pit(p: Vector3, x: int, y: int) -> void:
	var fl := Build.box(props, Vector3(T, 0.03, T), _m("pit"), p + Vector3(0, 0.015, 0))
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _cell(x + d.x, y + d.y) != "P":
			var along: bool = d.y != 0
			var lp := p + Vector3(d.x * (T / 2.0 - 0.1), 0, d.y * (T / 2.0 - 0.1))
			for k in 3:
				var off := (k - 1) * T / 3.0
				Build.rock(props, lp + (Vector3(off, 0.05, 0) if along else Vector3(0, 0.05, off)) + Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)), rng.randf_range(0.24, 0.34), rng.randi() % 9999, _m("mud"), 0.3)
	var shroud := _m("shroud")
	for i in 2:
		if rng.randf() < 0.2:
			continue
		var bp := p + Vector3(rng.randf_range(-0.2, 0.2), 0.17, -0.42 + i * 0.84)
		var body := Build.mesh(props, CapsuleMesh.new(), shroud, bp, Vector3(0, 0, PI / 2))
		body.rotation.y = rng.randf_range(-0.2, 0.2)
		body.scale = Vector3(0.34, 0.72, 0.4)
		# the cords that bind the shroud
		for q in [-0.42, 0.05, 0.45]:
			var tr := TorusMesh.new()
			tr.inner_radius = 0.165
			tr.outer_radius = 0.19
			var cord := Build.mesh(props, tr, _m("rope"), bp + Vector3(q, 0, 0).rotated(Vector3.UP, body.rotation.y), Vector3(0, body.rotation.y, PI / 2))
			cord.scale = Vector3(1.04, 1.0, 1.2)
	for k in 7:
		var ls := Build.box(props, Vector3(0.08, 0.01, 0.06), _m("lime"), p + Vector3(rng.randf_range(-0.8, 0.8), 0.035, rng.randf_range(-0.8, 0.8)), Vector3(0, rng.randf() * TAU, 0))
		ls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _house(p: Vector3, h0: float) -> void:
	# low enough that the camera sees over the street: a storey or two, a pitched roof, windows, the city's blue gas
	var h := clampf(h0 * 0.62, 2.6, 5.2)
	if p.z > (H * T) / 2.0 - T * 2.6:
		# the row nearest the camera stays low so it never hides the street behind it
		h = minf(h, 2.2)
	if low:
		# on a fight board the houses inside the grid stay a storey high so they never hide anyone
		var ox := absf(p.x) - W * T / 2.0
		var oz := absf(p.z) - H * T / 2.0
		if ox < 0.1 and oz < 0.1:
			h = clampf(h0 * 0.35, 1.7, 2.3)
		else:
			# and the ones round the edge stay low and thin out, so the board isn't walled in by roofs
			if maxf(ox, oz) > T * 1.5 and rng.randf() < 0.4:
				return
			h = minf(h, 3.0)
	var hn := Node3D.new()
	hn.position = p
	props.add_child(hn)
	_houses.append(hn)
	var m := _m("plaster" if rng.randf() < 0.5 else "brick")
	Build.box(hn, Vector3(T, h, T), m, Vector3(0, h / 2, 0))
	Build.box(hn, Vector3(T + 0.06, 0.16, T + 0.06), _m("wood_dark"), Vector3(0, h * 0.52, 0))
	var roof := PrismMesh.new()
	var rh := rng.randf_range(0.9, 1.5)
	if low and h < 2.5:
		rh *= 0.55
	roof.size = Vector3(T + 0.35, rh, T + 0.35)
	var roof_mi := Build.mesh(hn, roof, _m("roof_slate" if rng.randf() < 0.35 else "roof"), Vector3(0, h + rh / 2, 0), Vector3(0, PI / 2 if rng.randf() < 0.5 else 0.0, 0))
	hn.set_meta("roof", roof_mi)
	# shown only when the house sinks: the walls stand as a rim round a dark, open room
	var cap := Build.box(hn, Vector3(T - 0.28, 0.03, T - 0.28), _m("wood_dark"), Vector3(0, h + 0.06, 0))
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap.visible = false
	hn.set_meta("cap", cap)
	var night: bool = look["time"] == "night" or look["time"] == "dusk"
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color("#16110d")
	var door_face := rng.randi() % 4 if h > 2.0 and rng.randf() < 0.6 else -1
	var timbered := m == _m("plaster") and rng.randf() < 0.7
	for face in 4:
		var a := face * PI / 2
		var out := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a))
		for k in [-1.0, 1.0]:
			var wp: Vector3 = out * (T / 2 + 0.03) + side * (k * T * 0.24) + Vector3(0, h * 0.74, 0)
			var lit: bool = night and rng.randf() < 0.3
			var win := Build.box(hn, Vector3(0.42, 0.55, 0.05), _m("glow") if lit else shade, wp, Vector3(0, a, 0))
			win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# a stone sill under it, and on a dark window, often, shutters standing half open
			Build.box(hn, Vector3(0.52, 0.06, 0.14), _m("stone"), wp + out * 0.04 + Vector3(0, -0.31, 0), Vector3(0, a, 0))
			if not lit and rng.randf() < 0.45:
				for sd in [-1.0, 1.0]:
					# folded back against the wall either side of the window
					var sh := Build.box(hn, Vector3(0.22, 0.56, 0.035), _m("wood_dark"), wp + side * (sd * 0.35) + out * 0.03, Vector3(0, a, 0))
					sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a door on one face, below the windows: planks in a frame, a step before it
		if face == door_face:
			var dp: Vector3 = out * (T / 2 + 0.03) + side * rng.randf_range(-0.35, 0.35)
			var dh := minf(1.45, h * 0.6)
			Build.box(hn, Vector3(0.78, dh + 0.08, 0.06), _m("wood_dark"), dp + Vector3(0, dh / 2 + 0.04, 0), Vector3(0, a, 0))
			Build.box(hn, Vector3(0.64, dh, 0.08), _m("wood"), dp + out * 0.01 + Vector3(0, dh / 2, 0), Vector3(0, a, 0))
			Build.box(hn, Vector3(0.9, 0.1, 0.32), _m("stone"), dp + out * 0.14 + Vector3(0, 0.05, 0), Vector3(0, a, 0))
	if timbered:
		# the old houses are framed: dark corner posts and a rail under the eaves
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				Build.box(hn, Vector3(0.14, h, 0.14), _m("wood_dark"), Vector3(cx * (T / 2 - 0.04), h / 2, cz * (T / 2 - 0.04)))
		Build.box(hn, Vector3(T + 0.08, 0.12, T + 0.08), _m("wood_dark"), Vector3(0, h - 0.06, 0))
	if decor.begins_with("city") or decor.begins_with("lakefront"):
		if _lamps < 10 and rng.randf() < 0.3:
			_lamps += 1
			var a := float(rng.randi() % 4) * PI / 2
			var out := Vector3(sin(a), 0, cos(a))
			var lp := p + out * (T / 2 + 0.35) + Vector3(0, 2.1, 0)
			var br := Build.box(props, Vector3(0.05, 0.05, 0.4), _m("iron"), p + out * (T / 2 + 0.17) + Vector3(0, 2.35, 0), Vector3(0, a, 0))
			var ll := Build.lantern(props, lp, 1.1 if night else (0.0 if look["time"] == "day" else 0.3), 6.5, Color(0.42, 0.62, 1.0))
			# the wall lamp comes down with the house when it sinks, so it never hangs in the air
			hn.set_meta("lamp", [br, ll.get_parent() if ll.get_parent() != props else ll])

## a house seen from the roofs: walls, a pitched roof with a chimney, and a few windows lit
func _far_house(base: Vector3, bw: float, hh: float, bd: float) -> void:
	var turn := PI / 2 if rng.randf() < 0.5 else 0.0
	var hn := Node3D.new()
	hn.position = base
	hn.rotation.y = turn + rng.randf_range(-0.06, 0.06)
	props.add_child(hn)
	Build.box(hn, Vector3(bw, hh, bd), _m("brick" if rng.randf() < 0.65 else "plaster"), Vector3(0, hh / 2, 0))
	var pr := PrismMesh.new()
	var rh := rng.randf_range(1.2, 2.0)
	pr.size = Vector3(bw + 0.5, rh, bd + 0.5)
	Build.mesh(hn, pr, _m("roof"), Vector3(0, hh + rh / 2, 0))
	if rng.randf() < 0.7:
		Build.box(hn, Vector3(0.45, 1.3, 0.45), _m("brick"), Vector3(bw * rng.randf_range(-0.3, 0.3), hh + rh * 0.6, bd * 0.2))
	for face in 4:
		var a := face * PI / 2
		var out := Vector3(sin(a), 0, cos(a))
		var half := (bd if face % 2 == 0 else bw) / 2.0
		var span := (bw if face % 2 == 0 else bd) / 2.0 - 0.6
		for row in int(hh / 2.2):
			if rng.randf() < 0.55:
				continue
			var side := Vector3(cos(a), 0, -sin(a)) * rng.randf_range(-span, span)
			var win := Build.box(hn, Vector3(0.4, 0.55, 0.05), _m("glow") if rng.randf() < 0.6 else _m("black"), out * (half + 0.03) + side + Vector3(0, hh - 1.0 - row * 2.2, 0), Vector3(0, a, 0))
			win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# inside a house: lamps on the walls, and one hung low over the room
func _indoor_lights() -> void:
	for i in range(1, H - 1, 2):
		for sx in [0, W - 1]:
			var lp := tile_pos(sx, i) + Vector3((T * 0.5 + 0.22) * (1.0 if sx == 0 else -1.0), 2.1, 0)
			Build.lantern(props, lp, 1.3, 7.0, Color(1.0, 0.7, 0.4))
			# hung from an iron arm on the wall: a plate, the arm out over the lantern, a strut beneath it and a hook
			var d := 1.0 if sx == 0 else -1.0
			var face := tile_pos(sx, i) + Vector3(d * T * 0.5, 0, 0)
			var iron := _m("iron")
			var parts := [
				Build.box(props, Vector3(0.03, 0.3, 0.12), iron, Vector3(face.x + d * 0.015, 2.32, lp.z)),
				Build.box(props, Vector3(0.26, 0.03, 0.03), iron, Vector3(face.x + d * 0.13, 2.43, lp.z)),
				Build.box(props, Vector3(0.024, 0.26, 0.024), iron, Vector3(face.x + d * 0.09, 2.33, lp.z), Vector3(0, 0, d * 0.75)),
				Build.box(props, Vector3(0.016, 0.07, 0.016), iron, Vector3(lp.x, 2.4, lp.z)),
			]
			for b in parts:
				(b as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a woven rug: in the middle of a bedroom, before the hearth in the common room
	if decor == "room":
		_rug(Vector3(0, 0, 0.2), Vector2(3.4, 2.3), 0.04)
	elif _hearth_at != Vector3.INF:
		_rug(_hearth_at + Vector3(0, 0, 1.75), Vector2(3.0, 1.8), 0.0)
	var hang := OmniLight3D.new()
	hang.light_color = Color(1.0, 0.76, 0.5)
	hang.light_energy = 1.2
	hang.omni_range = maxf(W, H) * T * 0.7
	hang.position = Vector3(0, 3.2, 0)
	props.add_child(hang)

# the gas conduits under the intersection: pipes along the walls, hissing, with flanges and a valve-wheel or two
func _barrow_dress() -> void:
	# dark earth beyond the dry walls (low on the camera's side), and a grey cold coming down the passage
	for i in range(-1, W + 1):
		for j in [-1, H]:
			var near: bool = j == H
			if near and _cell(i, H - 1) == ".":
				continue
			Build.rock(props, tile_pos(i, j) + Vector3(0, 0.25 if near else 1.0, 0.4 if near else 0.0), 1.9, 7000 + i * 13 + j, _m("stone_dark"), 0.45 if near else 1.2)
	for j2 in range(0, H):
		for i2 in [-1, W]:
			Build.rock(props, tile_pos(i2, j2) + Vector3(0, 1.0, 0), 1.9, 7100 + j2 * 13 + i2, _m("stone_dark"), 1.2)
	var gap: Array = []
	for x in W:
		if _cell(x, H - 1) != "#":
			gap.append(x)
	if not gap.is_empty():
		var gc := (tile_pos(gap[0], H - 1) + tile_pos(gap[gap.size() - 1], H - 1)) / 2.0
		var cold := OmniLight3D.new()
		cold.light_color = Color(0.6, 0.7, 0.9)
		cold.light_energy = 1.3
		cold.omni_range = 11.0
		cold.omni_attenuation = 1.4
		cold.position = gc + Vector3(0, 2.2, 0)
		props.add_child(cold)
	# great flat stones set upright against the dry walls, the old way, and roots come through between them
	var ortho := _m("stone")
	for x in range(1, W - 1):
		if _cell(x, 0) != "#" or _cell(x, 1) == "#" or rng.randf() < 0.35:
			continue
		var op := tile_pos(x, 0) + Vector3(rng.randf_range(-0.3, 0.3), 0, T / 2 + 0.14)
		var oh := rng.randf_range(1.5, 2.1)
		Build.rock(props, op + Vector3(0, oh / 2, 0), 0.55, 7300 + x, ortho, 0.25).scale = Vector3(1.0, oh / 1.1, 0.28)
	for y in range(1, H - 1):
		for sx in [0, W - 1]:
			if _cell(sx, y) != "#" or rng.randf() < 0.4:
				continue
			var side: float = 1.0 if sx == 0 else -1.0
			var sp := tile_pos(sx, y) + Vector3(side * (T / 2 + 0.14), 0, rng.randf_range(-0.3, 0.3))
			var sh := rng.randf_range(1.4, 1.9)
			Build.rock(props, sp + Vector3(0, sh / 2, 0), 0.55, 7400 + y * 3 + sx, ortho, 0.25).scale = Vector3(0.28, sh / 1.1, 1.0)
	var root := StandardMaterial3D.new()
	root.albedo_color = Color("#2e2218")
	root.roughness = 1.0
	for k in 9:
		var rx := rng.randf_range(-W * T / 2 + T, W * T / 2 - T)
		var rz := -H * T / 2 + T + 0.2 if k < 6 else rng.randf_range(-H * T / 2 + T, 0.0)
		if k >= 6:
			rx = (-W * T / 2 + T + 0.2) * (1.0 if k % 2 == 0 else -1.0)
		var top := Vector3(rx, 3.0, rz)
		var mid := top + Vector3(rng.randf_range(-0.15, 0.15), -rng.randf_range(0.5, 0.8), rng.randf_range(0.0, 0.2))
		var tip := mid + Vector3(rng.randf_range(-0.12, 0.12), -rng.randf_range(0.3, 0.6), rng.randf_range(0.0, 0.15))
		_limb(props, top, mid, 0.045, 0.025, root, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_limb(props, mid, tip, 0.025, 0.006, root, 4).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not gap.is_empty():
		# dust hanging in the cold air from the passage
		var gc2 := (tile_pos(gap[0], H - 1) + tile_pos(gap[gap.size() - 1], H - 1)) / 2.0
		_smoke_col(gc2 + Vector3(0, 1.4, -1.5), 2.2, 0.025, 0.05, 50, 9.0, Color(0.8, 0.85, 1.0, 0.55))
	# a few things left in the corners: bones gone brown, a cracked pot
	for c in [Vector2i(1, 1), Vector2i(W - 2, 1), Vector2i(1, H - 2), Vector2i(W - 2, H - 2)]:
		if _cell(c.x, c.y) != ".":
			continue
		var cp := tile_pos(c.x, c.y)
		for b in 4:
			var bone := Build.cyl(props, 0.035, 0.03, rng.randf_range(0.35, 0.6), _m("bone"), cp + Vector3(rng.randf_range(-0.5, 0.5), 0.04, rng.randf_range(-0.5, 0.5)), Vector3(PI / 2, rng.randf_range(0, TAU), 0), 5)
			bone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Build.cyl(props, 0.16, 0.2, 0.34, _m("clay"), cp + Vector3(rng.randf_range(-0.3, 0.3), 0.17, rng.randf_range(-0.3, 0.3)), Vector3(0, 0, 0.12), 8)

## the dead on the barrow's slab: a shrouded body under a hide, bronze laid by the hand, ochre spilled round it
func _bier(top: Vector3, length: float) -> void:
	var hide := StandardMaterial3D.new()
	hide.albedo_color = Color("#4a3624")
	hide.roughness = 1.0
	var ochre := StandardMaterial3D.new()
	var og := Gradient.new()
	og.set_color(0, Color(0.5, 0.2, 0.09, 0.5))
	og.set_color(1, Color(0.4, 0.16, 0.08, 0.0))
	og.add_point(0.55, Color(0.46, 0.18, 0.08, 0.28))
	var ot := GradientTexture2D.new()
	ot.gradient = og
	ot.fill = GradientTexture2D.FILL_RADIAL
	ot.fill_from = Vector2(0.5, 0.5)
	ot.fill_to = Vector2(1.0, 0.5)
	ot.width = 128
	ot.height = 128
	ochre.albedo_texture = ot
	ochre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ochre.roughness = 1.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(length + 2.4, 3.6)
	Build.mesh(props, pm, ochre, Vector3(top.x, 0.016, top.z), Vector3.ZERO, Vector3.ONE, false)
	var body := CapsuleMesh.new()
	body.radius = 0.26
	body.height = 1.75
	Build.mesh(props, body, _m("shroud"), top + Vector3(0, 0.12, 0), Vector3(0, 0, PI / 2), Vector3(1.0, 1.0, 0.85))
	_blob(props, 0.15, _m("shroud"), top + Vector3(-0.95, 0.15, 0), Vector3(1.0, 0.9, 1.0))
	# the hide thrown over the legs, a dark heap with its edges hanging off the slab
	_blob(props, 1.0, hide, top + Vector3(0.4, 0.2, 0), Vector3(0.55, 0.2, 0.44))
	_blob(props, 1.0, hide, top + Vector3(0.1, 0.16, 0.05), Vector3(0.35, 0.16, 0.4))
	# a bronze bowl at the head, a spear along the near edge, a knife at the hip, beads and an antler
	Build.cyl(props, 0.15, 0.09, 0.09, _m("brass"), top + Vector3(-length / 2 + 0.3, 0.05, -0.2), Vector3.ZERO, 12)
	var shaft := Build.cyl(props, 0.022, 0.022, 1.9, _m("wood_dark"), top + Vector3(0.05, 0.03, 0.62), Vector3(0, 0, PI / 2), 6)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.cyl(props, 0.0, 0.05, 0.28, _m("brass"), top + Vector3(-1.04, 0.03, 0.62), Vector3(0, 0, PI / 2), 4)
	Build.box(props, Vector3(0.3, 0.015, 0.05), _m("brass"), top + Vector3(0.1, 0.02, -0.4), Vector3(0, 0.3, 0))
	for b in 9:
		var ba := float(b) / 9.0 * PI
		_blob(props, 0.025, _m("bone") if b % 3 else _m("brass"), top + Vector3(-0.72 + cos(ba) * 0.12, 0.02, -0.28 + sin(ba) * 0.08), Vector3.ONE)
	var an := top + Vector3(length / 2 - 0.35, 0.03, 0.25)
	_limb(props, an, an + Vector3(-0.35, 0.02, -0.15), 0.035, 0.025, _m("bone"), 5)
	_limb(props, an + Vector3(-0.15, 0.02, -0.06), an + Vector3(-0.2, 0.18, 0.08), 0.022, 0.008, _m("bone"), 4)
	_limb(props, an + Vector3(-0.3, 0.02, -0.12), an + Vector3(-0.38, 0.16, 0.0), 0.02, 0.006, _m("bone"), 4)

func _vault_pipes() -> void:
	var sides := [[Vector3(-1, 0, 0), H], [Vector3(1, 0, 0), H], [Vector3(0, 0, -1), W]]
	for sd in sides:
		var n: Vector3 = sd[0]
		var count: int = sd[1]
		var along := Vector3(n.z, 0, -n.x).abs()
		var inner := (W * T / 2.0 - T - 0.0) if n.x != 0 else (H * T / 2.0 - T)
		for k in 2:
			var y := 1.5 + k * 0.62
			var r := 0.13 if k == 0 else 0.09
			var len := float(count) * T
			var pipe := Build.cyl(props, r, r, len, _m("pipe"), n * (inner - 0.2 - k * 0.05) + Vector3(0, y, 0), Vector3(0, 0, PI / 2) if n.x == 0 else Vector3(PI / 2, 0, 0), 10)
			pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for f in range(1, count, 2):
				var fp: Vector3 = n * (inner - 0.2 - k * 0.05) + along * (float(f) * T - len / 2.0) + Vector3(0, y, 0)
				Build.cyl(props, r + 0.05, r + 0.05, 0.08, _m("iron"), fp, Vector3(0, 0, PI / 2) if n.x == 0 else Vector3(PI / 2, 0, 0), 10).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a valve-wheel off the lower pipe
		var wp: Vector3 = n * (inner - 0.42) + along * T * (1.0 if count > 6 else 0.0) + Vector3(0, 1.5, 0)
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.16
		wheel.outer_radius = 0.2
		Build.mesh(props, wheel, _m("iron"), wp, Vector3(0, 0, PI / 2) if n.x != 0 else Vector3(PI / 2, 0, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# down here the light is a few lanterns and the faint blue of the gas
	for i in range(1, H - 1, 2):
		for sx in [0, W - 1]:
			var lp := tile_pos(sx, i) + Vector3((T * 0.5 + 0.22) * (1.0 if sx == 0 else -1.0), 2.25, 0)
			Build.box(props, Vector3(0.4, 0.04, 0.04), _m("iron"), lp + Vector3(0.18 * (-1.0 if sx == 0 else 1.0), 0.18, 0))
			Build.lantern(props, lp, 1.6, 8.0, Color(1.0, 0.7, 0.4))
	for i in range(1, W - 1, 3):
		Build.lantern(props, tile_pos(i, 0) + Vector3(0, 2.25, T * 0.5 + 0.22), 1.6, 8.0, Color(1.0, 0.7, 0.4))
	var hiss := OmniLight3D.new()
	hiss.light_color = Color(0.4, 0.6, 1.0)
	hiss.light_energy = 1.2
	hiss.omni_range = maxf(W, H) * T
	hiss.position = Vector3(0, 3.5, -H * T * 0.3)
	props.add_child(hiss)

# the places in Darujhistan, where the street lamps burn the city's blue gas
func _daru() -> bool:
	return decor.begins_with("city") or decor.begins_with("lakefront") or decor.begins_with("estate") or decor.begins_with("roof")

# a Darujhistan gas lamp: an iron post on a plinth, a glass lantern on top with the blue flame hissing in it
func _gaslamp(p: Vector3) -> void:
	var b := Node3D.new()
	b.position = p
	props.add_child(b)
	Build.box(b, Vector3(0.42, 0.18, 0.42), _m("stone_dark"), Vector3(0, 0.09, 0))
	Build.cyl(b, 0.12, 0.16, 0.3, _m("iron"), Vector3(0, 0.33, 0), Vector3.ZERO, 12)
	Build.cyl(b, 0.055, 0.075, 2.3, _m("iron"), Vector3(0, 1.6, 0), Vector3.ZERO, 10)
	Build.cyl(b, 0.11, 0.07, 0.1, _m("iron"), Vector3(0, 2.78, 0), Vector3.ZERO, 10).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the lantern: four corner posts, panes of lit glass, a pointed cap and a ring on top
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#5a8cf0")
	glass.emission_enabled = true
	glass.emission = Color("#2c62e8")
	glass.emission_energy_multiplier = 1.8
	glass.roughness = 0.15
	var lant := Build.box(b, Vector3(0.26, 0.38, 0.26), glass, Vector3(0, 3.02, 0))
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.box(b, Vector3(0.035, 0.42, 0.035), _m("iron"), Vector3(sx * 0.14, 3.02, sz * 0.14)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the lantern's base plate and cap sit right against the flame, so they cast no shadow: from that close a
	# little plate throws a dark square the size of a room onto the street
	Build.box(b, Vector3(0.34, 0.04, 0.34), _m("iron"), Vector3(0, 2.82, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cap := Build.cyl(b, 0.02, 0.24, 0.2, _m("iron"), Vector3(0, 3.31, 0), Vector3.ZERO, 4)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap.rotation.y = PI / 4
	var ring := TorusMesh.new()
	ring.inner_radius = 0.035
	ring.outer_radius = 0.06
	Build.mesh(b, ring, _m("iron"), Vector3(0, 3.46, 0), Vector3(PI / 2, 0, 0))
	var night: bool = look["time"] in ["night", "dusk", "dark"]
	var l := OmniLight3D.new()
	l.light_color = Color(0.45, 0.66, 1.0)
	# the gas is turned down by day: the flame in the glass only, nothing thrown on the street
	l.light_energy = 1.9 if night else (0.0 if look["time"] == "day" else 0.6)
	if look["time"] == "day":
		glass.emission_energy_multiplier = 0.35
	l.omni_range = 8.5
	l.shadow_enabled = l.light_energy > 0.0
	l.position = Vector3(0, 3.0, 0)
	# the post runs right up under the flame, so to its own light it would throw a dark ring on the street:
	# the lamp's own parts sit on a layer of their own that this light's shadows leave out (the sun still sees them)
	for k in b.get_children():
		if k is GeometryInstance3D:
			(k as GeometryInstance3D).layers = 1 << 10
	l.shadow_caster_mask = 0xFFFFF & ~(1 << 10)
	b.add_child(l)

# an iron fire-basket on three splayed legs, a bed of coals glowing in it
func _brazier(p: Vector3) -> void:
	var b := Node3D.new()
	b.position = p
	b.rotation.y = rng.randf() * TAU
	props.add_child(b)
	for k in 3:
		var a := k * TAU / 3.0
		var leg := Build.box(b, Vector3(0.07, 1.0, 0.07), _m("iron"), Vector3(sin(a) * 0.3, 0.46, cos(a) * 0.3))
		leg.rotation = Vector3(-cos(a) * 0.32, 0, sin(a) * 0.32)
		Build.box(b, Vector3(0.14, 0.04, 0.14), _m("iron"), Vector3(sin(a) * 0.46, 0.02, cos(a) * 0.46))
	# the bowl flares out, with a lip round the top and straps down its sides
	# its own fire sits above the bowl, so the bowl casts no shadow, or it would black out a disc round its feet
	var bowl := Build.cyl(b, 0.46, 0.22, 0.34, _m("iron"), Vector3(0, 0.95, 0), Vector3.ZERO, 16)
	bowl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lip := TorusMesh.new()
	lip.inner_radius = 0.42
	lip.outer_radius = 0.5
	lip.rings = 20
	lip.ring_segments = 6
	Build.mesh(b, lip, _m("iron"), Vector3(0, 1.12, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 6:
		var a := k * TAU / 6.0 + 0.3
		var strap := Build.box(b, Vector3(0.05, 0.36, 0.03), _m("iron"), Vector3(sin(a) * 0.36, 0.95, cos(a) * 0.36), Vector3(0, a, 0))
		strap.rotate_object_local(Vector3.RIGHT, 0.62)
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a bed of ash and black coal fills the bowl, or the fire above lit its bare iron floor to a pale disc
	Build.cyl(b, 0.43, 0.43, 0.03, _m("coal"), Vector3(0, 1.11, 0), Vector3.ZERO, 16).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 12:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.34)
		var coal := Build.rock(b, Vector3(sin(a) * r, 1.1, cos(a) * r), rng.randf_range(0.09, 0.14), rng.randi() % 9999, _m("coal" if k % 3 else "ember"))
		coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flames.append(Build.fire(b, Vector3(0, 1.08, 0), 0.5, false))

func _quorl(p: Vector3, yaw: float) -> void:
	var q := Node3D.new()
	q.position = p
	q.rotation.y = yaw
	q.scale = Vector3.ONE * 1.7
	props.add_child(q)
	var body := StandardMaterial3D.new()
	body.albedo_color = Color("#0d0b10")
	body.metallic = 0.3
	body.roughness = 0.18
	var wing := StandardMaterial3D.new()
	wing.albedo_color = Color(0.9, 0.82, 0.62, 0.3)
	wing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wing.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing.roughness = 0.3
	# the long segmented body, lying low on the grass
	for k in 4:
		var seg := CapsuleMesh.new()
		seg.radius = 0.3 - k * 0.04
		seg.height = 1.1
		Build.mesh(q, seg, body, Vector3(0, 0.32, -0.3 + k * 0.85), Vector3(PI / 2, 0, 0))
	var head := SphereMesh.new()
	head.radius = 0.3
	head.height = 0.5
	Build.mesh(q, head, body, Vector3(0, 0.4, -0.95))
	# four wings, folded down and out
	for side in [-1.0, 1.0]:
		for k in 2:
			var w := BoxMesh.new()
			w.size = Vector3(2.0, 0.02, 0.55)
			var wi := Build.mesh(q, w, wing, Vector3(side * 1.05, 0.38 - k * 0.05, -0.45 + k * 0.6), Vector3(0, side * (0.12 + k * 0.22), side * -0.16))
			wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _bush(p: Vector3, s: float) -> void:
	# a shrub is a clump: three or four rounded masses pressed together, low and wider than tall, each a shade
	# different, so it reads as growth and not a ball
	var heath: bool = look["ground"] == "heath"
	var n := 3 + rng.randi() % 2
	var a0 := rng.randf() * TAU
	for i in n:
		var a := a0 + i * TAU / n + rng.randf_range(-0.3, 0.3)
		var d := 0.0 if i == 0 else rng.randf_range(0.25, 0.4) * s
		var r := (0.5 if i == 0 else rng.randf_range(0.32, 0.42)) * s
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 1.5
		sm.radial_segments = 12
		sm.rings = 7
		b.mesh = sm
		if heath:
			b.material_override = _m("scrub" if rng.randf() < 0.6 else "scrub2")
		else:
			b.material_override = _m("leaf" if rng.randf() < 0.6 else "leaf2")
		b.position = p + Vector3(cos(a) * d, r * 0.62, sin(a) * d)
		b.rotation.y = rng.randf() * TAU
		props.add_child(b)

## open country gets a real sward over its ground: thousands of small clumps of blades, one multimesh, thick on
## the open tiles, thin on the tracks, none in the walls, and on out past the map's edge so the plain doesn't stop
func _meadow_grass() -> void:
	var g: String = look["ground"]
	var lawn := g == "lawn" and decor != "estate_storm"
	if g != "grass" and g != "heath" and not lawn:
		return
	var heath := g == "heath"
	var t: String = look["time"]
	var lo := Color("#3e4a24") if not heath else Color("#4a4a28")
	var hi := Color("#7a7a3c") if not heath else Color("#948e54")
	if lawn:
		# Simtal's lawn: clipped short and kept green
		lo = Color("#2e4a22")
		hi = Color("#56783a")
	if t == "night":
		# under the moon the blades catch more light than the earth between them
		lo = lo.lightened(0.15)
		hi = hi.lightened(0.2)
	elif t == "dusk" or t == "dawn":
		# a low sun goes through the blades and lights them from behind, gold against the darker ground
		lo = lo.lightened(0.3).lerp(Color("#c8a050"), 0.25)
		hi = hi.lightened(0.45).lerp(Color("#f0c060"), 0.3)
	# one clump: seven blades leaning out from a point, darker at the root
	var st_ := SurfaceTool.new()
	st_.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crng := RandomNumberGenerator.new()
	crng.seed = 4242
	for b in 7:
		var a := crng.randf() * TAU
		var lean := crng.randf_range(0.05, 0.22)
		var h := crng.randf_range(0.55, 1.0)
		var w := crng.randf_range(0.025, 0.04)
		var base := Vector3(cos(a) * 0.04, 0, sin(a) * 0.04)
		var side := Vector3(-sin(a), 0, cos(a)) * w
		var tip := base + Vector3(cos(a) * lean, h, sin(a) * lean)
		for v in [[base - side, 0.0], [base + side, 0.0], [tip, 1.0]]:
			st_.set_color(Color(v[1], v[1], v[1]))
			st_.set_normal(Vector3.UP)
			st_.add_vertex(v[0])
	var mesh := st_.commit()
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.albedo_color = Color.WHITE
	mesh.surface_set_material(0, mat)
	# the blade's own shade (dark root, light tip) is folded into the instance colour by a tiny shader instead,
	# so each clump can carry its own tint
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
varying float tipv;
varying vec3 tint;
void vertex() {
	tipv = COLOR.r; tint = INSTANCE_CUSTOM.rgb; NORMAL = vec3(0.0, 1.0, 0.0);
	// the wind goes over the grass in long slow waves, the tips moving and the roots still
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float w = sin(TIME * 1.3 + wp.x * 0.35 + wp.z * 0.2) * 0.5 + sin(TIME * 2.7 + wp.x * 1.1) * 0.15;
	VERTEX.x += w * 0.18 * COLOR.r * COLOR.r;
	VERTEX.z += w * 0.06 * COLOR.r * COLOR.r;
}
void fragment() { NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); ALBEDO = mix(tint * 0.7, tint, tipv); ROUGHNESS = 1.0; }
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	mesh.surface_set_material(0, smat)
	var pts: Array = []
	var margin := 0 if lawn else (7 if not low else 4)
	for y in range(-margin, H + margin):
		for x in range(-margin, W + margin):
			var c := _cell(x, y)
			var n := 0
			if x < 0 or y < 0 or x >= W or y >= H:
				n = 10
			elif c == "1":
				n = 40
			elif c == "." or c == "*" or c == "2":
				n = 16
			elif c == ",":
				n = 0 if lawn else 5
			elif c == "_" or c == ":":
				n = 1
			for k in n:
				var gp := Vector3(rng.randf_range(-T / 2, T / 2), 0, rng.randf_range(-T / 2, T / 2))
				if c == "1":
					# up over the turf bank's dome, sunk a little so no blade floats
					gp = Vector3(rng.randf_range(-T * 0.75, T * 0.75), 0, rng.randf_range(-T * 0.75, T * 0.75))
					gp.y = _bank_height(_bank_top.get(Vector2i(x, y), PackedVector3Array()), tile_pos(x, y) + gp)
				pts.append(tile_pos(x, y) + gp)
	if pts.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for i in pts.size():
		var s := rng.randf_range(0.4, 0.7) if not low else rng.randf_range(0.5, 0.8)
		if lawn:
			s *= 0.45
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s, s * 1.3))
		mm.set_instance_transform(i, Transform3D(b, pts[i]))
		mm.set_instance_custom_data(i, lo.lerp(hi, rng.randf_range(0.0, 1.0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(mi)

## the Rhivi barrow: a long low mound of bare earth the grass never took, four waist-high stones leaning together
## over it, and on the east side the gap where one has fallen, dark inside in a way that has nothing to do with the sun
func _barrow(c: Vector3) -> void:
	var mound := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.7
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	mound.mesh = sm
	mound.material_override = _m("barrow_earth")
	mound.position = c + Vector3(0, -0.3, 0)
	mound.scale = Vector3(1.35, 1.0, 0.95)
	props.add_child(mound)
	# three standing, leaning in over the mound
	for st in [[Vector3(-2.15, 0, 0.1), Vector3(0, 0, -0.32)], [Vector3(-0.3, 0, -1.55), Vector3(0.3, 0, 0)], [Vector3(0.2, 0, 1.55), Vector3(-0.3, 0, 0)]]:
		var o: Vector3 = st[0]
		var stone := Build.box(props, Vector3(0.5, 1.25, 0.32) if absf(o.x) < 1.0 else Vector3(0.32, 1.25, 0.55), _m("pale_stone"), c + o + Vector3(0, 0.55, 0), st[1] + Vector3(0, rng.randf_range(-0.15, 0.15), 0))
		stone.scale = Vector3(1, 1, 1) * rng.randf_range(0.95, 1.1)
	# the fourth, fallen on its face in the grass on the east side
	Build.box(props, Vector3(1.25, 0.3, 0.5), _m("pale_stone"), c + Vector3(2.75, 0.14, 0.4), Vector3(0, 0.5, 0.06))
	# and the gap it left: a black mouth in the mound's flank with a lintel over it
	var mouth := Build.box(props, Vector3(0.7, 0.62, 0.66), _m("void_black"), c + Vector3(2.05, 0.28, 0), Vector3(0, 0, 0.35))
	mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.box(props, Vector3(0.5, 0.2, 1.1), _m("pale_stone"), c + Vector3(2.1, 0.68, 0), Vector3(0, 0, 0.35))
	for sz in [-0.48, 0.48]:
		Build.box(props, Vector3(0.36, 0.7, 0.2), _m("pale_stone"), c + Vector3(2.28, 0.3, sz), Vector3(0, 0, 0.12))

## a cart road: packed earth a little proud of the grass, two dark wheel ruts and a ridge of grass between them,
## a stone or two pressed in; it runs along whichever way its neighbours do
func _road(p: Vector3, x: int, y: int) -> void:
	var along_x := _cell(x - 1, y) in ["_", "<", ">"] or _cell(x + 1, y) in ["_", "<", ">"] or not (_cell(x, y - 1) in ["_", "<", ">"] or _cell(x, y + 1) in ["_", "<", ">"])
	var rot := Vector3(0, 0 if along_x else PI / 2, 0)
	# the bed thins out into the grass at its edges, no hard kerb
	var bpm := PlaneMesh.new()
	bpm.size = Vector2(T * 1.02, T * 1.45)
	var bed := Build.mesh(props, bpm, _road_soft(), p + Vector3(0, 0.025, 0), rot, Vector3.ONE, false)
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1, 1]:
		var off := Vector3(0, 0, side * 0.42) if along_x else Vector3(side * 0.42, 0, 0)
		var rut := Build.box(props, Vector3(T, 0.012, 0.2), _m("rut"), p + off + Vector3(0, 0.045, 0), rot)
		rut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in (4 if look["time"] != "night" else 0):
		var t := rng.randf_range(-T / 2, T / 2)
		var q := rng.randf_range(-0.1, 0.1) if i < 2 else (rng.randf_range(0.8, 0.95) * (1 if i % 2 else -1))
		_tuft(p + (Vector3(t, 0, q) if along_x else Vector3(q, 0, t)) + Vector3(0, 0.04, 0))
	if rng.randf() < 0.3:
		var t2 := rng.randf_range(-0.6, 0.6)
		var sd := 0.42 * (1 if rng.randf() < 0.5 else -1)
		var pd := Build.cyl(props, 0.17, 0.17, 0.01, _m("puddle"), p + (Vector3(t2, 0.052, sd) if along_x else Vector3(sd, 0.052, t2)), Vector3.ZERO, 14)
		pd.scale = Vector3(1.6, 1, 0.75) if along_x else Vector3(0.75, 1, 1.6)
		pd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng.randf() < 0.5:
		var e := rng.randf_range(-T / 2, T / 2)
		var q := rng.randf_range(-0.75, 0.75)
		Build.rock(props, p + (Vector3(e, 0.03, q) if along_x else Vector3(q, 0.03, e)), rng.randf_range(0.08, 0.16), rng.randi() % 9999, _m("stone_dark"), 0.4)

## a cordon post in the street: a squared watch post on a stone foot, a rope run to the next post along,
## sagging between them
func _cordon_post(p: Vector3, x: int, y: int) -> void:
	var top := p + Vector3(0, 1.0, 0)
	Build.box(props, Vector3(0.36, 0.14, 0.36), _m("stone_dark"), p + Vector3(0, 0.07, 0))
	Build.box(props, Vector3(0.14, 1.1, 0.14), _m("wood_dark"), p + Vector3(0, 0.6, 0), Vector3(0, rng.randf_range(-0.2, 0.2), 0))
	Build.box(props, Vector3(0.2, 0.06, 0.2), _m("wood_dark"), p + Vector3(0, 1.16, 0))
	Build.cyl(props, 0.085, 0.085, 0.08, _m("rope"), top, Vector3.ZERO, 8)
	# only to the very next post: a gap in the line is a way through and stays open
	for d in [Vector2i(1, 0), Vector2i(0, 1)]:
		if _cell(x + d.x, y + d.y) != "x":
			continue
		var b := tile_pos(x + d.x, y + d.y) + Vector3(0, 1.0, 0)
		var span := top.distance_to(b)
		var sag := 0.12 + span * 0.05
		var prev := top
		for k in range(1, 11):
			var t := k / 10.0
			var q := top.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
			var mid := (prev + q) / 2.0
			var cord := Build.box(props, Vector3(0.035, 0.035, prev.distance_to(q)), _m("rope"), mid)
			cord.look_at_from_position(mid, q, Vector3.UP)
			cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			prev = q

## a hole blown in the street: torn cobbles heaved up round a black mouth, broken setts flung about
func _street_hole(p: Vector3) -> void:
	var pit := Build.cyl(props, 0.85, 0.85, 0.02, _m("black"), p + Vector3(0, 0.015, 0), Vector3.ZERO, 18)
	pit.scale = Vector3(1.0, 1.0, rng.randf_range(0.8, 1.0))
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := Build.cyl(props, 1.0, 1.0, 0.012, _m("pit"), p + Vector3(0, 0.01, 0), Vector3.ZERO, 20)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scorch := Build.cyl(props, 1.6, 1.6, 0.008, _m("scuff"), p + Vector3(0, 0.006, 0), Vector3.ZERO, 20)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 11:
		var a := k * TAU / 11.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.8, 1.15)
		var sz := rng.randf_range(0.8, 1.4)
		Build.box(props, Vector3(0.32, 0.14, 0.24) * sz, _m("stone"), p + Vector3(cos(a) * r, 0.1, sin(a) * r), Vector3(rng.randf_range(-0.7, 0.7), -a, rng.randf_range(0.35, 0.9)))
	for k in 9:
		var a2 := rng.randf() * TAU
		var r2 := rng.randf_range(1.2, 2.6)
		Build.box(props, Vector3(0.22, 0.1, 0.17), _m("stone"), p + Vector3(cos(a2) * r2, 0.05, sin(a2) * r2), Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))

## a tether stake: a stout post, axe-pointed and driven at a lean, a rope bound round its head and a coil
## of it lying in the grass, with a short peg or two beside it
func _stake(p: Vector3) -> void:
	var n := Node3D.new()
	props.add_child(n)
	n.position = p
	n.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
	var hh := rng.randf_range(1.1, 1.5)
	Build.cyl(n, 0.1, 0.12, hh, _m("wood"), Vector3(0, hh / 2, 0), Vector3.ZERO, 7)
	var tip := Build.cyl(n, 0.0, 0.1, 0.14, _m("wood"), Vector3(0, hh + 0.07, 0), Vector3.ZERO, 7)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		Build.cyl(n, 0.125, 0.125, 0.05, _m("rope"), Vector3(0, hh - 0.18 - k * 0.07, 0), Vector3.ZERO, 10)
	for k in 3:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.17 + k * 0.035
		tor.outer_radius = tor.inner_radius + 0.045
		tor.rings = 16
		tor.ring_segments = 6
		Build.mesh(n, tor, _m("rope"), Vector3(0.45, 0.025 + (k % 2) * 0.02, 0.15), Vector3(0, 0, 0.05))
	Build.box(n, Vector3(0.05, 0.05, 0.5), _m("rope"), Vector3(0.12, 0.2, 0.07), Vector3(0.6, 0.9, 0))
	for k in rng.randi_range(1, 2):
		var a := rng.randf() * TAU
		Build.cyl(n, 0.04, 0.05, 0.35, _m("wood"), Vector3(cos(a) * 0.55, 0.15, sin(a) * 0.55), Vector3.ZERO, 6)
	Build.rock(n, Vector3(0, 0, 0), 0.22, rng.randi() % 9999, _m("turf"), 0.3)

## the height of a turf bank's skin over a ground point: the highest of its vertices near that point, a little sunk
func _bank_height(wv: PackedVector3Array, q: Vector3) -> float:
	var best := 0.0
	for v in wv:
		if Vector2(v.x - q.x, v.z - q.z).length_squared() < 0.09 and v.y > best:
			best = v.y
	return max(0.0, best - 0.06)

## a clump of thin dry blades fanning out from one root, not fat spikes
func _tuft(p: Vector3, tall := 1.0, mat := "dry", thick := 1.0) -> void:
	var n := rng.randi_range(5, 7) if thick <= 1.0 else rng.randi_range(8, 11)
	var a0 := rng.randf() * TAU
	for i in n:
		var a := a0 + TAU * i / n + rng.randf_range(-0.3, 0.3)
		var h := rng.randf_range(0.18, 0.38) * tall
		var lean := rng.randf_range(0.25, 0.6)
		var dir := Vector3(cos(a), 0, sin(a))
		# tilt the blade's tip out along dir, its root staying at the clump's heart
		var rot := Vector3(dir.z * lean, 0, -dir.x * lean)
		var mid := p + dir * (sin(lean) * h / 2 + 0.02) + Vector3(0, cos(lean) * h / 2, 0)
		# gathered, not built: thousands of blades as separate meshes cost a draw call each
		var key := "%s|%.2f" % [mat if look["time"] != "night" else "tuft_night", thick]
		if not _blades.has(key):
			_blades[key] = []
		_blades[key].append(Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(1, h, 1)), mid))

## a quay or a street can have eighteen lamps, each throwing shadows: only the ones nearest the middle of the
## board keep theirs (the rest still light the street), so a lamp-lit board doesn't cost a shadow pass per lamp
const SHADOW_LAMPS := 8
func _cap_shadows() -> void:
	var ls: Array = []
	var stack: Array = [self]
	while stack.size():
		var nd: Node = stack.pop_back()
		if nd is OmniLight3D or nd is SpotLight3D:
			if (nd as Light3D).shadow_enabled:
				ls.append(nd)
		stack.append_array(nd.get_children())
	if ls.size() <= SHADOW_LAMPS:
		return
	var mid := center()
	var at := {}
	for l in ls:
		# where the lamp stands on the board, walked up to the board itself (it may not be in the scene yet)
		var xf: Transform3D = (l as Node3D).transform
		var pn: Node = (l as Node).get_parent()
		while pn != null and pn != self and pn is Node3D:
			xf = (pn as Node3D).transform * xf
			pn = pn.get_parent()
		at[l] = xf.origin.distance_squared_to(mid)
	ls.sort_custom(func(a, b): return at[a] < at[b])
	for i in range(SHADOW_LAMPS, ls.size()):
		(ls[i] as Light3D).shadow_enabled = false

## a straw: gathered like the grass blades and drawn in the same batch pass
func _straw(size: Vector3, pos: Vector3, rot: Vector3) -> void:
	if not _blades.has("straw|box"):
		_blades["straw|box"] = []
	_blades["straw|box"].append(Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos))

## every gathered blade of one material and thickness as one MultiMesh: a unit cone stretched to each blade's height
func _flush_blades() -> void:
	for key in _blades:
		var parts: PackedStringArray = str(key).split("|")
		var cone: Mesh
		if parts[1] == "box":
			cone = BoxMesh.new()
		else:
			var cy := CylinderMesh.new()
			cy.top_radius = 0.0
			cy.bottom_radius = 0.014 * float(parts[1])
			cy.height = 1.0
			cy.radial_segments = 3
			cy.rings = 1
			cone = cy
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cone
		var xs: Array = _blades[key]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _m(parts[0])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		props.add_child(mmi)
	_blades.clear()

func _tree(p: Vector3, dead: bool, s := 1.0) -> void:
	var h := rng.randf_range(3.0, 4.2) * s
	Build.cyl(props, 0.14 * s, 0.24 * s, h, _m("wood_dark"), p + Vector3(0, h / 2, 0), Vector3.ZERO, 8)
	if dead:
		for i in 4:
			var a := rng.randf() * TAU
			Build.beam(props, p + Vector3(0, h * rng.randf_range(0.55, 0.9), 0), p + Vector3(cos(a) * 1.2, h * rng.randf_range(0.9, 1.2), sin(a) * 1.2), 0.08, _m("wood_dark"))
	else:
		# a crown of several rounded masses of leaf, not one ball: a big one in the middle, smaller ones around
		# and above it, each a shade different, so the tree has a shape and the light breaks over it
		var masses := [[Vector3(0, 0, 0), 1.15], [Vector3(0.75, -0.25, 0.3), 0.8], [Vector3(-0.7, -0.15, -0.35), 0.85],
			[Vector3(0.2, 0.55, -0.5), 0.75], [Vector3(-0.35, 0.5, 0.55), 0.7], [Vector3(0.3, -0.35, -0.75), 0.65]]
		var tilt := rng.randf() * TAU
		for mz in masses:
			var o: Vector3 = (mz[0] as Vector3).rotated(Vector3.UP, tilt)
			var r: float = mz[1] * s * rng.randf_range(0.9, 1.1)
			var c := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 1.7
			sm.radial_segments = 14
			sm.rings = 8
			c.mesh = sm
			c.material_override = _m("leaf" if rng.randf() < 0.6 else "leaf2")
			c.position = p + Vector3(0, h, 0) + o * s
			c.rotation.y = rng.randf() * TAU
			props.add_child(c)
		# a couple of limbs reaching up into the crown
		for i in 2:
			var a := tilt + i * PI + 0.6
			Build.beam(props, p + Vector3(0, h * 0.62, 0), p + Vector3(cos(a) * 0.7 * s, h * 0.95, sin(a) * 0.7 * s), 0.08 * s, _m("wood_dark"))

func _tent(p: Vector3, big: bool, s := 1.0) -> void:
	var w := (1.9 if big else 1.5) * s
	var h := (1.7 if big else 1.2) * s
	var d := w * 1.15
	var n := Node3D.new()
	n.position = p
	n.rotation.y = rng.randf_range(-0.2, 0.2) + (PI / 2 if rng.randf() < 0.5 else 0.0)
	props.add_child(n)
	var canvas := _m("canvas").duplicate() as StandardMaterial3D
	canvas.albedo_color = Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.22))
	var wall := 0.0
	if big:
		# a wall tent: a low canvas skirt under the roof
		wall = 0.45 * s
		Build.box(n, Vector3(w * 0.98, wall, d), canvas, Vector3(0, wall / 2, 0))
	var pm := PrismMesh.new()
	pm.size = Vector3(w, h, d)
	Build.mesh(n, pm, canvas, Vector3(0, wall + h / 2, 0))
	# the door: a dark triangle of shadow at the front, one flap tied back
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#0e0b09")
	dark.roughness = 1.0
	if big and look["time"] == "night":
		dark.emission_enabled = true
		dark.emission = Color("#ff9a50")
		dark.emission_energy_multiplier = 0.6
	var door := PrismMesh.new()
	door.size = Vector3(w * 0.38, (h + wall) * 0.72, 0.02)
	Build.mesh(n, door, dark, Vector3(0, (h + wall) * 0.36, d / 2 + 0.012))
	Build.box(n, Vector3(w * 0.12, (h + wall) * 0.6, 0.04), canvas, Vector3(w * 0.24, (h + wall) * 0.3, d / 2 + 0.05), Vector3(0, 0, -0.25))
	# the ridge pole, its uprights, and guy lines to pegs
	var wood := _m("wood_dark")
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color("#8a7a5c")
	rope.roughness = 1.0
	Build.box(n, Vector3(0.07, 0.07, d + 0.35), wood, Vector3(0, wall + h + 0.02, 0))
	for sz in [-1.0, 1.0]:
		Build.box(n, Vector3(0.06, wall + h + 0.25, 0.06), wood, Vector3(0, (wall + h + 0.25) / 2, sz * (d / 2 + 0.12)))
		var top := Vector3(0, wall + h + 0.1, sz * (d / 2 + 0.12))
		var peg := Vector3(0, 0.03, sz * (d / 2 + 0.95 * s))
		Build.beam(n, top, peg, 0.015, rope)
		Build.box(n, Vector3(0.06, 0.18, 0.06), wood, peg + Vector3(0, 0.06, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-0.3, 0.3]:
			if big:
				# guy lines from the eaves down to pegs, not sticks poking out
				var eave := Vector3(sx * w / 2, wall + 0.02, sz * d)
				var gp := Vector3(sx * (w / 2 + 0.85 * s), 0.03, sz * d * 1.15)
				Build.beam(n, eave, gp, 0.01, rope)
				Build.box(n, Vector3(0.05, 0.14, 0.05), wood, gp + Vector3(0, 0.04, 0))
			else:
				# the canvas edge pegged down at the corners
				Build.box(n, Vector3(0.05, 0.12, 0.05), wood, Vector3(sx * (w / 2 + 0.06), 0.04, sz * d * 1.55))
	if look["time"] == "night" and big:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffb070")
		l.light_energy = 0.9
		l.omni_range = 3.5
		l.position = p + Vector3(0, 0.6, 0)
		props.add_child(l)

func _wagon(p: Vector3, turn: bool) -> void:
	# a carter's wagon: a plank bed on two axles, spoked wheels, a canvas tilt over hoops,
	# a box seat up front and the tongue propped up
	var n := Node3D.new()
	n.position = p
	n.rotation.y = (PI / 2 if turn else 0.0) + rng.randf_range(-0.08, 0.08)
	props.add_child(n)
	var wd := _m("wood")
	var wk := _m("wood_dark")
	Build.box(n, Vector3(1.2, 0.08, 1.95), wk, Vector3(0, 0.56, 0))
	for sx in [-0.6, 0.6]:
		Build.box(n, Vector3(0.06, 0.42, 1.95), wd, Vector3(sx, 0.81, 0))
		for k in 3:
			Build.box(n, Vector3(0.07, 0.025, 1.96), wk, Vector3(sx, 0.66 + k * 0.14, 0))
	Build.box(n, Vector3(1.2, 0.42, 0.06), wd, Vector3(0, 0.81, 0.96))
	Build.box(n, Vector3(1.2, 0.36, 0.06), wd, Vector3(0, 0.78, -0.96), Vector3(-0.12, 0, 0))
	Build.box(n, Vector3(1.1, 0.25, 1.85), _m("black"), Vector3(0, 0.72, 0))
	# axles and four spoked wheels
	for sz in [-0.62, 0.62]:
		Build.cyl(n, 0.05, 0.05, 1.5, wk, Vector3(0, 0.4, sz), Vector3(0, 0, PI / 2), 6)
		for sx in [-0.7, 0.7]:
			var wh := Node3D.new()
			wh.position = Vector3(sx, 0.4, sz)
			wh.rotation = Vector3(rng.randf() * TAU, 0, 0)
			n.add_child(wh)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.33
			rim.outer_radius = 0.4
			rim.rings = 20
			rim.ring_segments = 5
			Build.mesh(wh, rim, wk, Vector3.ZERO, Vector3(0, 0, PI / 2))
			Build.cyl(wh, 0.08, 0.08, 0.16, wk, Vector3.ZERO, Vector3(0, 0, PI / 2), 8)
			for k in 8:
				var a := k * TAU / 8.0
				Build.box(wh, Vector3(0.035, 0.34, 0.035), wd, Vector3(0, cos(a) * 0.19, sin(a) * 0.19), Vector3(a, 0, 0))
	# the tilt: canvas stretched over four bent hoops
	var cov := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.64
	cm.bottom_radius = 0.64
	cm.height = 1.75
	cm.radial_segments = 20
	cov.mesh = cm
	cov.material_override = _m("canvas")
	cov.position = Vector3(0, 1.0, -0.05)
	cov.rotation.x = PI / 2
	cov.scale = Vector3(1, 1, 0.85)
	n.add_child(cov)
	for k in 4:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.635
		hoop.outer_radius = 0.67
		hoop.rings = 20
		hoop.ring_segments = 4
		var hm := Build.mesh(n, hoop, wk, Vector3(0, 1.0, -0.8 + k * 0.5), Vector3(PI / 2, 0, 0))
		hm.scale = Vector3(1, 1, 0.85)
	# each end drawn in on its puckering string to a dark round opening
	for ez in [-0.928, 0.828]:
		var hole := Build.cyl(n, 0.4, 0.4, 0.012, _m("black"), Vector3(0, 1.02, ez), Vector3(PI / 2, 0, 0), 16)
		hole.scale = Vector3(1, 1, 0.85)
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pk := TorusMesh.new()
		pk.inner_radius = 0.38
		pk.outer_radius = 0.6
		pk.rings = 20
		pk.ring_segments = 6
		var pm := Build.mesh(n, pk, _m("canvas"), Vector3(0, 1.0, ez), Vector3(PI / 2, 0, 0))
		pm.scale = Vector3(1, 0.35, 0.85)
	# the box seat, a footboard, and the tongue
	Build.box(n, Vector3(1.0, 0.1, 0.35), wd, Vector3(0, 1.12, 1.05))
	Build.box(n, Vector3(0.06, 0.5, 0.06), wk, Vector3(-0.45, 0.85, 1.12))
	Build.box(n, Vector3(0.06, 0.5, 0.06), wk, Vector3(0.45, 0.85, 1.12))
	Build.box(n, Vector3(1.0, 0.05, 0.3), wk, Vector3(0, 0.72, 1.3), Vector3(0.5, 0, 0))
	# the tongue propped up against the footboard, out of the way
	Build.box(n, Vector3(0.09, 0.09, 1.5), wd, Vector3(0, 1.05, 1.5), Vector3(-0.9, 0, 0))
	# a sack slumped at the tail
	var sack := Build.rock(n, Vector3(0.25, 0.85, -0.85), 0.28, rng.randi() % 9999, _m("canvas"), 0.8)
	sack.scale = Vector3(1.1, 0.9, 0.8)

func _horse(p: Vector3, a: float) -> void:
	# a picketed horse, head down at a fork of hay or up and looking: a barrel with chest and quarters, a neck
	# that tapers to a long head with a dark muzzle and pricked ears, straight forelegs, hind legs that break at
	# the hock, a mane, a full tail, and a lead rope to a peg; bay, chestnut, dun, grey or black
	var n := Node3D.new()
	n.position = p
	n.rotation.y = a
	props.add_child(n)
	var coats := [Color("#3a2418"), Color("#4e2c18"), Color("#6a5034"), Color("#5e5a56"), Color("#1e1612")]
	var ci := rng.randi() % coats.size()
	var m := StandardMaterial3D.new()
	m.albedo_color = coats[ci]
	m.roughness = 0.6
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#14100d") if ci != 3 else Color("#3a3634")
	dark.roughness = 0.9
	var hoof := StandardMaterial3D.new()
	hoof.albedo_color = Color("#221c18")
	hoof.roughness = 0.5
	var body := CapsuleMesh.new()
	body.radius = 0.3
	body.height = 1.4
	Build.mesh(n, body, m, Vector3(0, 1.06, 0), Vector3(PI / 2, 0, 0), Vector3(0.95, 1.05, 1.0))
	_blob(n, 0.31, m, Vector3(0, 1.1, 0.48), Vector3(0.88, 1.0, 0.8))
	_blob(n, 0.33, m, Vector3(0, 1.13, -0.48), Vector3(0.95, 0.98, 0.85))
	var grazing := rng.randf() < 0.5
	# the neck runs forward and up from the withers, or forward and down; the head hangs off its end
	var neck_base := Vector3(0, 1.26, 0.6)
	var neck_dir := (Vector3(0, -0.5, 0.86) if grazing else Vector3(0, 0.8, 0.6)).normalized()
	var poll := neck_base + neck_dir * 0.72
	_limb(n, neck_base, poll, 0.23, 0.12, m, 10)
	_blob(n, 0.14, m, poll, Vector3(0.75, 1.0, 1.0))
	var head_dir := (Vector3(0, -0.96, 0.28) if grazing else Vector3(0, -0.55, 0.84)).normalized()
	var muzzle := poll + head_dir * 0.5
	_limb(n, poll, muzzle, 0.11, 0.075, m, 8)
	_blob(n, 0.08, dark, muzzle, Vector3(0.85, 1.0, 1.0))
	for ex in [-0.055, 0.055]:
		_limb(n, poll + Vector3(ex, 0.03, -0.03), poll + Vector3(ex * 1.6, 0.18, -0.08), 0.03, 0.0, m, 4)
	if rng.randf() < 0.3:
		# a blaze down the face
		_limb(n, poll + head_dir * 0.08 + head_dir.cross(Vector3.RIGHT) * 0.085, muzzle + head_dir.cross(Vector3.RIGHT) * 0.06, 0.025, 0.02, _m("blaze"), 4)
	# mane along the crest, tail falling from the croup
	_limb(n, neck_base + Vector3(0, 0.17, -0.12), poll + Vector3(0, 0.1, -0.06), 0.045, 0.035, dark, 5)
	_blob(n, 0.07, dark, Vector3(0, 1.32, -0.86), Vector3.ONE)
	var swish := rng.randf_range(-0.12, 0.12)
	_limb(n, Vector3(0, 1.3, -0.88), Vector3(swish, 0.42, -1.0), 0.07, 0.03, dark, 7)
	var socks := rng.randf() < 0.35
	for sx in [-0.15, 0.15]:
		# forelegs: forearm, knee, cannon, fetlock, hoof
		var fz := 0.5 + rng.randf_range(-0.04, 0.04)
		_limb(n, Vector3(sx, 0.95, fz), Vector3(sx, 0.5, fz), 0.1, 0.065, m, 7)
		_blob(n, 0.062, m, Vector3(sx, 0.5, fz), Vector3.ONE)
		_limb(n, Vector3(sx, 0.5, fz), Vector3(sx, 0.11, fz + 0.03), 0.045, 0.04, _m("blaze") if socks and sx < 0 else m, 6)
		_blob(n, 0.05, m, Vector3(sx, 0.1, fz + 0.03), Vector3.ONE)
		Build.cyl(n, 0.055, 0.068, 0.08, hoof, Vector3(sx, 0.04, fz + 0.05), Vector3.ZERO, 8)
		# hind legs: gaskin down and back to the hock, cannon straight down from it
		var hz := -0.5 + rng.randf_range(-0.04, 0.04)
		var hock := Vector3(sx, 0.52, hz - 0.16)
		_limb(n, Vector3(sx, 1.0, hz), hock, 0.12, 0.06, m, 7)
		_blob(n, 0.06, m, hock, Vector3(0.9, 1.0, 1.2))
		_limb(n, hock, Vector3(sx, 0.11, hz - 0.1), 0.045, 0.04, _m("blaze") if socks and sx > 0 else m, 6)
		_blob(n, 0.05, m, Vector3(sx, 0.1, hz - 0.1), Vector3.ONE)
		Build.cyl(n, 0.055, 0.068, 0.08, hoof, Vector3(sx, 0.04, hz - 0.08), Vector3.ZERO, 8)
	if rng.randf() < 0.4:
		# a saddle blanket left on, dyed wool, hanging down both flanks
		var wool := StandardMaterial3D.new()
		wool.albedo_color = [Color("#4a2420"), Color("#283246"), Color("#4a4430")][rng.randi() % 3]
		wool.roughness = 1.0
		Build.box(n, Vector3(0.6, 0.025, 0.58), wool, Vector3(0, 1.385, 0.1))
		for s in [-1.0, 1.0]:
			Build.box(n, Vector3(0.025, 0.3, 0.58), wool, Vector3(s * 0.305, 1.24, 0.1), Vector3(0, 0, s * 0.14))
	# a lead rope from the halter to a peg in the ground ahead, and hay under the nose of a grazer
	var peg := Vector3(rng.randf_range(-0.25, 0.25), 0.12, muzzle.z + 0.55)
	Build.cyl(n, 0.035, 0.045, 0.3, _m("wood"), Vector3(peg.x, 0.13, peg.z), Vector3(0.2, 0, 0), 6)
	var sag := (muzzle + peg) / 2.0 + Vector3(0, -0.12 if not grazing else 0.0, 0)
	sag.y = maxf(sag.y, 0.05)
	_limb(n, muzzle + Vector3(0, -0.04, 0), sag, 0.015, 0.015, _m("rope"), 4)
	_limb(n, sag, peg + Vector3(0, 0.12, 0), 0.015, 0.015, _m("rope"), 4)
	if grazing:
		for k in 5:
			var hp := Vector3(muzzle.x + rng.randf_range(-0.2, 0.2), 0.04, muzzle.z + rng.randf_range(-0.12, 0.2))
			_blob(n, rng.randf_range(0.09, 0.15), _m("hay"), hp, Vector3(1.0, 0.28, 1.0))

## a stretched sphere, for the rounded parts of a creature
func _blob(parent: Node3D, r: float, mat: Material, at: Vector3, scl: Vector3) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	return Build.mesh(parent, s, mat, at, Vector3.ZERO, scl)

## a tapered rod from a to b, thicker at a
func _limb(parent: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, mat: Material, segs := 6) -> MeshInstance3D:
	var d := b - a
	var mi := Build.cyl(parent, rb, ra, d.length(), mat, (a + b) / 2.0, Vector3.ZERO, segs)
	var dn := d.normalized()
	if absf(dn.dot(Vector3.UP)) < 0.9999:
		mi.basis = Basis(Quaternion(Vector3.UP, dn))
	elif dn.y < 0:
		mi.basis = Basis(Vector3.RIGHT, PI)
	return mi

func _exit_mark(p: Vector3, c: String) -> void:
	var dir := {"<": Vector3(-1, 0, 0), ">": Vector3(1, 0, 0), "^": Vector3(0, 0, -1), "v": Vector3(0, 0, 1)}[c] as Vector3
	# two glowing chevrons on the ground pointing the way out, not a lit tile someone left lying there
	var n := Node3D.new()
	n.position = p + Vector3(0, 0.03, 0)
	n.rotation.y = atan2(dir.x, dir.z)
	marks.add_child(n)
	for t in [-0.15, 0.3]:
		for sx in [-1.0, 1.0]:
			var arm := Build.box(n, Vector3(0.13, 0.025, 0.56), _m("glow"), Vector3(sx * 0.19, 0, t - 0.19), Vector3(0, -sx * PI / 4, 0))
			arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			arm.transparency = 0.35 if t > 0.0 else 0.55

# ---------------------------------------------------------------- the camera

func cam_place(delta: float) -> void:
	if cam == null:
		return
	if orbit:
		cam_yaw += delta * 0.06
	_shake = maxf(0.0, _shake - delta * 2.5)
	var off := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	var want := cam_focus + off
	cam.position = cam.position.lerp(want, clampf(delta * 6.0, 0, 1)) if cam.position != Vector3.ZERO else want
	if _shake > 0:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.25
	cam.look_at(cam_focus + Vector3(0, 0.8, 0), Vector3.UP)

func shake(k := 1.0) -> void:
	_shake = maxf(_shake, k)

func _process(delta: float) -> void:
	_t += delta
	cam_place(delta)
	_cutaway(delta)

## houses standing between the camera and whoever it watches sink to a stub, so the street stays in view
func _cutaway(delta: float) -> void:
	if _houses.is_empty():
		return
	var fwd := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var side := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var reach := cam_dist * cos(cam_pitch) + 2.0
	var vs := get_viewport().get_visible_rect().size if cam != null else Vector2.ZERO
	var fy := -1.0
	var fd := 0.0
	if cam != null and vs.y > 0.0 and not cam.is_position_behind(cam_focus):
		fy = cam.unproject_position(cam_focus + Vector3(0, 1.0, 0)).y
		fd = cam.global_position.distance_to(cam_focus)
	for hn in _houses:
		if not is_instance_valid(hn):
			continue
		var d: Vector3 = (hn as Node3D).position - cam_focus
		var along := d.dot(fwd)
		var lat := absf(d.dot(side))
		var hide := not orbit and along > 1.2 and along < reach and lat < 4.0 + along * 0.35
		if not hide and along > 1.2 and cam != null and vs.y > 0.0:
			# a roof filling the bottom of the screen walls off the near street: sink it too
			var top: Vector3 = (hn as Node3D).global_position + Vector3(0, 3.0, 0)
			if not cam.is_position_behind(top):
				var sp := cam.unproject_position(top)
				var inx := sp.x > -vs.x * 0.1 and sp.x < vs.x * 1.1
				hide = inx and sp.y > vs.y * 0.72
				# nearer the camera than whoever it watches and drawn below them: it's in the way
				if not hide and fy >= 0.0 and inx:
					var low_top: Vector3 = (hn as Node3D).global_position + Vector3(0, 1.0, 0)
					var lsp := cam.unproject_position(low_top)
					hide = lsp.y > fy + vs.y * 0.06 and cam.global_position.distance_to((hn as Node3D).global_position) < fd - 1.0
		var want := 0.22 if hide else 1.0
		var sc: Vector3 = (hn as Node3D).scale
		sc.y = move_toward(sc.y, want, delta * 3.0)
		(hn as Node3D).scale = sc
		# a sunk house shows its walls cut off, not a squashed roof spread flat across the view
		var rf = ((hn as Node3D).get_meta("roof") if (hn as Node3D).has_meta("roof") else null)
		if rf != null and is_instance_valid(rf):
			(rf as Node3D).visible = sc.y > 0.6
		var cp = ((hn as Node3D).get_meta("cap") if (hn as Node3D).has_meta("cap") else null)
		if cp != null and is_instance_valid(cp):
			(cp as Node3D).visible = sc.y <= 0.6
		var lamp = ((hn as Node3D).get_meta("lamp") if (hn as Node3D).has_meta("lamp") else null)
		if lamp != null:
			var k := clampf((sc.y - 0.22) / 0.78, 0.0, 1.0)
			for ln in lamp:
				if is_instance_valid(ln):
					var n3 := ln as Node3D
					if not n3.has_meta("y0"):
						n3.set_meta("y0", n3.position.y)
					var y0: float = n3.get_meta("y0")
					n3.position.y = lerpf(y0 - 1.5, y0, k)

func handle_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = mb.pressed
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = clampf(cam_dist * 0.9, 6.0, 40.0)
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = clampf(cam_dist * 1.1, 6.0, 40.0)
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var hit = ground_at(mb.position)
			if hit != null:
				var fk := fig_near(hit)
				if fk != "":
					clicked_fig.emit(fk)
				else:
					var tl := pos_tile(hit)
					clicked_tile.emit(tl.x, tl.y)
				return true
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _drag:
			cam_yaw -= mm.relative.x * 0.006
			cam_pitch = clampf(cam_pitch + mm.relative.y * 0.004, 0.35, 1.45)
			return true
		var hit2 = ground_at(mm.position)
		if hit2 != null:
			var tl2 := pos_tile(hit2)
			if tl2 != _hover:
				_hover = tl2
				hover_tile.emit(tl2.x, tl2.y)
	return false

func ground_at(screen: Vector2):
	if cam == null:
		return null
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if absf(d.y) < 0.0001:
		return null
	var t := -o.y / d.y
	if t < 0:
		return null
	return o + d * t

func fig_near(p: Vector3) -> String:
	var best := ""
	var bd := 1.0
	for k in figs:
		var f: Node3D = figs[k]
		if not is_instance_valid(f) or not f.visible or f.has_meta("noclick"):
			continue
		var d := Vector2(f.position.x - p.x, f.position.z - p.z).length()
		if d < bd:
			bd = d
			best = k
	return best

# ---------------------------------------------------------------- figures

func add_fig(key: String, kind: String, nm: String, at: Vector3) -> Node3D:
	if figs.has(key) and is_instance_valid(figs[key]):
		return figs[key]
	var body := Looks.body(kind)
	var f: Node3D
	if body == "hound":
		f = Beast.new().setup(kind)
	else:
		f = Fig.new().setup(Looks.kit(st, kind), nm, body)
		if kind == "wight" or kind.contains("barrow") or kind.ends_with("_keeper"):
			# the barrow dead carry a little of their own cold light, as their eyes do on the page, so they read in the dark
			var gl := OmniLight3D.new()
			gl.light_color = Color(0.62, 0.55, 0.95)
			gl.light_energy = 0.35
			gl.omni_range = 1.6
			gl.shadow_enabled = false
			gl.position = Vector3(0, 1.7, 0.45)
			f.add_child(gl)
			(f as Fig).undead()
	f.position = at
	add_child(f)
	figs[key] = f
	return f

func drop_fig(key: String) -> void:
	if figs.has(key):
		if is_instance_valid(figs[key]):
			figs[key].queue_free()
		figs.erase(key)

func flame_flicker() -> void:
	pass

# a lantern post: a post on a stone footing, an arm braced out from the top and the lantern hung from it on a short
# chain, so it reads as a fixture of the street and not a stick with a light on it
func _lamp_post(p: Vector3, timber: bool) -> void:
	var b := Node3D.new()
	b.position = p
	b.rotation.y = rng.randf() * TAU
	props.add_child(b)
	var pm := _m("wood" if timber else "iron")
	Build.box(b, Vector3(0.34, 0.14, 0.34), _m("stone_dark"), Vector3(0, 0.07, 0))
	Build.box(b, Vector3(0.13, 2.75, 0.13), pm, Vector3(0, 1.45, 0))
	Build.box(b, Vector3(0.18, 0.06, 0.18), pm, Vector3(0, 2.84, 0))
	Build.box(b, Vector3(0.72, 0.07, 0.07), pm, Vector3(0.36, 2.62, 0))
	Build.box(b, Vector3(0.05, 0.5, 0.05), pm, Vector3(0.2, 2.42, 0), Vector3(0, 0, 0.9))
	Build.box(b, Vector3(0.02, 0.22, 0.02), _m("iron"), Vector3(0.64, 2.48, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.lantern(b, Vector3(0.64, 2.24, 0), 1.6, 8.0, Color(1.0, 0.8, 0.5) if timber else Color(1.0, 0.72, 0.4))
	_posts.append(p + Vector3(0, 2.8, 0))

# a Fete stall: a striped awning sloping to the street, a counter with goods set out on it
func _stall(p: Vector3) -> void:
	var b := Node3D.new()
	b.position = p
	props.add_child(b)
	for sx in [-0.85, 0.85]:
		Build.box(b, Vector3(0.1, 2.15, 0.1), _m("wood"), Vector3(sx, 1.07, -0.6))
		Build.box(b, Vector3(0.1, 1.85, 0.1), _m("wood"), Vector3(sx, 0.92, 0.65))
	var stripe := "cloth_blue" if rng.randf() < 0.4 else "cloth_red"
	for i in 5:
		var s := Build.box(b, Vector3(0.39, 0.05, 1.62), _m(stripe if i % 2 == 0 else "cloth_cream"), Vector3(-0.78 + i * 0.39, 2.03, 0.02), Vector3(0.19, 0, 0))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# a scalloped valance along the front edge
	for i in 6:
		Build.box(b, Vector3(0.3, 0.16, 0.03), _m(stripe if i % 2 == 0 else "cloth_cream"), Vector3(-0.8 + i * 0.32, 1.8, 0.83))
	Build.box(b, Vector3(1.7, 0.78, 0.6), _m("wood"), Vector3(0, 0.39, 0.25))
	Build.box(b, Vector3(1.85, 0.06, 0.72), _m("wood_dark"), Vector3(0, 0.8, 0.25))
	# the goods: a basket of fruit, a few clay jars, a bolt of cloth
	Build.cyl(b, 0.26, 0.2, 0.12, _m("wood_dark"), Vector3(-0.45, 0.89, 0.25), Vector3.ZERO, 10)
	var fruit: Color = [Color("#a8461e"), Color("#c08a2a"), Color("#6a7a2a")][rng.randi() % 3]
	var fm := StandardMaterial3D.new()
	fm.albedo_color = fruit
	fm.roughness = 0.6
	for k in 6:
		var a := k * 1.05
		var sp := SphereMesh.new()
		sp.radius = 0.07
		sp.height = 0.14
		sp.radial_segments = 8
		sp.rings = 4
		Build.mesh(b, sp, fm, Vector3(-0.45 + cos(a) * 0.12 * float(k > 0), 0.97 + 0.04 * float(k == 0), 0.25 + sin(a) * 0.12 * float(k > 0)), Vector3.ZERO, Vector3.ONE, false)
	for k in 3:
		Build.cyl(b, 0.06, 0.09, 0.24, _m("clay"), Vector3(0.15 + k * 0.17, 0.95, 0.18 + (k % 2) * 0.12), Vector3.ZERO, 8)
	Build.cyl(b, 0.09, 0.09, 0.5, _m(stripe), Vector3(0.62, 0.92, 0.3), Vector3(0, 0, PI / 2), 8)

# the Fete's bunting: strings of coloured pennants sagging between the lantern posts
func _bunting() -> void:
	if _posts.size() < 2:
		return
	var pairs := {}
	for i in _posts.size():
		var near := []
		for j in _posts.size():
			if j == i:
				continue
			var d: float = (_posts[i] as Vector3).distance_to(_posts[j])
			if d < T * 6.5:
				near.append([d, j])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for k in mini(2, near.size()):
			var j: int = near[k][1]
			pairs[Vector2i(mini(i, j), maxi(i, j))] = true
	var tri := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.11, 0, 0), Vector3(0.11, 0, 0), Vector3(0, -0.26, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.roughness = 0.9
	var cols := [Color("#9a2a20"), Color("#c09432"), Color("#2e4c86"), Color("#d4c6a0"), Color("#3e6a32"), Color("#8a3a6a")]
	var xf := []
	for key in pairs:
		var a: Vector3 = _posts[key.x]
		var c: Vector3 = _posts[key.y]
		var span := a.distance_to(c)
		var sag := 0.25 + span * 0.06
		var dir := (c - a)
		dir.y = 0
		dir = dir.normalized()
		var segs := 12
		var pts := []
		for s in segs + 1:
			var t := float(s) / segs
			pts.append(a.lerp(c, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
		for s in segs:
			var m: Vector3 = (pts[s] + pts[s + 1]) / 2.0
			var seg: Vector3 = pts[s + 1] - pts[s]
			var cord := Build.box(props, Vector3(0.02, 0.02, seg.length()), _m("rope"), m)
			cord.look_at_from_position(m, pts[s + 1], Vector3.UP if absf(seg.normalized().y) < 0.95 else Vector3.RIGHT)
			cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n := int(span / 0.38)
		for k in range(1, n):
			var t := float(k) / n
			var at := a.lerp(c, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
			var bs := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
			bs = bs.rotated(dir, rng.randf_range(-0.25, 0.25))
			xf.append([Transform3D(bs, at), cols[(k + key.x) % cols.size()]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tri
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i][0])
		mm.set_instance_color(i, xf[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(mi)

# the lake: deep blue-black water with small ripples moving on it, so it reads as water and not as slate
func _lake(pool := false) -> ShaderMaterial:
	var key := "_pool" if pool else "_lake"
	if _mats.has(key):
		return _mats[key]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.07, 0.12, 0.19);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 a = texture(ripple, wp.xz * 0.045 + TIME * vec2(0.012, 0.007)).rgb;
	vec3 b = texture(ripple, wp.xz * 0.09 - TIME * vec2(0.009, 0.014)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.55;
	ALBEDO = deep;
	ROUGHNESS = 0.07;
	METALLIC = 0.25;
	SPECULAR = 0.7;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("ripple", Build.noise_tex(61, 0.06, Color.BLACK, Color.WHITE, true, 512, 3))
	if look["time"] == "dawn":
		m.set_shader_parameter("deep", Color(0.12, 0.16, 0.22))
	if pool:
		# a fountain or a garden pond: shallow and clearer, a little green, rippling faster
		m.set_shader_parameter("deep", Color(0.1, 0.17, 0.19))
	_mats[key] = m
	return m

# the water for a basin or a pond: rippling, unless the storm has frozen it
func _pool_m() -> Material:
	return _m("water") if decor == "estate_storm" else _lake(true)

# a rowing boat moored at the quay: a hull pointed at both ends, dark inside, a thwart and a pair of oars
func _boat(p: Vector3, yaw: float, long := 1.0) -> void:
	var b := Node3D.new()
	b.position = p
	b.rotation.y = yaw
	b.scale = Vector3(1.0 + (long - 1.0) * 0.3, 1.0 + (long - 1.0) * 0.2, long)
	props.add_child(b)
	Build.box(b, Vector3(0.82, 0.34, 1.2), _m("wood"), Vector3.ZERO)
	for e in [1.0, -1.0]:
		var pr := PrismMesh.new()
		pr.size = Vector3(0.82, 0.42, 0.34)
		Build.mesh(b, pr, _m("wood"), Vector3(0, 0, e * 0.81), Vector3(e * PI / 2, 0, 0))
	var inner := Build.box(b, Vector3(0.66, 0.04, 1.3), _m("wood_dark"), Vector3(0, 0.15, 0))
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.box(b, Vector3(0.84, 0.05, 0.16), _m("wood"), Vector3(0, 0.19, 0.1))
	for sx in [-0.18, 0.18]:
		Build.box(b, Vector3(0.05, 0.04, 1.5), _m("wood"), Vector3(sx, 0.22, -0.1), Vector3(0, sx * 0.3, 0))

# a chimney stack on the roofs: brick, a stone band and cap, clay pots on top, and smoke from some of them
func _chimney(p: Vector3) -> void:
	var b := Node3D.new()
	b.position = p
	b.rotation.y = (rng.randi() % 4) * PI / 2
	props.add_child(b)
	Build.box(b, Vector3(1.0, 2.0, 0.72), _m("brick"), Vector3(0, 1.0, 0))
	Build.box(b, Vector3(1.1, 0.12, 0.82), _m("stone_dark"), Vector3(0, 1.62, 0))
	Build.box(b, Vector3(1.12, 0.14, 0.84), _m("stone_dark"), Vector3(0, 2.07, 0))
	var pots := rng.randi_range(1, 3)
	for k in pots:
		var px := (k - (pots - 1) / 2.0) * 0.3
		Build.cyl(b, 0.1, 0.13, 0.36, _m("clay"), Vector3(px, 2.32, 0), Vector3.ZERO, 8)
		var mouth := Build.cyl(b, 0.075, 0.075, 0.02, _m("black"), Vector3(px, 2.5, 0), Vector3.ZERO, 8)
		mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng.randf() < 0.6:
		_smoke(b, Vector3(0, 2.55, 0))

# smoke drifting up from a chimney, thinning as it goes
func _smoke(parent: Node3D, pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 5.0
	p.preprocess = 5.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.1
	pm.direction = Vector3(0.25, 1, 0.1)
	pm.spread = 10
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0.12, 0.05, 0.04)
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.5))
	sc.add_point(Vector2(1, 2.4))
	var st := CurveTexture.new()
	st.curve = sc
	pm.scale_curve = st
	var night: bool = look["time"] in ["night", "dusk", "dark"]
	var base := Color(0.42, 0.43, 0.5) if night else Color(0.55, 0.55, 0.56)
	var cr := Gradient.new()
	cr.set_color(0, Color(base, 0.0))
	cr.add_point(0.15, Color(base, 0.32))
	cr.set_color(cr.get_point_count() - 1, Color(base, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = cr
	pm.color_ramp = gt
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.7)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = Fig._soft_dot()
	qm.material = fm
	p.draw_pass_1 = qm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)

func _crates(x: int, p: Vector3) -> void:
	# crates set side by side, the third stacked on the first; each with dark corner battens and bands
	var spots := [Vector3(-0.42, 0, -0.3), Vector3(0.42, 0, 0.25), Vector3(-0.42, 0, -0.3)]
	var first_s := 0.0
	var n_crates := rng.randi_range(2, 3)
	if decor == "vault" and x == W / 2 - 1:
		n_crates = 2  # the lantern stands on the first crate: stack nothing on it, or it shines out through the cracks
	for i in n_crates:
		var s := rng.randf_range(0.55, 0.75)
		if i == 0:
			first_s = s
		if i == 2:
			s = min(s, first_s * 0.9)
		var base_y := first_s if i == 2 else 0.0
		var crate := Build.box(props, Vector3(s, s, s), _m("wood"), p + spots[i] + Vector3(rng.randf_range(-0.08, 0.08), base_y + s / 2, rng.randf_range(-0.08, 0.08)), Vector3(0, rng.randf_range(-0.35, 0.35), 0))
		for cx in [-1, 1]:
			for cz in [-1, 1]:
				Build.box(crate, Vector3(0.06, s + 0.01, 0.06), _m("wood_dark"), Vector3(cx * (s / 2 - 0.02), 0, cz * (s / 2 - 0.02)))
		for by in [-1, 1]:
			Build.box(crate, Vector3(s + 0.015, 0.05, s + 0.015), _m("wood_dark"), Vector3(0, by * (s / 2 - 0.04), 0))
		if decor == "vault" and i == 0 and x == W / 2 - 1:
			# the one lantern in the middle of the room, standing on a crate
			Build.lantern(crate, Vector3(0, s / 2 + 0.14, 0), 1.8, 8.0, Color(1.0, 0.72, 0.42))
			# the crate under the lamp throws no shadow of its own, or it blacks out a square of floor round itself
			crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for part in crate.get_children():
				if part is GeometryInstance3D:
					(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif decor == "vault":
			# Moranth munitions: a red wax seal on every lid, and a cord round the crate
			Build.cyl(crate, 0.12, 0.12, 0.03, _m("seal"), Vector3(0, s / 2 + 0.015, 0), Vector3.ZERO, 12)
			Build.box(crate, Vector3(s + 0.02, 0.03, 0.04), _m("rope"), Vector3(0, s / 2 - 0.01, 0))

## a tanner's drying frame: two posts and a rail, a hide stretched on it with cords at the corners
func _drying_frame(p: Vector3) -> void:
	var fr := Node3D.new()
	fr.position = p
	fr.rotation.y = rng.randf_range(-0.15, 0.15)
	props.add_child(fr)
	for sx in [-0.7, 0.7]:
		Build.box(fr, Vector3(0.1, 1.3, 0.1), _m("wood_dark"), Vector3(sx, 0.65, 0))
	Build.box(fr, Vector3(1.6, 0.08, 0.08), _m("wood"), Vector3(0, 1.28, 0))
	Build.box(fr, Vector3(1.6, 0.08, 0.08), _m("wood"), Vector3(0, 0.3, 0))
	var hide := StandardMaterial3D.new()
	hide.albedo_color = Color("#8a6a48").darkened(rng.randf_range(0.0, 0.3))
	hide.roughness = 0.85
	var h := Build.box(fr, Vector3(1.2, 0.85, 0.03), hide, Vector3(0, 0.8, 0), Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.04, 0.04)))
	h.scale = Vector3(1.0, 1.0, 1.0)
	for cx in [-0.62, 0.62]:
		for cy in [0.36, 1.24]:
			Build.box(fr, Vector3(0.12, 0.02, 0.02), _m("rope"), Vector3(cx, cy, 0))

## a tanner's pit: a square vat sunk in the yard, lined and kerbed with stone, full to a hand below the kerb with
## the brown liquor the hides soak in, a plank laid across it and a hide half under the surface
func _tan_pit(p: Vector3) -> void:
	var inner := T * 0.78
	var kerb := 0.14
	for k in 4:
		var a := k * PI / 2
		var out := Vector3(sin(a), 0, cos(a))
		Build.box(props, Vector3(inner + kerb * 2, 0.16, kerb), _m("stone"), p + out * (inner / 2 + kerb / 2) + Vector3(0, 0.08, 0), Vector3(0, a, 0))
	var liq := StandardMaterial3D.new()
	liq.albedo_color = Color("#3a2a14").lerp(Color("#2c3018"), rng.randf())
	liq.roughness = 0.12
	liq.metallic_specular = 0.8
	var l := Build.box(props, Vector3(inner, 0.02, inner), liq, p + Vector3(0, 0.05, 0))
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng.randf() < 0.6:
		# a hide soaking, one corner showing
		var hide := StandardMaterial3D.new()
		hide.albedo_color = Color("#4a3422")
		var hd := Build.box(props, Vector3(0.7, 0.02, 0.55), hide, p + Vector3(rng.randf_range(-0.3, 0.3), 0.065, rng.randf_range(-0.3, 0.3)), Vector3(0.04, rng.randf() * TAU, 0))
		hd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng.randf() < 0.5:
		Build.box(props, Vector3(T * 0.95, 0.05, 0.26), _m("wood"), p + Vector3(0, 0.19, rng.randf_range(-0.4, 0.4)), Vector3(0, rng.randf_range(-0.1, 0.1), 0))

# a rain barrel on the roofs: staves, two iron hoops, a lid half off
func _barrel(p: Vector3) -> void:
	var b := Node3D.new()
	b.position = p
	b.rotation.y = rng.randf() * TAU
	props.add_child(b)
	Build.cyl(b, 0.36, 0.33, 0.9, _m("wood"), Vector3(0, 0.45, 0), Vector3.ZERO, 12)
	for hy in [0.18, 0.72]:
		Build.cyl(b, 0.37 if hy > 0.5 else 0.345, 0.37 if hy > 0.5 else 0.345, 0.06, _m("iron"), Vector3(0, hy, 0), Vector3.ZERO, 12)
	var w := Build.cyl(b, 0.31, 0.31, 0.02, _m("water"), Vector3(0, 0.84, 0), Vector3.ZERO, 12)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.cyl(b, 0.37, 0.37, 0.04, _m("wood_dark"), Vector3(0.2, 0.92, 0.05), Vector3(0.0, 0, 0.12), 12)

# what's set on a table: at Lady Simtal's Fete a white cloth, a lit candelabrum, a platter and goblets;
# anywhere else a candle stub and a mug or two
func _table_set(p: Vector3, feast: bool) -> void:
	var b := Node3D.new()
	b.position = p + Vector3(0, 0.84, 0)
	props.add_child(b)
	var night: bool = look["time"] in ["night", "dusk", "dark", "under"]
	if feast:
		Build.box(b, Vector3(1.6, 0.02, 1.0), _m("linen"), Vector3(0, 0.0, 0))
		for e in [-1.0, 1.0]:
			Build.box(b, Vector3(1.6, 0.34, 0.02), _m("linen"), Vector3(0, -0.17, e * 0.5))
			Build.box(b, Vector3(0.02, 0.34, 1.0), _m("linen"), Vector3(e * 0.8, -0.17, 0))
		# the candelabrum: a stem and three arms, a candle on each
		Build.cyl(b, 0.09, 0.12, 0.04, _m("brass"), Vector3(0, 0.03, 0), Vector3.ZERO, 10)
		Build.cyl(b, 0.025, 0.025, 0.42, _m("brass"), Vector3(0, 0.25, 0), Vector3.ZERO, 6)
		Build.box(b, Vector3(0.44, 0.03, 0.03), _m("brass"), Vector3(0, 0.44, 0))
		for cx in [-0.22, 0.0, 0.22]:
			var cy := 0.5 if cx != 0.0 else 0.56
			Build.cyl(b, 0.025, 0.025, 0.14 if cx != 0.0 else 0.2, _m("candle"), Vector3(cx, cy, 0), Vector3.ZERO, 6)
			var fl := SphereMesh.new()
			fl.radius = 0.02
			fl.height = 0.06
			Build.mesh(b, fl, _m("flame"), Vector3(cx, cy + (0.1 if cx != 0.0 else 0.13), 0), Vector3.ZERO, Vector3.ONE, false)
		if night:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.72, 0.42)
			l.light_energy = 0.9
			l.omni_range = 4.0
			l.position = Vector3(0, 0.75, 0)
			l.set_script(load("res://scripts/world/flicker.gd"))
			b.add_child(l)
		# a platter of fruit and four goblets of wine
		var px := -0.48 if rng.randf() < 0.5 else 0.48
		Build.cyl(b, 0.2, 0.17, 0.03, _m("brass"), Vector3(px, 0.025, 0), Vector3.ZERO, 12)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = [Color("#8a2a3a"), Color("#c08a2a"), Color("#6a7a2a")][rng.randi() % 3]
		fm.roughness = 0.5
		for k in 5:
			var sp := SphereMesh.new()
			sp.radius = 0.055
			sp.height = 0.11
			sp.radial_segments = 8
			sp.rings = 4
			var a := k * 1.25
			Build.mesh(b, sp, fm, Vector3(px + cos(a) * 0.09 * float(k > 0), 0.08 + 0.03 * float(k == 0), sin(a) * 0.09 * float(k > 0)), Vector3.ZERO, Vector3.ONE, false)
		for g in [Vector3(-0.3, 0, 0.32), Vector3(0.3, 0, 0.32), Vector3(-0.3, 0, -0.32), Vector3(0.3, 0, -0.32)]:
			if rng.randf() < 0.2:
				continue
			Build.cyl(b, 0.035, 0.035, 0.02, _m("brass"), g + Vector3(0, 0.02, 0), Vector3.ZERO, 8).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Build.cyl(b, 0.008, 0.008, 0.08, _m("brass"), g + Vector3(0, 0.07, 0), Vector3.ZERO, 4).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Build.cyl(b, 0.04, 0.025, 0.07, _m("brass"), g + Vector3(0, 0.14, 0), Vector3.ZERO, 8).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Build.cyl(b, 0.034, 0.034, 0.01, _m("wine"), g + Vector3(0, 0.17, 0), Vector3.ZERO, 8).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var cp := Vector3(rng.randf_range(-0.4, 0.4), 0.06, rng.randf_range(-0.2, 0.2))
		Build.cyl(b, 0.04, 0.05, 0.12, _m("candle"), cp, Vector3.ZERO, 6)
		if night:
			# the stub is lit after dark, a little pool of light on the boards around the table
			var cf := SphereMesh.new()
			cf.radius = 0.022
			cf.height = 0.07
			Build.mesh(b, cf, _m("flame"), cp + Vector3(0, 0.1, 0), Vector3.ZERO, Vector3.ONE, false)
			var cl := OmniLight3D.new()
			cl.light_color = Color(1.0, 0.7, 0.4)
			cl.light_energy = 1.2
			cl.omni_range = 4.2
			cl.position = cp + Vector3(0, 0.35, 0)
			cl.set_script(load("res://scripts/world/flicker.gd"))
			b.add_child(cl)
		for k in rng.randi_range(1, 2):
			Build.cyl(b, 0.06, 0.055, 0.15, _m("wood_dark"), Vector3(rng.randf_range(-0.6, 0.6), 0.075, rng.randf_range(-0.3, 0.3)), Vector3.ZERO, 8)

# turn a figure to stone: every part of it takes the one material, so it reads as carved and not as a man in grey
func _carve(n: Node, m: Material) -> void:
	for k in n.get_children():
		if k is GeometryInstance3D:
			(k as GeometryInstance3D).material_override = m
		_carve(k, m)

# the fountain playing: a jet from the spire falling back into the upper bowl, and water spilling over the bowl's
# rim into the basin
func _spray(fc: Vector3) -> void:
	var drop := StandardMaterial3D.new()
	drop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	drop.vertex_color_use_as_albedo = true
	drop.albedo_texture = Fig._soft_dot()
	var night: bool = look["time"] in ["night", "dusk", "dark"]
	var col := Color(0.7, 0.8, 0.9, 0.5) if night else Color(0.85, 0.92, 1.0, 0.55)
	for which in 2:
		var p := GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -6.5, 0)
		pm.color = col
		pm.scale_min = 0.6
		pm.scale_max = 1.0
		if which == 0:
			p.amount = 60
			p.lifetime = 0.75
			pm.direction = Vector3.UP
			pm.spread = 14
			pm.initial_velocity_min = 2.0
			pm.initial_velocity_max = 2.5
			p.position = fc + Vector3(0, 2.62, 0)
		else:
			p.amount = 90
			p.lifetime = 0.6
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_radius = 0.93
			pm.emission_ring_inner_radius = 0.9
			pm.emission_ring_height = 0.0
			pm.direction = Vector3(0, -1, 0)
			pm.spread = 5
			pm.radial_velocity_min = 0.35
			pm.radial_velocity_max = 0.5
			pm.initial_velocity_min = 0.1
			pm.initial_velocity_max = 0.3
			p.position = fc + Vector3(0, 1.86, 0)
		p.process_material = pm
		var qm := QuadMesh.new()
		qm.size = Vector2(0.07, 0.12)
		qm.material = drop
		p.draw_pass_1 = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		props.add_child(p)

## a woven rug laid on the boards: bands of madder red, ochre and dark wool, a darker border and fringed ends
func _rug(at: Vector3, size: Vector2, turn: float) -> void:
	var img := Image.create(64, 96, false, Image.FORMAT_RGBA8)
	var red := Color("#7a2a1e")
	var och := Color("#b8863a")
	var dark := Color("#2e1d16")
	var cream := Color("#cdbb94")
	for y in 96:
		for x in 64:
			var c := red
			var bx := mini(x, 63 - x)
			var by := mini(y, 95 - y)
			if by < 3:
				c = cream if (x % 3) != 0 else Color(0, 0, 0, 0)
			elif bx < 5 or by < 9:
				c = dark
			elif bx < 7 or by < 11:
				c = och
			else:
				var band := (y - 11) % 18
				if band < 2:
					c = dark
				elif band < 4:
					c = och
				elif absi(x - 32) + absi(band - 11) < 6:
					c = och.lerp(cream, 0.3)
			var n := (sin(x * 2.1 + y * 0.7) * 0.5 + 0.5) * 0.08
			if c.a > 0:
				c = c.darkened(n)
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.roughness = 1.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var pm := PlaneMesh.new()
	pm.size = Vector2(size.x, size.y)
	var mi := Build.mesh(props, pm, m, at + Vector3(0, 0.014, 0), Vector3(0, turn, 0), Vector3.ONE, false)
	mi.rotate_object_local(Vector3.UP, PI / 2)

## a tallow candle with a small steady flame and a little light of its own
func _candle(at: Vector3) -> void:
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color("#e6dcc0")
	wax.roughness = 0.6
	Build.cyl(props, 0.035, 0.04, 0.16, wax, at + Vector3(0, 0.08, 0), Vector3.ZERO, 10)
	Build.cyl(props, 0.07, 0.08, 0.02, _m("pipe"), at + Vector3(0, 0.01, 0), Vector3.ZERO, 12)
	var fl := StandardMaterial3D.new()
	fl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl.albedo_color = Color(1.0, 0.82, 0.45)
	var sm := SphereMesh.new()
	sm.radius = 0.022
	sm.height = 0.07
	Build.mesh(props, sm, fl, at + Vector3(0, 0.2, 0), Vector3.ZERO, Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = 0.9
	l.omni_range = 3.2
	l.position = at + Vector3(0, 0.3, 0)
	props.add_child(l)
