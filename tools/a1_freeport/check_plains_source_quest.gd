extends SceneTree

const REWARD = preload("res://c1_reward_probe.gd")
const STORE = preload("res://c3_asset_store.gd")


func _initialize() -> void:
	var battle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var service := REWARD.new()
	service.source_quest = battle.plains_source_quest
	service.workshop = assets.workshop.duplicate()
	service.growth_config = assets.growth
	var quest_id: String = service.source_quest.quest_id
	var gland: String = service.source_quest.item_id
	var actor := "test_a"
	service.growth_state(actor).level = 6
	var request := {"quest_id": quest_id, "action": "accept", "command_id": "1"}
	var ok: bool = service.source_quest_action(actor, request, true).get("code") == "quest_level_required"
	ok = ok and service.issue_source_quest_item(actor, 0.0).is_empty()
	service.growth_state(actor).level = 7
	request.command_id = "2"
	ok = ok and service.source_quest_action(actor, request, false).get("code") == "quest_out_of_range"
	request.command_id = "3"
	ok = ok and service.source_quest_action(actor, request, true).get("state") == "active"
	ok = ok and service.issue_source_quest_item(actor, 90.01).is_empty()
	for i in range(4):
		var issued := service.issue_source_quest_item(actor, 90.0)
		ok = ok and not issued.is_empty()
		if not issued.is_empty():
			ok = ok and service.pickup(actor, str(10 + i), issued.notice.reward_id).get("quantity") == 1
	ok = ok and service.issue_source_quest_item(actor, 0.0).is_empty()
	ok = ok and service.inventories[actor][gland] == 4
	request = {"quest_id": quest_id, "action": "deliver", "command_id": "30"}
	service.workshop.inventory_slots = 2
	ok = ok and service.source_quest_action(actor, request, true).get("code") == "inventory_full"
	ok = ok and service.inventories[actor][gland] == 4 and service.gold.is_empty()
	service.workshop.inventory_slots = 6
	request.command_id = "31"
	var delivered := service.source_quest_action(actor, request, true)
	ok = ok and delivered.get("state") == "completed" and delivered.gold == assets.workshop.start_gold + 972
	ok = ok and same_items(service.inventories[actor], service.source_quest.items)
	ok = ok and service.source_quest_action(actor, request, true) == delivered
	request.command_id = "32"
	ok = ok and service.source_quest_action(actor, request, true).gold == delivered.gold
	ok = ok and service.growth_state(actor).level == 7 and service.growth_state(actor).get("common_xp", 0) == 0
	var state := service.save_state()
	state.merge({"workshop_open": false, "positions": {}, "combat_sequence": 0, "remaining_normal_wave": 0})
	var store := STORE.new()
	store.path = OS.get_environment("YUANLIE_SOURCE_QUEST_TEST_SAVE")
	ok = ok and not store.path.is_empty() and store.commit(state)
	var reload := STORE.new()
	reload.path = store.path
	var restored := reload.load_state()
	var recovered := REWARD.new()
	recovered.workshop = service.workshop
	recovered.source_quest = service.source_quest
	recovered.growth_config = assets.growth
	if not restored.state.is_empty():
		recovered.restore_state(restored.state)
	ok = ok and recovered.source_quest_state(actor) == "completed"
	ok = ok and same_items(recovered.inventories.get(actor, {}), service.source_quest.items)
	ok = ok and recovered.gold.get(actor) == delivered.get("gold")
	print("PLAINS SOURCE QUEST ", "PASS" if ok else "FAIL", " level=7 glands=4 reward_gold=972")
	quit(0 if ok else 1)


func same_items(actual: Dictionary, expected: Dictionary) -> bool:
	return actual.size() == expected.size() and expected.keys().all(
		func(item): return int(actual.get(item, 0)) == int(expected[item]))
