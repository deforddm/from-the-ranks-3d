class_name TentSet
extends Node3D
## Tattersail's tent: candle smoke, wet canvas, and the Deck laid out across a camp table.

var env: Environment
var cam: Camera3D
var tatt: Fig
var squad: Array = []
var _t := 0.0
var active := false

func _ready() -> void:
	env = Build.environment("tent")
	_build()

func _build() -> void:
	# the floor, and a rug
	Build.cyl(self, 5.0, 5.0, 0.1, Build.mat("earth"), Vector3(0, -0.05, 0), Vector3.ZERO, 32)
	var rug := StandardMaterial3D.new()
	rug.albedo_texture = Build.noise_tex(41, 0.08, Color("#3a1814"), Color("#5a2a1c"), false, 256, 2)
	rug.roughness = 1.0
	Build.box(self, Vector3(3.6, 0.02, 2.6), rug, Vector3(0, 0.01, 0.2))
	# the canvas, from inside
	var wall := CylinderMesh.new()
	wall.top_radius = 4.8
	wall.bottom_radius = 4.8
	wall.height = 2.6
	wall.radial_segments = 28
	wall.cap_top = false
	wall.cap_bottom = false
	Build.mesh(self, wall, Build.mat("canvas_in"), Vector3(0, 1.3, 0))
	var roof := CylinderMesh.new()
	roof.top_radius = 0.15
	roof.bottom_radius = 4.8
	roof.height = 2.4
	roof.radial_segments = 28
	roof.cap_bottom = false
	Build.mesh(self, roof, Build.mat("canvas_in"), Vector3(0, 3.8, 0))
	Build.cyl(self, 0.08, 0.1, 5.0, Build.mat("wood_dark"), Vector3(0, 2.5, -1.6))
	# the table and what is on it
	var table := Node3D.new()
	table.position = Vector3(0, 0, -0.6)
	add_child(table)
	Build.box(table, Vector3(2.0, 0.08, 1.1), Build.mat("wood"), Vector3(0, 0.78, 0))
	for s in [-1, 1]:
		for z in [-1, 1]:
			Build.box(table, Vector3(0.07, 0.78, 0.07), Build.mat("wood_dark"), Vector3(s * 0.9, 0.39, z * 0.45))
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("#2a2238")
	cloth.roughness = 1.0
	Build.box(table, Vector3(1.3, 0.01, 0.8), cloth, Vector3(0, 0.825, 0))
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var face := StandardMaterial3D.new()
	face.albedo_color = Color("#cbbf9e")
	var back := StandardMaterial3D.new()
	back.albedo_color = Color("#4a3624")
	for i in range(7):
		var p := Vector3(-0.5 + (i % 4) * 0.33, 0.835, -0.15 + (i / 4) * 0.32)
		Build.box(table, Vector3(0.14, 0.006, 0.21), face if i % 2 == 0 else back, p, Vector3(0, r.randf_range(-0.15, 0.15), 0))
	Build.box(table, Vector3(0.16, 0.06, 0.22), back, Vector3(0.75, 0.86, 0.25))
	# candles
	for p in [Vector3(-0.8, 0.82, -0.35), Vector3(0.78, 0.82, -0.3), Vector3(0.1, 0.82, 0.38)]:
		Build.cyl(table, 0.03, 0.035, 0.18, Build.mat("canvas"), p + Vector3(0, 0.09, 0), Vector3.ZERO, 8)
		var flame := StandardMaterial3D.new()
		flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame.albedo_color = Color(1.0, 0.8, 0.4)
		flame.emission_enabled = true
		flame.emission = Color(1.0, 0.7, 0.3)
		flame.emission_energy_multiplier = 6.0
		var fm := SphereMesh.new()
		fm.radius = 0.018
		fm.height = 0.06
		Build.mesh(table, fm, flame, p + Vector3(0, 0.21, 0), Vector3.ZERO, Vector3.ONE, false)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.66, 0.35)
		l.light_energy = 1.1
		l.omni_range = 5.5
		l.shadow_enabled = true
		l.position = p + Vector3(0, 0.3, 0)
		l.set_script(load("res://scripts/world/flicker.gd"))
		table.add_child(l)
	# a cot, a chest, a map on a board, a stand of scrolls
	Build.box(self, Vector3(0.9, 0.4, 2.0), Build.mat("wood_dark"), Vector3(-3.2, 0.2, -1.0), Vector3(0, 0.4, 0))
	Build.box(self, Vector3(0.85, 0.12, 1.9), Build.mat("canvas"), Vector3(-3.2, 0.45, -1.0), Vector3(0, 0.4, 0))
	Build.box(self, Vector3(1.0, 0.6, 0.6), Build.mat("wood"), Vector3(3.0, 0.3, -1.8), Vector3(0, -0.5, 0))
	Build.box(self, Vector3(1.04, 0.06, 0.64), Build.mat("iron"), Vector3(3.0, 0.62, -1.8), Vector3(0, -0.5, 0))
	var mapm := StandardMaterial3D.new()
	mapm.albedo_texture = Build.noise_tex(44, 0.03, Color("#8a7a5a"), Color("#c8b48a"), false, 256, 4)
	Build.box(self, Vector3(1.4, 1.0, 0.04), mapm, Vector3(1.6, 1.7, -3.9), Vector3(0.05, 0.35, 0))
	for i in range(5):
		Build.cyl(self, 0.04, 0.04, 0.5, Build.mat("canvas"), Vector3(3.6, 1.0 + i * 0.09, 0.4), Vector3(0, 0, PI / 2), 6)
	Build.box(self, Vector3(0.3, 1.0, 0.6), Build.mat("wood_dark"), Vector3(3.75, 0.5, 0.4))
	# Tattersail, at her cards
	tatt = Fig.new().setup({"skin": Color("#d8b8a0"), "hair": Color("#2a1c18"), "cloth": Color("#2f2b3c"), "trim": Color("#9a86e0"), "helm": "none", "robe": true,
		"long_hair": true, "weapon": "cards", "shield": false, "build": 0.95}, "")
	tatt.position = Vector3(0, 0, -1.55)
	add_child(tatt)
	tatt.get_node("body").position.y = -0.32
	Build.box(self, Vector3(0.5, 0.45, 0.45), Build.mat("wood_dark"), Vector3(0, 0.22, -1.75))
	cam = Camera3D.new()
	cam.fov = 46
	add_child(cam)
	_place_cam(0.0)

func refresh_squad() -> void:
	for f in squad:
		f.queue_free()
	squad.clear()
	if Game.S.is_empty():
		return
	var spots := [Vector3(-2.3, 0, 0.9), Vector3(2.5, 0, 0.6), Vector3(-3.0, 0, 1.9), Vector3(3.1, 0, 1.7), Vector3(-1.6, 0, 2.6)]
	var i := 0
	for id in Game.S["squad"]:
		var f := Fig.new().setup(DB.TPL[id]["kit"], "")
		f.position = spots[i]
		f.rotation.y = atan2(-f.position.x, -1.4 - f.position.z)
		add_child(f)
		squad.append(f)
		i += 1

func _place_cam(t: float) -> void:
	var a := 0.32 + sin(t * 0.12) * 0.08
	cam.position = Vector3(sin(a) * 4.0, 2.05 + sin(t * 0.17) * 0.05, cos(a) * 4.0 + 0.6)
	cam.look_at(Vector3(0, 1.05, -1.0))

func set_active(on: bool) -> void:
	active = on
	visible = on
	if on:
		cam.make_current()

func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_place_cam(_t)
	if randf() < delta * 0.25:
		tatt.act("talk", 1.4)
