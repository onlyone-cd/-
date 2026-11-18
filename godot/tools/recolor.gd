## 把像素素材的配色拉进"灰调水墨"的色域：降饱和、压亮度、轻微青灰偏移。
## 用法：godot --headless --path godot --script res://tools/recolor.gd -- --dir=res://assets/units/anim --sat=0.42 --val=0.90
extends SceneTree

func _init() -> void:
	var dir := "res://assets/units/anim"
	var sat := 0.42
	var val := 0.90
	var out_dir := ""
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--dir="):
			dir = s.substr(6)
		elif s.begins_with("--sat="):
			sat = float(s.substr(6))
		elif s.begins_with("--val="):
			val = float(s.substr(6))
		elif s.begins_with("--out="):
			out_dir = s.substr(6)

	var da := DirAccess.open(dir)
	if da == null:
		print("FAIL 打不开 ", dir)
		quit(1)
		return
	var n := 0
	da.list_dir_begin()
	var f := da.get_next()
	while f != "":
		if not da.current_is_dir() and f.to_lower().ends_with(".png"):
			_recolor_file(dir.path_join(f), sat, val)
			n += 1
		f = da.get_next()
	da.list_dir_end()
	print("RECOLOR 处理 ", n, " 张  饱和度x", sat, " 明度x", val)
	quit()

func _recolor_file(path: String, sat: float, val: float) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		print("FAIL 读不到 ", path)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a < 0.02:
				continue
			var hh := c.h
			var ss := c.s * sat
			var vv := clampf(c.v * val + 0.04, 0.0, 1.0)
			var d := Color.from_hsv(hh, ss, vv, c.a)
			# 再往冷灰偏一点点，压掉"塑料感"
			d.r = d.r * 0.97 + d.b * 0.03
			img.set_pixel(x, y, d)
	img.save_png(ProjectSettings.globalize_path(path))
