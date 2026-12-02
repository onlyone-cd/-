extends SceneTree


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var service = load("res://c1_reward_probe.gd").new()
	service.workshop = config.workshop
	service.workshop.inventory_slots = 2
	service.growth_config = config.growth
	var actor := "test_a"
	var growth: Dictionary = service.growth_state(actor)
	var book: String = config.growth.book_id
	var wanted: String = config.growth.books.compose_only_sample
	var fragments: String = config.growth.books.fragment_id
	var material: String = config.rules.death.item_id
	var cost := int(config.growth.books.compose_cost)
	service.inventories[actor] = {book: 1, material: 1}
	var ok := verify(craft(service, actor, "1", "recycle", book).get("code") == "book_keep_first_copy", "保留唯一未学书")
	service.inventories[actor][book] = 2
	ok = verify(craft(service, actor, "2", "recycle", book).get("code") == "inventory_full"
		and service.inventories[actor][book] == 2, "分解满包原样保留") and ok
	ok = verify(craft(service, actor, "3", "recycle", config.growth.bow.intro_id).get("code") == "invalid_book_craft", "入门书不分解") and ok
	service.inventories[actor] = {book: 1, material: 1}
	growth.learned[config.growth.skill_id] = 1
	growth.level = 1
	var recycled := craft(service, actor, "4", "recycle", book)
	ok = verify(recycled.get("output_id") == fragments and not service.inventories[actor].has(book)
		and service.inventories[actor][fragments] == config.growth.books.recycle_yield, "分解释放原书格") and ok
	ok = verify(craft(service, actor, "4", "recycle", book) == recycled and
		craft(service, actor, "4", "compose", wanted).get("code") == "command_conflict", "分解重试与请求冲突") and ok
	ok = verify(craft(service, actor, "5", "compose", wanted).get("code") == "book_fragments_required", "碎片不足") and ok
	service.inventories[actor][fragments] = cost + 1
	ok = verify(craft(service, actor, "6", "compose", wanted).get("code") == "inventory_full"
		and service.inventories[actor][fragments] == cost + 1, "合成满包原样保留") and ok
	service.inventories[actor][fragments] = cost
	var composed := craft(service, actor, "7", "compose", wanted)
	ok = verify(composed.get("output_id") == wanted and service.inventories[actor].get(wanted) == 1
		and not service.inventories[actor].has(fragments) and growth.level == 1 and growth.learned.size() == 1,
		"合成指定阶书且成长不变") and ok
	var gated: Dictionary = service.learn_skill(actor, {"command_id": "8", "skill_id": config.growth.bow.skill_id, "rank": 4})
	ok = verify(gated.get("code") == "skill_previous_rank" and service.inventories[actor].get(wanted) == 1, "合成品仍需符合学习条件") and ok
	var state: Dictionary = service.save_state()
	state.merge({"positions": {}, "combat_sequence": 0, "remaining_normal_wave": 0, "workshop_open": true})
	var store = load("res://c3_asset_store.gd").new()
	var save_path := ProjectSettings.globalize_path("user://book_fixture_%d.json" % OS.get_process_id())
	store.path = save_path
	ok = verify(store.commit(state), "保存资产") and ok
	var reopened = load("res://c3_asset_store.gd").new()
	reopened.path = save_path
	var saved: Dictionary = reopened.load_state()
	if saved.ok and not saved.state.is_empty():
		service.restore_state(saved.state)
		var replay := craft(service, actor, "7", "compose", wanted)
		ok = verify(replay.get("output_id") == wanted and service.inventories[actor].get(wanted) == 1
			and not service.inventories[actor].has(fragments), "重启保留原回执与库存") and ok
	else:
		ok = verify(false, "加载回执存档")
	DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(save_path + ".backup")
	print("SKILL BOOK CRAFT RULES ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func craft(service, actor: String, id: String, action: String, item: String) -> Dictionary:
	return service.book_craft(actor, {"command_id": id, "action": action, "item_id": item})


func verify(condition: bool, label: String) -> bool:
	if not condition:
		push_error(label)
	return condition
