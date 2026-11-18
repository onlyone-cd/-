## 拼一张素材缩略图，用来快速看清一个目录里所有图长什么样。
## 用法：godot --headless --path godot --script res://tools/contact.gd -- \
##         --dir=D:/some/path --dst=res://_contact.png --cols=5 --scale=3
extends SceneTree

func _init() -> void:
	var dir := ""
	var dst := "res://_contact.png"
	var cols := 5
	var sc := 3
	var maxw := 0   # >0 时按每格最大宽度等比缩小，忽略 --scale
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--dir="):
			dir = s.substr(6)
		elif s.begins_with("--dst="):
			dst = s.substr(6)
		elif s.begins_with("--cols="):
			cols = int(s.substr(7))
		elif s.begins_with("--scale="):
			sc = int(s.substr(8))
		elif s.begins_with("--w="):
			maxw = int(s.substr(4))
	if dir == "":
		print("FAIL 缺少 --dir")
		quit(1)
		return

	var files := _collect(dir)
	files.sort()
	if files.size() == 0:
		print("FAIL 目录里没有 png: ", dir)
		quit(1)
		return

	# 先量出最大单元，再统一格子大小
	var cw := 0
	var ch := 0
	var imgs: Array[Image] = []
	for f in files:
		var im := Image.load_from_file(f)
		if im == null:
			continue
		im.convert(Image.FORMAT_RGBA8)
		imgs.append(im)
		cw = maxi(cw, im.get_width())
		ch = maxi(ch, im.get_height())
	cw = (cw + 1) * sc
	ch = (ch + 3) * sc
	# --w 模式：把所有图按同一个因子缩到 maxw 宽，保持相对大小
	var fit := 0.0
	if maxw > 0:
		fit = float(maxw) / float(cw)
		sc = 1
		cw = maxw
		ch = int(ceil(float(ch) * fit)) + 3
	var rows := int(ceil(float(imgs.size()) / float(cols)))
	var canvas := Image.create(cw * cols, ch * rows, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.86, 0.87, 0.84, 1.0))

	for i in range(imgs.size()):
		var im: Image = imgs[i]
		if fit > 0.0:
			im.resize(maxi(1, int(im.get_width() * fit)), maxi(1, int(im.get_height() * fit)), Image.INTERPOLATE_BILINEAR)
		elif sc != 1:
			im.resize(im.get_width() * sc, im.get_height() * sc, Image.INTERPOLATE_NEAREST)
		var cx := (i % cols) * cw
		var cy := int(i / cols) * ch
		# 底边对齐：脚踩在同一水平线上，方便比大小
		var ox := cx + int((cw - im.get_width()) * 0.5)
		var oy := cy + ch - im.get_height() - 2 * sc
		canvas.blit_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i(ox, oy))

	canvas.save_png(ProjectSettings.globalize_path(dst))
	for i in range(files.size()):
		print(i, "  ", files[i].get_file())
	print("CONTACT ", canvas.get_width(), "x", canvas.get_height(), " saved ", dst)
	quit()

func _collect(d: String) -> Array[String]:
	var out: Array[String] = []
	var da := DirAccess.open(d)
	if da == null:
		return out
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		var p := d.path_join(n)
		if da.current_is_dir():
			out.append_array(_collect(p))
		elif n.to_lower().ends_with(".png"):
			out.append(p)
		n = da.get_next()
	da.list_dir_end()
	return out
