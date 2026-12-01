extends Node
## Autoload: every sound in the game is made here, in code, when it is first
## needed. No sample files: clashes, footfalls, munitions, the Deck, the wind
## over the Pale and the music are all synthesised.

const RATE := 22050
var _cache := {}
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _music_key := ""
var _amb_key := ""
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 7
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.55
	rev.wet = 0.18
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), rev)
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_amb = AudioStreamPlayer.new()
	_amb.bus = "SFX"
	add_child(_amb)
	apply_volumes()

func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(Game.settings["master"]))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, float(Game.settings["music"]))))

# ---------------------------------------------------------------- playing

func play(key: String, vol := 0.0, pitch := 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var s := _stream(key)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.volume_db = vol
			p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
			p.play()
			return

func music(key: String) -> void:
	if key == _music_key or DisplayServer.get_name() == "headless":
		return
	_music_key = key
	if key == "":
		_music.stop()
		return
	_music.stream = _stream("m_" + key)
	_music.volume_db = -6.0
	_music.play()

func ambience(key: String) -> void:
	if key == _amb_key or DisplayServer.get_name() == "headless":
		return
	_amb_key = key
	if key == "":
		_amb.stop()
		return
	_amb.stream = _stream("a_" + key)
	_amb.volume_db = -10.0
	_amb.play()

func _stream(key: String) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var buf := PackedFloat32Array()
	var loop := false
	match key:
		"step": buf = _noise_hit(0.09, 900.0, 0.5)
		"step_stone": buf = _noise_hit(0.07, 2200.0, 0.35)
		"swing": buf = _whoosh(0.22)
		"clash": buf = _metal(0.5, [520.0, 1310.0, 2210.0, 3370.0])
		"hit": buf = _mix(_noise_hit(0.12, 500.0, 0.9), _tone(0.12, 90.0, 0.8, 30.0))
		"miss": buf = _whoosh(0.16)
		"bolt": buf = _mix(_twang(0.25, 180.0), _whoosh(0.12))
		"sharper": buf = _boom(0.7, 0.9, 1400.0)
		"burner": buf = _mix(_boom(0.5, 0.5, 900.0), _crackle(1.4))
		"cusser": buf = _boom(1.8, 1.0, 500.0)
		"fire": buf = _crackle(1.0)
		"magic": buf = _shimmer(0.9, [440.0, 554.0, 659.0, 831.0])
		"shadow": buf = _shimmer(1.0, [146.0, 174.0, 220.0, 207.0])
		"heal": buf = _shimmer(0.9, [523.0, 659.0, 784.0, 1046.0])
		"coin": buf = _metal(0.35, [1800.0, 2700.0, 4100.0])
		"card": buf = _noise_hit(0.05, 3000.0, 0.4)
		"click": buf = _tone(0.04, 1200.0, 0.25, 60.0)
		"dice": buf = _dice()
		"fall": buf = _mix(_noise_hit(0.3, 300.0, 0.9), _tone(0.3, 60.0, 0.8, 10.0))
		"rumble": buf = _boom(2.2, 0.6, 180.0)
		"level": buf = _shimmer(1.4, [392.0, 494.0, 587.0, 784.0])
		"bell": buf = _metal(2.4, [220.0, 440.0 * 1.19, 660.0 * 1.05, 880.0 * 1.31])
		"a_wind": buf = _wind(8.0, 0.35); loop = true
		"a_tunnel": buf = _drips(8.0); loop = true
		"a_dark": buf = _drone(8.0, [55.0, 82.4, 110.5], 0.25); loop = true
		"a_tent": buf = _wind(8.0, 0.12); loop = true
		"m_title": buf = _music_loop(24.0, [146.83, 164.81, 174.61, 196.0, 220.0, 233.08, 261.63], 0.62, 5); loop = true
		"m_camp": buf = _music_loop(24.0, [130.81, 146.83, 155.56, 174.61, 196.0, 207.65, 233.08], 0.5, 11); loop = true
		"m_battle": buf = _battle_loop(16.0); loop = true
		"m_dark": buf = _music_loop(24.0, [110.0, 116.54, 130.81, 146.83, 155.56, 174.61], 0.42, 23); loop = true
		_: return null
	var s := _to_wav(buf, loop)
	_cache[key] = s
	return s

func _to_wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in range(buf.size()):
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s

# ---------------------------------------------------------------- the voices

func _n(sec: float) -> int:
	return int(sec * RATE)

func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var o := PackedFloat32Array()
	o.resize(n)
	for i in range(n):
		o[i] = (a[i] if i < a.size() else 0.0) + (b[i] if i < b.size() else 0.0)
	return o

func _lp(buf: PackedFloat32Array, cut: float) -> PackedFloat32Array:
	var a := clampf(TAU * cut / RATE, 0.0, 1.0)
	var y := 0.0
	for i in range(buf.size()):
		y += a * (buf[i] - y)
		buf[i] = y
	return buf

func _noise_hit(sec: float, cut: float, amp: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / o.size()
		o[i] = _rng.randf_range(-1, 1) * pow(1.0 - t, 3.0) * amp
	return _lp(o, cut)

func _tone(sec: float, hz: float, amp: float, decay: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	var ph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += TAU * hz * (1.0 - 0.4 * t / sec) / RATE
		o[i] = sin(ph) * amp * exp(-t * decay)
	return o

func _whoosh(sec: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	var y := 0.0
	for i in range(o.size()):
		var t := float(i) / o.size()
		var cut := 400.0 + 2600.0 * sin(PI * t)
		var a := clampf(TAU * cut / RATE, 0.0, 1.0)
		y += a * (_rng.randf_range(-1, 1) - y)
		o[i] = y * sin(PI * t) * 0.6
	return o

func _metal(sec: float, partials: Array) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for k in range(partials.size()):
			v += sin(TAU * float(partials[k]) * t) * exp(-t * (6.0 + k * 3.0)) / (k + 1.5)
		o[i] = v * 0.55 + (_rng.randf_range(-1, 1) * exp(-t * 80.0) * 0.4)
	return o

func _twang(sec: float, hz: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = (sin(TAU * hz * t) + 0.5 * sin(TAU * hz * 2.01 * t)) * exp(-t * 18.0) * 0.5
	return o

func _boom(sec: float, amp: float, cut: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	var y := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var c := cut * exp(-t * 2.5) + 60.0
		var a := clampf(TAU * c / RATE, 0.0, 1.0)
		y += a * (_rng.randf_range(-1, 1) - y)
		o[i] = (y * 2.2 + sin(TAU * 48.0 * t) * exp(-t * 4.0) * 0.7) * exp(-t * 3.0 / sec) * amp
	return o

func _crackle(sec: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / o.size()
		if _rng.randf() < 0.004:
			o[i] = _rng.randf_range(-0.9, 0.9)
		else:
			o[i] = _rng.randf_range(-1, 1) * 0.06
		o[i] *= (1.0 - t)
	return _lp(o, 3000.0)

func _shimmer(sec: float, notes: Array) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for k in range(notes.size()):
			var on := float(k) * 0.07
			if t > on:
				v += sin(TAU * float(notes[k]) * t + sin(TAU * 5.0 * t) * 0.6) * exp(-(t - on) * 3.0)
		o[i] = v * 0.18 * minf(1.0, t * 40.0)
	return o

func _dice() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(0.6))
	for k in range(6):
		var at := _n(0.02 + k * 0.08 + _rng.randf() * 0.03)
		var len := _n(0.03)
		for i in range(len):
			if at + i < o.size():
				o[at + i] += _rng.randf_range(-1, 1) * (1.0 - float(i) / len) * (0.7 - k * 0.09)
	return _lp(o, 4000.0)

func _wind(sec: float, amp: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	var y := 0.0
	var y2 := 0.0
	for i in range(o.size()):
		var t := float(i) / o.size()
		var gust := 0.6 + 0.4 * sin(TAU * t * 2.0) * sin(TAU * t * 3.0 + 1.0)
		var c := 220.0 + 380.0 * gust
		var a := clampf(TAU * c / RATE, 0.0, 1.0)
		y += a * (_rng.randf_range(-1, 1) - y)
		y2 += a * (y - y2)
		o[i] = y2 * amp * 3.0 * gust
	_fade_loop(o)
	return o

func _drips(sec: float) -> PackedFloat32Array:
	var o := _wind(sec, 0.06)
	for k in range(9):
		var at := _n(_rng.randf_range(0.2, sec - 0.5))
		var hz := _rng.randf_range(900.0, 1900.0)
		for i in range(_n(0.25)):
			var t := float(i) / RATE
			o[at + i] += sin(TAU * hz * t * (1.0 + t * 2.0)) * exp(-t * 26.0) * 0.25
	return o

func _drone(sec: float, notes: Array, amp: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for k in range(notes.size()):
			v += sin(TAU * float(notes[k]) * t + sin(TAU * 0.25 * t * (k + 1)) * 0.8)
		o[i] = v * amp / notes.size()
	_fade_loop(o)
	return o

func _fade_loop(o: PackedFloat32Array) -> void:
	var n := mini(_n(0.25), o.size() / 2)
	for i in range(n):
		var w := float(i) / n
		o[i] *= w
		o[o.size() - 1 - i] *= w

func _music_loop(sec: float, scale: Array, tempo: float, seed: int) -> PackedFloat32Array:
	## A slow piece: a low drone, a bowed line wandering the mode, and a plucked
	## figure now and then. Each bar is decided by the seed, so it never changes.
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var o := PackedFloat32Array()
	o.resize(_n(sec))
	var root: float = scale[0]
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = (sin(TAU * root * 0.5 * t) + 0.5 * sin(TAU * root * 0.75 * t + 0.3)) * 0.12 * (0.8 + 0.2 * sin(TAU * t / sec))
	var beat := 1.0 / tempo
	var tt := 0.0
	var idx := 3
	while tt < sec - beat * 2.0:
		idx = clampi(idx + r.randi_range(-2, 2), 0, scale.size() - 1)
		var hz: float = scale[idx] * 2.0
		var dur := beat * float(r.randi_range(2, 4))
		var s0 := _n(tt)
		for i in range(_n(dur)):
			if s0 + i >= o.size():
				break
			var t := float(i) / RATE
			var env := minf(1.0, t * 3.0) * minf(1.0, (dur - t) * 2.0)
			o[s0 + i] += (sin(TAU * hz * t + sin(TAU * 5.0 * t) * 0.15) + 0.3 * sin(TAU * hz * 2.0 * t)) * 0.13 * env
		if r.randf() < 0.35:
			var ph: float = scale[(idx + 2) % scale.size()] * 4.0
			for i in range(_n(0.9)):
				if s0 + i >= o.size():
					break
				var t := float(i) / RATE
				o[s0 + i] += sin(TAU * ph * t) * exp(-t * 5.0) * 0.08
		tt += dur
	_fade_loop(o)
	return o

func _battle_loop(sec: float) -> PackedFloat32Array:
	var o := _music_loop(sec, [110.0, 123.47, 130.81, 146.83, 164.81, 174.61], 1.1, 41)
	var beat := 0.5
	var tt := 0.0
	var k := 0
	while tt < sec:
		var s0 := _n(tt)
		var accent := 1.0 if k % 4 == 0 else 0.55
		for i in range(_n(0.35)):
			if s0 + i >= o.size():
				break
			var t := float(i) / RATE
			o[s0 + i] += sin(TAU * (70.0 - t * 60.0) * t) * exp(-t * 9.0) * 0.45 * accent
		tt += beat if k % 8 != 6 else beat * 0.5
		k += 1
	return o
