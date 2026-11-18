## 从精灵表切一帧，并按整数倍最近邻放大（保持像素硬边）。
## 用法：godot --headless --path godot --script res://tools/slice_frame.gd -- \
##         --src=res://_sheet.png --dst=res://_frame.png --x=0 --y=0 --w=16 --h=16 --scale=6
extends SceneTree

func _init() -> void:
	var src := ""
	var dst := "res://_frame.png"
	var x := 0
	var y := 0
	var w := 16
	var h := 16
	var sc := 6
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--src="):
			src = s.substr(6)
		elif s.begins_with("--dst="):
			dst = s.substr(6)
		elif s.begins_with("--x="):
			x = int(s.substr(4))
		elif s.begins_with("--y="):
			y = int(s.substr(4))
		elif s.begins_with("--w="):
			w = int(s.substr(4))
		elif s.begins_with("--h="):
			h = int(s.substr(4))
		elif s.begins_with("--scale="):
			sc = int(s.substr(8))

	if src == "":
		print("FAIL 缺少 --src")
		quit(1)
		return
	var sheet := Image.load_from_file(ProjectSettings.globalize_path(src))
	if sheet == null:
		print("FAIL 读不到 ", src)
		quit(1)
		return
	if x + w > sheet.get_width() or y + h > sheet.get_height():
		print("FAIL 越界 sheet=", sheet.get_width(), "x", sheet.get_height())
		quit(1)
		return
	var frame := sheet.get_region(Rect2i(x, y, w, h))
	frame.convert(Image.FORMAT_RGBA8)
	if sc > 1:
		frame.resize(w * sc, h * sc, Image.INTERPOLATE_NEAREST)
	frame.save_png(ProjectSettings.globalize_path(dst))
	print("SLICE ", w, "x", h, " @", x, ",", y, " -> ", w * sc, "x", h * sc, " saved ", dst)
	quit()
