## 入口
## 只做三件事：注册世界容器、加载首张地图、接重来键。
## 其余全部交给 SceneMan 和 WorldBase。
extends Node

var pixel_mode := false

func _ready() -> void:
	# 像素风实验：整屏按 360x202 渲染再整数倍放大，模拟低分辨率像素游戏的观感
	if OS.get_cmdline_user_args().has("--pixel"):
		pixel_mode = true
		_apply_pixel_mode()
	# 只查美术图到货情况，不跑游戏
	if OS.get_cmdline_user_args().has("--sprites"):
		_unit_check()
		return
	SceneMan.register_container($WorldContainer)
	SceneMan.world_loaded.connect(_on_world_loaded)
	await get_tree().process_frame
	var start_world := "village"
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--world="):
			start_world = s.substr(8)
	SceneMan.load_world(start_world, "default", true)
	if OS.get_cmdline_user_args().has("--shot"):
		_take_shot()
	# 调试：--nohud 藏掉整个 HUD，单看世界画面
	if OS.get_cmdline_user_args().has("--nohud"):
		var hud := get_tree().get_first_node_in_group("hud")
		if hud is CanvasItem:
			(hud as CanvasItem).visible = false
	# 调试：--bag 直接打开行囊，方便截图核对界面
	if OS.get_cmdline_user_args().has("--bag"):
		var hud2 := get_tree().get_first_node_in_group("hud")
		if hud2 != null and hud2.has_method("_toggle_bag"):
			hud2.call("_toggle_bag")
	if OS.get_cmdline_user_args().has("--test"):
		var t := Node.new()
		t.set_script(load("res://core/smoke_test.gd"))
		t.name = "SmokeTest"
		add_child(t)
	# 调试：地面着色器每像素要跑两次 Voronoi，弱显卡上必须实测帧时间
	if OS.get_cmdline_user_args().has("--perf"):
		_perf_sample()
	if OS.get_cmdline_user_args().has("--diag"):
		var d := Node.new()
		d.set_script(load("res://tools/diag.gd"))
		add_child(d)
	if OS.get_cmdline_user_args().has("--diag2"):
		var d2 := Node.new()
		d2.set_script(load("res://tools/diag2.gd"))
		add_child(d2)

## 采样 6 秒真实帧间隔。取平均与 P95，P95 才反映卡顿感。
func _perf_sample() -> void:
	await get_tree().create_timer(1.2).timeout
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var t0 := last
	while Time.get_ticks_usec() - t0 < 6_000_000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	times.sort()
	var total := 0.0
	for v in times:
		total += v
	var avg := total / float(times.size())
	var p95 := times[int(float(times.size()) * 0.95)]
	var vp := get_viewport().get_visible_rect().size
	print("[perf] 视口 %dx%d  帧数 %d  平均 %.2f ms (%.0f fps)  P95 %.2f ms  最差 %.2f ms" % [
		int(vp.x), int(vp.y), times.size(), avg, 1000.0 / maxf(avg, 0.001),
		p95, times[times.size() - 1],
	])
	get_tree().quit()

## 检查 assets/units/ 里哪些美术图已到货
func _unit_check() -> void:
	var keys: Array = Mobs.ORDER.duplicate()
	keys.insert(0, "player")
	for id in ["smith", "herb", "elder", "inn", "master"]:
		keys.append("npc_" + id)
	var ok := 0
	for k in keys:
		var on := UnitSprites.has_sprite(String(k))
		if on:
			ok += 1
		print("%s %s.png" % ["[有]" if on else "[缺]", k])
	print("=== 美术图 %d / %d 就位 ===" % [ok, keys.size()])
	get_tree().quit()

## 调试用：带 --shot 启动时，等画面稳定后存一张 PNG 再退出。
## 用于无人值守的视觉验收，正式发行版可删。
func _take_shot() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ProjectSettings.globalize_path("res://") + "_shot.png"
	for a in args:
		if String(a).ends_with(".png"):
			out = String(a)
	await get_tree().create_timer(2.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out)
	print("SHOT_SAVED ", out)
	get_tree().quit()

## 像素风模式：把整个 2D 画面按 360x202 渲染，再整数倍放大到窗口。
## 视口越小 → 每个"像素"越大。相机同样按比例缩小，取景范围不减。
func _apply_pixel_mode() -> void:
	var w := get_window()
	w.content_scale_size = Vector2i(360, 202)
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER

func _on_world_loaded(_id: String) -> void:
	var root := SceneMan.world_root()
	if root == null:
		return
	for c in root.get_children():
		if c is WorldBase:
			var w := c as WorldBase
			var pl := w.player()
			if pl != null:
				pl.global_position = w.spawn_position(SceneMan.pending_entry)
				if pl.has_method("setup_camera"):
					pl.call("setup_camera")
				# 低分辨率下相机要同比缩小，否则只看得见一小块地
				if pixel_mode and pl.get("cam") != null:
					var cam := pl.get("cam") as Camera2D
					cam.zoom = Vector2(Cfg.ZOOM, Cfg.ZOOM) * 0.25
			# 调试：--at=x,y 直接把玩家丢到某处，便于定点截图
			for a in OS.get_cmdline_user_args():
				var s := String(a)
				if s.begins_with("--at=") and pl != null:
					var parts := s.substr(5).split(",")
					if parts.size() == 2:
						pl.global_position = Vector2(float(parts[0]), float(parts[1]))
			# 调试：--lineup 在玩家右侧排一行野兽，用来比对美术
			if OS.get_cmdline_user_args().has("--lineup") and pl != null:
				var i := 0
				for k in ["dog", "wilddog", "boar", "bear", "snake"]:
					w.spawn_mob(k, pl.global_position + Vector2(70.0 + i * 78.0, -10.0))
					i += 1

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R and GameData.hp <= 0.0:
			GameData.reset()
			SceneMan.load_world("village", "default")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var w := get_window()
			w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN \
				else Window.MODE_FULLSCREEN
			get_viewport().set_input_as_handled()
