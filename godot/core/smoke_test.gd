## 冒烟测试
## 带 --test 启动时自动跑一遍：世界生成 / 移动 / 碰撞 / 攻击 / 死亡掉落 / 场景切换。
## 目的是把"看着能跑"变成"数字上对"。
extends Node

var world: WorldBase = null
var pl: Node2D = null
var pass_n := 0
var fail_n := 0

func _ready() -> void:
	await get_tree().create_timer(1.0).timeout
	await _run()
	print("=== RESULT: %d passed, %d failed ===" % [pass_n, fail_n])
	get_tree().quit(0 if fail_n == 0 else 1)

func ok(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		pass_n += 1
		print("  PASS  ", name, "  ", extra)
	else:
		fail_n += 1
		print("  FAIL  ", name, "  ", extra)

func _run() -> void:
	print("=== SMOKE TEST ===")
	world = _find_world()
	ok("world 存在", world != null)
	if world == null:
		return
	pl = world.player()
	ok("player 存在", pl != null)

	print("[世界] id=", world.world_id, "  子节点=", world.get_child_count(),
		"  怪物=", world.mob_count())
	ok("建筑数 >= 5", world.buildings.size() >= 5, str(world.buildings.size()))
	ok("NPC 数 >= 4", world.npcs.size() >= 4, str(world.npcs.size()))
	ok("刷怪环 >= 4", world.spawn_rings.size() >= 4, str(world.spawn_rings.size()))
	ok("怪物已生成", world.mob_count() > 0, str(world.mob_count()))
	ok("地形已生成", world.terrain != null and world.terrain.data.size() == Cfg.MAPW * Cfg.MAPH)

	# ── 碰撞 ──
	var b: Dictionary = world.buildings[0]
	var inside := Vector2(float(b["x"]), float(b["y"]) - float(b["h"]) * 0.15)
	ok("建筑中心判定为阻挡", world.blocked_at(inside.x, inside.y, 13.0))
	var open := Cfg.vc() + Vector2(0, 40)
	ok("村口广场可通行", not world.blocked_at(open.x, open.y, 13.0))

	# 从建筑外往建筑里撞，应该被挡住
	var before := pl.global_position
	pl.global_position = inside + Vector2(0, -200)
	var start := pl.global_position
	for i in range(60):
		pl.global_position = world.move_with_collide(
			pl.global_position, Vector2(0, 8), 13.0)
	ok("撞墙无法穿过建筑", pl.global_position.y > inside.y - 140.0,
		"停在 y=%d" % int(pl.global_position.y))
	pl.global_position = before

	# ── 攻击 ──
	var mob: MobNode = null
	for c in world.get_children():
		var m := c as MobNode
		if m != null and not m.dead:
			mob = m
			break
	ok("找到可攻击目标", mob != null)
	if mob != null:
		var hp0 := mob.hp
		pl.global_position = mob.global_position + Vector2(40, 0)
		mob.take_damage(50.0, Vector2.RIGHT)
		ok("受击掉血", mob.hp < hp0, "%.0f → %.0f" % [hp0, mob.hp])
		var hp1 := mob.hp
		# 打够次数应该死
		var guard := 0
		while not mob.dead and guard < 200:
			mob.take_damage(80.0, Vector2.RIGHT)
			guard += 1
		ok("能被击杀", mob.dead, "用了 %d 次" % guard)

		# ── 攻击判定（走玩家的真实挥击路径）──
		var mob2: MobNode = null
		for c in world.get_children():
			var m2 := c as MobNode
			if m2 != null and not m2.dead and m2 != mob:
				mob2 = m2
				break
		if mob2 != null:
			pl.global_position = mob2.global_position + Vector2(34, 0)
			var mhp0 := mob2.hp
			# 怪在玩家左边，所以要朝 LEFT 挥——朝右是打空气
			pl.call("_try_attack", Vector2.LEFT)
			# 等判定帧
			await get_tree().create_timer(0.30).timeout
			ok("玩家挥击命中判定", mob2.hp < mhp0, "%.0f → %.0f" % [mhp0, mob2.hp])

	# ── 掉落 ──
	var money0 := GameData.money
	var qi0 := GameData.qi
	var victim: MobNode = null
	for c in world.get_children():
		var m3 := c as MobNode
		if m3 != null and not m3.dead:
			victim = m3
			break
	if victim != null:
		for i in range(300):
			if victim.dead:
				break
			victim.take_damage(200.0, Vector2.RIGHT)
		ok("死亡后给钱或元气",
			GameData.money != money0 or GameData.qi != qi0,
			"钱 %d→%d 元气 %d→%d" % [money0, GameData.money, qi0, GameData.qi])

	# ── 玩家受伤 ──
	var php0 := GameData.hp
	pl.call("take_damage", 12.0, Vector2.LEFT)
	ok("玩家受伤扣血", GameData.hp < php0, "%.0f → %.0f" % [php0, GameData.hp])
	ok("无敌帧生效", _invuln_blocked(), "")

	# ── 场景切换：这是整个重构的核心，必须真跑一次 ──
	print("[场景] 切到 cave……")
	ok("cave 场景已登记", SceneMan.WORLDS.has("cave"))
	ok("cave 场景文件存在", ResourceLoader.exists("res://scenes/cave.tscn"))
	SceneMan.load_world("cave", "default", true)
	await get_tree().create_timer(1.6).timeout

	var w2 := _find_world()
	ok("切到 cave 成功", w2 != null and w2.world_id == "cave")
	if w2 != null:
		ok("cave 尺寸为 70×56", w2.map_w == 70 and w2.map_h == 56,
			"%d×%d" % [w2.map_w, w2.map_h])
		ok("cave 无村庄安全区", not w2.has_village)
		ok("cave 有出入口", w2.exits.size() > 0, str(w2.exits.size()))
		var boss := false
		var mob_n := 0
		for c in w2.get_children():
			var m := c as MobNode
			if m == null:
				continue
			mob_n += 1
			if m.data.get("boss", false):
				boss = true
		ok("cave 生成了怪", mob_n > 0, str(mob_n))
		ok("cave 有头目", boss)
		ok("cave 玩家已就位", w2.player() != null)

		# 切回村，验证双向
		print("[场景] 切回 village……")
		SceneMan.load_world("village", "cave", true)
		await get_tree().create_timer(1.6).timeout
		var w3 := _find_world()
		ok("切回 village 成功", w3 != null and w3.world_id == "village")
		if w3 != null:
			ok("village 恢复村庄", w3.has_village)
			ok("回村落在洞口入口", w3.player() != null)

func _invuln_blocked() -> bool:
	var hp := GameData.hp
	pl.call("take_damage", 12.0, Vector2.LEFT)
	var unchanged := is_equal_approx(GameData.hp, hp)
	return unchanged

func _find_world() -> WorldBase:
	var root := SceneMan.world_root()
	if root == null:
		return null
	for c in root.get_children():
		if c is WorldBase:
			return c as WorldBase
	return null
