## 临时诊断：碰撞抽样 + 界面状态
extends Node

func _ready() -> void:
	await get_tree().create_timer(0.8).timeout
	var pl := get_tree().get_first_node_in_group("player")
	if pl == null:
		print("[diag] 没有 player"); get_tree().quit(); return
	var w := pl.get_parent()

	# ① 抽 15 个道具，看中心点是否被判定为阻挡
	var kinds := ["tree", "bamboo", "rock", "stele", "lantern"]
	for k in kinds:
		var n := 0
		var hit := 0
		for p in w.props_data:
			if String(p.get("kind", "")) != k:
				continue
			n += 1
			if n > 6:
				break
			if w.blocked_at(float(p["x"]), float(p["y"]), 13.0):
				hit += 1
		print("[diag] %s 抽样6个，中心被挡 %d 个" % [k, hit])

	# ② 站在树心能不能走进去
	var tree = null
	for p in w.props_data:
		if String(p.get("kind", "")) == "tree":
			tree = p
			break
	if tree != null:
		var from := Vector2(float(tree["x"]), float(tree["y"]) - 60.0)
		var to := Vector2(float(tree["x"]), float(tree["y"]))
		var out: Vector2 = from
		for i in range(40):
			out = w.move_with_collide(out, (to - out).normalized() * 3.0, 13.0)
		print("[diag] 朝树心走 40 步: 起点 %s → 停在 %s，距树心 %.0f" % [
			from, out, out.distance_to(to)])

	# ③ 背包
	print("[diag] 背包格数=", GameData.bag.size(),
		" 丹=", GameData.bag_count("pill_hp"),
		" 散=", GameData.bag_count("pill_qi"))
	var hud := get_tree().get_first_node_in_group("hud")
	print("[diag] hud bag_open=", hud.get("bag_open"), " mouse_filter=", hud.mouse_filter)

	# ④ 技能冷却读出
	print("[diag] heavy_cd=", pl.get("heavy_cd"), " dodge_cd=", pl.get("dodge_cd"),
		" meditate=", pl.get("meditate_t"))

	# ⑤ 掉落抽样：杀 30 只，看背包变化
	var before := GameData.bag_count("hide") + GameData.bag_count("stone") \
		+ GameData.bag_count("bamboo") + GameData.bag_count("pill_hp")
	var killed := 0
	for c in w.get_children():
		if c is MobNode and not c.dead and killed < 30:
			c.hp = 1.0
			c.take_damage(999.0, Vector2.RIGHT)
			killed += 1
	var after := GameData.bag_count("hide") + GameData.bag_count("stone") \
		+ GameData.bag_count("bamboo") + GameData.bag_count("pill_hp")
	print("[diag] 杀 %d 只，兜里物品 %d → %d" % [killed, before, after])
	get_tree().quit()
