class_name Camp
extends Node3D
## The Malazan camp outside Pale, the night after the city fell: the cadre tent, Pell's wagon, the burial
## pits, the crater where the sky came down, and the north wall with the sapper tunnel in its rubble.
## The sergeant walks it with the squad behind.

signal interact(id: String)
signal prompt(text: String)

const SPOTS := {
	"tent": {"pos": Vector3(0, 0, 3.2), "r": 3.0, "verb": "Enter Tattersail's tent"},
	"pell": {"pos": Vector3(13.5, 0, 1.5), "r": 3.2, "verb": "Talk to Quartermaster Pell"},
	"garrow": {"pos": Vector3(-12.5, 0, 4.0), "r": 3.0, "verb": "Talk to the soldier by the pits"},
	"claw": {"pos": Vector3(-2.8, 0, -18.5), "r": 3.2, "verb": "Approach the grey cloak"},
	"mouth": {"pos": Vector3(16.0, 0, -38.5), "r": 3.6, "verb": "The tunnel mouth"},
}
const START := Vector3(1.5, 0, -2.0)
const START_FACING := PI + 0.6
const CRATER := Vector3(-10, 0, -27)
const CRATER_R := 9.5

var env: Environment
var sun: DirectionalLight3D
var cam: Camera3D
var player: Fig
var squad: Array = []          # [id, Fig]
var npcs := {}                 # id -> Fig
var active := false
var talking := false
var title_mode := false
var _title_hidden := {}         # things the title orbit is passing over, out of the shot for the moment
var obstacles: Array = []      # [Vector2 centre, radius]
var _trail: Array = []
var _yaw := 0.4
var _pitch := 0.55
var _dist := 9.5
var _drag := false
var _goal = null
var _goal_spot := ""
var _near := ""
var _focus = null
var _t := 0.0
var _noise := FastNoiseLite.new()
var _crater_glow: OmniLight3D
var _crater_mat: StandardMaterial3D

func _ready() -> void:
	_noise.seed = 21
	_noise.frequency = 0.03
	env = Build.environment("camp")
	_build()

# ---------------------------------------------------------------- the ground

func height(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 0.6
	var d := Vector2(x - CRATER.x, z - CRATER.z).length()
	if d < CRATER_R + 3.0:
		var k := clampf(d / CRATER_R, 0.0, 1.4)
		if k < 1.0:
			h -= 3.6 * (1.0 - k * k)
		else:
			h += sin((k - 1.0) / 0.4 * PI) * 0.9
	# the camp's own ground is trodden flat
	var camp_k := clampf(1.0 - Vector2(x, z - 2).length() / 22.0, 0.0, 1.0)
	h = lerpf(h, 0.0, camp_k * 0.85)
	# the wall's rubble rises toward it
	if z < -36.0:
		h += (-36.0 - z) * 0.18
	return h

func _ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(180, 180)
	pm.subdivide_width = 120
	pm.subdivide_depth = 120
	var arr := pm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(v.size()):
		v[i].y = height(v[i].x, v[i].z)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	st.generate_tangents()
	var mi := Build.mesh(self, st.commit(), Build.mat("earth"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, height(p.x, p.z), p.z)

# ---------------------------------------------------------------- the camp

func _build() -> void:
	_ground()
	sun = DirectionalLight3D.new()
	sun.light_color = Color("#c79a7a")
	sun.light_energy = 0.55
	sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(-120), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#7a88b8")
	moon.light_energy = 0.18
	moon.rotation = Vector3(deg_to_rad(-55), deg_to_rad(40), 0)
	add_child(moon)
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 400
	add_child(cam)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	_command_tent(Vector3(0, 0, 7.5))
	# rows of soldiers' tents
	var tents := [Vector3(-9, 0, 14), Vector3(-4, 0, 17), Vector3(4, 0, 17), Vector3(9, 0, 14), Vector3(-9, 0, 20), Vector3(9, 0, 21), Vector3(0, 0, 23),
		Vector3(19, 0, 12), Vector3(23, 0, 6), Vector3(-22, 0, 18), Vector3(-26, 0, 10), Vector3(16, 0, 19), Vector3(-15, 0, 24), Vector3(26, 0, -4), Vector3(-28, 0, -4)]
	for i in range(tents.size()):
		_tent(on_ground(tents[i]), r.randf_range(-0.4, 0.4) + (PI / 2 if i % 3 == 0 else 0.0), r.randf_range(0.9, 1.15))
	# fires with soldiers round them
	_fire_with_soldiers(Vector3(-6, 0, 10), 3, 11)
	_fire_with_soldiers(Vector3(7, 0, 11), 2, 12)
	_fire_with_soldiers(Vector3(20, 0, 2), 3, 13)
	_fire_with_soldiers(Vector3(-22, 0, 4), 2, 14)
	_pell_wagon(Vector3(15.5, 0, 0))
	_burial_pits(Vector3(-17, 0, 7))
	_crater()
	_north_wall()
	_city()
	# standards and a few stakes of order
	for p in [Vector3(-3, 0, 3), Vector3(3, 0, 3)]:
		_standard(on_ground(p))
	for i in range(40):
		var p := Vector3(r.randf_range(-45, 45), 0, r.randf_range(-34, 30))
		if p.distance_to(Vector3(0, 0, 8)) < 14 or Vector2(p.x - CRATER.x, p.z - CRATER.z).length() < CRATER_R + 2:
			continue
		Build.rubble(self, on_ground(p), r.randf_range(0.6, 2.0), r.randi_range(2, 6), 300 + i)
	# figures
	npcs["pell"] = _npc({"skin": Color("#b48a6a"), "hair": Color("#5a4a3a"), "cloth": Color("#5e5040"), "trim": Color("#8a7a5a"), "helm": "none", "weapon": "ledger", "shield": false, "build": 1.1, "beard": true}, "Pell", Vector3(13.2, 0, 2.6), PI * 0.9)
	npcs["garrow"] = _npc({"skin": Color("#a88066"), "hair": Color("#2a2018"), "cloth": Color("#4a3a2a"), "armour": Color("#2b2420"), "trim": Color("#6a4a3a"), "helm": "none", "weapon": "none", "shield": false, "build": 1.0}, "Garrow", Vector3(-13.2, 0, 5.4), 0.6)
	npcs["claw"] = _npc({"skin": Color("#c2a088"), "hair": Color("#1a1612"), "cloth": Color("#5a5a5e"), "cloak": true, "cloak_col": Color("#6a6a70"), "trim": Color("#77777e"), "helm": "hood", "weapon": "none", "shield": false, "build": 1.02}, "A grey cloak", Vector3(-3.6, 0, -20.2), PI + 0.5)
	for id in npcs:
		obstacles.append([Vector2(npcs[id].position.x, npcs[id].position.z), 0.6])
	_build_squad()

func _npc(kit: Dictionary, nm: String, pos: Vector3, rot: float) -> Fig:
	var f := Fig.new().setup(kit, nm)
	f.position = on_ground(pos)
	f.rotation.y = rot
	add_child(f)
	return f

func _build_squad() -> void:
	for p in squad:
		p[1].queue_free()
	squad.clear()
	if player:
		player.queue_free()
	player = Fig.new().setup(DB.TPL["sgt"]["kit"], "")
	add_child(player)
	if not Game.S.is_empty():
		for id in Game.S["squad"]:
			if id == "sgt":
				continue
			var f := Fig.new().setup(DB.TPL[id]["kit"], DB.TPL[id]["name"])
			add_child(f)
			squad.append([id, f])
			if id == "kettle":
				f.carry_lamp(true)
	place_player(START, START_FACING)

func refresh_squad() -> void:
	_build_squad()

func place_player(p: Vector3, facing := PI) -> void:
	player.position = on_ground(p)
	player.rotation.y = facing
	_trail.clear()
	for i in range(squad.size()):
		var back := Vector3(sin(facing), 0, cos(facing)) * -(1.4 + i * 1.3) + Vector3((i % 2) * 1.2 - 0.6, 0, 0)
		squad[i][1].position = on_ground(p + back)
		squad[i][1].rotation.y = facing
	for i in range(80):
		_trail.append(player.position)
	_yaw = facing + PI
	_snap_cam()

# ---------------------------------------------------------------- set pieces

func _command_tent(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	Build.cyl(root, 3.6, 3.7, 2.2, Build.mat("canvas"), Vector3(0, 1.1, 0), Vector3.ZERO, 20)
	Build.cyl(root, 0.15, 4.3, 2.6, Build.mat("canvas"), Vector3(0, 3.5, 0), Vector3.ZERO, 20)
	Build.cyl(root, 0.06, 0.06, 1.2, Build.mat("wood_dark"), Vector3(0, 5.2, 0))
	var flag := Build.box(root, Vector3(0.02, 0.5, 0.8), Build.mat("cloth_red"), Vector3(0, 5.55, 0.42))
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the flap, open, with lamplight behind it
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.62, 0.3)
	glow.emission_energy_multiplier = 1.6
	glow.albedo_color = Color(0.3, 0.2, 0.1)
	Build.box(root, Vector3(1.6, 2.0, 0.1), glow, Vector3(0, 1.0, -3.62))
	Build.box(root, Vector3(0.9, 2.1, 0.06), Build.mat("canvas"), Vector3(-1.2, 1.05, -3.7), Vector3(0, 0.5, 0))
	Build.box(root, Vector3(0.9, 2.1, 0.06), Build.mat("canvas"), Vector3(1.2, 1.05, -3.7), Vector3(0, -0.5, 0))
	Build.lantern(root, Vector3(0, 1.4, -2.8), 2.2, 8.0)
	Build.lantern(root, Vector3(1.7, 2.1, -3.95), 1.0, 5.0)
	for i in range(10):
		var a := i * TAU / 10.0
		Build.beam(root, Vector3(cos(a) * 3.7, 2.2, sin(a) * 3.7), Vector3(cos(a) * 5.4, 0.0, sin(a) * 5.4), 0.03, Build.mat("wood_dark"))
	obstacles.append([Vector2(at.x, at.z), 4.0])

func _tent(at: Vector3, rot: float, s: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rot
	root.scale = Vector3.ONE * s
	add_child(root)
	var pr := PrismMesh.new()
	pr.size = Vector3(2.8, 1.9, 3.4)
	Build.mesh(root, pr, Build.mat("canvas"), Vector3(0, 0.95, 0))
	Build.box(root, Vector3(1.0, 1.2, 0.05), Build.mat("black"), Vector3(0, 0.6, 1.71))
	Build.cyl(root, 0.04, 0.04, 2.2, Build.mat("wood_dark"), Vector3(0, 1.0, 1.75))
	obstacles.append([Vector2(at.x, at.z), 1.9 * s])

func _fire_with_soldiers(at: Vector3, n: int, seed_: int) -> void:
	var p := on_ground(at)
	Build.fire(self, p, 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var cloths := [Color("#4a3d30"), Color("#3e3a36"), Color("#55402c"), Color("#463a2e")]
	for i in range(n):
		var a := i * TAU / n + r.randf() * 0.6
		var kit := {"skin": Color("#b48a6a").lerp(Color("#7a5a44"), r.randf()), "hair": Color("#2a2018"), "cloth": cloths[i % cloths.size()],
			"armour": Color("#3a3028"), "trim": Color("#6a5a44"), "helm": "cap" if r.randf() < 0.5 else "none", "weapon": "none", "shield": false, "build": r.randf_range(0.92, 1.08)}
		var f := Fig.new().setup(kit, "")
		f.position = on_ground(p + Vector3(cos(a), 0, sin(a)) * 1.8)
		f.rotation.y = atan2(-cos(a), -sin(a))
		add_child(f)
		# sitting: down on their heels by the fire
		f.get_node("body").position.y = -0.42
		obstacles.append([Vector2(f.position.x, f.position.z), 0.5])
	obstacles.append([Vector2(p.x, p.z), 1.0])

func _pell_wagon(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = on_ground(at)
	root.rotation.y = 0.3
	add_child(root)
	Build.box(root, Vector3(2.0, 0.2, 3.6), Build.mat("wood"), Vector3(0, 0.9, 0))
	Build.box(root, Vector3(2.0, 0.6, 0.08), Build.mat("wood"), Vector3(0, 1.3, 1.78))
	Build.box(root, Vector3(0.08, 0.6, 3.6), Build.mat("wood"), Vector3(0.98, 1.3, 0))
	Build.box(root, Vector3(0.08, 0.6, 3.6), Build.mat("wood"), Vector3(-0.98, 1.3, 0))
	var cover := CylinderMesh.new()
	cover.top_radius = 1.05
	cover.bottom_radius = 1.05
	cover.height = 3.0
	cover.radial_segments = 16
	var cm := Build.mat("canvas").duplicate() as StandardMaterial3D
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	Build.mesh(root, cover, cm, Vector3(0, 1.6, -0.2), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.9))
	for s in [-1, 1]:
		for zz in [-1.2, 1.2]:
			Build.cyl(root, 0.55, 0.55, 0.12, Build.mat("wood_dark"), Vector3(s * 1.08, 0.55, zz), Vector3(0, 0, PI / 2), 14)
	for i in range(5):
		Build.box(root, Vector3(0.6, 0.5, 0.6), Build.mat("wood"), Vector3(-1.9 + (i % 2) * 0.1, 0.25 + (i / 3) * 0.5, -1.4 + i * 0.55), Vector3(0, i * 0.4, 0))
	Build.box(root, Vector3(1.2, 0.8, 0.8), Build.mat("wood_dark"), Vector3(-1.8, 0.4, 1.2))
	Build.lantern(root, Vector3(-1.1, 2.0, 1.9), 1.6, 7.0)
	obstacles.append([Vector2(root.position.x, root.position.z), 2.3])
	obstacles.append([Vector2(root.position.x - 1.8, root.position.z), 1.0])

func _burial_pits(at: Vector3) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in range(4):
		var p := on_ground(at + Vector3((i % 2) * 5.0 - 2.5, 0, (i / 2) * 5.0 - 2.5))
		Build.box(self, Vector3(3.6, 0.3, 2.0), Build.mat("black"), p + Vector3(0, -0.12, 0))
		Build.box(self, Vector3(3.8, 0.12, 0.25), Build.mat("mud"), p + Vector3(0, 0.05, 1.1))
		for j in range(3):
			Build.rock(self, p + Vector3(r.randf_range(-1.5, 1.5), 0.1, -1.6 - r.randf()), r.randf_range(0.5, 0.9), 500 + i * 5 + j, Build.mat("mud"), 0.5)
		obstacles.append([Vector2(p.x, p.z), 1.8])
	for i in range(3):
		Build.cyl(self, 0.05, 0.05, 1.3, Build.mat("wood_dark"), on_ground(at + Vector3(-4 + i * 4, 0, -5.2)) + Vector3(0, 0.6, 0), Vector3(0.3 * (i - 1), 0, 0.25))
	Build.lantern(self, on_ground(at + Vector3(3, 0, -4)) + Vector3(0, 1.5, 0), 1.1, 9.0)

func _crater() -> void:
	var c := on_ground(CRATER)
	_crater_mat = StandardMaterial3D.new()
	_crater_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crater_mat.albedo_color = Color(0.45, 0.32, 0.9, 0.55)
	_crater_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crater_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var disk := CylinderMesh.new()
	disk.top_radius = 6.5
	disk.bottom_radius = 6.5
	disk.height = 0.02
	disk.radial_segments = 32
	Build.mesh(self, disk, _crater_mat, c + Vector3(0, 0.25, 0), Vector3.ZERO, Vector3.ONE, false)
	_crater_glow = OmniLight3D.new()
	_crater_glow.light_color = Color(0.55, 0.42, 1.0)
	_crater_glow.light_energy = 3.0
	_crater_glow.omni_range = 18.0
	_crater_glow.position = c + Vector3(0, 1.5, 0)
	add_child(_crater_glow)
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 5.0
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 6.0
	pm.direction = Vector3.UP
	pm.spread = 20
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.3
	pm.scale_max = 0.8
	pm.color = Color(0.7, 0.6, 1.0, 0.8)
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = Fig._soft_dot_add()
	qm.material = fm
	p.draw_pass_1 = qm
	p.position = c + Vector3(0, 0.3, 0)
	add_child(p)
	# broken stone thrown out around the lip
	var r := RandomNumberGenerator.new()
	r.seed = 900
	for i in range(34):
		var a := r.randf() * TAU
		var d := CRATER_R + r.randf_range(-0.5, 3.0)
		var q := CRATER + Vector3(cos(a), 0, sin(a)) * d
		Build.rock(self, on_ground(q), r.randf_range(0.4, 1.3), 1000 + i, Build.mat("stone_dark"), r.randf_range(0.5, 0.9))
	for i in range(8):
		var a := r.randf() * TAU
		var q := CRATER + Vector3(cos(a), 0, sin(a)) * r.randf_range(2, 6)
		var b := Build.box(self, Vector3(0.8, 3.0, 0.8), Build.mat("pale_stone"), on_ground(q) + Vector3(0, 0.6, 0), Vector3(r.randf_range(-0.9, 0.9), r.randf() * TAU, r.randf_range(-0.9, 0.9)))
		b.scale = Vector3.ONE * r.randf_range(0.6, 1.4)
	obstacles.append([Vector2(CRATER.x, CRATER.z), CRATER_R - 1.5])

func _north_wall() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 55
	var x := -70.0
	while x < 70.0:
		var w := r.randf_range(5.0, 9.0)
		var gap := absf(x - 16.0) < 6.0
		var hh := r.randf_range(4.0, 11.0) if not gap else r.randf_range(2.0, 3.5)
		if r.randf() < 0.15:
			hh *= 0.35
		var p := Vector3(x + w / 2.0, 0, -46.0 + r.randf_range(-0.6, 0.6))
		var base := height(p.x, p.z)
		Build.box(self, Vector3(w, hh, 4.0), Build.mat("pale_stone"), Vector3(p.x, base + hh / 2.0 - 0.5, p.z), Vector3(0, r.randf_range(-0.03, 0.03), r.randf_range(-0.02, 0.02)))
		if hh > 6.0 and r.randf() < 0.6:
			for j in range(int(w / 1.4)):
				Build.box(self, Vector3(0.8, 0.8, 4.2), Build.mat("pale_stone"), Vector3(p.x - w / 2 + 0.6 + j * 1.4, base + hh - 0.1, p.z))
		Build.rubble(self, Vector3(p.x, base, -42.5), w * 0.4, 5, 600 + int(x))
		x += w
	# the tunnel mouth: a black slot shored with scavenged beams
	var m := on_ground(Vector3(16, 0, -42.2))
	var root := Node3D.new()
	root.position = m
	add_child(root)
	Build.box(root, Vector3(2.4, 2.4, 3.0), Build.mat("black"), Vector3(0, 1.0, -1.0))
	for s in [-1, 1]:
		Build.box(root, Vector3(0.3, 2.6, 0.3), Build.mat("wood"), Vector3(s * 1.3, 1.1, 0.4), Vector3(0, 0, s * 0.06))
	Build.box(root, Vector3(3.3, 0.32, 0.36), Build.mat("wood"), Vector3(0, 2.45, 0.4), Vector3(0, 0, 0.05))
	Build.beam(root, Vector3(-1.6, 0, 1.6), Vector3(-1.1, 2.2, 0.5), 0.2)
	Build.rubble(root, Vector3(0, 0, 1.0), 2.5, 9, 701)
	Build.lantern(root, Vector3(1.6, 1.9, 0.9), 1.4, 7.0)
	var draft := GPUParticles3D.new()
	draft.amount = 20
	draft.lifetime = 4.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 1.0, 0.3)
	pm.direction = Vector3(0, 0.3, 1)
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3.ZERO
	pm.color = Color(0.6, 0.55, 0.5, 0.25)
	pm.scale_min = 2.0
	pm.scale_max = 4.0
	draft.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.6, 0.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = Fig._soft_dot()
	qm.material = sm
	draft.draw_pass_1 = qm
	draft.position = Vector3(0, 1.0, 0.2)
	root.add_child(draft)
	obstacles.append([Vector2(m.x - 2.6, m.z + 0.4), 0.8])
	obstacles.append([Vector2(m.x + 2.6, m.z + 0.4), 0.8])

func _city() -> void:
	# Pale itself, broken, beyond the wall: towers against the dusk
	var r := RandomNumberGenerator.new()
	r.seed = 1234
	for i in range(46):
		var p := Vector3(r.randf_range(-90, 90), 0, r.randf_range(-58, -120))
		var w := r.randf_range(4, 10)
		var hh := r.randf_range(6, 26)
		if r.randf() < 0.3:
			hh *= 0.4
		var b := Build.box(self, Vector3(w, hh, r.randf_range(4, 10)), Build.mat("pale_stone"), Vector3(p.x, hh / 2.0 + height(p.x, -46) * 0.5, p.z), Vector3(r.randf_range(-0.05, 0.05), r.randf() * 0.4, r.randf_range(-0.08, 0.08)))
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if r.randf() < 0.35:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.45, 0.2)
			l.light_energy = 2.0
			l.omni_range = 14.0
			l.position = Vector3(p.x, r.randf_range(1, 4), p.z + 5)
			add_child(l)
	# smoke going up from the city
	for i in range(4):
		var s := GPUParticles3D.new()
		s.amount = 30
		s.lifetime = 12.0
		s.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 60, 40))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 3.0
		pm.direction = Vector3(0.2, 1, 0)
		pm.spread = 10
		pm.initial_velocity_min = 1.2
		pm.initial_velocity_max = 2.0
		pm.gravity = Vector3(0.15, 0, 0)
		pm.scale_min = 6
		pm.scale_max = 12
		pm.color = Color(0.12, 0.1, 0.1, 0.35)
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
		s.position = Vector3(r.randf_range(-60, 60), 4, r.randf_range(-70, -110))
		add_child(s)

func _standard(at: Vector3) -> void:
	Build.cyl(self, 0.05, 0.06, 4.0, Build.mat("wood_dark"), at + Vector3(0, 2.0, 0))
	var f := Build.box(self, Vector3(0.9, 1.3, 0.03), Build.mat("cloth_red"), at + Vector3(0.48, 3.3, 0))
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.box(self, Vector3(1.0, 0.05, 0.05), Build.mat("wood_dark"), at + Vector3(0.48, 3.97, 0))

# ---------------------------------------------------------------- walking

func set_active(on: bool) -> void:
	active = on
	visible = true
	cam.current = on or title_mode
	if on:
		cam.make_current()

func focus_on(spot: String) -> void:
	_focus = null
	if spot == "" or not SPOTS.has(spot):
		return
	var at: Vector3 = npcs[spot].position if npcs.has(spot) else on_ground(SPOTS[spot]["pos"])
	_focus = at
	player.face(at)
	if npcs.has(spot):
		npcs[spot].face(player.position)
		npcs[spot].act("talk", 1.2)

func clear_focus() -> void:
	_focus = null

func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT or e.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_dist = clampf(_dist - 1.0, 4.0, 22.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_dist = clampf(_dist + 1.0, 4.0, 22.0)
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed and not talking:
			_click(e.position)
	elif e is InputEventMouseMotion and _drag:
		_yaw -= e.relative.x * 0.006
		_pitch = clampf(_pitch + e.relative.y * 0.004, 0.15, 1.25)
	elif e is InputEventKey and e.pressed and not e.echo and not talking:
		if e.keycode == KEY_E or e.keycode == KEY_F:
			if _near != "":
				_goal = null
				interact.emit(_near)
				get_viewport().set_input_as_handled()

func _click(sp: Vector2) -> void:
	var from := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	# march along the ray to the ground
	var p := from
	for i in range(400):
		p += dir * 0.5
		if p.y <= height(p.x, p.z):
			break
	_goal_spot = ""
	for id in SPOTS:
		var at: Vector3 = npcs[id].position if npcs.has(id) else SPOTS[id]["pos"]
		if Vector2(p.x - at.x, p.z - at.z).length() < 2.2:
			_goal_spot = id
	_goal = Vector3(p.x, 0, p.z)
	Sfx.play("click", -16.0, 0.7)

func _process(delta: float) -> void:
	_t += delta
	if _crater_mat:
		_crater_mat.albedo_color.a = 0.45 + sin(_t * 1.3) * 0.12
		_crater_glow.light_energy = 3.0 + sin(_t * 1.3) * 0.8 + sin(_t * 7.1) * 0.15
	if title_mode:
		var c := Vector3(0, 2, -8)
		var a := _t * 0.03 + 0.8
		cam.position = c + Vector3(sin(a) * 26, 7.5 + sin(_t * 0.1), cos(a) * 26)
		cam.look_at(c + Vector3(0, 1, 0))
		# the orbit runs out through the tent lines: whatever the camera is passing right over (a tent, a wagon)
		# would poke up into the bottom of the picture, so it steps out of the shot until the camera has gone by
		var cp := Vector2(cam.position.x, cam.position.z)
		for k in get_children():
			if not (k is Node3D) or k == cam or k is Light3D or k is WorldEnvironment:
				continue
			var n3 := k as Node3D
			var near_cam := Vector2(n3.position.x, n3.position.z).distance_to(cp) < 10.5
			if near_cam and n3.visible:
				n3.visible = false
				_title_hidden[n3] = true
			elif not near_cam and _title_hidden.has(n3):
				n3.visible = true
				_title_hidden.erase(n3)
		return
	if not _title_hidden.is_empty():
		for n4 in _title_hidden.keys():
			if is_instance_valid(n4):
				(n4 as Node3D).visible = true
		_title_hidden.clear()
	if not active:
		return
	var mv := Vector3.ZERO
	if not talking:
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
		var right := Vector3(cos(_yaw), 0, -sin(_yaw))
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			mv += fwd
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			mv -= fwd
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			mv += right
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			mv -= right
		if Input.is_key_pressed(KEY_Q):
			_yaw += delta * 1.6
		if Input.is_key_pressed(KEY_R):
			_yaw -= delta * 1.6
		if mv != Vector3.ZERO:
			_goal = null
		elif _goal != null:
			var d: Vector3 = _goal - player.position
			d.y = 0
			var stop := 2.2 if _goal_spot != "" else 0.3
			if d.length() < stop:
				_goal = null
				if _goal_spot != "":
					var s := _goal_spot
					_goal_spot = ""
					interact.emit(s)
			else:
				mv = d.normalized()
	var spd := 4.6 if not Input.is_key_pressed(KEY_SHIFT) else 7.0
	if mv.length() > 0.01:
		mv = mv.normalized()
		var np := player.position + mv * spd * delta
		np = _collide(np)
		player.position = on_ground(np)
		player.rotation.y = lerp_angle(player.rotation.y, atan2(mv.x, mv.z), delta * 12.0)
		player.moving = true
		player.speed = spd
		if player.position.distance_to(_trail[0]) > 0.25:
			_trail.push_front(player.position)
			if _trail.size() > 120:
				_trail.pop_back()
	else:
		player.moving = false
	_follow(delta)
	_update_near()
	_update_cam(delta)

func _collide(p: Vector3) -> Vector3:
	p.x = clampf(p.x, -44.0, 44.0)
	p.z = clampf(p.z, -40.5, 32.0)
	for o in obstacles:
		var c: Vector2 = o[0]
		var r: float = o[1] + 0.35
		var d := Vector2(p.x, p.z) - c
		if d.length() < r:
			var push := c + d.normalized() * r
			p.x = push.x
			p.z = push.y
	return p

func _follow(delta: float) -> void:
	for i in range(squad.size()):
		var f: Fig = squad[i][1]
		var want_i := mini(_trail.size() - 1, 6 + i * 6)
		var want: Vector3 = _trail[want_i]
		var d := want - f.position
		d.y = 0
		if d.length() > 0.4:
			var spd := clampf(d.length() * 2.6, 0.0, 7.5)
			var np := f.position + d.normalized() * spd * delta
			np = _collide(np)
			f.position = on_ground(np)
			f.rotation.y = lerp_angle(f.rotation.y, atan2(d.x, d.z), delta * 8.0)
			f.moving = true
			f.speed = spd
		else:
			f.moving = false
			if _focus != null:
				var fd: Vector3 = _focus - f.position
				f.rotation.y = lerp_angle(f.rotation.y, atan2(fd.x, fd.z), delta * 3.0)

func _update_near() -> void:
	var best := ""
	var bd := 99.0
	for id in SPOTS:
		if not spot_open(id):
			continue
		var at: Vector3 = SPOTS[id]["pos"]
		var d := Vector2(player.position.x - at.x, player.position.z - at.z).length()
		if d < float(SPOTS[id]["r"]) and d < bd:
			bd = d
			best = id
	for id in npcs:
		npcs[id].label.visible = player.position.distance_to(npcs[id].position) < 9.0 and npcs[id].visible
	if best != _near:
		_near = best
		prompt.emit(("E   " + str(SPOTS[best]["verb"])) if best != "" and not talking else "")

func spot_open(id: String) -> bool:
	if id == "claw":
		return npcs["claw"].visible
	return true

func _snap_cam() -> void:
	var tgt := player.position + Vector3(0, 1.4, 0)
	cam.position = tgt + Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	cam.look_at(tgt)

func _update_cam(delta: float) -> void:
	var tgt := player.position + Vector3(0, 1.4, 0)
	var dist := _dist
	var pitch := _pitch
	if _focus != null:
		tgt = (player.position + (_focus as Vector3)) / 2.0 + Vector3(0, 1.5, 0)
		dist = 6.5
		pitch = 0.32
	var want := tgt + Vector3(sin(_yaw) * cos(pitch), sin(pitch), cos(_yaw) * cos(pitch)) * dist
	var gh := height(want.x, want.z) + 0.8
	if want.y < gh:
		want.y = gh
	cam.position = cam.position.lerp(want, clampf(delta * 5.0, 0, 1))
	var look := cam.global_transform.looking_at(tgt, Vector3.UP)
	cam.global_transform = cam.global_transform.interpolate_with(look, clampf(delta * 8.0, 0, 1))
