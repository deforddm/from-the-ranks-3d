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
	Build.box(_body, Vector3(0.7, 0.75, 2.0) * s, m, Vector3(0, 1.25, 0) * s)
	Build.box(_body, Vector3(0.6, 0.6, 0.7) * s, m, Vector3(0, 1.6, 1.15) * s, Vector3(-0.3, 0, 0))
	Build.box(_body, Vector3(0.38, 0.35, 0.6) * s, m, Vector3(0, 1.55, 1.6) * s)
	for sx in [-0.14, 0.14]:
		Build.box(_body, Vector3(0.08, 0.06, 0.04) * s, eye, Vector3(sx, 1.78, 1.5) * s)
		Build.box(_body, Vector3(0.1, 0.25, 0.08) * s, m, Vector3(sx * 1.5, 2.0, 1.15) * s, Vector3(0.3, 0, 0))
	Build.box(_body, Vector3(0.12, 0.12, 0.9) * s, m, Vector3(0, 1.45, -1.3) * s, Vector3(0.6, 0, 0))
	for sx in [-0.25, 0.25]:
		for sz in [-0.75, 0.75]:
			var leg := Node3D.new()
			leg.position = Vector3(sx, 1.0, sz) * s
			_body.add_child(leg)
			Build.box(leg, Vector3(0.18, 1.0, 0.2) * s, m, Vector3(0, -0.5, 0) * s)
			_legs.append(leg)
	if hurt:
		var r := StandardMaterial3D.new()
		r.albedo_color = Color("#6a1a14")
		Build.box(_body, Vector3(0.72, 0.3, 0.5) * s, r, Vector3(0, 1.3, -0.3) * s)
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
