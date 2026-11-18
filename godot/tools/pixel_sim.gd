## 调试工具：把一张截图降采样再放大，模拟"如果这套美术是像素风"的观感。
## 用法：godot --headless --path godot --script res://tools/pixel_sim.gd -- --src=res://_in.png --dst=res://_out.png --k=4
extends SceneTree

func _init() -> void:
	var src := "res://_in.png"
	var dst := "res://_out.png"
	var k := 4
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--src="):
			src = s.substr(6)
		elif s.begins_with("--dst="):
			dst = s.substr(6)
		elif s.begins_with("--k="):
			k = int(s.substr(4))
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	if img == null:
		print("FAIL 读不到 ", src)
		quit(1)
		return
	var w := img.get_width()
	var h := img.get_height()
	if k <= 1:
		# 只放大：把一张小图按最近邻撑到 4 倍，用于看清像素颗粒
		var up := 4
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("--up="):
				up = int(String(a).substr(5))
		img.resize(w * up, h * up, Image.INTERPOLATE_NEAREST)
		img.save_png(ProjectSettings.globalize_path(dst))
		print("PIXEL_UP ", w, "x", h, " -> ", w * up, "x", h * up, " saved ", dst)
		quit()
		return
	var sw: int = maxi(1, w / k)
	var sh: int = maxi(1, h / k)
	# 先三次方盒平均降采样（相当于真实像素化的取样），再用最近邻放大，保持硬边
	img.resize(sw, sh, Image.INTERPOLATE_LANCZOS)
	img.resize(w, h, Image.INTERPOLATE_NEAREST)
	img.save_png(ProjectSettings.globalize_path(dst))
	print("PIXEL_SIM ", sw, "x", sh, " -> ", w, "x", h, " saved ", dst)
	quit()
