## 程序化音效
## Web 版用 WebAudio 即时合成，Godot 这边预生成 AudioStreamWAV 缓存。
## 好处：不用一个 wav 文件，改参数就能调手感。
extends Node

const RATE := 22050

var _cache := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _noise := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_noise.seed = 20261117
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_cache["swing"] = _gen_swing()
	_cache["hit"] = _gen_hit()
	_cache["hurt"] = _gen_hurt()
	_cache["coin"] = _gen_coin()
	_cache["realm"] = _gen_realm()

func play(id: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _cache.has(id):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _cache[id]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

# ── 合成工具 ────────────────────────────────────────────────
func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var n := samples.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s

## 挥击：带通噪声 + 快起快落，模拟破空
func _gen_swing() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := pow(1.0 - t, 2.2) * (1.0 - exp(-t * 60.0))
		var w := _noise.randf_range(-1.0, 1.0)
		lp += (w - lp) * 0.45
		var hp := w - lp
		out[i] = hp * env * 0.32
	return _wav(out)

## 命中：低频冲击 + 短噪声
func _gen_hit() -> AudioStreamWAV:
	var dur := 0.13
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var tt := float(i) / float(RATE)
		var env := pow(1.0 - t, 3.0)
		var thump := sin(TAU * 92.0 * tt * (1.0 - t * 0.55)) * env * 0.55
		var crack := _noise.randf_range(-1.0, 1.0) * pow(1.0 - t, 7.0) * 0.30
		out[i] = thump + crack
	return _wav(out)

## 受伤：下滑的低频，听着"沉"
func _gen_hurt() -> AudioStreamWAV:
	var dur := 0.26
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var f := lerpf(260.0, 120.0, t)
		phase += TAU * f / float(RATE)
		var env := pow(1.0 - t, 1.6)
		out[i] = sin(phase) * env * 0.34
	return _wav(out)

## 铜钱：两个高音短促叠加
func _gen_coin() -> AudioStreamWAV:
	var dur := 0.30
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var tt := float(i) / float(RATE)
		var e1 := exp(-tt * 22.0)
		var e2 := exp(-maxf(0.0, tt - 0.06) * 26.0)
		var v := sin(TAU * 1568.0 * tt) * e1 * 0.20
		if tt > 0.06:
			v += sin(TAU * 2093.0 * tt) * e2 * 0.18
		out[i] = v
	return _wav(out)

## 突破：上行三音
func _gen_realm() -> AudioStreamWAV:
	var notes := [392.0, 523.25, 783.99]
	var dur := 0.22
	var n := int(RATE * dur * notes.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for k in range(notes.size()):
		var base := k * int(RATE * dur)
		for i in range(int(RATE * dur)):
			var tt := float(i) / float(RATE)
			var env := exp(-tt * 9.0) * 0.26
			out[base + i] += sin(TAU * notes[k] * tt) * env
	return _wav(out)
