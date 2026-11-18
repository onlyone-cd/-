## 临时工具：生成一张假角色图，用来验证「塞图即生效」这条管线通不通。
## 验证完就删，正式美术由外部 AI 出图替换。
extends SceneTree

func _init() -> void:
	var W := 512
	var H := 768
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var robe := Color8(63, 90, 104)
	var skin := Color8(214, 180, 148)
	var red := Color8(180, 70, 47)
	var dark := Color8(30, 40, 44)

	_circle(img, 256, 150, 76, skin)
	_circle(img, 256, 96, 34, dark)
	for y in range(216, 640):
		var t := float(y - 216) / 424.0
		var half := int(lerpf(62.0, 96.0, t))
		for x in range(256 - half, 256 + half):
			img.set_pixel(x, y, robe)
	for y in range(430, 470):
		for x in range(256 - 70, 256 + 70):
			img.set_pixel(x, y, red)
	for y in range(640, 756):
		for x in range(256 - 56, 256 - 12):
			img.set_pixel(x, y, dark)
		for x in range(256 + 12, 256 + 56):
			img.set_pixel(x, y, dark)
	# 朝右的刀，用来确认朝向没镜像反
	for i in range(160):
		_circle(img, 256 + 70 + i, 300 - int(i * 0.35), 5, Color8(200, 210, 215))

	img.save_png("res://assets/units/player.png")
	print("SPRITE_OK ", img.get_width(), "x", img.get_height())
	quit()

func _circle(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for y in range(cy - r, cy + r):
		for x in range(cx - r, cx + r):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var dx := x - cx
			var dy := y - cy
			if dx * dx + dy * dy <= r * r:
				img.set_pixel(x, y, c)
