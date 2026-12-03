class_name Build
extends RefCounted
## Shared pieces for building the world in code: materials painted from noise, solids, rocks, beams,
## fires and lanterns, and each place's sky and air.

static var _mats := {}

static func noise_tex(seed_: int, freq: float, c0: Color, c1: Color, normal := false, size := 512, octaves := 5) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = 6.0
	else:
		var g := Gradient.new()
		g.set_color(0, c0)
		g.set_color(1, c1)
		t.color_ramp = g
	return t

## a material painted from noise, cached by name
static func mat(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	var m := StandardMaterial3D.new()
	m.roughness = 0.92
	match nm:
		"earth":
			m.albedo_texture = noise_tex(3, 0.012, Color("#2b241d"), Color("#4a3d2e"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(4, 0.03, Color.BLACK, Color.WHITE, true)
			m.uv1_scale = Vector3(14, 14, 1)
		"mud":
			m.albedo_texture = noise_tex(5, 0.02, Color("#1f1a15"), Color("#3a3026"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(6, 0.04, Color.BLACK, Color.WHITE, true)
			m.uv1_scale = Vector3(6, 6, 1)
			m.roughness = 0.6
		"stone":
			m.albedo_texture = noise_tex(7, 0.03, Color("#3d3833"), Color("#6a625a"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(8, 0.05, Color.BLACK, Color.WHITE, true)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
		"stone_dark":
			m.albedo_texture = noise_tex(9, 0.03, Color("#201d1b"), Color("#45403a"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(10, 0.05, Color.BLACK, Color.WHITE, true)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.4, 0.4, 0.4)
		"pale_stone":
			m.albedo_texture = noise_tex(11, 0.02, Color("#6a6258"), Color("#9a9184"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(12, 0.04, Color.BLACK, Color.WHITE, true)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.18, 0.18, 0.18)
		"floor":
			m.albedo_texture = noise_tex(13, 0.02, Color("#2a2420"), Color("#4a413a"))
			m.normal_enabled = true
			m.normal_texture = noise_tex(14, 0.06, Color.BLACK, Color.WHITE, true)
			m.uv1_scale = Vector3(5, 6, 1)
		"canvas":
			m.albedo_texture = noise_tex(15, 0.05, Color("#8a7d66"), Color("#a89a80"), false, 256, 3)
			m.uv1_scale = Vector3(3, 3, 1)
			m.roughness = 1.0
		"canvas_in":
			m.albedo_texture = noise_tex(16, 0.05, Color("#6e5e48"), Color("#8c7a5e"), false, 256, 3)
			m.uv1_scale = Vector3(4, 4, 1)
			m.roughness = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"wood":
			m.albedo_texture = noise_tex(17, 0.01, Color("#3a2818"), Color("#5e4429"), false, 256, 2)
			m.uv1_scale = Vector3(1, 6, 1)
			m.roughness = 0.85
		"wood_dark":
			m.albedo_color = Color("#2a1d12")
			m.roughness = 0.9
		"iron":
			m.albedo_color = Color("#56534e")
			m.metallic = 0.7
			m.roughness = 0.45
		"cloth_red":
			m.albedo_color = Color("#5a1e18")
		"black":
			m.albedo_color = Color("#070605")
			m.roughness = 1.0
		_:
			m.albedo_color = Color("#777")
	_mats[nm] = m
	return m

static func mesh(parent: Node, mesh_: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(parent: Node, size: Vector3, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, m, pos, rot)

static func cyl(parent: Node, r0: float, r1: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, segs := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = segs
	return mesh(parent, c, m, pos, rot)

## a lumpy rock: a sphere pushed about by noise
static func rock_mesh(seed_: int, radius := 1.0, rough := 0.35, squash := 0.7) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 1.3 / radius
	for i in range(verts.size()):
		var v := verts[i]
		var d := 1.0 + n.get_noise_3dv(v * 1.7) * rough * 2.0
		v *= d
		v.y *= squash
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()

static func rock(parent: Node, pos: Vector3, radius: float, seed_: int, m: Material = null, squash := 0.7) -> MeshInstance3D:
	var r := mesh(parent, rock_mesh(seed_, radius, 0.3, squash), m if m != null else mat("stone"), pos, Vector3(0, seed_ * 0.7, 0))
	return r

## rubble: a heap of broken stone and a few dressed blocks
static func rubble(parent: Node, pos: Vector3, spread: float, n: int, seed_: int, m: Material = null) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	for i in range(n):
		var p := pos + Vector3(r.randf_range(-spread, spread), 0, r.randf_range(-spread, spread))
		if r.randf() < 0.35:
			box(parent, Vector3(r.randf_range(0.4, 1.2), r.randf_range(0.3, 0.6), r.randf_range(0.4, 0.9)), mat("pale_stone"),
				p + Vector3(0, 0.15, 0), Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3)))
		else:
			rock(parent, p, r.randf_range(0.3, 0.9) * (spread / 3.0 + 0.6), seed_ * 31 + i, m, r.randf_range(0.45, 0.8))

static func beam(parent: Node, a: Vector3, b: Vector3, thick := 0.22, m: Material = null) -> MeshInstance3D:
	var d := b - a
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, thick, d.length())
	var mi := mesh(parent, bm, m if m != null else mat("wood"), (a + b) / 2.0)
	mi.look_at_from_position((a + b) / 2.0, b, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT)
	return mi

## a fire that flickers, with embers
static func fire(parent: Node, pos: Vector3, power := 1.0, with_ring := true) -> OmniLight3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	if with_ring:
		for i in range(8):
			var a := i * TAU / 8.0
			rock(root, Vector3(cos(a), 0.05, sin(a)) * 0.55 * power, 0.16 * power, 200 + i, mat("stone_dark"))
		for i in range(3):
			box(root, Vector3(0.12, 0.12, 0.9) * power, mat("wood_dark"), Vector3(0, 0.08, 0), Vector3(0.2, i * 1.05, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.58, 0.28)
	l.light_energy = 2.4 * power
	l.omni_range = 11.0 * power
	l.omni_attenuation = 1.3
	l.shadow_enabled = true
	l.position = Vector3(0, 0.7, 0)
	l.set_script(load("res://scripts/world/flicker.gd"))
	root.add_child(l)
	var p := GPUParticles3D.new()
	p.amount = int(40 * power)
	p.lifetime = 1.1
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25 * power
	pm.direction = Vector3.UP
	pm.spread = 12
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.8, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var cr := Gradient.new()
	cr.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	cr.add_point(0.4, Color(1.0, 0.45, 0.12, 0.8))
	cr.set_color(cr.get_point_count() - 1, Color(0.3, 0.1, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = cr
	pm.color_ramp = gt
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.35, 0.5) * power
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = Fig._soft_dot_add()
	qm.material = fm
	p.draw_pass_1 = qm
	p.position = Vector3(0, 0.15, 0)
	root.add_child(p)
	return l

## a hanging or standing lantern
static func lantern(parent: Node, pos: Vector3, energy := 1.4, rng_ := 7.0, col := Color(1.0, 0.7, 0.4)) -> OmniLight3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var gm := StandardMaterial3D.new()
	gm.emission_enabled = true
	gm.emission = col
	gm.emission_energy_multiplier = 3.0
	gm.albedo_color = col
	# an iron lantern: the lit glass in a frame of four corner posts, a base plate, a pointed hood and a ring to hang it by
	mesh(root, BoxMesh.new(), gm, Vector3.ZERO, Vector3.ZERO, Vector3(0.15, 0.2, 0.15), false)
	var iron := mat("iron")
	box(root, Vector3(0.21, 0.035, 0.21), iron, Vector3(0, -0.118, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for cx in [-0.088, 0.088]:
		for cz in [-0.088, 0.088]:
			box(root, Vector3(0.022, 0.24, 0.022), iron, Vector3(cx, 0, cz)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(root, Vector3(0.21, 0.025, 0.21), iron, Vector3(0, 0.115, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cyl(root, 0.0, 0.16, 0.12, iron, Vector3(0, 0.185, 0), Vector3(0, PI / 4, 0), 4).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := TorusMesh.new()
	ring.inner_radius = 0.025
	ring.outer_radius = 0.04
	ring.rings = 8
	ring.ring_segments = 6
	mesh(root, ring, iron, Vector3(0, 0.27, 0), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_
	l.shadow_enabled = energy > 0.0
	l.set_script(load("res://scripts/world/flicker.gd"))
	root.add_child(l)
	return l

## the air of a place
static func environment(kind: String) -> Environment:
	var e := Environment.new()
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 1.1
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 1.6
	e.adjustment_enabled = true
	e.adjustment_saturation = 0.92
	e.adjustment_contrast = 1.06
	match kind:
		"camp", "title":
			var sky := Sky.new()
			var sm := ProceduralSkyMaterial.new()
			sm.sky_top_color = Color("#141a2a")
			sm.sky_horizon_color = Color("#6a4a3a")
			sm.ground_horizon_color = Color("#2a201a")
			sm.ground_bottom_color = Color("#0c0a08")
			sm.sun_angle_max = 12.0
			sm.sky_curve = 0.12
			sm.sky_energy_multiplier = 0.9
			sky.sky_material = sm
			e.background_mode = Environment.BG_SKY
			e.sky = sky
			e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			e.ambient_light_energy = 0.55
			e.fog_enabled = true
			e.fog_light_color = Color("#3a2e2a")
			e.fog_density = 0.012
			e.fog_sky_affect = 0.25
			e.volumetric_fog_enabled = true
			e.volumetric_fog_density = 0.012
			e.volumetric_fog_albedo = Color("#8a7a70")
			e.volumetric_fog_length = 80.0
		"tent":
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color("#050403")
			e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			e.ambient_light_color = Color("#3a2c20")
			e.ambient_light_energy = 0.35
			e.volumetric_fog_enabled = true
			e.volumetric_fog_density = 0.03
			e.volumetric_fog_albedo = Color("#c8b090")
		"tunnel":
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color("#030302")
			e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			e.ambient_light_color = Color("#2a2622")
			e.ambient_light_energy = 0.35
			e.volumetric_fog_enabled = true
			e.volumetric_fog_density = 0.035
			e.volumetric_fog_albedo = Color("#b8a894")
		"dark":
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color("#020104")
			e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			e.ambient_light_color = Color("#2a2540")
			e.ambient_light_energy = 0.55
			e.volumetric_fog_enabled = true
			e.volumetric_fog_density = 0.06
			e.volumetric_fog_albedo = Color("#4a3e7a")
			e.volumetric_fog_emission = Color("#0a0618")
			e.volumetric_fog_emission_energy = 0.4
			e.adjustment_saturation = 0.8
	return e
