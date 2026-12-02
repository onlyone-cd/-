extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func attempt(service, actor: String, id: String, rank := 1) -> Dictionary:
	return service.learn_skill(actor, {"command_id": id, "skill_id": "S_0001", "rank": rank})

func check(condition: bool, label: String) -> bool:
	if not condition:
		push_error(label)
	return condition

func run() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var script := load("res://c1_reward_probe.gd")
	var service = script.new()
	service.rules = config.rules
	service.workshop = config.workshop
	service.growth_config = config.growth
	service.growth_config.erase("bow")
	service.growth_config.erase("intro_id")
	service.growth_config.erase("trial")
	service.growth_config.erase("books")
	var actor := "test_a"
	var book: String = config.growth.book_id
	var ok := true
	ok = check(attempt(service, actor, "1", 2).get("code") == "invalid_skill", "wrong rank") and ok
	service.inventories[actor] = {book: 1}
	ok = check(attempt(service, actor, "2").get("code") == "skill_mastery_required", "book only") and ok
	service.inventories[actor].erase(book)
	for i in range(int(config.growth.mastery_required) - 1):
		service.apply_combat_event({"type": "hit", "instance": "1", "actor": actor})
	ok = check(attempt(service, actor, "8").get("code") == "skill_mastery_required", "九点未达标") and ok
	service.apply_combat_event({"type": "hit", "instance": "1", "actor": actor})
	ok = check(service.growth_state(actor).mastery[config.growth.weapon_id] == 10, "第十次有效命中") and ok
	ok = check(attempt(service, actor, "3").get("code") == "skill_book_required", "mastery only") and ok
	var death := {"type": "death", "instance": "1", "source_pool": config.growth.source_pool}
	var drops: Array = service.apply_combat_event(death)
	ok = check(drops.size() == 2 and drops[1].notice.item_id == book and service.apply_combat_event(death).is_empty(), "book and material") and ok
	ok = check(service.pickup("test_b", "4", drops[1].notice.reward_id).get("code") == "reward_unavailable", "wrong owner") and ok
	service.pickup(actor, "5", drops[1].notice.reward_id)
	var learned := attempt(service, actor, "6")
	ok = check(learned.get("level") == 1 and service.stats_for(actor).attack == 44 and not service.inventories[actor].has(book), "learn and spend book") and ok
	ok = check(attempt(service, actor, "6") == learned and attempt(service, actor, "7").get("code") == "skill_already_learned", "idempotent") and ok
	var state: Dictionary = service.save_state()
	state.merge({"positions": {}, "combat_sequence": 1, "workshop_open": false, "remaining_normal_wave": 1})
	var store_script := load("res://c3_asset_store.gd")
	var store = store_script.new()
	store.path = ProjectSettings.globalize_path("user://growth_fixture_%d.json" % OS.get_process_id())
	ok = check(store.commit(state), "commit") and ok
	var reopened = store_script.new()
	reopened.path = store.path
	var saved: Dictionary = reopened.load_state()
	var restored = script.new()
	restored.workshop = config.workshop
	restored.growth_config = config.growth
	restored.restore_state(saved.state)
	var replay := attempt(restored, actor, "6")
	var restored_skill: Dictionary = restored.growth_state(actor)
	ok = check(saved.ok and restored.stats_for(actor).attack == 44 and restored_skill.learned.get("S_0001") == 1
		and int(restored_skill.common_xp) == int(config.growth.common_xp_per_kill)
		and replay.get("type") == learned.type and replay.get("command_id") == learned.command_id
		and replay.get("skill_id") == learned.skill_id and replay.get("rank") == learned.rank
		and replay.get("level") == learned.level, "restart and replay") and ok
	DirAccess.remove_absolute(store.path)
	DirAccess.remove_absolute(store.path + ".backup")
	print("GROWTH RULES ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

