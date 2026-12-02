class_name Beast
extends Node3D
## A Hound of Shadow: a long dark body on four legs, eyes that burn. Moves and acts like a figure does.

var moving := false
var speed := 0.0
var label: Label3D
var ring: MeshInstance3D
var _t := 0.0
var _legs: Array = []
var _body: Node3D
var _down := false
var _down_w := 0.0
var _flinch := 0.0
var _act := 0.0

func setup(kind: String) -> Beast:
	var hurt := kind.contains("hurt")
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#1c1a1e")
	m.roughness = 0.8
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color("#ffd27a")
	eye.emission_enabled = true
	eye.emission = Color("#ffb040")
	eye.emission_energy_multiplier = 4.0
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_body = Node3D.new()
	add_child(_body)
	var s := 1.5
	var nose := StandardMaterial3D.new()
	nose.albedo_color = Color("#0c0b0d")
	nose.roughness = 0.4
	# a long deep-chested body, tucked at the loins, a shaggy ruff over the shoulders and along the back
	var body := CapsuleMesh.new()
	body.radius = 0.36 * s
	body.height = 1.75 * s
	Build.mesh(_body, body, m, Vector3(0, 1.28, -0.02) * s, Vector3(PI / 2, 0, 0), Vector3(0.88, 1.0, 1.0))
	_blob(0.46, m, Vector3(0, 1.3, 0.52), Vector3(0.82, 1.08, 1.0))
	_blob(0.38, m, Vector3(0, 1.27, -0.64), Vector3(0.85, 0.95, 1.0))
	Build.mesh(_body, Build.rock_mesh(31, 0.4 * s, 0.5, 0.75), m, Vector3(0, 1.62, 0.5) * s, Vector3(0.2, 0, 0), Vector3(0.95, 0.85, 1.25))
	Build.mesh(_body, Build.rock_mesh(37, 0.3 * s, 0.45, 0.6), m, Vector3(0, 1.55, -0.1) * s, Vector3.ZERO, Vector3(0.9, 0.7, 1.6))
	# the neck thrusting forward, a broad skull, a long muzzle with the jaw under it, ears laid back a little
	_limb(Vector3(0, 1.52, 0.72), Vector3(0, 1.78, 1.12), 0.3, 0.2, m, 10)
	_blob(0.25, m, Vector3(0, 1.82, 1.24), Vector3(0.92, 0.85, 1.05))
	_limb(Vector3(0, 1.8, 1.34), Vector3(0, 1.7, 1.82), 0.15, 0.085, m, 8)
	_limb(Vector3(0, 1.66, 1.32), Vector3(0, 1.6, 1.72), 0.1, 0.055, m, 6)
	_blob(0.065, nose, Vector3(0, 1.71, 1.84), Vector3(1.1, 0.8, 0.9))
	for sx in [-0.11, 0.11]:
		_blob(0.05, eye, Vector3(sx, 1.88, 1.42), Vector3(1.0, 0.6, 0.8))
		_limb(Vector3(sx * 1.1, 1.98, 1.18), Vector3(sx * 1.6, 2.24, 1.06), 0.075, 0.0, m, 5)
	# the tail carried low
	_limb(Vector3(0, 1.42, -0.92), Vector3(0, 0.95, -1.42), 0.1, 0.05, m, 7)
	_blob(0.09, m, Vector3(0, 0.92, -1.45), Vector3(0.9, 1.4, 0.9))
	for sx in [-0.2, 0.2]:
		for sz in [-0.62, 0.55]:
			var leg := Node3D.new()
			leg.position = Vector3(sx, 1.0, sz) * s
			_body.add_child(leg)
			_legs.append(leg)
			if sz > 0:
				# foreleg: a heavy forearm straight down to a wrist, a pastern and a wide paw
				_limb(Vector3(0, 0.28, 0), Vector3(0, -0.48, 0.02), 0.15, 0.08, m, 8, leg)
				_limb(Vector3(0, -0.48, 0.02), Vector3(0, -0.9, 0.07), 0.075, 0.06, m, 6, leg)
			else:
				# hind leg: a big thigh angling back to the hock, then down to the paw
				_limb(Vector3(0, 0.28, 0.05), Vector3(0, -0.36, -0.2), 0.2, 0.08, m, 8, leg)
				_limb(Vector3(0, -0.36, -0.2), Vector3(0, -0.9, -0.08), 0.07, 0.058, m, 6, leg)
			_blob(0.1, m, Vector3(0, -0.94, 0.1 if sz > 0 else -0.04), Vector3(1.0, 0.55, 1.35), leg)
	if hurt:
		var r := StandardMaterial3D.new()
		r.albedo_color = Color("#6a1a14")
		r.roughness = 0.3
		_blob(0.22, r, Vector3(0.3, 1.32, -0.3), Vector3(0.3, 1.0, 1.4))
	var l := OmniLight3D.new()
	l.light_color = Color("#ffb040")
	l.light_energy = 0.6
	l.omni_range = 2.5
	l.position = Vector3(0, 2.6, 2.3)
	add_child(l)
	label = Label3D.new()
	label.visible = false
	add_child(label)
	ring = MeshInstance3D.new()
	add_child(ring)
	for nd in find_children("*", "MeshInstance3D", true, false):
		(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return self

## a stretched sphere on the body (or on a leg), in the hound's own unscaled units
func _blob(r: float, mat: Material, at: Vector3, scl: Vector3, parent: Node3D = null) -> void:
	var s := 1.5
	var sm := SphereMesh.new()
	sm.radius = r * s
	sm.height = r * s * 2.0
	sm.radial_segments = 14
	sm.rings = 7
	Build.mesh(parent if parent != null else _body, sm, mat, at * s, Vector3.ZERO, scl)

## a tapered rod from a to b, thicker at a
func _limb(a: Vector3, b: Vector3, ra: float, rb: float, mat: Material, segs := 6, parent: Node3D = null) -> void:
	var s := 1.5
	var d := (b - a) * s
	var mi := Build.cyl(parent if parent != null else _body, rb * s, ra * s, d.length(), mat, (a + b) / 2.0 * s, Vector3.ZERO, segs)
	var dn := d.normalized()
	if absf(dn.dot(Vector3.UP)) < 0.9999:
		mi.basis = Basis(Quaternion(Vector3.UP, dn))
	elif dn.y < 0:
		mi.basis = Basis(Vector3.RIGHT, PI)

func face(p: Vector3) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.01:
		rotation.y = atan2(d.x, d.z)

func act(_what: String, _dur := 0.6) -> void:
	_act = 1.0

func flinch() -> void:
	_flinch = 1.0

func set_down(on: bool) -> void:
	_down = on

func set_ring(_on: bool, _col := Color.WHITE) -> void:
	pass

func _process(delta: float) -> void:
	_t += delta
	_flinch = maxf(0.0, _flinch - delta * 3)
	_act = maxf(0.0, _act - delta * 2.5)
	_down_w = move_toward(_down_w, 1.0 if _down else 0.0, delta * 2)
	var w := 1.0 if moving else 0.0
	for i in _legs.size():
		(_legs[i] as Node3D).rotation.x = sin(_t * 9.0 + (PI if i % 3 == 0 else 0.0)) * 0.6 * w
	_body.position.y = sin(_t * 2.0) * 0.03 - _down_w * 1.2
	_body.rotation.z = _down_w * 1.3
	_body.rotation.x = -_flinch * 0.2 + _act * 0.25
