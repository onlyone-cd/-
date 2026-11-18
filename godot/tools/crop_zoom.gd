## 临时工具：把截图里的人物区域裁出来放大 3 倍，肉眼看细节
extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := "res://_h4.png"
	var dst := "res://_h4_zoom.png"
	for a in args:
		var s := String(a)
		if s.begins_with("--src="):
			src = s.substr(6)
		if s.begins_with("--dst="):
			dst = s.substr(6)
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	if img == null:
		print("LOAD_FAIL ", src)
		quit()
		return
	var w := 220
	var h := 230
	var x := (img.get_width() - w) / 2 - 20
	var y := (img.get_height() - h) / 2 - 40
	var r := img.get_region(Rect2i(x, y, w, h))
	r.resize(w * 3, h * 3, Image.INTERPOLATE_NEAREST)
	r.save_png(ProjectSettings.globalize_path(dst))
	print("CROP_OK ", dst)
	quit()
