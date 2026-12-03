class_name Fig
extends Node3D
## A person (or a shade, or the Stonebound) built in code from simple solids on
## a jointed body, dressed from a kit, and animated procedurally: breathing at
## rest, a walk, blows, throws, casting, flinching and falling.

var kit: Dictionary = {}
var kind := "person"       # person, shade, stone
var J := {}
var label: Label3D
var ring: MeshInstance3D
var moving := false
var speed := 0.0
var _t := 0.0
var _walk := 0.0
var _act := ""
var _act_t := 0.0
var _act_dur := 0.0
var _down := false
var _down_w := 0.0
## a shade's robe, hood-dark and eyes, and its smoke: a slain shade thins away instead of falling
var _shade_mats: Array = []
var _shade_smoke: GPUParticles3D
var _flinch := 0.0
var _cast_light: OmniLight3D
var _scale := 1.0
var _mats := {}
var _weapon: Node3D
var _lamp: OmniLight3D

static var _font: Font

static func font() -> Font:
	if _font == null:
		_font = load("res://fonts/AlegreyaSans-Bold.ttf")
	return _font

func setup(k: Dictionary, nm := "", what := "person") -> Fig:
	kit = k
	kind = what
	_scale = float(k.get("build", 1.0))
	if kind == "shade":
		_build_shade()
	elif kind == "stone":
		_build_stone()
	else:
		_build_person()
	label = Label3D.new()
	label.text = nm
	label.font = font()
	label.font_size = 44
	label.pixel_size = 0.0045
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.modulate = Color("#e6dac2")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 2.15 * (_scale if kind == "person" else 1.0) + (0.9 if kind == "stone" else 0.0), 0)
	label.visible = false
	add_child(label)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	ring.mesh = tm
	ring.scale = Vector3(1, 0.15, 1) * (2.0 if kind == "stone" else 1.0)
	ring.position.y = 0.03
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1, 1, 1, 0.8)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	return self

func set_ring(on: bool, col := Color.WHITE) -> void:
	ring.visible = on
	(ring.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.85)

func carry_lamp(on: bool) -> void:
	if on and _lamp == null:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color(1.0, 0.72, 0.42)
		_lamp.light_energy = 2.2
		_lamp.omni_range = 9.0
		_lamp.shadow_enabled = true
		_lamp.position = Vector3(0.35, 1.25, 0.25)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.16
		bulb.mesh = sm
		var m := StandardMaterial3D.new()
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.35)
		m.emission_energy_multiplier = 4.0
		m.albedo_color = Color(1, 0.8, 0.5)
		bulb.material_override = m
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lamp.add_child(bulb)
		add_child(_lamp)
	elif not on and _lamp != null:
		_lamp.queue_free()
		_lamp = null

## on a night board a soldier in dark kit is a hole in the dark: let the cloth give back a little of its own colour
func night_lift(k: float) -> void:
	for m in _mats.values():
		var sm := m as StandardMaterial3D
		if sm == null or sm.emission_enabled:
			continue
		sm.emission_enabled = true
		# a cool moonlit sheen, so even black kit shows its shape
		sm.emission = sm.albedo_color.lerp(Color(0.55, 0.6, 0.78), 0.35)
		sm.emission_energy_multiplier = k

# ---------------------------------------------------------------- materials

func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f" % [c.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	_mats[key] = m
	return m

func _mesh(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _cap(parent: Node3D, r: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0 + 0.001)
	cm.radial_segments = 14
	cm.rings = 6
	return _mesh(parent, cm, m, pos, rot, scl)

func _box(parent: Node3D, size: Vector3, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, m, pos, rot)

func _cyl(parent: Node3D, r0: float, r1: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, segs := 14) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = segs
	return _mesh(parent, c, m, pos, rot)

func _sph(parent: Node3D, r: float, m: Material, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 10
	return _mesh(parent, s, m, pos, Vector3.ZERO, scl)

## a cloak: a curved sheet from the collar that wraps the back and flares toward the knee, with a soft wave
## in the hem, drawn from both sides
func _drape(chest: Node3D, m: StandardMaterial3D, s: float) -> MeshInstance3D:
	var dm := m.duplicate() as StandardMaterial3D
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 14
	var rows := 8
	var top := 0.29 * s
	var h := 1.15 * s
	for r in rows + 1:
		var v := float(r) / rows
		var rx := lerpf(0.255, 0.36, v) * s
		var rz := lerpf(0.17, 0.27, v) * s
		for c in cols + 1:
			var u := float(c) / cols
			var a := lerpf(-1.35, 1.35, u)
			var wave := sin(a * 6.0 + 0.7) * 0.018 * s * v * v
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(sin(a) * (rx + wave), top - h * v + wave * 0.6, -cos(a) * (rz + wave) - 0.03 * s * v))
	for r in rows:
		for c in cols:
			var i := r * (cols + 1) + c
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + cols + 1)
			st.add_index(i + 1)
			st.add_index(i + cols + 2)
			st.add_index(i + cols + 1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = dm
	chest.add_child(mi)
	return mi

func _joint(parent: Node3D, nm: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	J[nm] = n
	return n

## the barrow dead: sunken dark sockets with a cold violet light in each, grave rags hanging from the arms
## and the belt, the hide gone grey and the cloth gone to grave colour
func undead() -> void:
	if not J.has("head"):
		return
	var s := _scale
	var head: Node3D = J["head"]
	var sock := _mat(Color("#0a0809"), 1.0)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.72, 0.62, 1.0)
	for side in [-1, 1]:
		_sph(head, 0.027 * s, sock, Vector3(0.042 * side * s, 0.022 * s, 0.093 * s), Vector3(1.1, 0.85, 0.6))
		_sph(head, 0.016 * s, glow, Vector3(0.042 * side * s, 0.022 * s, 0.106 * s))
	_box(head, Vector3(0.07, 0.012, 0.02) * s, sock, Vector3(0, -0.058 * s, 0.106 * s))
	var rag := _mat(Color("#3a3830"), 1.0)
	var rag2 := _mat(Color("#2a2824"), 1.0)
	for nm in ["sh_l", "sh_r", "el_l", "el_r"]:
		if not J.has(nm):
			continue
		for k in 2:
			var b := _box(J[nm], Vector3(0.06, 0.22 + k * 0.06, 0.012) * s, rag if k == 0 else rag2, Vector3((k - 0.5) * 0.08 * s, -0.24 * s, -0.08 * s))
			b.rotation = Vector3(0.15, k * 0.6, (k - 0.5) * 0.3)
	if J.has("hips"):
		for i in 7:
			var a2 := float(i) / 7.0 * TAU
			var tl := (0.22 + fmod(i * 0.31, 0.16)) * s
			var b2 := _box(J["hips"], Vector3(0.07 * s, tl, 0.012 * s), rag if i % 2 else rag2, Vector3(sin(a2) * 0.26 * s, -0.08 * s - tl / 2, cos(a2) * 0.26 * s))
			b2.rotation = Vector3(0, a2, 0)
			b2.rotate_object_local(Vector3.RIGHT, 0.12)
	for nd in find_children("*", "MeshInstance3D", true, false):
		(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# ---------------------------------------------------------------- a person

func _build_person() -> void:
	var s := _scale
	var skin := _mat(kit.get("skin", Color("#c99a78")), 0.7)
	var cloth := _mat(kit.get("cloth", Color("#5a4632")), 0.95)
	var trim := _mat(kit.get("trim", Color("#d6a24a")), 0.6, 0.2)
	var leather := _mat(Color("#3b2a1d"), 0.8)
	var sole := _mat(Color("#1e1610"), 0.9)
	var iron := _mat(Color("#7d7a74"), 0.38, 0.75)
	var hair := _mat(kit.get("hair", Color("#3a2a1e")), 0.9)
	var robe: bool = kit.get("robe", false)
	var arm_m := cloth if robe else _mat(kit.get("armour", Color("#4a3a2a")), 0.75, 0.1)
	var skin_c: Color = kit.get("skin", Color("#c99a78"))
	var lip := _mat(skin_c.lerp(Color("#5a2a22"), 0.65), 0.7)
	var body := _joint(self, "body", Vector3.ZERO)
	var hips := _joint(body, "hips", Vector3(0, 0.95 * s, 0))
	# legs: trousers to the knee, then a boot with a turned-down cuff and a rounded toe on a dark sole
	for side in [-1, 1]:
		var nm := "l" if side < 0 else "r"
		var thigh := _joint(hips, "thigh_" + nm, Vector3(0.11 * side * s, -0.02, 0))
		_cyl(thigh, 0.085 * s, 0.064 * s, 0.44 * s, cloth if not robe else leather, Vector3(0, -0.21 * s, 0))
		var shin := _joint(thigh, "shin_" + nm, Vector3(0, -0.45 * s, 0))
		_sph(shin, 0.064 * s, cloth if not robe else leather, Vector3.ZERO)
		_cyl(shin, 0.06 * s, 0.05 * s, 0.14 * s, cloth if not robe else leather, Vector3(0, -0.07 * s, 0))
		_cyl(shin, 0.068 * s, 0.058 * s, 0.3 * s, leather, Vector3(0, -0.3 * s, 0))
		_cyl(shin, 0.078 * s, 0.074 * s, 0.05 * s, leather, Vector3(0, -0.16 * s, 0))
		_sph(shin, 0.068 * s, leather, Vector3(0, -0.432 * s, 0.07 * s), Vector3(0.85, 0.58, 1.65))
		_box(shin, Vector3(0.12, 0.02, 0.27) * s, sole, Vector3(0, -0.465 * s, 0.055 * s))
	# torso: a waist that widens to the shoulders, not a barrel
	var spine := _joint(hips, "spine", Vector3(0, 0.06 * s, 0))
	var chest := _joint(spine, "chest", Vector3(0, 0.26 * s, 0))
	_cap(spine, 0.155 * s, 0.4 * s, cloth, Vector3(0, 0.12 * s, 0), Vector3.ZERO, Vector3(1.05, 1, 0.72))
	var torso := _cyl(chest, 0.2 * s, 0.155 * s, 0.3 * s, arm_m, Vector3(0, 0.08 * s, 0), Vector3.ZERO, 16)
	torso.scale = Vector3(1.15, 1, 0.68)
	_sph(chest, 0.2 * s, arm_m, Vector3(0, 0.23 * s, 0), Vector3(1.15, 0.45, 0.68))
	_cyl(chest, 0.062 * s, 0.085 * s, 0.05 * s, _mat((kit.get("cloth", Color("#5a4632")) as Color).darkened(0.15), 0.95), Vector3(0, 0.29 * s, 0))
	if not robe:
		# a strap across the chest
		_box(chest, Vector3(0.05, 0.42, 0.02) * s, leather, Vector3(0.0, 0.1 * s, 0.135 * s), Vector3(0, 0, 0.62))
	# the belt round the waist, and the tunic or robe below it
	var belt := _cyl(hips, 0.175 * s, 0.18 * s, 0.065 * s, leather, Vector3(0, 0.0, 0))
	belt.scale = Vector3(1.04, 1, 0.78)
	_box(hips, Vector3(0.06, 0.055, 0.02) * s, trim, Vector3(0, 0.0, 0.143 * s))
	if robe:
		var rb := _cyl(hips, 0.17 * s, 0.33 * s, 0.82 * s, cloth, Vector3(0, -0.4 * s, 0))
		rb.scale = Vector3(1, 1, 0.85)
	else:
		var sk := _cyl(hips, 0.178 * s, 0.25 * s, 0.32 * s, cloth, Vector3(0, -0.15 * s, 0))
		sk.scale = Vector3(1.02, 1, 0.8)
	# head: skull and jaw, ears, a nose, brows and a mouth that read at a distance
	var neck := _joint(chest, "neck", Vector3(0, 0.3 * s, 0))
	_cyl(neck, 0.05 * s, 0.06 * s, 0.11 * s, skin, Vector3(0, 0.035 * s, 0))
	var head := _joint(neck, "head", Vector3(0, 0.155 * s, 0))
	_sph(head, 0.115 * s, skin, Vector3(0, 0.0, 0.0), Vector3(0.9, 1.05, 1.0))
	_sph(head, 0.02 * s, skin, Vector3(0, -0.008 * s, 0.112 * s), Vector3(0.8, 1.35, 1.0))
	for side in [-1, 1]:
		_sph(head, 0.026 * s, skin, Vector3(0.102 * side * s, -0.004 * s, -0.004 * s), Vector3(0.45, 1.0, 0.75))
	var eye := _mat(Color("#1a1412"), 0.4)
	for side in [-1, 1]:
		_sph(head, 0.013 * s, eye, Vector3(0.04 * side * s, 0.02 * s, 0.1 * s))
		_box(head, Vector3(0.046, 0.012, 0.018) * s, hair, Vector3(0.042 * side * s, 0.046 * s, 0.1 * s), Vector3(0, 0, -0.16 * side))
	_box(head, Vector3(0.042, 0.011, 0.012) * s, lip, Vector3(0, -0.056 * s, 0.104 * s))
	if kit.get("beard", false):
		_sph(head, 0.09 * s, hair, Vector3(0, -0.075 * s, 0.045 * s), Vector3(1.0, 0.8, 0.72))
	match str(kit.get("helm", "none")):
		"cap":
			_sph(head, 0.125 * s, iron, Vector3(0, 0.035 * s, -0.005), Vector3(1, 0.78, 1.05))
			_cyl(head, 0.13 * s, 0.135 * s, 0.025 * s, iron, Vector3(0, 0.02 * s, 0))
		"full":
			_sph(head, 0.128 * s, iron, Vector3(0, 0.03 * s, -0.005), Vector3(1, 0.85, 1.05))
			_box(head, Vector3(0.025, 0.12, 0.03) * s, iron, Vector3(0, -0.02 * s, 0.12 * s))
			for side in [-1, 1]:
				_box(head, Vector3(0.02, 0.12, 0.09) * s, iron, Vector3(0.115 * side * s, -0.05 * s, 0.02 * s))
		"hood":
			_sph(head, 0.14 * s, cloth, Vector3(0, 0.03 * s, -0.048 * s), Vector3(1.02, 1.08, 1.02))
			_sph(head, 0.118 * s, hair, Vector3(0, 0.05 * s, -0.02 * s), Vector3(1, 0.7, 1))
		"hat":
			_cyl(head, 0.11 * s, 0.13 * s, 0.1 * s, cloth, Vector3(0, 0.12 * s, 0))
			_cyl(head, 0.24 * s, 0.24 * s, 0.02 * s, cloth, Vector3(0, 0.07 * s, 0))
		_:
			_sph(head, 0.118 * s, hair, Vector3(0, 0.035 * s, -0.018 * s), Vector3(1, 0.85, 1.02))
			if kit.get("long_hair", false):
				_cap(head, 0.07 * s, 0.3 * s, hair, Vector3(0, -0.1 * s, -0.09 * s))
	# arms: a low pauldron, sleeve, elbow, bracer, and a hand shaped like one
	for side in [-1, 1]:
		var nm := "l" if side < 0 else "r"
		var sh := _joint(chest, "sh_" + nm, Vector3(0.25 * side * s, 0.2 * s, 0))
		_sph(sh, 0.08 * s, arm_m, Vector3(0.01 * side * s, 0.015 * s, 0), Vector3(1.05, 0.72, 1.0))
		_cap(sh, 0.058 * s, 0.3 * s, cloth, Vector3(0, -0.14 * s, 0))
		var el := _joint(sh, "el_" + nm, Vector3(0, -0.29 * s, 0))
		_sph(el, 0.052 * s, cloth if robe else leather, Vector3.ZERO)
		if robe:
			_cyl(el, 0.05 * s, 0.072 * s, 0.26 * s, cloth, Vector3(0, -0.13 * s, 0))
		else:
			_cyl(el, 0.054 * s, 0.044 * s, 0.25 * s, leather, Vector3(0, -0.13 * s, 0))
		var hand := _joint(el, "hand_" + nm, Vector3(0, -0.29 * s, 0))
		_sph(hand, 0.045 * s, skin, Vector3(0, -0.02 * s, 0), Vector3(0.75, 1.1, 0.95))
		_sph(hand, 0.017 * s, skin, Vector3(-0.025 * side * s, 0.0, 0.025 * s), Vector3(1, 1.4, 1))
	# cloak
	if kit.get("cloak", false) or kit.get("helm", "") == "hood":
		var cm := _mat(kit.get("cloak_col", kit.get("cloth", Color("#55545a"))), 0.95)
		var back := _drape(chest, cm, s)
		back.name = "cloak"
	# kit in the hands
	_weapon = _gear_weapon(J["hand_l"], str(kit.get("weapon", "none")), iron, leather, trim)
	if kit.get("shield", false):
		var sh_n := Node3D.new()
		J["hand_r"].add_child(sh_n)
		# the face of the shield looks the way the hand points (its -y) when the arm is raised to guard
		sh_n.position = Vector3(0.0, -0.07 * s, 0.05 * s)
		var shield := _cyl(sh_n, 0.3 * s, 0.3 * s, 0.05 * s, _mat(kit.get("trim", Color("#7d6a52")).darkened(0.35), 0.8), Vector3.ZERO, Vector3.ZERO, 20)
		_sph(sh_n, 0.07 * s, iron, Vector3(0, -0.02 * s, 0), Vector3(1, 0.6, 1))
		_cyl(sh_n, 0.305 * s, 0.305 * s, 0.03 * s, iron, Vector3(0, 0.005, 0), Vector3.ZERO, 20)
		shield.name = "shield"
	if kit.get("satchel", false):
		_box(hips, Vector3(0.18, 0.16, 0.08) * s, leather, Vector3(0.2 * s, -0.08 * s, 0.05 * s))
	for nd in find_children("*", "MeshInstance3D", true, false):
		(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _gear_weapon(h: Node3D, w: String, iron: Material, leather: Material, trim: Material) -> Node3D:
	var g := Node3D.new()
	h.add_child(g)
	g.position = Vector3(0, -0.04, 0)
	var s := _scale
	match w:
		"sword":
			_box(g, Vector3(0.05, 0.75, 0.012) * s, iron, Vector3(0, 0.0, 0.42 * s), Vector3(PI / 2, 0, 0))
			_box(g, Vector3(0.2, 0.03, 0.04) * s, trim, Vector3(0, 0, 0.05 * s))
			_cyl(g, 0.02 * s, 0.02 * s, 0.14 * s, leather, Vector3(0, 0, -0.03 * s), Vector3(PI / 2, 0, 0))
		"spear":
			_cyl(g, 0.018 * s, 0.022 * s, 1.9 * s, _mat(Color("#6b4f33"), 0.8), Vector3(0, 0, 0.35 * s), Vector3(PI / 2, 0, 0), 8)
			_cyl(g, 0.0, 0.04 * s, 0.25 * s, iron, Vector3(0, 0, 1.4 * s), Vector3(PI / 2, 0, 0), 8)
		"club":
			_cyl(g, 0.045 * s, 0.025 * s, 0.85 * s, _mat(Color("#5a4127"), 0.9), Vector3(0, 0, 0.3 * s), Vector3(PI / 2, 0, 0), 8)
		"staff":
			_cyl(g, 0.022 * s, 0.025 * s, 1.7 * s, _mat(Color("#4a3a2a"), 0.9), Vector3(0, -0.5 * s, 0), Vector3.ZERO, 8)
		"shovel":
			_cyl(g, 0.02 * s, 0.02 * s, 1.3 * s, _mat(Color("#6b4f33"), 0.8), Vector3(0, -0.3 * s, 0), Vector3.ZERO, 8)
			_box(g, Vector3(0.2, 0.26, 0.02) * s, iron, Vector3(0, -1.0 * s, 0))
		"crossbow":
			# held level: the hand's -y points ahead when the arm comes up, so the stock runs that way
			var wood := _mat(Color("#5a4127"), 0.8)
			var cord := _mat(Color("#cbbf9f"), 0.9)
			_box(g, Vector3(0.055, 0.62, 0.065) * s, wood, Vector3(0, -0.2 * s, 0.03 * s))
			_box(g, Vector3(0.05, 0.16, 0.08) * s, wood, Vector3(0, 0.14 * s, 0.0), Vector3(-0.35, 0, 0))
			var prod := _box(g, Vector3(0.62, 0.04, 0.035) * s, _mat(Color("#3e2e1e"), 0.7), Vector3(0, -0.47 * s, 0.05 * s))
			prod.rotation = Vector3(0, 0, 0)
			for side in [-1, 1]:
				var cs := _box(g, Vector3(0.008, 0.33, 0.008) * s, cord, Vector3(0.155 * side * s, -0.33 * s, 0.07 * s))
				cs.rotation = Vector3(0, 0, 1.13 * side)
			_box(g, Vector3(0.085, 0.07, 0.09) * s, _mat(Color("#8b6a3a"), 0.7, 0.3), Vector3(0, -0.2 * s, 0.07 * s))
			_box(g, Vector3(0.018, 0.4, 0.018) * s, _mat(Color("#6b5a40"), 0.8), Vector3(0, -0.34 * s, 0.075 * s))
		"knife":
			_box(g, Vector3(0.035, 0.24, 0.01) * s, iron, Vector3(0, 0, 0.14 * s), Vector3(PI / 2, 0, 0))
		"ledger":
			_box(g, Vector3(0.22, 0.04, 0.28) * s, _mat(Color("#5b3d24"), 0.8), Vector3(0, 0, 0.08 * s))
		"cards":
			_box(g, Vector3(0.07, 0.015, 0.1) * s, _mat(Color("#d8d0c0"), 0.6), Vector3(0, 0, 0.05 * s))
	return g

# ---------------------------------------------------------------- a shade, and the Stonebound

func _build_shade() -> void:
	var body := _joint(self, "body", Vector3.ZERO)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.03, 0.06, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.18, 0.12, 0.35)
	m.emission_energy_multiplier = 0.6
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 1.0
	var core := _joint(body, "hips", Vector3(0, 0.85, 0))
	_cap(core, 0.28, 1.2, m, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1, 1, 0.7))
	_cyl(core, 0.25, 0.5, 0.9, m, Vector3(0, -0.5, 0))
	# a deep hood, pointed behind, with nothing in it but dark and two pale eyes
	var head := _joint(core, "head", Vector3(0, 0.75, 0.05))
	_sph(head, 0.2, m, Vector3(0, 0.02, -0.02), Vector3(1.0, 1.05, 1.15))
	_cyl(head, 0.0, 0.12, 0.3, m, Vector3(0, 0.12, -0.2), Vector3(-1.1, 0, 0), 8)
	var void_m := StandardMaterial3D.new()
	void_m.albedo_color = Color(0.0, 0.0, 0.01)
	void_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sph(head, 0.12, void_m, Vector3(0, -0.01, 0.165), Vector3(0.9, 1.1, 0.45))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(0.75, 0.68, 1.0)
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade_mats = [[m, 0.78], [void_m, 1.0], [em, 1.0]]
	for side in [-1, 1]:
		_sph(head, 0.022, em, Vector3(0.045 * side, 0.025, 0.215), Vector3(1.3, 0.7, 0.5))
	# a ragged hem of tatters stirring off the robe's foot
	for i in 11:
		var a := float(i) / 11.0 * TAU + 0.2
		var tl := 0.22 + fmod(float(i) * 0.37, 0.18)
		var tat := _box(core, Vector3(0.15, tl + 0.12, 0.02), m, Vector3(sin(a) * 0.47, -0.62 - tl * 0.3, cos(a) * 0.47))
		tat.rotation = Vector3(0, a, 0)
		tat.rotate_object_local(Vector3.RIGHT, 0.22)
	for side in [-1, 1]:
		var nm := "l" if side < 0 else "r"
		var sh := _joint(core, "sh_" + nm, Vector3(0.3 * side, 0.45, 0))
		_cap(sh, 0.07, 0.7, m, Vector3(0, -0.3, 0.05), Vector3(0.2, 0, 0))
		var el := _joint(sh, "el_" + nm, Vector3(0, -0.6, 0.1))
		# a sleeve that flares and hangs in rags, and long thin fingers out of it
		_cyl(el, 0.06, 0.13, 0.4, m, Vector3(0, -0.12, 0.04), Vector3.ZERO, 8)
		_box(el, Vector3(0.1, 0.25, 0.02), m, Vector3(0.05 * side, -0.38, -0.04), Vector3(0.3, 0, 0.2 * side))
		for k in 3:
			_cyl(el, 0.0, 0.016, 0.22, m, Vector3((k - 1) * 0.03, -0.42, 0.06), Vector3(0.25, 0, (k - 1) * 0.2), 4)
		J["hand_" + nm] = el
	for nd in find_children("*", "MeshInstance3D", true, false):
		(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smoke := GPUParticles3D.new()
	smoke.amount = 24
	smoke.lifetime = 1.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.4
	pm.gravity = Vector3(0, 0.4, 0)
	pm.scale_min = 0.4
	pm.scale_max = 0.9
	pm.color = Color(0.05, 0.04, 0.1, 0.5)
	smoke.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.5, 0.5)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = _soft_dot()
	qm.material = sm
	smoke.draw_pass_1 = qm
	smoke.position.y = 0.6
	body.add_child(smoke)
	_shade_smoke = smoke

func _build_stone() -> void:
	# a thing of piled boulders that walks: lumpy weathered stone, moss on the shoulders, a crack of cold
	# violet light down the chest and under the brow
	var body := _joint(self, "body", Vector3.ZERO)
	var rock := _mat(Color("#77706a"), 0.95)
	rock.albedo_texture = Build.noise_tex(7, 0.03, Color("#5a544e"), Color("#8a837a"))
	var rock2 := _mat(Color("#5a5450"), 0.95)
	rock2.albedo_texture = Build.noise_tex(9, 0.03, Color("#3e3935"), Color("#6a625a"))
	var moss := _mat(Color("#4a5236"), 1.0)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.35, 0.25, 0.6)
	glow.emission_enabled = true
	glow.emission = Color(0.6, 0.45, 1.0)
	glow.emission_energy_multiplier = 3.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var hips := _joint(body, "hips", Vector3(0, 1.4, 0))
	_boulder(hips, 0.6, rock, Vector3(0, 0.68, 0), Vector3(1.25, 1.0, 0.85), 101)
	_boulder(hips, 0.44, rock2, Vector3(0, 0.08, 0.02), Vector3(1.1, 0.9, 0.9), 102)
	_boulder(hips, 0.3, rock2, Vector3(0.2, 1.12, -0.25), Vector3(1.2, 0.8, 1.0), 103)
	# the crack of light down the chest
	var crack := [Vector3(0.05, 0.98, 0.56), Vector3(-0.07, 0.74, 0.6), Vector3(0.05, 0.5, 0.58), Vector3(-0.03, 0.28, 0.5)]
	for i in crack.size() - 1:
		var p0: Vector3 = crack[i]
		var p1: Vector3 = crack[i + 1]
		var c := _box(hips, Vector3(0.06, p0.distance_to(p1) + 0.06, 0.05), glow, (p0 + p1) / 2.0)
		c.rotation.z = atan2(p1.x - p0.x, p0.y - p1.y)
	var head := _joint(hips, "head", Vector3(0, 1.42, 0.2))
	_boulder(head, 0.34, rock2, Vector3(0, 0.04, 0), Vector3(1.05, 0.85, 1.0), 104)
	_boulder(head, 0.2, rock, Vector3(0, 0.16, 0.18), Vector3(1.7, 0.55, 0.9), 105)
	for side in [-1, 1]:
		_sph(head, 0.055, glow, Vector3(0.12 * side, 0.01, 0.3), Vector3(1.3, 0.6, 0.6))
	for side in [-1, 1]:
		var nm := "l" if side < 0 else "r"
		var sh := _joint(hips, "sh_" + nm, Vector3(0.78 * side, 0.95, 0))
		_boulder(sh, 0.38, rock2, Vector3(0, 0.0, 0), Vector3(1.0, 0.9, 1.0), 110 + side)
		_boulder(sh, 0.26, moss, Vector3(0.04 * side, 0.24, -0.02), Vector3(1.25, 0.4, 1.15), 112 + side)
		_boulder(sh, 0.27, rock, Vector3(0, -0.42, 0), Vector3(0.95, 1.5, 0.95), 114 + side)
		var el := _joint(sh, "el_" + nm, Vector3(0, -0.8, 0))
		_boulder(el, 0.25, rock2, Vector3(0, -0.28, 0), Vector3(1.0, 1.45, 1.0), 116 + side)
		_boulder(el, 0.32, rock, Vector3(0, -0.78, 0.04), Vector3(1.0, 0.95, 1.05), 118 + side)
		J["hand_" + nm] = el
	for side in [-1, 1]:
		var nm := "l" if side < 0 else "r"
		var th := _joint(hips, "thigh_" + nm, Vector3(0.36 * side, -0.1, 0))
		_boulder(th, 0.3, rock2, Vector3(0, -0.38, 0), Vector3(1.0, 1.4, 1.0), 120 + side)
		var sn := _joint(th, "shin_" + nm, Vector3(0, -0.75, 0))
		_boulder(sn, 0.28, rock, Vector3(0, -0.25, 0.03), Vector3(1.0, 1.25, 1.05), 122 + side)
		_boulder(sn, 0.33, rock2, Vector3(0, -0.55, 0.1), Vector3(1.0, 0.45, 1.35), 124 + side)
	var l := OmniLight3D.new()
	l.light_color = Color(0.55, 0.4, 1.0)
	l.light_energy = 0.7
	l.omni_range = 3.0
	l.position = Vector3(0, 2.2, 1.1)
	body.add_child(l)
	for nd in find_children("*", "MeshInstance3D", true, false):
		(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _boulder(parent: Node3D, r: float, m: Material, pos: Vector3, scl: Vector3, seed_: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Build.rock_mesh(seed_, r, 0.2, 1.0)
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

static var _dot: ImageTexture
## the same soft dot with its colour fading with its alpha, for additive glows: the Compatibility renderer
## adds the whole quad's colour, so a dot that only fades in alpha draws as a lit square
static var _dot_add: ImageTexture
static func _soft_dot_add() -> ImageTexture:
	if _dot_add != null:
		return _dot_add
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0, 1) ** 2
			img.set_pixel(x, y, Color(a, a, a, a))
	_dot_add = ImageTexture.create_from_image(img)
	return _dot_add

static func _soft_dot() -> ImageTexture:
	if _dot != null:
		return _dot
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0, 1) ** 2))
	_dot = ImageTexture.create_from_image(img)
	return _dot

# ---------------------------------------------------------------- acting

func face(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() > 0.01:
		var want := atan2(d.x, d.z)
		var tw := create_tween()
		tw.tween_property(self, "rotation:y", lerp_angle(rotation.y, want, 1.0), 0.18)

func act(what: String, dur := 0.6) -> void:
	_act = what
	_act_t = 0.0
	_act_dur = dur
	if what == "cast":
		if _cast_light == null:
			_cast_light = OmniLight3D.new()
			_cast_light.omni_range = 4.0
			_cast_light.position = Vector3(0, 1.6, 0.4)
			add_child(_cast_light)
		_cast_light.light_color = kit.get("trim", Color("#a08de0"))
		_cast_light.light_energy = 3.0

func flinch() -> void:
	_flinch = 1.0

func set_down(on: bool) -> void:
	_down = on

func is_down() -> bool:
	return _down

func _process(delta: float) -> void:
	_t += delta
	_flinch = maxf(0.0, _flinch - delta * 3.5)
	_down_w = move_toward(_down_w, 1.0 if _down else 0.0, delta * 2.5)
	if moving:
		_walk += delta * (7.5 if kind != "stone" else 4.0) * clampf(speed / 3.5, 0.6, 1.6)
	if _act != "":
		_act_t += delta
		if _act_t >= _act_dur:
			_act = ""
			if _cast_light != null:
				_cast_light.light_energy = 0.0
	if J.is_empty():
		return
	var w := 1.0 if moving else 0.0
	var sw := sin(_walk) * w
	var breathe := sin(_t * 1.6) * 0.012
	var body: Node3D = J["body"]
	var hips: Node3D = J["hips"]
	var base_y := 0.95 * _scale if kind == "person" else (1.4 if kind == "stone" else 0.85)
	hips.position.y = base_y + absf(cos(_walk)) * 0.035 * w + breathe
	if kind == "shade":
		hips.position.y = base_y + sin(_t * 2.0) * 0.08
	if kind == "shade":
		# a slain shade does not fall: it sinks a little, thins to nothing and is gone
		var gone := _down_w
		hips.position.y -= gone * 0.5
		for pair in _shade_mats:
			var sm: StandardMaterial3D = pair[0]
			sm.albedo_color.a = float(pair[1]) * (1.0 - gone)
		if _shade_smoke != null:
			_shade_smoke.emitting = gone < 0.4
		body.visible = gone < 0.98
	# lie down when out of the fight
	var lie := 0.0 if kind == "shade" else _down_w
	body.rotation.x = lerpf(0.0, -PI / 2.0, lie)
	body.position.y = lerpf(0.0, 0.2, lie)
	body.position.z = lerpf(0.0, -0.6, lie)
	if J.has("thigh_l"):
		(J["thigh_l"] as Node3D).rotation.x = sw * 0.55
		(J["thigh_r"] as Node3D).rotation.x = -sw * 0.55
		(J["shin_l"] as Node3D).rotation.x = maxf(0.0, -cos(_walk)) * 0.6 * w
		(J["shin_r"] as Node3D).rotation.x = maxf(0.0, cos(_walk)) * 0.6 * w
	# a figure faces +z, so its own left hand is the joint built on the +x side (named "_r" when the
	# bodies were built); the poses below are written for the figure's own hands and mirrored onto those
	var shl: Node3D = J.get("sh_r")
	var shr: Node3D = J.get("sh_l")
	var ell: Node3D = J.get("el_r")
	var elr: Node3D = J.get("el_l")
	if shl == null:
		return
	var rest_l := Vector3(-sw * 0.4 - 0.15, 0, -0.12)
	var rest_r := Vector3(sw * 0.4 - 0.2, 0, 0.12)
	var el_l := Vector3(-0.35, 0, 0)
	var el_r := Vector3(-0.45, 0, 0)
	if kit.get("shield", false):
		rest_l = Vector3(-0.55, 0.3, -0.1)
		el_l = Vector3(-1.1, 0, 0)
	if str(kit.get("weapon", "")) == "crossbow":
		rest_r = Vector3(-0.6, 0, 0.1)
		el_r = Vector3(-0.9, 0, 0)
	var k := 0.0
	if _act != "":
		k = sin(clampf(_act_t / _act_dur, 0, 1) * PI)
		match _act:
			"strike":
				rest_r = rest_r.lerp(Vector3(-1.9, 0.2, 0.3), k)
				el_r = el_r.lerp(Vector3(-0.2, 0, 0), k)
				if J.has("chest"):
					(J["chest"] as Node3D).rotation.y = 0.35 * k
			"thrust":
				rest_r = rest_r.lerp(Vector3(-1.45, 0, 0.0), k)
				el_r = el_r.lerp(Vector3(0.0, 0, 0), k)
			"shoot":
				rest_r = Vector3(-1.45, 0, 0.05)
				el_r = Vector3(-0.1, 0, 0)
				rest_l = rest_l.lerp(Vector3(-1.4, 0, -0.2), k)
			"throw":
				rest_r = rest_r.lerp(Vector3(-2.6, 0, 0.2), k)
				el_r = el_r.lerp(Vector3(-0.6, 0, 0), k)
			"cast":
				rest_r = rest_r.lerp(Vector3(-2.0, 0, 0.4), k)
				rest_l = rest_l.lerp(Vector3(-2.0, 0, -0.4), k)
				el_r = el_r.lerp(Vector3(-0.3, 0, 0), k)
				el_l = el_l.lerp(Vector3(-0.3, 0, 0), k)
			"bash":
				rest_l = rest_l.lerp(Vector3(-1.4, 0.4, 0), k)
				el_l = el_l.lerp(Vector3(-0.2, 0, 0), k)
			"talk":
				rest_r = rest_r.lerp(Vector3(-0.7, 0, 0.3), k * 0.6)
				el_r = el_r.lerp(Vector3(-1.2, 0, 0), k * 0.6)
	elif J.has("chest"):
		(J["chest"] as Node3D).rotation.y = move_toward((J["chest"] as Node3D).rotation.y, 0.0, delta * 2.0)
	shl.rotation = Vector3(rest_l.x, -rest_l.y, -rest_l.z)
	shr.rotation = Vector3(rest_r.x, -rest_r.y, -rest_r.z)
	ell.rotation = el_l
	elr.rotation = el_r
	if J.has("head"):
		(J["head"] as Node3D).rotation.x = -_flinch * 0.35 + sin(_t * 0.7) * 0.02
	if J.has("spine"):
		(J["spine"] as Node3D).rotation.x = _flinch * 0.25 + (0.1 if _act == "strike" else 0.0) * k
	if kind == "stone":
		hips.rotation.x = 0.15 * k if _act != "" else 0.0
