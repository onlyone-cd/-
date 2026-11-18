## 把目录下所有「网格合集图」按 cols×rows 均分切开，每格裁掉透明边后单独存盘，
## 并输出一份 manifest.csv（原图, 行, 列, 裁后宽, 裁后高, 原始宽, 原始高, alpha占比）。
##
## 用法：godot --headless --path godot --script res://tools/slice_grid.gd -- \
##         --dir="D:/some/dir" --out="D:/some/out" --cols=5 --rows=3 --pad=2
extends SceneTree

var _out_dir := ""
var _cols := 5
var _rows := 3
var _pad := 2
var _lines: Array[String] = []

func _init() -> void:
	var dir := ""
	_out_dir = ""
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--dir="):
			dir = s.substr(6)
		elif s.begins_with("--out="):
			_out_dir = s.substr(6)
		elif s.begins_with("--cols="):
			_cols = int(s.substr(7))
		elif s.begins_with("--rows="):
			_rows = int(s.substr(7))
		elif s.begins_with("--pad="):
			_pad = int(s.substr(6))

	if dir == "" or _out_dir == "":
		print("FAIL 需要 --dir 和 --out")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var files := _collect(dir)
	files.sort()
	_lines.append("src,row,col,w,h,sw,sh,alpha")
	var total := 0
	var empty := 0
	for f in files:
		var im := Image.load_from_file(f)
		if im == null:
			print("SKIP 读不到 ", f)
			continue
		im.convert(Image.FORMAT_RGBA8)
		var sw := im.get_width()
		var sh := im.get_height()
		var cw := sw / _cols
		var ch := sh / _rows
		var base := f.get_file().get_basename()
		for r in range(_rows):
			for c in range(_cols):
				var rect := Rect2i(c * cw, r * ch, cw, ch)
				var cell := im.get_region(rect)
				var used := cell.get_used_rect()
				if used.size.x <= 0 or used.size.y <= 0:
					empty += 1
					continue
				# 留一点边距，避免裁太紧
				var x0 := maxi(0, used.position.x - _pad)
				var y0 := maxi(0, used.position.y - _pad)
				var x1 := mini(cw, used.position.x + used.size.x + _pad)
				var y1 := mini(ch, used.position.y + used.size.y + _pad)
				var cut := cell.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
				var name := "%s_r%dc%d.png" % [base, r + 1, c + 1]
				cut.save_png(_out_dir.path_join(name))
				_lines.append("%s,%d,%d,%d,%d,%d,%d,%.3f" % [
					base, r + 1, c + 1, cut.get_width(), cut.get_height(), sw, sh, _alpha_ratio(cut)
				])
				total += 1
		print("OK ", base, "  ", sw, "x", sh, " -> ", _cols * _rows)

	var mf := FileAccess.open(_out_dir.path_join("manifest.csv"), FileAccess.WRITE)
	for l in _lines:
		mf.store_line(l)
	mf.close()
	print("DONE 切片 ", total, " 空 ", empty, " 写入 ", _out_dir)
	quit()

func _alpha_ratio(im: Image) -> float:
	var w := im.get_width()
	var h := im.get_height()
	if w <= 0 or h <= 0:
		return 0.0
	var data := im.get_data()
	var n := w * h
	var hit := 0
	var i := 3
	while i < data.size():
		if data[i] > 8:
			hit += 1
		i += 4
	return float(hit) / float(n)

func _collect(d: String) -> Array[String]:
	var out: Array[String] = []
	var da := DirAccess.open(d)
	if da == null:
		return out
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		if not da.current_is_dir():
			var low := n.to_lower()
			if low.ends_with(".png") or low.ends_with(".jpg"):
				out.append(d.path_join(n))
		n = da.get_next()
	da.list_dir_end()
	return out
