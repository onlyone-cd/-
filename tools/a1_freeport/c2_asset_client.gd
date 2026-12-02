extends SceneTree

var port: int
var digest: String
var passed := true


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	port = int(args[0])
	digest = args[1]
	if args.size() > 4:
		await verify_saved_roles(args)
		print("C3 CLIENT PASS" if passed else "C3 CLIENT FAIL")
		quit(0 if passed else 1)
		return
	var a := await connect_role(args[2], "test_a")
	var b := await connect_role(args[3], "test_b")
	var invalid := await connect_role("invalid", "")
	if a.peer == null or b.peer == null or invalid.peer == null:
		quit(1)
		return
	var first: Dictionary = a.rewards[0]
	var second: Dictionary = a.rewards[1]
	var b_first: Dictionary = b.rewards[0]
	# 两个连接先发请求，再读取响应，覆盖争用同一奖励的情况。
	claim(a.peer, "7000", first.reward_id)
	claim(b.peer, "7000", first.reward_id)
	check((await read(b.peer, "S2C_Error")).get("code") == "reward_unavailable", "跨角色争领被拒")
	check((await read(a.peer, "S2C_Error")).get("code") == "inventory_full", "满包保留奖励")
	claim(a.peer, "7000", second.reward_id)
	check((await read(a.peer, "S2C_Error")).get("code") == "command_conflict", "满包命令仍绑定原奖励")
	claim(a.peer, "7002", "18446744073709551616")
	check((await read(a.peer, "S2C_Error")).get("code") == "invalid_pickup", "超范围奖励 ID 被拒")
	send(a.peer, {"type": "C2_TestFreeSlot"})
	check((await read(a.peer, "C2_TestSlotFreed")).get("removed") == true, "释放一格")
	claim(a.peer, "7000", first.reward_id)
	var receipt := await read(a.peer, "S2C_AssetGranted")
	check(receipt.get("inventory_total") == first.quantity, "同命令重试成功")
	claim(a.peer, "7003", second.reward_id)
	var stacked := await read(a.peer, "S2C_AssetGranted")
	check(stacked.get("inventory_total") == first.quantity + second.quantity, "满包已有材料堆叠")
	claim(a.peer, "7000", first.reward_id)
	check(await read(a.peer, "S2C_AssetGranted") == receipt, "回放返回原结算时数量")
	claim(b.peer, "7001", b_first.reward_id)
	var dropped := await read(b.peer, "S2C_AssetGranted", true)
	check(dropped.is_empty() and b.peer.get_close_code() == 1011, "提交后回执前断线")
	# 等服务端处理关闭和名单变化，再恢复同一角色。
	check((await read(a.peer, "S2C_Roster", false, ["test_a"])).get("players") == ["test_a"], "关闭后名单移除")
	var resumed := await connect_role(args[3], "test_b", 1)
	if resumed.peer == null:
		quit(1)
		return
	check(resumed.rewards[0].reward_id == b.rewards[1].reward_id, "重连重新通知未领的奖励")
	claim(resumed.peer, "7001", b_first.reward_id)
	var recovered := await read(resumed.peer, "S2C_AssetGranted")
	check(recovered.get("reward_id") == b_first.reward_id and recovered.get("inventory_total") == b_first.quantity, "同角色恢复原回执")
	claim(resumed.peer, "7004", b_first.reward_id)
	recovered.command_id = "7004"
	check(await read(resumed.peer, "S2C_AssetGranted") == recovered, "换命令重领仍无额外发放")
	var b_second: Dictionary = resumed.rewards[0]
	claim(resumed.peer, "7005", b_second.reward_id)
	var uncommitted := await read(resumed.peer, "S2C_AssetGranted", true)
	check(uncommitted.is_empty() and resumed.peer.get_close_code() == 1011, "提交前断线")
	check((await read(a.peer, "S2C_Roster", false, ["test_a"])).get("players") == ["test_a"], "再次断开后名单移除")
	var restored := await connect_role(args[3], "test_b", 1)
	if restored.peer == null:
		quit(1)
		return
	check(restored.rewards[0] == b_second, "未提交的奖励可重新领取")
	claim(restored.peer, "7005", b_second.reward_id)
	var newly_granted := await read(restored.peer, "S2C_AssetGranted")
	check(newly_granted.get("inventory_total") == b_first.quantity + b_second.quantity, "重试完成首次提交")
	claim(restored.peer, "7005", b_second.reward_id)
	check(await read(restored.peer, "S2C_AssetGranted") == newly_granted, "首次提交之后仍可原样重放")
	verify_craft_failures()
	print("C2 ASSETS PASS" if passed else "C2 ASSETS FAIL")
	quit(0 if passed else 1)


func verify_craft_failures() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var service = load("res://c1_reward_probe.gd").new()
	service.workshop = config.workshop
	var recipe: Dictionary = config.workshop.recipe
	var actor := "craft_fixture"
	var request := {"npc_id": recipe.npc_id, "recipe_id": recipe.recipe_id, "recipe_version": recipe.recipe_version}
	service.gold[actor] = recipe.cost_gold
	var cases := ["insufficient_materials", "insufficient_gold", "inventory_full"]
	for index in range(cases.size()):
		var inventory: Dictionary = {} if index == 0 else recipe.materials.duplicate()
		service.inventories[actor] = inventory
		service.gold[actor] = int(recipe.cost_gold) - 1 if index == 1 else int(recipe.cost_gold)
		var owned := {}
		if index == 2:
			for slot in range(int(config.workshop.inventory_slots) - inventory.size()):
				owned[str(100001 + slot)] = {"item_id": recipe.item_id, "slot": recipe.slot}
			# 多保留两类材料的各一件，扣减后仍占用两格且无成品空位。
			for item_id: String in inventory:
				inventory[item_id] += 1
		service.equipment[actor] = owned
		var balance: int = service.gold[actor]
		var snapshot := inventory.duplicate()
		var starting_equipment := owned.duplicate(true)
		request.command_id = str(index + 1)
		var result: Dictionary = service.craft(actor, request, true)
		check(result.get("code") == cases[index] and service.craft(actor, request, true) == result,
			"制作失败可重放：" + cases[index])
		check(service.inventories[actor] == snapshot and service.gold[actor] == balance \
			and service.equipment[actor] == starting_equipment and service.equipment_sequence == 0,
			"制作失败不改变资产：" + cases[index])
	print("C2 CRAFT FAILURE CHECK: materials, gold, capacity")


func verify_saved_roles(args: PackedStringArray) -> void:
	for index in range(2):
		var actor := "test_a" if index == 0 else "test_b"
		var resumed := await connect_role(args[index + 2], actor, 1)
		if resumed.peer == null:
			check(false, "存档角色缺失：" + actor)
			return
		var peer: WebSocketPeer = resumed.peer
		# 旧存档没有位置，默认出生点有离地偏移。等角色胶囊落地后再做快照对照。
		for _frame in range(12):
			await physics_frame
		send(peer, {"type": "C2S_AssetQuery"})
		var before := await read(peer, "S2C_AssetSnapshot")
		var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
		var recipe: Dictionary = config.workshop.recipe
		var craft := {"type": "C2S_Craft", "command_id": "9000", "npc_id": recipe.npc_id,
			"recipe_id": recipe.recipe_id, "recipe_version": recipe.recipe_version}
		send(peer, craft)
		var replay_craft := await read(peer, "S2C_CraftResult")
		send(peer, {"type": "C2S_QuestAction", "command_id": "9105", "quest_id": config.workshop.tutorial.quest_id, "action": "deliver"})
		var replay_quest := await read(peer, "S2C_QuestResult")
		send(peer, {"type": "C2S_AssetQuery"})
		var after := await read(peer, "S2C_AssetSnapshot")
		var before_assets := before.duplicate()
		var after_assets := after.duplicate()
		before_assets.erase("position_cm")
		after_assets.erase("position_cm")
		check(before_assets == after_assets and resumed.rewards == after.get("pending_rewards"), "重放不改变资产：" + actor)
		print("C3_CLIENT_STATE ", JSON.stringify({"actor": actor, "snapshot": after, "craft": replay_craft, "quest": replay_quest}))
		peer.close()
		var deadline := Time.get_ticks_msec() + 1000
		while peer.get_ready_state() != WebSocketPeer.STATE_CLOSED and Time.get_ticks_msec() < deadline:
			peer.poll()
			await process_frame


func connect_role(key: String, actor: String, expected_count := 2) -> Dictionary:
	var peer := WebSocketPeer.new()
	if peer.connect_to_url("ws://127.0.0.1:%d" % port) != OK:
		return {"peer": null}
	var deadline := Time.get_ticks_msec() + 5000
	while peer.get_ready_state() == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() < deadline:
		peer.poll()
		await process_frame
	send(peer, {"type": "C2S_Hello", "version": "1.0", "collision_sha256": digest, "resume_key": key})
	if actor.is_empty():
		check((await read(peer, "S2C_Error")).get("code") == "invalid_resume_key", "非法重连凭证被拒")
		return {"peer": peer}
	var welcome := await read(peer, "S2C_Welcome")
	if welcome.get("id") != actor:
		check(false, "恢复角色不符：" + actor)
		return {"peer": null}
	var rewards: Array[Dictionary] = []
	for _index in range(expected_count):
		var notice := await read(peer, "S2C_RewardAvailable")
		if notice.is_empty():
			return {"peer": null}
		rewards.append(notice)
	return {"peer": peer, "rewards": rewards}


func read(peer: WebSocketPeer, type: String, allow_close := false, roster: Array = []) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		peer.poll()
		while peer.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if message.type == type and (roster.is_empty() or message.players == roster):
				return message
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			if not allow_close:
				check(false, "等待时连接关闭：" + type)
			return {}
		await process_frame
	check(false, "响应超时：" + type)
	return {}


func claim(peer: WebSocketPeer, command_id: String, reward_id: String) -> void:
	send(peer, {"type": "C2S_Pickup", "command_id": command_id, "reward_id": reward_id})


func send(peer: WebSocketPeer, message: Dictionary) -> void:
	check(peer.send_text(JSON.stringify(message)) == OK, "消息发送：" + message.type)


func check(ok: bool, context: String) -> void:
	if not ok:
		passed = false
		push_error(context)
