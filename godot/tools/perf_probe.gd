## 帧率采样：跑固定秒数，输出平均值与最差 10% 帧时间。
## 地面着色器每像素要做两次 Voronoi（9 次循环）+ 若干噪声，
## 换到弱显卡上到底扛不扛得住，只能实测。
extends SceneTree

var _elapsed := 0.0
var _frames := 0
var _times: Array[float] = []
var _dur := 6.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--dur="):
			_dur = float(s.substr(6))
	print("[perf] 采样开始，目标 %.1f 秒" % _dur)

func _process(delta: float) -> bool:
	_elapsed += delta
	_frames += 1
	_times.append(delta)
	if _elapsed < _dur:
		return false
	_times.sort()
	var total := 0.0
	for t in _times:
		total += t
	var avg := total / float(_times.size())
	var p95 := _times[int(float(_times.size()) * 0.95)]
	var worst := _times[_times.size() - 1]
	print("[perf] 帧数 %d  平均 %.2f ms (%.1f fps)  P95 %.2f ms  最差 %.2f ms  |  平均帧率下每秒可算 %.0f 万像素" % [
		_frames, avg * 1000.0, 1.0 / maxf(avg, 0.0001),
		p95 * 1000.0, worst * 1000.0,
		1920.0 * 1080.0 / 10000.0 * (1.0 / maxf(avg, 0.0001)),
	])
	return true
