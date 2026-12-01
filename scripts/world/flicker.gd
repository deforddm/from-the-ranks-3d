extends OmniLight3D
## A flame's light: never quite steady.

var _base := -1.0
var _t := 0.0
var _seed := 0.0

func _ready() -> void:
	_base = light_energy
	_seed = randf() * 100.0

func _process(delta: float) -> void:
	_t += delta
	var k := sin(_t * 9.0 + _seed) * 0.05 + sin(_t * 23.0 + _seed * 2.0) * 0.04 + sin(_t * 3.1 + _seed) * 0.05
	light_energy = _base * (1.0 + k)
