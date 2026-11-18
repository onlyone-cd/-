## 临时诊断：相机状态
extends Node

func _ready() -> void:
	await get_tree().create_timer(2.6).timeout
	var pl := get_tree().get_first_node_in_group("player")
	if pl == null:
		print("[d2] 无 player"); get_tree().quit(); return
	var cam = pl.get("cam")
	print("[d2] player world=", pl.global_position)
	print("[d2] cam pos(局部)=", cam.position, " global=", cam.global_position)
	print("[d2] cam screen_center=", cam.get_screen_center_position())
	print("[d2] cam limit=", cam.limit_left, ",", cam.limit_top, " ~ ",
		cam.limit_right, ",", cam.limit_bottom)
	print("[d2] cam smoothing=", cam.position_smoothing_enabled,
		" speed=", cam.position_smoothing_speed, " enabled=", cam.enabled,
		" current=", cam.is_current())
	print("[d2] viewport offset=", get_viewport().canvas_transform.origin,
		" scale=", get_viewport().canvas_transform.get_scale())
	get_tree().quit()
