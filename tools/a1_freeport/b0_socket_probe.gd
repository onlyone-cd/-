extends Node

# B0 本机样板协议。正式坐标和网络字段以确认后的技术契约为准。
const VERSION := "1.0"
const REED_HUNT = preload("res://reed_hunt.gd")
const MONSTER_INTEREST = preload("res://monster_interest.gd")
const PLAINS_ENTRY = preload("res://plains_entry.gd")
const PING_MS := 5000
const TIMEOUT_MS := 15000
const OBSTACLE_SIZE := Vector3(3.8, 3.0, 0.8)
const OBSTACLE_FORWARD := 3.8
var listener: TCPServer
var socket: WebSocketPeer
var peers := {}
var digest: String
var terrain: Dictionary
var hello: Dictionary
var expected_error: String
var identity: String
var last_reply: int
var last_ping: int
var roster_ok := false
var pong_ok := false
var movement_mode := false
var step_height: float
var simulation_tick := 0
var crossed_gate := false
var last_move_sent := 0
var stream: Node3D
var returned_once := false
var shot_requested := false
var monster := {}
var pair_shot_saved := false
var combat
var guard_impact: Callable
var guard_service: RefCounted
var massive_strike: RefCounted
var defender_combo_ranks := {}
var source_spell_ranks := {}
var source_area_spell_ranks := {}
var guard_recovery: RefCounted
var combat_mode := false
var combat_target: String
var combat_intents := {}
var regional_hunters := {}
var source_monster_stats := false
var source_monster_engaged := false
var source_monster_downed := {}
var copper_sites := {}
var gather_site_titles := {}
var isolated_trials := {}
var material_vendor := Vector3.INF
var outfit_smiths := {}
var craft_stages := {}
var weapon_smith := Vector3.INF
var regional_respawns := []
var combat_events := []
var world_combat := false
var combat_volumes: Node3D
var combat_origin: Vector3
var combat_ready_sent := false
var ai_mode := false
var monster_ai
var monster_walker: CharacterBody3D
var ai_player_hp: int
var retreat := false
var ai_events := []
var encounter_mode := false
var counter_open := false
var encounter_hitters := {}
var live_combat := false
var live_hit := false
var flee := false
var live_events := []
var normal_combat := false
var online_respawn := false
var normal_can_attack := false
var observed_respawn := false
var respawn_check := {}
var obstacle_mode := false
var obstacle_validated := false
var obstacle_clearance := {"chase": 0, "return": 0}
var reward_mode := false
var reward_service
var reward_notice := {}
var reward_results: Array[Dictionary] = []
var reward_combat_done := false
var craft_mode := false
var remaining_normal_wave := 0
var workshop_open := false
var workshop_ids := {}
var workshop_route: Array[Vector2] = []
var workshop_waypoint := 0
var workshop_queried := false
var workshop_receipts := {}
var workshop_craft_messages: Array[Dictionary] = []
var tutorial_mode := false
var tutorial_id := ""
var tutorial_started := false
var tutorial_base_stats := {}
var c2_mode := false
var c2_roles := {}
var c2_reply_dropped := false
var c2_request_dropped := false
var c3_store
var c3_positions := {}
var d1_mode := false
var playable_mode := false
var sword_attacks: Dictionary
var bow_trial: Dictionary
var bow_trial_stamina := {}
const BOW_TRIAL_STAMINA := 60
var sword_ready_tick: Dictionary
var sword_chain: Dictionary
const SWORD_BUFFER_SECONDS := 0.5
const SWORD_COMBO_NEXT := {"101001": "101002", "101002": "101003", "101003": "101004", "101004": "101005"}
var skill_ready_tick := {}
var bow_source := {}
var armor_source := {}
# 暂借同武器附带技的已验证瞄准与收招时长，等待原普攻男女资源绑定。
const BOW_BASIC_AIM_SECONDS := 0.7
const BOW_BASIC_RELEASE_SECONDS := 0.833333
var weapon_ready_tick := {}
var trial_actor := ""
var practice_hunt := false
var field_preview := false
var hunt_demo := false
var monster_size_multiplier := 1.0
var monster_size_by_tier := {}
var regional_aggro_radius := 0.0
var starter_hunt_position: Array = []
var d1_rtt_ms: Array[float] = []
var d1_frame_ms: Array[float] = []
var d1_server_frame_ms: Array[float] = []


static func read_sword_profile(base: Dictionary, clips: Dictionary, battle, require_source_ratios := false) -> Dictionary:
	var profile := {}
	for source_id: String in ["101001", "101002", "101003", "101004", "101005"]:
		var timing: Dictionary = base.get(source_id, {}).duplicate()
		var clip: String = timing.get("clip", "")
		if not clips.has(clip) or not clips.has(clip + "_recovery"):
			return {"error": "缺少单手剑挥击或收招片段：" + source_id}
		timing.swing_seconds = float(clips[clip].duration)
		timing.duration_seconds = timing.swing_seconds + float(clips[clip + "_recovery"].duration)
		if not 0.0 < float(timing.hit_seconds) or battle.ticks(timing.hit_seconds) >= battle.ticks(timing.swing_seconds):
			return {"error": "单手剑原命中时间超出挥击片段：" + source_id}
		if require_source_ratios and not float(timing.get("apply_ratio", 0.0)) > 0.0:
			return {"error": "缺少单手剑服务端倍率，请重跑战斗配置导出：" + source_id}
		profile[source_id] = timing
	return profile


func start(bundle: Dictionary, args: PackedStringArray) -> void:
	digest = bundle.sha256
	terrain = bundle.data.terrain
	movement_mode = "--b1-movement" in args
	stream = get_parent().get_node_or_null("StreamProbe")
	shot_requested = "--b1-shot" in args
	combat_mode = "--b2-network" in args
	world_combat = "--b2-world" in args
	ai_mode = "--b2-ai" in args
	encounter_mode = "--b2-encounter" in args
	live_combat = "--b2-live" in args
	normal_combat = "--b2-normal" in args
	online_respawn = "--b2-respawn" in args
	obstacle_mode = "--b2-obstacle" in args
	tutorial_mode = "--c1-tutorial" in args
	craft_mode = "--c1-craft" in args or tutorial_mode
	reward_mode = "--c1-rewards" in args or craft_mode
	step_height = float(bundle.data.source_step_height)
	var index := args.find("--b0-socket")
	if args.size() < index + 3:
		fail("缺少样板角色或端口")
		return
	var role := args[index + 1]
	var port := args[index + 2].to_int()
	var storage_mode := "--c3-storage" in args
	d1_mode = "--d1-metrics" in args
	playable_mode = "--playable" in args
	field_preview = "--play-field" in args
	hunt_demo = "--play-hunt-demo" in args
	if playable_mode and (not storage_mode or not tutorial_mode or not world_combat or not normal_combat or d1_mode):
		fail("人工试玩需要独立的教学存档模式")
		return
	if reward_mode and (not combat_mode or live_combat or normal_combat == encounter_mode):
		fail("C1 奖励分别接普通怪战斗或精英同场验收")
		return
	if role == "server":
		if storage_mode:
			if not tutorial_mode or args.size() != index + 6 or args[index + 4] == args[index + 5] \
					or mini(args[index + 4].length(), args[index + 5].length()) < 16:
				fail("C3 需要隔离存档路径与两份角色凭证")
				return
			c2_roles = {args[index + 4]: "test_a", args[index + 5]: "test_b"}
			c3_store = load("res://c3_asset_store.gd").new()
			c3_store.path = args[index + 3]
		c2_mode = "--c2-assets" in args
		if c2_mode:
			if args.size() != index + 5 or args[index + 3].length() < 16 or args[index + 4].length() < 16 \
					or args[index + 3] == args[index + 4] or reward_mode or combat_mode or movement_mode:
				fail("C2 资产专项需要两份独立测试凭证")
				return
			c2_roles = {args[index + 3]: "test_a", args[index + 4]: "test_b"}
			reward_mode = true
		if reward_mode:
			var reward_config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
			if not reward_config is Dictionary or reward_config.get("schema") != 1 or not reward_config.get("rules") is Dictionary:
				fail("缺少 C1 服务端奖励配置")
				return
			reward_service = load("res://c1_reward_probe.gd").new()
			reward_service.rules = reward_config.rules
			const SUPPLY := "res://source_supply.json"
			reward_service.early_guide_enabled = "--play-early-guide" in args
			if "--play-hunt-demo" in args and ("--play-flow-kits" in args or reward_service.early_guide_enabled) and FileAccess.file_exists(SUPPLY):
				var supply: Variant = JSON.parse_string(FileAccess.get_file_as_string(SUPPLY))
				if supply is Dictionary and supply.get("schema") == 1:
					reward_service.source_supply = supply
			if reward_service.early_guide_enabled and not reward_service.source_supply.has_all(["material_sources", "project_recipes"]):
				fail("缺少前 30 重材料来源配置，请重跑原配方导出")
				return
			if playable_mode and "--play-growth" in args:
				if not reward_config.get("growth") is Dictionary:
					fail("缺少单手剑成长配置")
					return
				reward_service.growth_config = reward_config.growth
				var early_ranks: Dictionary = reward_service.growth_config.get("early_book_ranks", {})
				reward_service.growth_config.erase("early_book_ranks")
				if reward_service.early_guide_enabled:
					reward_service.growth_config.staged_book_ranks.merge(early_ranks)
					for skill: String in early_ranks:
						var shared: Dictionary = reward_service.growth_config.shared_skill_wear.get_or_add(skill, {})
						for rank: String in early_ranks[skill]:
							shared[rank] = early_ranks[skill][rank].weapon_ids
					if not reward_service.apply_live_progression():
						fail("缺少主入口成长配置，请重跑 B2 导出")
						return
				if not "--play-books" in args:
					reward_service.growth_config.erase("books")
				if not "--play-trial" in args:
					reward_service.growth_config.erase("trial")
				if not "--play-bow" in args:
					reward_service.growth_config.erase("bow")
					reward_service.growth_config.erase("intro_id")
				elif not reward_service.growth_config.get("bow") is Dictionary:
					fail("缺少弓成长配置")
					return
			if c2_mode:
				if not reward_config.get("workshop") is Dictionary or not reward_config.workshop.has("inventory_slots"):
					fail("缺少 C2 背包配置，请重跑服务端配置导出")
					return
				setup_c2_fixture(reward_config.workshop)
			if craft_mode:
				if not reward_config.get("workshop") is Dictionary or not reward_config.workshop.get("recipe") is Dictionary:
					fail("缺少 C1 工匠配置，请重跑服务端配置导出")
					return
				reward_service.workshop = reward_config.workshop
				if reward_service.early_guide_enabled:
					# 前 30 重指引以狩猎、出售和打造闭环取得金币。
					reward_service.workshop.start_gold = 0
					reward_service.growth_config.erase("books")
				if reward_service.growth_config.has("trial"):
					reward_service.workshop.inventory_slots = reward_service.growth_config.trial.inventory_slots
				if not reward_service.early_guide_enabled and "--play-flow-kits" in args:
					var kit_config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://flow_kits.json"))
					if not kit_config is Dictionary or not reward_service.growth_config.has_all(["bow", "trial", "flow"]):
						fail("缺少三套流派试玩配置")
						return
					reward_service.flow_kits = kit_config.kits
				if reward_service.uses_source_stats():
					reward_service.workshop.inventory_slots += 12
				var normal_rule: Dictionary = reward_config.rules.death
				remaining_normal_wave = ceili(reward_config.workshop.recipe.materials[normal_rule.item_id] / float(normal_rule.min_quantity))
				workshop_ids = {"npc_id": reward_config.workshop.recipe.npc_id, "recipe_id": reward_config.workshop.recipe.recipe_id}
				if d1_mode:
					workshop_route = get_parent().smith_route_points(terrain)
					workshop_route.push_front(Vector2(terrain.walk_x, -8.0))
		if combat_mode:
			var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
			if not config is Dictionary:
				fail("缺少 B2 服务端战斗配置")
				return
			combat = load("res://b2_combat_probe.gd").new()
			combat.configure(config)
			source_monster_stats = "--play-source-monster-stats" in args
			if source_monster_stats:
				var source_profiles: Dictionary = config.get("source_monster_profiles", {})
				if not source_profiles.has_all(["normal", "elite", "spider03", "book_118640", "book_119104"]):
					fail("缺少奇兵原怪物数值，请重跑 B2 导出")
					return
				for profile_role: String in ["normal", "elite"]:
					combat.definitions[profile_role].merge(source_profiles[profile_role], true)
			defender_combo_ranks = config.get("defender_combo_ranks", {})
			if reward_service.early_guide_enabled:
				source_spell_ranks = config.get("source_spell_ranks", {})
				source_area_spell_ranks = config.get("source_area_spell_ranks", {})
			if config.has_all(["guard_probe", "massive_strike", "resources"]) \
					and config.guard_probe.has_all(["weapon_forms", "shield_items", "guard_actions", "skills"]):
				guard_service = preload("res://b2_guard_probe.gd").new()
				guard_service.profile = config.guard_probe
				guard_recovery = preload("res://b2_resource_recovery.gd").new()
				guard_recovery.constants = config.resources.constants
				massive_strike = preload("res://b2_massive_strike.gd").new()
				massive_strike.profile = config.massive_strike
				guard_impact = guard_service.resolve_monster_impact.bind(combat, massive_strike)
			if reward_service.uses_source_stats():
				bow_source = config.get("bow_source_probe", {})
				armor_source = config.get("armor_source_probe", {})
				if bow_source.is_empty() or not armor_source.has_all(["heads", "fire_resist"]):
					fail("统一试玩缺少弓及承伤对照，请重新导出 B2 配置")
					return
			if "--play-plains-source-quest" in args:
				reward_service.source_quest = config.get("plains_source_quest", {})
				if reward_service.source_quest.is_empty() or not terrain.plains.has("source_hunt"):
					fail("缺少泰雷斯原任务配置或内陆刷点")
					return
				combat.definitions.spider03 = reward_service.source_quest.monster
				reward_service.staged_books_enabled = not config.get("staged_book_monsters", {}).is_empty() and hunt_demo
				if reward_service.staged_books_enabled:
					combat.definitions.merge(config.staged_book_monsters)
				if source_monster_stats:
					for source_role: String in ["spider03", "book_118640", "book_119104"]:
						if combat.definitions.has(source_role):
							combat.definitions[source_role].merge(config.source_monster_profiles[source_role], true)
				if reward_service.early_guide_enabled:
					reward_service.guide_sources = {"107003": "泰雷斯 · 苔蜘蛛", "118007": "芦石猎场 · 克里普",
						"111034": "芦石猎场 · 克拉瑟斯"}
					var trials: Dictionary = config.get("early_trials", {})
					if not trials.has_all(["10", "20", "30"]):
						fail("缺少三档试炼原怪物配置，请重跑 B2 导出")
						return
					for level: String in ["10", "20", "30"]:
						var title: String = reward_service.trial_for_level(int(level)).stage + "试炼 · " + trials[level].title
						combat.definitions["trial_" + level] = trials[level].merged({"title": title}, true)
					var hunters: Dictionary = config.get("additional_hunters", {})
					for hunter_role: String in hunters:
						if reward_service.source_supply.get("loot", {}).get(hunters[hunter_role].death_pool, []).is_empty():
							fail("新增猎物缺少可运行的原掉落池：" + hunter_role)
							return
						reward_service.guide_sources[hunters[hunter_role].death_pool] = "泰雷斯 · " + hunters[hunter_role].title
					combat.definitions.merge(hunters)
					var starters: Dictionary = config.get("starter_hunters", {})
					if starters.is_empty():
						fail("缺少开荒猎物配置")
						return
					combat.definitions.merge(starters)
					monster_size_by_tier = config.get("hunt_size_by_tier", {})
					if not monster_size_by_tier.has_all(["normal", "elite", "boss"]):
						fail("缺少猎场分级体型配置")
						return
					regional_aggro_radius = float(config.get("hunt_regional_aggro_radius", 0.0))
					if regional_aggro_radius <= 0.0:
						fail("缺少区域怪警戒距离")
						return
				if reward_service.uses_source_stats() and int(combat.definitions.spider03.get("source_level", 0)) <= 0:
					fail("苔蜘蛛缺少原等级，请重新导出 B2 配置")
					return
				reward_service.copper_route = config.get("copper_route", {})
				if not reward_service.copper_route.is_empty():
					var source_point: Array = reward_service.copper_route.smith_position
					weapon_smith = get_parent().b2_floor_at(source_point[0], source_point[2])
					for site: String in reward_service.copper_route.mine_offsets:
						var offset: Array = reward_service.copper_route.mine_offsets[site]
						var point: Vector3 = get_parent().b2_floor_at(float(terrain.walk_x) + offset[0],
							REED_HUNT.south_edge(terrain) - offset[1])
						if point.is_finite():
							copper_sites[site] = position_cm(point)
					if reward_service.early_guide_enabled:
						var vendor: Array = reward_service.copper_route.vendor_position
						material_vendor = get_parent().b2_floor_at(vendor[0], vendor[2])
						if not material_vendor.is_finite():
							fail("自由港武器商人的原站位没有走面")
							return
						for npc: String in reward_service.copper_route.outfit_smiths:
							var source: Dictionary = reward_service.copper_route.outfit_smiths[npc]
							var point: Vector3 = get_parent().b2_floor_at(source.position[0], source.position[2])
							if point.is_finite():
								outfit_smiths[npc] = {"title": source.title, "position": position_cm(point)}
						for pool: String in reward_service.copper_route.get("gather_sources", {}):
							var source: Dictionary = reward_service.copper_route.gather_sources[pool]
							register_gather_sites(pool, source.title, source.offsets)
							if not reward_service.guide_sources.has(pool):
								register_gather_sites(pool, source.title, source.get("fallback", {}))
						craft_stages = reward_service.early_craft_stages([workshop_ids.npc_id, "N_003003"] + outfit_smiths.keys())
					if not weapon_smith.is_finite() or copper_sites.is_empty():
						fail("自由采集路线缺少工匠或矿脉走面")
						return
					print("COPPER ROUTE ", weapon_smith, " sites=", copper_sites)
			if hunt_demo:
				monster_size_multiplier = float(monster_size_by_tier.get("normal",
					config.params.get("hunt_monster_size_multiplier", 0.0)))
				if not 0.0 < monster_size_multiplier or monster_size_multiplier > 1.0:
					fail("缺少有效的统一试玩怪物尺寸倍率，请重跑战斗配置导出")
					return
				combat.part_break_enabled = false
				if not reward_service.early_guide_enabled:
					reward_service.use_elite_kill_reward(str(config.definitions.elite.death_pool))
			if "--play-bow-trial" in args:
				if not playable_mode or not field_preview or not reward_service.growth_config.has("bow") \
						or not config.get("bow_trial") is Dictionary:
					fail("原弓技验收需要开放芦石猎场与弓样板")
					return
				bow_trial = config.bow_trial
			if playable_mode and "--play-sword-first" in args:
				var rig: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://rig_probe.json"))
				if not rig is Dictionary or not config.get("sword_attacks") is Dictionary:
					fail("缺少单手剑原动作或命中配置")
					return
				var sword_profile := read_sword_profile(config.sword_attacks, rig.get("clips", {}), combat, hunt_demo)
				if sword_profile.has("error"):
					fail(sword_profile.error)
					return
				sword_attacks = sword_profile
			if c3_store != null and not restore_c3():
				fail("C3 两份存档均不可安全恢复")
				return
			var monster_role := "normal" if normal_combat else "elite"
			if not workshop_open:
				combat_target = combat.spawn(monster_role, Vector2(2, 0))
			if world_combat:
				# 障碍专项使用标高一致的内侧街面，避免把过接缝混入绕行验收。
				var hunt_z := REED_HUNT.FIGHT_Z if field_preview else (-7.0 if obstacle_mode else -17.0)
				combat_origin = get_parent().b2_floor_at(1.5625, hunt_z)
				if not combat_origin.is_finite():
					fail("自由港精英出生点缺少走面")
					return
				if playable_mode and "--play-monster-interest-check" in args:
					var point: Vector3 = get_parent().b2_floor_at(8.0, -44.0)
					if not point.is_finite():
						fail("第二扇区验收实例的站位缺少走面")
						return
					var fixture: String = combat.spawn("normal", Vector2(point.x, point.z))
					combat.monsters[fixture].world_position = point
				combat_volumes = load("res://b2_hit_volumes.gd").new()
				combat_volumes.position = combat_origin
				get_parent().add_child(combat_volumes)
				combat_volumes.add_capsules(config.definitions[monster_role], combat_target, monster_multiplier(monster_role))
				if playable_mode and "--play-plains-quest-route" in args and not spawn_regional_hunt():
					fail("泰雷斯样板猎物的站位缺少走面")
					return
				if playable_mode and not reward_service.source_quest.is_empty() and not spawn_source_spiders():
					fail("泰雷斯原蜘蛛没有有效走面刷点")
					return
				if reward_service.staged_books_enabled and not spawn_staged_book_hunt():
					fail("阶段猎物缺少有效站位")
					return
				if reward_service.early_guide_enabled and not spawn_additional_hunters(config.get("additional_hunters", {})):
					fail("新增猎物缺少有效刷点")
					return
				if reward_service.early_guide_enabled and not spawn_starter_hunters(config.starter_hunters):
					fail("开荒猎物缺少有效刷点")
					return
				if source_monster_stats:
					reset_source_teaching_monster(monster_role)
				elif ai_mode or not bow_trial.is_empty():
					monster_walker = get_parent().make_walker(combat_origin, 1 | get_parent().CL2_LAYER, false, monster_size_multiplier)
					monster_ai = load("res://b2_monster_ai.gd").new()
					monster_ai.windup_ticks = combat.ticks(config.params.monster_windup)
					monster_ai.damage = int(config.params["monster_atk_" + monster_role])
					ai_player_hp = int(config.params.char_hp)
					if live_combat or not bow_trial.is_empty():
						monster_ai.home = combat_origin
					if obstacle_mode:
						var center := combat_origin + Vector3(0, 0.9, OBSTACLE_FORWARD)
						monster_ai.navigation_map = get_parent().bake_b2_obstacle_navigation(
							combat_origin, center, OBSTACLE_SIZE, bundle.data.triangles)
						if not monster_ai.navigation_map.is_valid():
							fail("障碍专项导航烘焙为空")
							return
						monster_walker.collision_mask |= get_parent().FIXTURE_LAYER
		if "--b1-stream" in args:
			# 固定样板实例由服务进程持有，客户端近景生命周期不影响它。
			monster = {"id": "freeport_probe_monster_1", "position": [400, 2311, 2300]}
			print("B1_MONSTER_SPAWN ", monster.id)
		listener = TCPServer.new()
		if listener.listen(port, "127.0.0.1") != OK:
			fail("本机端口监听失败")
			return
		print("B0_LISTEN ", listener.get_local_port())
		return
	expected_error = args[index + 3] if args.size() > index + 3 else ""
	hello = {"type": "C2S_Hello", "version": VERSION, "collision_sha256": digest}
	if storage_mode and args.size() > index + 4:
		hello.resume_key = args[index + 4]
	if expected_error == "protocol_mismatch":
		hello.version = "0.0"
	if expected_error == "map_mismatch":
		hello.collision_sha256 = "0".repeat(64)
	last_reply = Time.get_ticks_msec()
	socket = WebSocketPeer.new()
	if socket.connect_to_url("ws://127.0.0.1:%d" % port) != OK:
		fail("本机连接启动失败")


func _process(delta: float) -> void:
	if d1_mode and not peers.is_empty():
		d1_server_frame_ms.append(delta * 1000.0)
		if d1_server_frame_ms.size() == 600:
			print("D1_SERVER_FRAME ", JSON.stringify(d1_server_frame_ms))
			d1_server_frame_ms.clear()
	if d1_mode and socket != null and not identity.is_empty() and not DisplayServer.get_name() == "headless":
		d1_frame_ms.append(delta * 1000.0)
	if listener != null:
		poll_server()
	elif socket != null:
		poll_client()


func _physics_process(delta: float) -> void:
	if listener != null and ai_mode:
		advance_monster_ai(delta)
		return
	if listener != null and combat_mode:
		advance_combat(delta)
		return
	if listener == null or not movement_mode:
		return
	simulation_tick += 1
	var states := {}
	for session: Dictionary in peers.values():
		if session.id.is_empty():
			continue
		var walker: CharacterBody3D = session.walker
		var direction := Vector2.ZERO
		if Time.get_ticks_msec() - int(session.move_seen) < 1000:
			direction = session.direction
		# B1 沿用已验证的 A1 探针速度，正式移动数值由后续契约接入。
		get_parent().move_probe_walker(walker, direction * get_parent().WALK_SPEED, delta, step_height)
		states[session.id] = position_cm(walker.position)
	if simulation_tick % 6 == 0 and not states.is_empty():
		for peer: WebSocketPeer in peers:
			if peer.get_ready_state() == WebSocketPeer.STATE_OPEN and not peers[peer].id.is_empty():
				send(peer, {"type": "S2C_StateSync", "tick": simulation_tick, "positions": states, "monster": monster})


func poll_server() -> void:
	var now := Time.get_ticks_msec()
	if listener.is_connection_available():
		var peer := WebSocketPeer.new()
		if playable_mode:
			peer.outbound_buffer_size = 256 * 1024
		if peer.accept_stream(listener.take_connection()) == OK:
			peers[peer] = {"id": "", "seen": now, "rejected": false}
	for peer: WebSocketPeer in peers.keys():
		peer.poll()
		var session: Dictionary = peers[peer]
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED or now - int(session.seen) >= TIMEOUT_MS:
			peer.close(-1)
			peers.erase(peer)
			if session.has("walker"):
				if c3_store != null and c3_positions.get(session.id) != position_cm(session.walker.position):
					c3_positions[session.id] = position_cm(session.walker.position)
					commit_c3()
				session.walker.queue_free()
			if not session.id.is_empty():
				combat_intents.erase(session.id)
				sword_chain.erase(session.id)
				sword_ready_tick.erase(session.id)
				broadcast_roster()
			continue
		if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
			continue
		if session.rejected:
			# 让错误消息离开发送队列后，再发送关闭帧。
			if now >= int(session.close_after) and peer.get_current_outbound_buffered_amount() == 0:
				peer.close(1008, "handshake rejected")
			continue
		while peer.get_available_packet_count() > 0 and not session.rejected:
			handle_request(peer, session, read_packet(peer), now)


func handle_request(peer: WebSocketPeer, session: Dictionary, message: Dictionary, now: int) -> void:
	if session.id.is_empty():
		if message.get("type") != "C2S_Hello":
			reject(peer, session, "invalid_hello")
		elif message.get("version") != VERSION:
			reject(peer, session, "protocol_mismatch")
		elif message.get("collision_sha256") != digest:
			reject(peer, session, "map_mismatch")
		elif message.get("hunt_layout", "") != (REED_HUNT.LAYOUT_VERSION if field_preview else ""):
			reject(peer, session, "map_mismatch")
		else:
			var occupied := roster()
			var next_id := "test_b" if "test_a" in occupied else "test_a"
			if not c2_roles.is_empty():
				var resume_key: Variant = message.get("resume_key")
				next_id = c2_roles.get(resume_key, "") if resume_key is String else ""
				if next_id.is_empty():
					reject(peer, session, "invalid_resume_key")
					return
			if next_id in occupied:
				reject(peer, session, "probe_full")
				return
			session.id = next_id
			session.seen = now
			var point: Array = terrain.markers.smith.position
			if movement_mode:
				var offset := 1.4 if not monster.is_empty() and next_id == "test_b" else 0.0
				var walker: CharacterBody3D = get_parent().create_b1_walker(offset)
				if walker == null:
					session.id = ""
					reject(peer, session, "spawn_unavailable")
					return
				session.walker = walker
				session.direction = Vector2.ZERO
				session.move_seen = 0
				point = [walker.position.x, walker.position.y, walker.position.z]
			elif world_combat:
				var x := combat_origin.x + (-0.20 if next_id == "test_a" else 0.20)
				var start: Vector3 = get_parent().b2_floor_at(x, REED_HUNT.START_Z if field_preview else combat_origin.z + 8.0)
				if not start.is_finite():
					session.id = ""
					reject(peer, session, "spawn_unavailable")
					return
				var predicts: bool = playable_mode and not d1_mode and message.get("move_prediction") == true
				session.walker = get_parent().make_walker(start, 1 | get_parent().CL2_LAYER, predicts)
				if c3_positions.has(next_id):
					var saved: Array = c3_positions[next_id]
					session.walker.position = Vector3(saved[0], saved[1], saved[2]) / 100.0
				if obstacle_mode:
					session.walker.collision_mask |= get_parent().FIXTURE_LAYER
				session.direction = Vector2.ZERO
				session.move_seen = 0
				session.combat_ready = false
				if d1_mode:
					# 已交付角色重登保留存档位置，专项自动走路只用于尚未抵达的角色。
					session.workshop_step = workshop_route.size() if workshop_open and \
						reward_service.tutorials.get(next_id, {}).get("state") == "completed" else 0
				if ai_mode or not bow_trial.is_empty():
					session.hp = ai_player_hp
				var feet: Vector3 = session.walker.position
				point = [feet.x, feet.y, feet.z]
			var welcome := {"type": "S2C_Welcome", "version": VERSION, "collision_sha256": digest,
				"id": next_id, "zone_id": terrain.zone_id, "field_id": terrain.field_id,
				"position_cm": position_cm(Vector3(point[0], point[1], point[2]))}
			if hunt_demo:
				welcome.monster_size_multiplier = monster_size_multiplier
			if not copper_sites.is_empty():
				welcome.copper_route = {"smith": position_cm(weapon_smith), "sites": copper_sites,
					"recipe": reward_service.copper_route.recipe, "titles": gather_site_titles}
				if material_vendor.is_finite():
					welcome.copper_route.vendor = position_cm(material_vendor)
					welcome.copper_route.outfit_smiths = outfit_smiths
					welcome.craft_stages = craft_stages
					welcome.starter_hunt_position = starter_hunt_position
			if playable_mode and world_combat and not d1_mode and message.get("move_prediction") == true:
				session.move_queue = []
				session.move_received = 0
				session.move_applied = 0
				welcome.move_prediction = true
			if craft_mode:
				welcome.workshop = workshop_ids
			if tutorial_mode:
				welcome.quest_id = reward_service.workshop.tutorial.quest_id
				if playable_mode and not reward_service.growth_config.is_empty():
					var new_character: bool = reward_service.initialize_weapon(next_id, message.get("start_weapon_id"), hunt_demo)
					var granted_kits: bool = not reward_service.early_guide_enabled and reward_service.grant_flow_kits(next_id)
					if (new_character or granted_kits) and not commit_c3():
						return
				var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
				welcome.stats = reward_service.stats_for(next_id, now_ms)
				if welcome.stats.has("hp_max"):
					session.hp = welcome.stats.hp_max
					session.hp_max = welcome.stats.hp_max
					session.armor_points = welcome.stats.armor_points
					session.toughness_physical_reduction = welcome.stats.toughness_physical_reduction
					session.equipment_effect_expiry = reward_service.next_equipment_effect_expiry(next_id, now_ms)
					welcome.source_bow_basic = true
					welcome.guard_enabled = hunt_demo and guard_service != null
					if welcome.guard_enabled:
						session.guard_fighter = {"stamina": welcome.stats.stamina_max, "energy": welcome.stats.energy_max,
							"guard_facing": Vector2.DOWN, "combat_stance": true}
						refresh_guard_fighter(session, welcome.stats)
			send(peer, welcome)
			if c2_mode or c3_store != null:
				for notice: Dictionary in reward_service.pending_rewards(next_id):
					send(peer, notice)
			broadcast_roster()
		return
	if message.get("type") == "C2S_Ping":
		session.seen = now
		send(peer, {"type": "S2C_Pong", "sent_ms": message.get("sent_ms")} if d1_mode else {"type": "S2C_Pong"})
	if c3_store != null and message.get("type") == "C2S_AssetQuery":
		send(peer, c3_snapshot(session))
		return
	if playable_mode and message.get("type") == "C2S_SourceSkillQuery":
		var line: Variant = message.get("line")
		if line is String and line.length() <= 12 and line.is_valid_int():
			var result: Dictionary = reward_service.source_skill_learning(session.id, line)
			send(peer, {"type": "S2C_SourceSkillQuery", "line": line, "definition": result})
		return
	if not armor_source.is_empty() and not reward_service.flow_kits.is_empty() and message.get("type") == "C2S_ArmorComparison":
		send(peer, armor_comparison())
		return
	if not copper_sites.is_empty() and message.get("type") == "C2S_Gather":
		var site: Variant = message.get("site_id")
		var nearby: bool = site is String and copper_sites.has(site) \
			and session.walker.position.distance_to(get_parent().as_vector(copper_sites[site]) / 100.0) <= 3.0
		var result: Dictionary = reward_service.gather_copper(session.id, message, nearby)
		if commit_c3():
			send(peer, result)
		return
	if playable_mode and reward_service.early_guide_enabled and message.get("type") == "C2S_MaterialSale":
		var nearby: bool = session.walker.position.distance_to(material_vendor) <= float(reward_service.workshop.interact_radius)
		var result: Dictionary = reward_service.sell_material(session.id, message, nearby)
		if commit_c3():
			send(peer, result)
		return
	if playable_mode and message.get("type") == "C2S_QuestAction" and not reward_service.source_quest.is_empty() \
			and message.get("quest_id") == reward_service.source_quest.quest_id:
		var npc: Vector3 = get_parent().as_vector(terrain.plains.quest_markers.quest_npc.position)
		var result: Dictionary = reward_service.source_quest_action(session.id, message, session.walker.position.distance_to(npc) <= 3.0)
		if commit_c3():
			send(peer, result)
		return
	if playable_mode and message.get("type") == "C2S_QuestAction" and message.get("quest_id") == reward_service.REGIONAL_QUEST_ID \
			and reward_service.source_quest.is_empty() and terrain.get("plains", {}).has("quest_markers"):
		var npc: Vector3 = get_parent().as_vector(terrain.plains.quest_markers.quest_npc.position)
		var nearby: bool = session.walker.position.distance_to(npc) <= 3.0
		var result: Dictionary = reward_service.regional_quest_action(session.id, message, nearby)
		if commit_c3():
			send(peer, result)
		return
	if playable_mode and reward_service.growth_config.has("books") and message.get("type") == "C2S_SkillBookCraft":
		var result: Dictionary = reward_service.book_craft(session.id, message)
		if commit_c3():
			send(peer, result)
		return
	if playable_mode and reward_service.growth_config.has("trial") and message.get("type") == "C2S_GrowthTrial":
		var result: Dictionary = reward_service.growth_trial(session.id, message)
		if commit_c3():
			refresh_shared_health(session)
			send(peer, result)
		return
	if playable_mode and reward_service.growth_config.has("trial") and message.get("type") == "C2S_TrainingHunt":
		if reward_service.early_guide_enabled:
			send(peer, {"type": "S2C_Error", "command_id": "", "code": "training_hunt_unavailable"})
			return
		if workshop_open and combat_target.is_empty() and reward_service.growth_state(session.id).get("trial_state") != "active":
			practice_hunt = true
			spawn_growth_encounter()
		return
	if playable_mode and not reward_service.growth_config.is_empty() and message.get("type") == "C2S_LearnSkill":
		var result: Dictionary = reward_service.learn_skill(session.id, message)
		if commit_c3():
			refresh_shared_health(session)
			send(peer, result)
		return
	if playable_mode and reward_service.growth_config.has("bow"):
		if message.get("type") == "C2S_SaveEquipmentPreset":
			var result: Dictionary = reward_service.save_equipment_preset(session.id, message)
			if commit_c3():
				send(peer, result)
			return
		if message.get("type") == "C2S_UnlockWeapon":
			var result: Dictionary = reward_service.unlock_weapon(session.id, message)
			if commit_c3():
				refresh_shared_health(session)
				send(peer, result)
			return
		if message.get("type") == "C2S_SwitchWeapon":
			var actor: String = session.id
			var before: String = reward_service.growth_state(actor).weapon_id
			var before_slots: Dictionary = reward_service.slots.get(actor, {})
			var before_preferred: Dictionary = reward_service.growth_state(actor).get("preferred_loadouts", {}).duplicate()
			var blocked: bool = combat.attacks.has(actor) or combat_intents.has(actor) \
				or session.has("bow_aim_tick") \
				or simulation_tick < int(sword_ready_tick.get(actor, 0)) \
				or simulation_tick < int(weapon_ready_tick.get(actor, 0))
			var result: Dictionary = reward_service.switch_weapon(actor, message, blocked)
			var progress: Dictionary = reward_service.growth_state(actor)
			if progress.weapon_id != before or reward_service.slots.get(actor, {}) != before_slots \
					or progress.get("preferred_loadouts", {}) != before_preferred:
				weapon_ready_tick[actor] = simulation_tick + combat.ticks(reward_service.growth_config.bow.switch_seconds)
				refresh_shared_health(session)
			if commit_c3():
				send(peer, result)
			return
	if reward_mode and message.get("type") == "C2S_Pickup":
		if c2_mode and session.id == "test_b" and message.get("command_id") == "7005" and not c2_request_dropped:
			c2_request_dropped = true
			print("C2_CLOSE_BEFORE_COMMIT")
			peer.close(1011, "c2 test disconnect")
			return
		var result: Dictionary = reward_service.pickup(session.id, message.get("command_id"), message.get("reward_id"))
		if not commit_c3():
			return
		print("C1_PICKUP_SERVER ", JSON.stringify({"actor": session.id, "result": result,
			"inventory": reward_service.inventories.get(session.id, {})}))
		if c2_mode and session.id == "test_b" and result.get("command_id") == "7001" \
				and result.type == "S2C_AssetGranted" and not c2_reply_dropped:
			# 专项在资产提交后主动断开，保留原回执用来核对重连重试。
			c2_reply_dropped = true
			print("C2_CLOSE_AFTER_COMMIT ", JSON.stringify(result))
			peer.close(1011, "c2 test disconnect")
			return
		send(peer, result)
		return
	if c2_mode and session.id == "test_a" and message.get("type") == "C2_TestFreeSlot":
		var removed: bool = reward_service.equipment.test_a.erase("100001")
		send(peer, {"type": "C2_TestSlotFreed", "removed": removed})
		return
	if craft_mode and message.get("type") in ["C2S_RecipeQuery", "C2S_Craft", "C2S_Equip", "C2S_QuestAction"]:
		handle_workshop_request(peer, session, message)
		return
	if message.get("type") == "C2S_Guard":
		if session.has("guard_fighter") and message.get("held") is bool:
			set_player_guard(peer, session, message.held)
		return
	if combat_mode and message.get("type") == "C2S_Attack":
		var target: Variant = message.get("target")
		var skill: Variant = message.get("skill_id", "")
		var bow_phase: Variant = message.get("bow_phase", "")
		if not skill is String or not bow_phase is String:
			return
		if reward_service != null and reward_service.early_guide_enabled and session.has("guard_fighter") \
				and reward_service.growth_config.get("project_bow_skills", {}).has(skill) and bow_phase.is_empty():
			var reason := start_project_bow_skill(session, skill, target)
			send(peer, {"type": "S2C_BowSkillResult", "result": reason, "skill_id": skill,
				"stamina": session.guard_fighter.stamina})
			return
		if session.has("guard_fighter") and (source_spell_ranks.has(skill) or source_area_spell_ranks.has(skill)) and bow_phase.is_empty():
			var reason := start_player_source_area_spell(session, skill, target) if source_area_spell_ranks.has(skill) \
				else start_player_source_spell(session, skill, target)
			send(peer, {"type": "S2C_SourceSpellResult", "result": reason, "skill_id": skill,
				"energy": session.guard_fighter.energy})
			return
		if session.has("guard_fighter") and skill == guard_service.profile.skills.bastion and bow_phase.is_empty():
			cast_player_bastion(peer, session)
			return
		if session.has("guard_fighter") and skill == massive_strike.profile.skill_id and bow_phase.is_empty():
			cast_player_massive_strike(peer, session, target)
			return
		if session.has("guard_fighter") and defender_combo_ranks.has(skill) and bow_phase.is_empty():
			cast_player_defender_skill(peer, session, skill, target)
			return
		if not bow_phase.is_empty():
			if bow_source.is_empty() or skill != "" or reward_service.growth_state(session.id).weapon_id != "W_0002":
				return
			if bow_phase == "aim":
				if not session.has("bow_aim_tick") and not combat.attacks.has(session.id) \
						and not combat_intents.has(session.id) and session.get("hp", 1) > 0:
					session.bow_aim_tick = simulation_tick
					broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "bow_basic_aim",
						"actor": session.id, "cast_seconds": BOW_BASIC_AIM_SECONDS,
						"instance": target if target is String and combat.monsters.has(target) \
							and can_target_monster(session.walker.position, target, session.id) else ""}})
				return
			var aimed := int(session.get("bow_aim_tick", -1))
			session.erase("bow_aim_tick")
			if aimed < 0:
				return
			var ready: bool = simulation_tick - aimed >= combat.ticks(BOW_BASIC_AIM_SECONDS)
			broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "bow_basic_aim_end", "actor": session.id,
				"released_early": bow_phase == "release" and not ready}})
			if bow_phase != "release" or not ready or not target is String or session.get("hp", 1) <= 0:
				return
		elif session.has("bow_aim_tick"):
			return
		elif not bow_source.is_empty() and skill == "" and reward_service.growth_state(session.id).weapon_id == "W_0002":
			return
		if not bow_trial.is_empty() and session.get("hp", 0) <= 0:
			return
		if skill != "" and (bow_trial.is_empty() or skill != bow_trial.skill_id):
			if not playable_mode or reward_service.growth_config.is_empty():
				return
			if reward_service.equipped_weapon_skill_rank(session.id, skill) == 0:
				return
		if target is String and (target == combat_target or regional_hunters.has(target)) \
				and combat.monsters.get(target, {}).get("hp", 0) > 0:
			if playable_mode and not can_target_monster(session.walker.position, target, session.id):
				return
			if regional_hunters.has(target) and (skill == bow_trial.get("skill_id", "S_190540") \
					or (session.hp if session.has("hp_max") else session.get("regional_hp", int(combat.params.char_hp))) <= 0):
				return
			if session.has("guard_fighter") and session.guard_fighter.has("guard_started_tick"):
				set_player_guard(peer, session, false)
			combat_intents[session.id] = {"target": target, "skill": skill, "source_bow_basic": bow_phase == "release"}
		elif online_respawn:
			send(peer, {"type": "S2C_CombatResult", "event": {"type": "stale_target", "target": target}})
	if (movement_mode or world_combat) and message.get("type") == "C2S_Move":
		var x: Variant = message.get("x")
		var z: Variant = message.get("z")
		if not (x is float or x is int) or not (z is float or z is int) or absf(x) > 1.0 or absf(z) > 1.0:
			return
		if session.has("move_queue"):
			var sequence: Variant = message.get("sequence")
			if not (sequence is int or sequence is float) or sequence != int(session.move_received) + 1 \
				or session.move_queue.size() >= get_parent().MOVE_HISTORY_LIMIT:
				return
			session.move_received = int(sequence)
			session.move_queue.append(Vector2(x, z).limit_length())
			return
		session.direction = Vector2(x, z).limit_length()
		session.move_seen = now


func reject(peer: WebSocketPeer, session: Dictionary, code: String) -> void:
	send(peer, {"type": "S2C_Error", "code": code})
	session.rejected = true
	session.close_after = Time.get_ticks_msec() + 100
	print("B0_SERVER_REJECT ", code)


func can_start_guard_skill(session: Dictionary) -> bool:
	return session.hp > 0 and not combat.attacks.has(session.id) and not combat_intents.has(session.id) \
		and not session.has("bow_aim_tick") and simulation_tick >= int(sword_ready_tick.get(session.id, 0)) \
		and simulation_tick >= int(weapon_ready_tick.get(session.id, 0))


func start_project_bow_skill(session: Dictionary, skill: String, target: Variant) -> String:
	var actor: String = session.id
	var progress: Dictionary = reward_service.growth_state(actor)
	if progress.weapon_id != "W_0002":
		return "weapon"
	var rank := int(progress.learned.get(skill, 0))
	var profile: Dictionary = reward_service.growth_config.project_bow_skills[skill].ranks.get(str(rank), {}).duplicate()
	if profile.is_empty() or not progress.weapons.has("W_0002"):
		return "unlearned"
	var fighter: Dictionary = session.guard_fighter
	if not can_start_guard_skill(session) or not fighter.combat_stance or fighter.has("guard_started_tick"):
		return "busy"
	var key := [actor, skill]
	if simulation_tick < int(skill_ready_tick.get(key, 0)):
		return "cooldown"
	if int(fighter.stamina) < int(profile.stamina):
		return "resource"
	var origin: Vector3 = session.walker.position
	if not target is String or (target != combat_target and not regional_hunters.has(target)) \
			or combat.monsters.get(target, {}).get("hp", 0) <= 0 or not can_target_monster(origin, target, actor):
		return "target"
	var monster: Dictionary = combat.monsters[target]
	var target_point: Vector3 = combat_origin if target == combat_target else monster.world_position
	if origin.distance_to(target_point) > float(profile.reach):
		return "range"
	var offset := target_point - origin
	var aim := Vector2(offset.x, offset.z)
	var height := monster_aim_height(monster.role, 1.7) * monster_multiplier(monster.role)
	profile.direction = (offset + Vector3.UP * (height - 1.2)).normalized()
	profile.speed = float(bow_source.speed)
	profile.attacker_level = maxi(1, int(progress.level))
	profile.project_bow = true
	var timing := {"hit_seconds": BOW_BASIC_AIM_SECONDS + float(bow_source.launch_after_act),
		"duration_seconds": BOW_BASIC_AIM_SECONDS + BOW_BASIC_RELEASE_SECONDS}
	var damage: float = reward_service.stats_for(actor).attack * float(profile.ratio)
	if not combat.start_attack(actor, target, aim, simulation_tick, damage, skill, "W_0002", profile, timing, rank):
		return "target"
	fighter.stamina -= int(profile.stamina)
	fighter.guard_facing = aim.normalized()
	skill_ready_tick[key] = simulation_tick + combat.ticks(float(profile.cooldown))
	session.attack_move_until = combat.attacks[actor].ends
	sword_ready_tick[actor] = session.attack_move_until
	broadcast_combat({"type":"S2C_CombatResult","event":{"type":"attack_started","actor":actor,
		"instance":target,"skill_id":skill,"skill_rank":rank,"weapon_id":"W_0002","tick":simulation_tick,
		"project_bow":true,"cast_seconds":BOW_BASIC_AIM_SECONDS,"act_seconds":BOW_BASIC_RELEASE_SECONDS,
		"move_lock_seconds":float(session.attack_move_until - simulation_tick) / Engine.physics_ticks_per_second}})
	return "started"


func trace_project_bow(actor: String, origin: Vector3, direction: Vector3, reach: float, limit: int) -> Dictionary:
	var from := origin + Vector3.UP * 1.2
	var to := from + direction * reach
	var result := {"from": from, "to": to, "contacts": []}
	var seen := {}
	var excluded: Array[RID] = []
	var mask: int = 1 | get_parent().CL2_LAYER | get_parent().FIXTURE_LAYER
	var space: PhysicsDirectSpaceState3D = get_parent().get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, mask | 512)
	query.hit_from_inside = true
	while result.contacts.size() < limit:
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var body: CollisionObject3D = hit.collider
		var id: String = body.get_meta("instance", "")
		if id.is_empty():
			result.to = hit.position
			break
		excluded.append(hit.rid)
		if seen.has(id) or int(combat.monsters.get(id, {}).get("hp", 0)) <= 0 \
				or not can_target_monster(origin, id, actor):
			continue
		seen[id] = true
		result.contacts.append({"target":id,"point":hit.position,"contact":0})
		if result.contacts.size() == limit:
			result.to = hit.position
	return result


func cast_player_bastion(peer: WebSocketPeer, session: Dictionary) -> void:
	if not guard_service.profile.has("bastion_ranks"):
		return
	var fighter: Dictionary = session.guard_fighter
	var reason := "busy"
	if can_start_guard_skill(session):
		reason = guard_service.cast_bastion(fighter, combat, simulation_tick)
	var reply := {"type": "S2C_BastionResult", "result": reason, "energy": fighter.energy}
	if reason == "started":
		reply.rank = fighter.bastion_rank
		reply.duration = fighter.bastion_buff.duration_seconds
		reply.source_action_id = fighter.bastion_buff.source_action_id
	send(peer, reply)


func set_player_guard(peer: WebSocketPeer, session: Dictionary, held: bool) -> void:
	var fighter: Dictionary = session.guard_fighter
	var source_action := ""
	if not held:
		guard_service.end_guard(fighter)
	elif can_start_guard_skill(session):
		source_action = guard_service.start_guard(fighter, fighter.weapon, fighter.shield, simulation_tick)
	var guarding := fighter.has("guard_started_tick")
	send(peer, {"type": "S2C_GuardState", "guarding": guarding, "accepted": not held or guarding,
		"stamina": fighter.stamina, "source_action_id": source_action})


func cast_player_massive_strike(peer: WebSocketPeer, session: Dictionary, target: Variant) -> void:
	var actor: String = session.id
	var fighter: Dictionary = session.guard_fighter
	var reason := "target"
	var weapon: String = reward_service.growth_state(actor).weapon_id
	var origin: Vector3 = session.walker.position
	if not can_start_guard_skill(session):
		reason = "busy"
	elif target is String and (target == combat_target or regional_hunters.has(target)) \
			and combat.monsters.get(target, {}).get("hp", 0) > 0 and can_target_monster(origin, target, session.id):
		var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
		var offset := point - origin
		var aim := Vector2(offset.x, offset.z)
		fighter.learned_rank = int(reward_service.growth_state(actor).learned.get(massive_strike.profile.skill_id, 0))
		fighter.attack = reward_service.stats_for(actor).attack
		reason = massive_strike.cast(combat, fighter, actor, target, aim, simulation_tick, weapon)
		if reason == "started":
			guard_service.end_guard(fighter)
			fighter.guard_facing = aim.normalized()
			sword_chain.erase(actor)
			var attack: Dictionary = combat.attacks[actor]
			session.attack_move_until = attack.ends
			sword_ready_tick[actor] = attack.ends
			broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "attack_started",
				"actor": actor, "instance": target, "tick": simulation_tick, "skill_id": attack.skill_id,
				"weapon_id": weapon, "skill_rank": attack.skill_rank, "source_action_id": attack.source_action_id,
				"regional": regional_hunters.has(target),
				"move_lock_seconds": float(attack.ends - simulation_tick) / Engine.physics_ticks_per_second}})
	send(peer, {"type": "S2C_MassiveStrikeResult", "result": reason, "stamina": fighter.stamina})


func start_player_source_spell(session: Dictionary, skill: String, target: Variant) -> String:
	var actor: String = session.id
	var progress: Dictionary = reward_service.growth_state(actor)
	var rank := int(progress.learned.get(skill, 0))
	var spell: Dictionary = source_spell_ranks[skill].get(str(rank), {}).duplicate()
	if spell.is_empty():
		return "unlearned"
	var fighter: Dictionary = session.guard_fighter
	var weapon: String = progress.weapon_id
	var form: String = reward_service.weapon_definition(weapon).get("source_form", fighter.weapon)
	if not spell.act_by_weapon.has(form):
		return "weapon"
	if not can_start_guard_skill(session) or not fighter.combat_stance or fighter.has("guard_started_tick"):
		return "busy"
	var key := [actor, skill]
	if simulation_tick < int(skill_ready_tick.get(key, 0)):
		return "cooldown"
	if int(fighter.energy) < int(spell.energy):
		return "energy"
	var origin: Vector3 = session.walker.position
	if not target is String or (target != combat_target and not regional_hunters.has(target)) \
			or combat.monsters.get(target, {}).get("hp", 0) <= 0 or not can_target_monster(origin, target, actor):
		return "target"
	var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
	if origin.distance_to(point) > float(spell.reach):
		return "range"
	var offset := point - origin
	var cast := float(spell.cast_seconds) / float(fighter.get("resource_rates", {}).get("cast_speed_factor", 1.0))
	var act := float(spell.act_by_weapon[form])
	var timing := {"source_action_id": spell.source_action_id, "hit_seconds": cast + float(spell.release_seconds),
		"duration_seconds": cast + act}
	var stats: Dictionary = reward_service.stats_for(actor)
	var damage := source_spell_damage(stats, spell)
	spell.spell = source_spell_snapshot(progress, stats, spell)
	if not combat.start_attack(actor, target, Vector2(offset.x, offset.z), simulation_tick, damage, skill, weapon, spell, timing, rank):
		return "busy"
	fighter.energy -= int(spell.energy)
	skill_ready_tick[key] = simulation_tick + combat.ticks(cast + float(spell.cooldown_seconds))
	session.attack_move_until = combat.attacks[actor].ends
	sword_ready_tick[actor] = session.attack_move_until
	broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "attack_started", "actor": actor,
		"instance": target, "tick": simulation_tick, "skill_id": skill, "skill_rank": rank, "weapon_id": weapon,
		"source_action_id": spell.source_action_id, "spell_element": spell.resist.type,
		"cast_seconds": cast, "act_seconds": act, "move_lock_seconds": cast + act}})
	return "started"


func source_spell_damage(stats: Dictionary, profile: Dictionary) -> float:
	return (float(stats.magic_attack_min) + float(stats.magic_attack_max)) * 0.5 * float(profile.apply_ratio)


func source_spell_snapshot(progress: Dictionary, stats: Dictionary, profile: Dictionary) -> Dictionary:
	return {"attacker": {"level": maxi(1, int(progress.level)),
			"base_magic_critical_percent": stats.base_magic_critical_percent},
		"resist": profile.resist, "critical_enabled": profile.critical_enabled, "slow": profile.get("slow", {})}


func start_player_source_area_spell(session: Dictionary, skill: String, target: Variant) -> String:
	var actor: String = session.id
	var progress: Dictionary = reward_service.growth_state(actor)
	var rank := int(progress.learned.get(skill, 0))
	var profile: Dictionary = source_area_spell_ranks[skill].get(str(rank), {})
	if profile.is_empty():
		return "unlearned"
	var fighter: Dictionary = session.guard_fighter
	var weapon: String = progress.weapon_id
	var form: String = reward_service.weapon_definition(weapon).get("source_form", fighter.weapon)
	var rule: Dictionary = combat.source_skill_rule(skill.trim_prefix("S_"), rank, form)
	if rule.is_empty() or not profile.act_by_weapon.has(form):
		return "weapon"
	if session.hp <= 0 or not fighter.combat_stance or fighter.has("guard_started_tick") \
			or session.has("bow_aim_tick") or combat_intents.has(actor) or simulation_tick < int(weapon_ready_tick.get(actor, 0)):
		return "busy"
	var active: Dictionary = combat.source_skill_active(actor, simulation_tick)
	if active.is_empty() and simulation_tick < int(sword_ready_tick.get(actor, 0)):
		return "busy"
	var blocked: String = combat.source_skill_block_reason(actor, rule, simulation_tick, active)
	if not blocked.is_empty():
		return blocked
	var focus: Dictionary = fighter.get("source_skill_buffs", {})
	if skill == "S_53000" and simulation_tick >= int(focus.get("3005", 0)):
		return "skill_buff_required"
	if int(fighter.energy) < int(profile.energy):
		return "energy"
	var origin: Vector3 = session.walker.position
	var aim: Vector2 = fighter.get("guard_facing", Vector2.DOWN)
	if target is String and not target.is_empty() and (target == combat_target or regional_hunters.has(target)) \
			and combat.monsters.has(target) and can_target_monster(origin, target, actor):
		var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
		var offset := Vector2(point.x - origin.x, point.z - origin.z)
		if not offset.is_zero_approx():
			aim = offset
	var act := float(profile.act_by_weapon[form])
	var timing := {"source_action_id": profile.source_action_id, "hit_seconds": 0.0,
		"duration_seconds": act, "area": true}
	var stats: Dictionary = reward_service.stats_for(actor)
	if not combat.start_source_skill(actor, "", aim, simulation_tick, rule.line, rank, form,
			source_spell_damage(stats, profile), timing, skill, weapon):
		return "busy"
	if skill == "S_52720":
		fighter.get_or_add("source_skill_buffs", {})["3005"] = simulation_tick + combat.ticks(float(profile.combo_buff_seconds))
	elif skill == "S_53000":
		focus.erase("3005")
	combat.queue_area_spell(actor, profile, origin, source_spell_snapshot(progress, stats, profile), simulation_tick)
	fighter.energy -= int(profile.energy)
	fighter.guard_facing = aim.normalized()
	session.attack_move_until = combat.attacks[actor].ends
	sword_ready_tick[actor] = session.attack_move_until
	broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "attack_started", "actor": actor,
		"aim": [aim.normalized().x, aim.normalized().y], "instance": target if target is String else "",
		"tick": simulation_tick, "skill_id": skill, "skill_rank": rank, "weapon_id": weapon,
		"source_action_id": profile.source_action_id, "spell_element": profile.resist.type, "spell_motion": profile.motion,
		"cast_seconds": 0.0, "act_seconds": act, "move_lock_seconds": act}})
	return "started"


func resolve_source_spell_area(area: Dictionary, capsule: Array) -> Dictionary:
	var responses := {}
	var targets: Array = regional_hunters.keys()
	if combat.monsters.has(combat_target):
		targets.push_front(combat_target)
	for id: String in targets:
		if int(combat.monsters.get(id, {}).get("hp", 0)) <= 0 or not can_target_monster(area.origin, id, area.actor):
			continue
		var volumes: Node3D = regional_hunters.get(id, {}).get("volume", combat_volumes)
		var contact: int = volumes.strike_capsule(area.origin, area.aim, capsule, id, hunt_demo,
			1 | get_parent().CL2_LAYER | get_parent().FIXTURE_LAYER)
		if contact >= 0:
			responses[id] = contact
	return responses


func cast_player_defender_skill(peer: WebSocketPeer, session: Dictionary, skill: String, target: Variant) -> void:
	var actor: String = session.id
	var fighter: Dictionary = session.guard_fighter
	var progress: Dictionary = reward_service.growth_state(actor)
	var rank := int(progress.learned.get(skill, 0))
	var timing: Dictionary = defender_combo_ranks[skill].get(str(rank), {}).duplicate()
	var reason := "unlearned"
	if not timing.is_empty():
		reason = start_player_defender_skill(session, progress.weapon_id, skill, rank, timing, target)
	send(peer, {"type": "S2C_DefenderSkillResult", "result": reason, "skill_id": skill,
		"rank": rank, "stamina": fighter.stamina, "energy": fighter.energy})


func start_player_defender_skill(session: Dictionary, weapon_id: String, skill: String,
		rank: int, timing: Dictionary, target: Variant) -> String:
	var actor: String = session.id
	var fighter: Dictionary = session.guard_fighter
	var active: Dictionary = combat.source_skill_active(actor, simulation_tick)
	if session.hp <= 0 or not fighter.combat_stance or session.has("bow_aim_tick") or combat_intents.has(actor) \
			or simulation_tick < int(weapon_ready_tick.get(actor, 0)) \
			or (fighter.has("guard_started_tick") and not timing.on_guard) \
			or (active.is_empty() and simulation_tick < int(sword_ready_tick.get(actor, 0))):
		return "action_busy"
	var line := skill.trim_prefix("S_")
	var form: String = reward_service.weapon_definition(weapon_id).get("source_form", fighter.weapon)
	var rule: Dictionary = combat.source_skill_rule(line, rank, form)
	if rule.is_empty():
		return "weapon"
	var blocked: String = combat.source_skill_block_reason(actor, rule, simulation_tick, active)
	if not blocked.is_empty():
		return blocked
	if fighter.stamina < timing.stamina or fighter.energy < timing.energy:
		return "resource"
	if timing.get("requires_counter", false) and simulation_tick >= int(fighter.get("counter_until", 0)):
		return "counter"
	var buffs: Dictionary = fighter.get_or_add("source_skill_buffs", {})
	var consumed_buff: String = timing.get("consume_buff", "")
	if not consumed_buff.is_empty() and simulation_tick >= int(buffs.get(consumed_buff, 0)):
		return "skill_buff_required"
	var origin: Vector3 = session.walker.position
	if not target is String or (target != combat_target and not regional_hunters.has(target)) \
			or combat.monsters.get(target, {}).get("hp", 0) <= 0 or not can_target_monster(origin, target, session.id):
		return "target"
	var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
	var aim := Vector2(point.x - origin.x, point.z - origin.z)
	timing.duration_seconds = timing.duration_by_weapon[form]
	var damage: float = reward_service.stats_for(actor).attack * timing.apply_ratio
	if not combat.start_source_skill(actor, target, aim, simulation_tick, line, rank, form,
			damage, timing, skill, weapon_id):
		return "action_busy"
	fighter.stamina -= int(timing.stamina)
	fighter.energy -= int(timing.energy)
	buffs.erase(consumed_buff)
	for buff: String in timing.get("start_buffs", {}):
		buffs[buff] = simulation_tick + combat.ticks(float(timing.start_buffs[buff]))
	if timing.get("requires_counter", false):
		fighter.erase("counter_until")
	guard_service.end_guard(fighter)
	fighter.guard_facing = aim.normalized()
	sword_chain.erase(actor)
	var attack: Dictionary = combat.attacks[actor]
	session.attack_move_until = attack.ends
	sword_ready_tick[actor] = attack.ends
	broadcast_combat({"type": "S2C_CombatResult", "event": {"type": "attack_started",
		"actor": actor, "instance": target, "tick": simulation_tick, "skill_id": skill,
		"weapon_id": weapon_id, "skill_rank": rank, "source_action_id": timing.source_action_id,
		"source_motion": timing.motion, "act_seconds": timing.duration_seconds,
		"regional": regional_hunters.has(target), "move_lock_seconds": timing.duration_seconds}})
	return "started"


func setup_c2_fixture(workshop: Dictionary) -> void:
	reward_service.workshop = workshop
	var owned := {}
	for index in range(int(workshop.inventory_slots)):
		owned[str(100001 + index)] = {"item_id": workshop.recipe.item_id, "slot": workshop.recipe.slot}
	reward_service.equipment.test_a = owned
	var rule: Dictionary = reward_service.rules.death
	for instance in ["1", "2"]:
		for actor in ["test_a", "test_b"]:
			reward_service.apply_combat_event({"type": "hit", "actor": actor, "instance": instance})
		reward_service.apply_combat_event({"type": "death", "instance": instance, "source_pool": rule.source_pool})


func roster() -> Array[String]:
	var ids: Array[String] = []
	for session: Dictionary in peers.values():
		if not session.id.is_empty():
			ids.append(session.id)
	ids.sort()
	return ids


func broadcast_roster() -> void:
	var ids := roster()
	print("B0_SERVER_ROSTER ", JSON.stringify(ids))
	for peer: WebSocketPeer in peers:
		if not peers[peer].id.is_empty():
			send(peer, {"type": "S2C_Roster", "players": ids})


func poll_client() -> void:
	var now := Time.get_ticks_msec()
	socket.poll()
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN and not hello.is_empty():
		send(socket, hello)
		hello.clear()
		last_ping = now
	while socket.get_available_packet_count() > 0:
		var message := read_packet(socket)
		last_reply = now
		match message.get("type"):
			"S2C_Error":
				if craft_mode and not identity.is_empty() and message.has("command_id"):
					record_workshop_reply(message)
					continue
				if reward_mode and not identity.is_empty() and message.has("command_id"):
					reward_results.append(message)
					if finish_reward_client():
						return
					continue
				if not expected_error.is_empty() and message.get("code") == expected_error:
					print("B0_REJECT ", expected_error)
					get_tree().quit(0)
				else:
					fail("握手被拒绝：%s" % message)
				return
			"S2C_Welcome":
				var point: Array = terrain.markers.smith.position
				var expected := [roundi(point[0] * 100), roundi(point[1] * 100), roundi(point[2] * 100)]
				if movement_mode:
					var offset := 1.4 if stream != null and message.get("id") == "test_b" else 0.0
					var start: CharacterBody3D = get_parent().create_b1_walker(offset)
					if start == null:
						fail("客户端缺少出生走面")
						return
					expected = position_cm(start.position)
					start.queue_free()
				if world_combat:
					var point_cm: Variant = message.get("position_cm")
					if not point_cm is Array or point_cm.size() != 3 or not point_cm.all(is_integer_coordinate):
						fail("自由港战斗缺少出生坐标")
						return
					expected = point_cm
				if message.get("version") != VERSION or message.get("collision_sha256") != digest \
						or message.get("zone_id") != terrain.zone_id or message.get("field_id") != terrain.field_id \
						or not position_matches(message.get("position_cm"), expected) or message.get("id") not in ["test_a", "test_b"]:
					fail("服务端地图、身份或坐标与样板数据不符")
					return
				identity = message.id
				print("B0_WELCOME ", JSON.stringify(message))
				if craft_mode:
					workshop_ids = message.workshop
					workshop_route = get_parent().smith_route_points(terrain)
					workshop_route.push_front(Vector2(terrain.walk_x, -8.0))
					send(socket, {"type": "C2S_RecipeQuery"}.merged(workshop_ids))
					if tutorial_mode:
						tutorial_id = message.quest_id
						tutorial_base_stats = message.stats
						var view := get_parent().get_node_or_null("CombatView")
						if view != null:
							view.show_workshop_stats(tutorial_base_stats)
						send_tutorial_action("9100", "accept")
			"S2C_Roster":
				var players: Variant = message.get("players")
				print("B0_CLIENT_ROSTER ", JSON.stringify(players))
				if players is Array and players.size() == 2 and "test_a" in players and "test_b" in players:
					if combat_mode and not world_combat and not roster_ok:
						send(socket, {"type": "C2S_Attack", "target": "1"})
					roster_ok = true
			"S2C_CombatResult":
				if combat_mode:
					var event: Dictionary = message.event
					if craft_mode:
						continue
					if online_respawn:
						handle_respawn_test_event(event)
						continue
					if live_combat:
						live_events.append(event)
						if event.type == "hit":
							live_hit = true
						if event.type == "monster_resolve" and event.hit and (live_hit or obstacle_mode):
							flee = true
						if event.type == "monster_home":
							print("B2_LIVE_CLIENT ", JSON.stringify({"observer": identity, "events": live_events}))
							get_tree().quit(0)
							return
						continue
					if ai_mode and event.type in ["monster_windup", "monster_resolve"]:
						var preview := get_parent().get_node_or_null("CombatView")
						if preview != null:
							preview.apply_monster_event(event)
							if event.type == "monster_windup" and event.attack == 1 and event.target == identity:
								save_stream_shot("res://b2_attack_warning.png")
						ai_events.append(event)
						if event.target == identity:
							retreat = event.type == "monster_windup" and event.attack == 1
						if encounter_mode and event.type == "monster_resolve" and event.attack == 1:
							counter_open = true
						if not encounter_mode and event.type == "monster_resolve" and event.attack == 2:
							print("B2_AI_CLIENT ", JSON.stringify({"observer": identity, "events": ai_events}))
							get_tree().quit(0)
							return
					var combat_view := get_parent().get_node_or_null("CombatView")
					if combat_view != null and event.type in ["part_break", "death"]:
						combat_view.apply_monster_event(event)
					if event.type == "hit" and event.actor == identity:
						send(socket, {"type": "C2S_Attack", "target": event.instance})
					if (encounter_mode or normal_combat) and event.type == "hit":
						encounter_hitters[event.actor] = true
					if event.type in ["part_break", "death"]:
						combat_events.append(event)
					if event.type == "death":
						if normal_combat:
							var hitters := encounter_hitters.keys()
							hitters.sort()
							print("B2_NORMAL_HITTERS ", JSON.stringify(hitters))
						if encounter_mode:
							var hitters := encounter_hitters.keys()
							hitters.sort()
							print("B2_ENCOUNTER ", JSON.stringify({"observer": identity, "events": ai_events + combat_events, "hitters": hitters}))
						print("B2_NETWORK ", JSON.stringify({"observer": identity, "events": combat_events}))
						if reward_mode:
							reward_combat_done = true
							if finish_reward_client():
								return
							continue
						if combat_view != null:
							set_process(false)
							await get_tree().create_timer(0.8).timeout
							get_tree().quit(0 if await save_combat_shot() else 1)
						else:
							get_tree().quit(0)
						return
			"S2C_StateSync":
				if craft_mode:
					drive_workshop_client(message)
					continue
				if world_combat and not combat_ready_sent and message.get("combat_ready", false):
					combat_ready_sent = true
					print("B2_APPROACH ", JSON.stringify({"observer": identity, "positions": message.positions, "tick": message.tick}))
					send(socket, {"type": "C2S_Attack", "target": "1"})
				if stream != null and not stream.update_view(message.positions, identity, message.monster):
					fail("进区前碰撞未就绪，或固定怪物实例发生变更")
					return
				if shot_requested and stream != null and stream.saw_pair and not pair_shot_saved:
					pair_shot_saved = true
					save_stream_shot("res://b1_pair_" + identity + ".png")
				if movement_mode and expected_error.is_empty() and check_crossing(message):
					return
			"S2C_Pong":
				pong_ok = true
				print("B0_PONG ", identity)
				if d1_mode and is_integer_coordinate(message.get("sent_ms")):
					d1_rtt_ms.append(now - float(message.sent_ms))
			"S2C_RewardAvailable":
				if craft_mode:
					send(socket, {"type": "C2S_Pickup", "command_id": message.reward_id, "reward_id": message.reward_id})
				elif reward_mode:
					if not reward_notice.is_empty():
						fail("同一事件收到多份领取通知")
						return
					reward_notice = message
					request_reward_replays(message.reward_id)
			"S2C_AssetGranted":
				if craft_mode:
					workshop_receipts[message.reward_id] = message
				elif reward_mode:
					reward_results.append(message)
					if finish_reward_client():
						return
			"S2C_Recipe":
				if craft_mode:
					workshop_craft_messages.append(message)
					var request := {"type": "C2S_Craft", "command_id": "9000", "recipe_version": message.recipe_version}.merged(workshop_ids)
					send(socket, request)
					send(socket, request)
					request.command_id = "9001"
					send(socket, request)
			"S2C_CraftResult":
				if craft_mode:
					record_workshop_reply(message)
			"S2C_EquipResult", "S2C_QuestResult":
				if tutorial_mode:
					record_workshop_reply(message)
	# 错误文本帧与关闭帧可能在同一次轮询到达，先消费队列再判定关闭。
	if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED or now - last_reply >= TIMEOUT_MS:
		fail("连接未在时限内完成验证")
		return
	if socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if movement_mode and roster_ok and identity == "test_a" and now - last_move_sent >= 100:
		send(socket, {"type": "C2S_Move", "x": 0, "z": -1 if crossed_gate and not returned_once else 1})
		last_move_sent = now
	if live_combat and roster_ok and now - last_move_sent >= 100:
		send(socket, {"type": "C2S_Move", "x": 0, "z": 1 if flee else 0})
		if not flee and not obstacle_mode and (not online_respawn or normal_can_attack):
			send(socket, {"type": "C2S_Attack", "target": "1"})
		last_move_sent = now
	if ai_mode and not live_combat and roster_ok and now - last_move_sent >= 100:
		var direction := 1 if retreat else 0
		if encounter_mode and counter_open and not combat_ready_sent:
			direction = -1
		send(socket, {"type": "C2S_Move", "x": 0, "z": direction})
		last_move_sent = now
	if world_combat and not craft_mode and not ai_mode and roster_ok and not combat_ready_sent and now - last_move_sent >= 100:
		send(socket, {"type": "C2S_Move", "x": 0, "z": -1})
		last_move_sent = now
	if not identity.is_empty() and now - last_ping >= (1000 if d1_mode else PING_MS):
		send(socket, {"type": "C2S_Ping", "sent_ms": now} if d1_mode else {"type": "C2S_Ping"})
		last_ping = now
	if not movement_mode and not combat_mode and expected_error.is_empty() and not identity.is_empty() and roster_ok and pong_ok:
		print("B0_CONNECTED ", identity, " roster=2 pong=ok")
		get_tree().quit(0)


func advance_monster_ai(delta: float) -> void:
	simulation_tick += 1
	if not respawn_check.is_empty() and not verify_respawn_collision():
		return
	var players := {}
	for session: Dictionary in peers.values():
		if session.id.is_empty():
			continue
		var direction: Vector2 = session.direction if Time.get_ticks_msec() - int(session.move_seen) < 1000 else Vector2.ZERO
		if encounter_mode and counter_open and session.walker.position.z <= combat_origin.z + 5.6:
			direction = Vector2.ZERO
		get_parent().move_probe_walker(session.walker, direction * get_parent().WALK_SPEED, delta, step_height)
		players[session.id] = session
	if players.size() != 2 and not live_combat:
		return
	if obstacle_mode and not obstacle_validated:
		if players.size() != 2 or NavigationServer3D.map_get_iteration_id(monster_ai.navigation_map) == 0:
			return
		var target: Vector3 = players.test_a.walker.position
		if monster_ai.clear_path(get_parent(), monster_walker.position, target, get_parent().FIXTURE_LAYER):
			fail("追击起点到玩家的路线未被专项障碍挡住")
			return
		var route := NavigationServer3D.map_get_path(monster_ai.navigation_map, monster_walker.position, target, true)
		print("B2_OBSTACLE_PATH ", route)
		if route.size() < 3 or route[-1].distance_to(target) > 1.0:
			fail("导航未返回到障碍另一侧的完整路线")
			return
		obstacle_validated = true
	if live_combat and combat.monsters[combat_target].hp <= 0:
		if online_respawn:
			advance_online_respawn()
		return
	if encounter_mode and counter_open:
		var snapshot := {}
		var positions := {}
		var ready := true
		for id: String in players:
			var point: Vector3 = players[id].walker.position
			snapshot[id] = position_cm(point)
			positions[id] = point
			ready = ready and point.z <= combat_origin.z + 5.6
		if simulation_tick % 6 == 0:
			broadcast_combat({"type": "S2C_StateSync", "positions": snapshot, "combat_ready": ready, "tick": simulation_tick})
		settle_player_attacks(positions, ready)
		return
	var previous_z := monster_walker.position.z
	monster_ai.spell_speed_factor = monster_spell_speed(combat_target)
	var event: Dictionary = monster_ai.advance(get_parent(), monster_walker, players, simulation_tick, delta, step_height)
	combat_volumes.position = monster_walker.position
	if obstacle_mode:
		var center_z := combat_origin.z + OBSTACLE_FORWARD
		if simulation_tick % 60 == 0:
			print("B2_OBSTACLE_POSITION ", monster_walker.position)
		if previous_z <= center_z and monster_walker.position.z > center_z:
			obstacle_clearance.chase = roundi(absf(monster_walker.position.x - combat_origin.x) * 100)
		elif monster_ai.returning and previous_z >= center_z and monster_walker.position.z < center_z:
			obstacle_clearance["return"] = roundi(absf(monster_walker.position.x - combat_origin.x) * 100)
		if event.get("type") == "monster_return" and monster_ai.clear_path(
				get_parent(), monster_walker.position, combat_origin, get_parent().FIXTURE_LAYER):
			fail("脱战点到出生点的直线未被专项障碍挡住")
			return
		if event.get("type") == "monster_home":
			print("B2_OBSTACLE_ROUTE ", JSON.stringify(obstacle_clearance))
	if not event.is_empty():
		event.instance = combat_target
		print("B2_AI_SERVER ", JSON.stringify(event))
		broadcast_combat({"type": "S2C_CombatResult", "event": event})
		# 同场验收固定第一轮后的反击窗口，便于复验整条结算链。
		if encounter_mode and event.type == "monster_resolve" and not event.hit:
			counter_open = true
			combat_origin = monster_walker.position
	if live_combat:
		advance_live_attacks(players)


func advance_live_attacks(players: Dictionary) -> void:
	if monster_ai.returning or monster_ai.target_id.is_empty():
		combat_intents.clear()
		combat.attacks.clear()
		return
	var positions := {}
	for id: String in players:
		var session: Dictionary = players[id]
		if session.hp <= 0:
			continue
		positions[id] = session.walker.position
		if combat_intents.erase(id):
			var offset: Vector3 = monster_walker.position - session.walker.position
			combat.start_attack(id, combat_target, Vector2(offset.x, offset.z), simulation_tick)
	var resolver := func(actor, target, aim, broken):
		var from: Vector3 = positions[actor] + Vector3.UP * (1.1 if normal_combat else 1.8)
		var to: Vector3 = from + Vector3(aim.x, 0, aim.y) * combat.REACH
		return combat_volumes.strike(from, to, target, broken, 1 | get_parent().CL2_LAYER)
	for event: Dictionary in combat.advance(simulation_tick, positions, resolver):
		print("B2_AI_SERVER ", JSON.stringify(event))
		broadcast_combat({"type": "S2C_CombatResult", "event": event})
		if online_respawn and event.type == "death":
			combat_intents.clear()
			combat.attacks.clear()
			combat_volumes.queue_free()
			monster_walker.queue_free()


func advance_online_respawn() -> void:
	for event: Dictionary in combat.advance(simulation_tick, {}):
		combat_target = event.instance
		combat_volumes = load("res://b2_hit_volumes.gd").new()
		combat_volumes.position = combat_origin
		get_parent().add_child(combat_volumes)
		combat_volumes.add_capsules(combat.definitions.normal, combat_target, monster_size_multiplier)
		monster_walker = get_parent().make_walker(combat_origin, 1 | get_parent().CL2_LAYER, false, monster_size_multiplier)
		monster_ai = load("res://b2_monster_ai.gd").new()
		monster_ai.windup_ticks = combat.ticks(combat.params.monster_windup)
		monster_ai.damage = int(combat.params.monster_atk_normal)
		monster_ai.home = combat_origin
		event.hp = combat.monsters[combat_target].hp
		event.part_damage = combat.monsters[combat_target].part_damage
		respawn_check = event


func verify_respawn_collision() -> bool:
	var from := combat_origin + Vector3(0, 1.1, 2)
	var to := from - Vector3.BACK * 4.0
	if combat_volumes.strike(from, to, respawn_check.instance, false, 0) != 0 \
			or combat_volumes.strike(from, to, respawn_check.previous, false, 0) != -1:
		fail("刷新后的原胶囊未关联新实例")
		return false
	print("B2_RESPAWN_COLLISION ", respawn_check.instance)
	print("B2_AI_SERVER ", JSON.stringify(respawn_check))
	broadcast_combat({"type": "S2C_CombatResult", "event": respawn_check})
	respawn_check = {}
	return true


func handle_respawn_test_event(event: Dictionary) -> void:
	if event.type == "stale_target" and not observed_respawn:
		return
	live_events.append(event)
	if event.type == "monster_resolve" and event.hit:
		normal_can_attack = true
	if event.type == "death":
		normal_can_attack = false
	if event.type == "respawn":
		observed_respawn = true
		send(socket, {"type": "C2S_Attack", "target": event.previous})
	if event.type == "stale_target":
		print("B2_RESPAWN_CLIENT ", JSON.stringify({"observer": identity, "events": live_events}))
		get_tree().quit(0)


func advance_combat(delta: float) -> void:
	simulation_tick += 1
	if playable_mode and reward_service.early_guide_enabled:
		for actor: String in roster():
			var progress: Dictionary = reward_service.growth_state(actor)
			var level := int(progress.level)
			if level in [10, 20, 30] and progress.get("trial_state") == "active" and not isolated_trials.values().has(actor):
				var marker: Array = terrain.plains.quest_markers.objective.position
				var point: Vector3 = get_parent().b2_floor_at(float(marker[0]), float(marker[2]) + 6.0)
				if point.is_finite():
					isolated_trials[spawn_regional_monster(point, "trial_" + str(level))] = actor
	if workshop_open and combat_target.is_empty() and playable_mode and reward_service.growth_config.has("trial"):
		for actor: String in roster():
			if reward_service.early_guide_enabled and int(reward_service.growth_state(actor).level) <= 30:
				continue
			if field_preview and not reward_service.early_guide_enabled \
					and reward_service.tutorials.get(actor, {}).get("state") != "completed":
				continue
			if reward_service.growth_state(actor).get("trial_state") == "active":
				trial_actor = actor
				spawn_growth_encounter()
				break
	var positions := {}
	for id: String in roster():
		positions[id] = Vector2(0, 0)
	var ready := positions.size() == 2
	if world_combat:
		var snapshot := {}
		var arrivals := {}
		var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
		var approach_scale := monster_multiplier("normal" if normal_combat else "elite")
		var approach_z: float = combat_origin.z + combat.REACH + (0.2 if normal_combat else 2.6) * approach_scale
		for session: Dictionary in peers.values():
			if session.id.is_empty():
				continue
			refresh_expired_equipment_effects(session, now_ms)
			var walker: CharacterBody3D = session.walker
			var direction := Vector2.ZERO
			if session.has("move_queue"):
				# 每个服务端物理帧只消费一条输入，积压也不会加速角色。
				if not session.move_queue.is_empty():
					direction = session.move_queue.pop_front()
					session.move_applied += 1
			elif (playable_mode or workshop_open or not session.combat_ready) and Time.get_ticks_msec() - int(session.move_seen) < 1000:
				direction = session.direction
			if d1_mode and workshop_open and not workshop_route.is_empty():
				var offset := Vector2(walker.position.x, walker.position.z)
				while session.workshop_step < workshop_route.size() and offset.distance_to(workshop_route[session.workshop_step]) <= 0.075:
					session.workshop_step += 1
				var arrived: bool = session.workshop_step == workshop_route.size()
				arrivals[session.id] = arrived
				direction = Vector2.ZERO if arrived else (workshop_route[session.workshop_step] - offset).limit_length(get_parent().WALK_SPEED * delta) / (get_parent().WALK_SPEED * delta)
			if hunt_demo and simulation_tick < int(session.get("attack_move_until", 0)):
				direction = Vector2.ZERO
			if session.has("guard_fighter"):
				var fighter: Dictionary = session.guard_fighter
				if not direction.is_zero_approx():
					fighter.guard_facing = direction.normalized()
				fighter.hp = session.hp
				fighter.guarding = fighter.has("guard_started_tick")
				fighter.in_combat = combat.attacks.has(session.id) or fighter.get("regional_combat", false)
				fighter.resource_max.hp = session.hp
				guard_recovery.advance(delta, fighter, fighter.resource_max, fighter.resource_rates)
			get_parent().move_probe_walker(walker, direction * get_parent().WALK_SPEED, delta, step_height)
			session.combat_ready = absf(walker.position.z - approach_z) <= 0.16 if craft_mode else walker.position.z <= approach_z
			ready = ready and session.combat_ready
			positions[session.id] = walker.position
			snapshot[session.id] = position_cm(walker.position)
		if not bow_trial.is_empty() and normal_combat and not combat_target.is_empty():
			advance_bow_trial_monster(delta)
		elif source_monster_stats and source_monster_engaged and not combat_target.is_empty():
			advance_source_teaching_monster(delta)
		if not regional_hunters.is_empty() or not regional_respawns.is_empty():
			advance_regional_hunt(delta)
		if simulation_tick % 6 == 0:
			var state := {"type": "S2C_StateSync", "positions": snapshot, "combat_ready": ready, "tick": simulation_tick}
			if field_preview:
				var fields := {}
				for actor: String in positions:
					var point: Vector3 = positions[actor]
					if PLAINS_ENTRY.contains_plains(terrain, point):
						fields[actor] = PLAINS_ENTRY.PLAINS_FIELD_ID
					else:
						fields[actor] = REED_HUNT.FIELD_ID if REED_HUNT.contains(terrain, point) else terrain.field_id
				state.fields = fields
				if terrain.get("plains", {}).has("quest_markers"):
					state.regional_hp = {}
					for session: Dictionary in peers.values():
						if not session.id.is_empty():
							state.regional_hp[session.id] = session.get("hp", 0) if session.has("hp_max") \
								else session.get("regional_hp", int(combat.params.char_hp))
				state.ranged_z = (monster_ai.home.z if not bow_trial.is_empty() and normal_combat else combat_origin.z) + 8.0
				if not bow_trial.is_empty():
					state.bow_trial_monster_moving = normal_combat and not monster_ai.home.is_equal_approx(combat_origin)
					state.bow_trial_hp = {}
					for session: Dictionary in peers.values():
						if not session.id.is_empty():
							state.bow_trial_hp[session.id] = session.hp
			if craft_mode:
				state.workshop_open = workshop_open
				state.combat_target = combat_target
				state.approach_z = approach_z
				if playable_mode:
					var target: Dictionary = combat.monsters.get(combat_target, {})
					state.hunt_available = not target.is_empty()
					state.monster_position_cm = [] if target.is_empty() else position_cm(combat_origin)
					state.monster_hp = target.get("hp", 0)
					state.monster_broken = target.get("broken", false)
					state.monster_role = target.get("role", "")
					var hands := {}
					var swords := {}
					for actor: String in positions:
						var hand_item: String = reward_service.slots.get(actor, {}).get("hands", "")
						hands[actor] = reward_service.equipment.get(actor, {}).get(hand_item, {}).get("item_id") == "I_62134900"
						var item: String = reward_service.slots.get(actor, {}).get("rweapon", "")
						swords[actor] = reward_service.equipment.get(actor, {}).get(item, {}).get("item_id") == "I_00073000"
					state.hands_equipped = hands
					if not copper_sites.is_empty():
						state.pirate_sword_equipped = swords
					if reward_service.growth_config.has("bow"):
						var weapons := {}
						for actor: String in positions:
							weapons[actor] = reward_service.growth_state(actor).weapon_id
						state.weapons = weapons
				if d1_mode:
					state.workshop_arrivals = arrivals
				if simulation_tick % 300 == 0:
					print("C1_WORKSHOP_WALK ", JSON.stringify(state))
			var instances := monster_interest_instances() if playable_mode else {}
			for peer: WebSocketPeer in peers:
				var session: Dictionary = peers[peer]
				# 物理步可能先于网络处理，发送扇区事件前先接收对端的关闭状态。
				peer.poll()
				if session.id.is_empty() or peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
					continue
				# 客户端加载区块时暂缓重复快照，让进入、退出和奖励消息保留发送空间。
				if playable_mode and peer.get_current_outbound_buffered_amount() > peer.outbound_buffer_size / 4:
					continue
				var visible_state := state.duplicate() if playable_mode else state
				if session.has("move_queue"):
					var walker: CharacterBody3D = session.walker
					visible_state.move_ack = {"sequence": session.move_applied, "vertical_speed": walker.velocity.y,
						"grounded": walker.is_on_floor()}
				else:
					visible_state.erase("move_ack")
				if session.has("guard_fighter"):
					var fighter: Dictionary = session.guard_fighter
					visible_state.guard_action_id = fighter.get("guard_action", "")
					visible_state.guard_shield_item_id = fighter.shield_item_id
					visible_state.counter_ticks = maxi(0, int(fighter.get("counter_until", 0)) - simulation_tick)
					visible_state.massive_strike_cooldown_ticks = maxi(0, int(fighter.get("ready_at", 0)) - simulation_tick)
				if playable_mode:
					if session.has("hp_max"):
						visible_state.health = {"current": session.hp, "maximum": session.hp_max}
					update_monster_interest(peer, session, visible_state, instances)
				send(peer, visible_state)
	if not workshop_open or not trial_actor.is_empty() or practice_hunt or not regional_hunters.is_empty():
		settle_player_attacks(positions, ready)


func can_target_monster(observer: Vector3, id: String, actor: String) -> bool:
	if isolated_trials.has(id) and isolated_trials[id] != actor:
		return false
	var monster: Dictionary = combat.monsters[id]
	var point: Vector3 = combat_origin if id == combat_target else monster.world_position
	if regional_hunters.has(id) and not PLAINS_ENTRY.contains_plains(terrain, observer):
		return false
	var definition: Dictionary = combat.definitions[monster.role]
	if definition.has("hunt_level") and int(reward_service.growth_state(actor).level) < int(definition.hunt_level):
		return false
	return MONSTER_INTEREST.contains(observer, point, definition.get("huge", false))


func register_gather_sites(pool: String, title: String, offsets: Dictionary) -> void:
	for site: String in offsets:
		var offset: Array = offsets[site]
		var point: Vector3 = get_parent().b2_floor_at(float(terrain.walk_x) + offset[0], REED_HUNT.south_edge(terrain) - offset[1])
		if not point.is_finite():
			continue
		copper_sites[site] = position_cm(point)
		gather_site_titles[site] = title
		reward_service.gather_site_pools[site] = pool
		reward_service.guide_sources[pool] = title


func spawn_regional_hunt() -> bool:
	var marker: Array = terrain.plains.quest_markers.objective.position
	for side: float in [-1.0, 1.0]:
		var point: Vector3 = get_parent().b2_floor_at(float(marker[0]) + side * 1.65, float(marker[2]) - 1.25)
		if not point.is_finite():
			return false
		spawn_regional_monster(point)
	return true


func spawn_source_spiders() -> bool:
	var count := 0
	for spawn: Dictionary in terrain.plains.source_hunt.spawns:
		var point: Vector3 = get_parent().b2_floor_at(float(spawn.position[0]), float(spawn.position[2]))
		if point.is_finite():
			spawn_regional_monster(point, "spider03")
			count += 1
	print("PLAINS SOURCE SPIDERS ", count, "/", terrain.plains.source_hunt.spawns.size())
	return count == terrain.plains.source_hunt.spawns.size()


func spawn_staged_book_hunt() -> bool:
	var marker: Array = terrain.plains.quest_markers.objective.position
	var placements := {"book_118640": Vector2(-6.0, -4.0), "book_119104": Vector2(6.0, -4.0)}
	var points := {}
	for role: String in placements:
		var offset: Vector2 = placements[role]
		var point: Vector3 = get_parent().b2_floor_at(float(marker[0]) + offset.x, float(marker[2]) + offset.y)
		if not point.is_finite() or not PLAINS_ENTRY.contains_plains(terrain, point):
			return false
		points[role] = point
	for role: String in points:
		spawn_regional_monster(points[role], role)
	return true


func spawn_regional_monster(point: Vector3, role := "normal") -> String:
	var id: String = combat.spawn(role, Vector2(point.x, point.z))
	var definition: Dictionary = combat.definitions[role]
	combat.monsters[id].world_position = point
	var multiplier := monster_multiplier(role)
	var rig_size := multiplier * float(definition.get("rig_scale", 1.0))
	var walker: CharacterBody3D = get_parent().make_walker(point, 1 | get_parent().CL2_LAYER, false, rig_size)
	var volume: Node3D = preload("res://b2_hit_volumes.gd").new()
	walker.add_child(volume)
	volume.add_capsules(definition, id, multiplier)
	var ai := preload("res://b2_monster_ai.gd").new()
	ai.home = point
	ai.damage = int(definition.get("damage", combat.params.monster_atk_normal))
	ai.damage_max = int(definition.get("damage_max", ai.damage))
	if source_monster_stats:
		ai.physical_source_level = int(definition.get("source_level", 0))
	if definition.get("rig") == "spider03":
		ai.physical_source_level = int(definition.get("source_level", 0))
		ai.guard_attack = definition.get("guard_attack", {})
		ai.guard_impact = guard_impact
	ai.chase_speed = float(definition.get("speed", ai.chase_speed))
	ai.windup_ticks = combat.ticks(float(definition.get("windup_seconds", combat.params.monster_windup)))
	regional_hunters[id] = {"walker": walker, "volume": volume, "ai": ai, "engaged": false}
	return id


func spawn_additional_hunters(hunters: Dictionary) -> bool:
	var marker: Array = terrain.plains.quest_markers.objective.position
	for role: String in hunters:
		var offset: Array = hunters[role].offset
		var point: Vector3 = get_parent().b2_floor_at(float(marker[0]) + offset[0], float(marker[2]) + offset[1])
		if not point.is_finite() or not PLAINS_ENTRY.contains_plains(terrain, point):
			printerr("新增猎物刷点不可用 ", role)
			return false
		spawn_regional_monster(point, role)
	print("SOURCE HUNT ROSTER ", hunters.size())
	return true


func spawn_starter_hunters(hunters: Dictionary) -> bool:
	var marker: Array = terrain.plains.quest_markers.quest_npc.position
	var count := 0
	for role: String in hunters:
		for offset: Array in hunters[role].offsets:
			var point: Vector3 = get_parent().b2_floor_at(float(marker[0]) + offset[0], float(marker[2]) + offset[1])
			if not point.is_finite() or not PLAINS_ENTRY.contains_plains(terrain, point):
				printerr("开荒怪刷点不可用 ", role, " ", offset)
				return false
			if starter_hunt_position.is_empty():
				starter_hunt_position = position_cm(point)
			spawn_regional_monster(point, role)
			count += 1
	print("STARTER HUNT ROSTER ", count)
	return true


func monster_multiplier(role: String) -> float:
	var definition: Dictionary = combat.definitions[role]
	var default_tier := "elite" if role == "book_119104" else "normal"
	return float(monster_size_by_tier.get(definition.get("size_tier", default_tier), monster_size_multiplier))


func advance_regional_hunt(delta: float) -> void:
	var waiting := []
	for spawn: Dictionary in regional_respawns:
		if simulation_tick >= spawn.tick:
			spawn_regional_monster(spawn.home, spawn.role)
		else:
			waiting.append(spawn)
	regional_respawns = waiting
	var players := {}
	var sessions := {}
	var max_hp := int(combat.params.char_hp)
	for session: Dictionary in peers.values():
		if not session.id.is_empty() and PLAINS_ENTRY.contains_plains(terrain, session.walker.position):
			sessions[session.id] = session
			players[session.id] = {"walker": session.walker, "hp": session.hp if session.has("hp_max") else session.get("regional_hp", max_hp)}
			if session.has("hp_max"):
				var victim: Dictionary = players[session.id]
				victim.armor_points = session.armor_points
				victim.toughness_physical_reduction = session.toughness_physical_reduction
				victim.combat_level = maxi(1, int(reward_service.growth_state(session.id).level))
				if session.has("guard_fighter"):
					victim.guard_fighter = session.guard_fighter
					session.guard_fighter.regional_combat = false
	for id: String in regional_hunters:
		var hunter: Dictionary = regional_hunters[id]
		var owner: String = isolated_trials.get(id, "")
		var targets := players if owner.is_empty() else ({owner: players[owner]} if players.has(owner) else {})
		if not hunter.engaged:
			if regional_aggro_radius <= 0.0:
				continue
			var walker: CharacterBody3D = hunter.walker
			var closest := regional_aggro_radius
			for actor: String in targets:
				var victim: Dictionary = targets[actor]
				var point: Vector3 = victim.walker.position
				var distance := walker.position.distance_to(point)
				if victim.hp > 0 and distance <= closest and can_target_monster(point, id, actor) \
						and hunter.ai.clear_path(get_parent(), walker.position, point, walker.collision_mask):
					closest = distance
					hunter.ai.target_id = actor
			if hunter.ai.target_id.is_empty():
				continue
			hunter.engaged = true
		hunter.ai.spell_speed_factor = monster_spell_speed(id)
		var event: Dictionary = hunter.ai.advance(get_parent(), hunter.walker, targets, simulation_tick, delta, step_height)
		var fighter: Dictionary = players.get(hunter.ai.target_id, {}).get("guard_fighter", {})
		if not fighter.is_empty():
			fighter.regional_combat = true
		combat.monsters[id].world_position = hunter.walker.position
		if event.is_empty():
			continue
		event.instance = id
		event.regional = true
		if event.type == "monster_home":
			hunter.engaged = false
		if event.type == "monster_resolve" and event.hit and event.hp <= 0:
			var victim_fighter: Dictionary = players.get(event.target, {}).get("guard_fighter", {})
			if not victim_fighter.is_empty():
				guard_service.end_guard(victim_fighter)
				victim_fighter.erase("counter_until")
		broadcast_combat({"type": "S2C_CombatResult", "event": event})
	var any_engaged := regional_hunters.values().any(func(hunter: Dictionary): return hunter.engaged)
	for id: String in sessions:
		var session: Dictionary = sessions[id]
		if session.has("hp_max"):
			session.hp = players[id].hp if any_engaged else session.hp_max
		else:
			session.regional_hp = players[id].hp if any_engaged else max_hp
	for session: Dictionary in peers.values():
		if not session.id.is_empty() and not sessions.has(session.id):
			session.erase("regional_hp")
			if session.has("guard_fighter"):
				session.guard_fighter.regional_combat = false


func monster_interest_instances() -> Dictionary:
	var instances := {}
	for id: String in combat.monsters:
		var instance: Dictionary = combat.monsters[id]
		# 教学怪沿用真实走位。区域刷怪可为每个实例提供自己的世界坐标。
		var point: Variant = combat_origin if id == combat_target else instance.get("world_position")
		if not point is Vector3:
			continue
		var role: String = instance.role
		instances[id] = {"position": point, "huge": combat.definitions[role].get("huge", false),
			"view": {"combat_target": id, "monster_role": role, "monster_position_cm": position_cm(point),
			"monster_hp": instance.hp, "monster_broken": instance.broken, "regional": regional_hunters.has(id),
			"rig": combat.definitions[role].get("rig", ""),
			"rig_scale": combat.definitions[role].get("rig_scale", 1.0),
			"size_multiplier": monster_multiplier(role),
			"monster_title": combat.definitions[role].get("title", "")}}
	return instances



func update_monster_interest(peer: WebSocketPeer, session: Dictionary, state: Dictionary, instances: Dictionary) -> void:
	var previous: Dictionary = session.get("visible_monsters", {})
	var visible := MONSTER_INTEREST.visible_instances(session.walker.position, instances)
	for id: String in visible.keys():
		if isolated_trials.has(id) and isolated_trials[id] != session.id:
			visible.erase(id)
			continue
		var role: String = visible[id].view.monster_role
		var level := int(combat.definitions[role].get("hunt_level", 0))
		if level > 0 and int(reward_service.growth_state(session.id).level) < level:
			visible.erase(id)
	var views := {}
	for id: String in previous:
		if not visible.has(id):
			var reason := "aoi" if instances.has(id) else "removed"
			send(peer, {"type": "S2C_MonsterOut", "instance": id, "reason": reason})
	for id: String in visible:
		var instance: Dictionary = visible[id]
		views[id] = instance.view
		if not previous.has(id):
			send(peer, {"type": "S2C_MonsterIn", "huge": instance.huge, "primary": id == combat_target}.merged(instance.view))
	session.visible_monsters = views
	state.visible_monsters = views
	# 教学按钮和旧走测继续读取当前剧情目标。
	if not visible.has(combat_target):
		state.combat_target = ""
		for key in ["monster_role", "monster_position_cm", "monster_hp", "monster_broken", "bow_trial_monster_moving"]:
			state.erase(key)


func spawn_growth_encounter() -> void:
	combat_target = combat.spawn("elite", Vector2.ZERO)
	if source_monster_stats:
		combat.monsters[combat_target].hp = int(combat.params.monster_hp_elite)
	if is_instance_valid(combat_volumes):
		combat_volumes.queue_free()
	combat_volumes = load("res://b2_hit_volumes.gd").new()
	combat_volumes.position = combat_origin
	get_parent().add_child(combat_volumes)
	combat_volumes.add_capsules(combat.definitions.elite, combat_target, monster_multiplier("elite"))


func resolve_player_hit_damage(attack: Dictionary) -> Dictionary:
	var damage: float = attack.damage
	var magical: bool = attack.has("spell")
	var weapon: String = guard_service.profile.weapon_forms.get(attack.weapon_id, "") if guard_service != null else ""
	if not weapon.is_empty() and massive_strike != null:
		for session: Dictionary in peers.values():
			if session.id == attack.actor and session.has("guard_fighter"):
				damage *= massive_strike.counter_damage_factor(session.guard_fighter, weapon, attack.skill_id, simulation_tick, magical)
				break
	if magical:
		var monster: Dictionary = combat.monsters[attack.target]
		var definition: Dictionary = combat.definitions[monster.role]
		var spell: Dictionary = attack.spell
		var victim := {"level": maxi(1, int(definition.get("source_level", 1))), "resists": definition.get("resists", {})}
		var outcome: Dictionary = combat.resolve_attribute_hit(damage, "magic", spell.attacker, victim, spell.resist,
			spell.critical_enabled, randf() * 100.0, randf() * 100.0)
		var slow: Dictionary = spell.get("slow", {})
		if not slow.is_empty() and outcome.damage > 0:
			var resisted: Dictionary = combat.resolve_attribute_hit(1, "magic", spell.attacker, victim, slow.resist,
				false, randf() * 100.0, 100.0)
			var previous: Dictionary = monster.get("spell_slow", {})
			if resisted.resisted.is_empty() and (simulation_tick >= int(previous.get("ends", 0)) \
					or int(slow.power) >= int(previous.get("power", 0))):
				outcome.spell_slow_id = slow.id
				monster.spell_slow = {"factor": slow.factor, "power": slow.power,
					"ends": simulation_tick + combat.ticks(slow.seconds)}
		return outcome
	var target: Dictionary = combat.monsters.get(attack.target, {})
	if source_monster_stats and not target.is_empty() and (attack.target != combat_target or (trial_actor.is_empty() and not practice_hunt)):
		var definition: Dictionary = combat.definitions[target.role]
		if definition.has("armor_points"):
			var debuff: Dictionary = target.get("source_armor_debuff", {})
			if not debuff.is_empty() and simulation_tick < int(debuff.ends):
				var reduced := roundi(int(definition.armor_points) * (1.0 + float(debuff.physical) * int(debuff.stacks)))
				definition = definition.merged({"armor_points": maxi(0, reduced)}, true)
			var level := int(attack.get("attacker_level", reward_service.growth_state(attack.actor).level))
			damage *= combat.source_monster_physical_factor(level, attack.weapon_id, definition)
	if attack.weapon_id == "W_0008" and not target.is_empty() and reward_service.early_guide_enabled:
		var stats: Dictionary = reward_service.stats_for(attack.actor)
		if float(stats.get("dual_physical_critical_percent", 0.0)) > 0.0:
			var source_level: int = combat.definitions[target.role].get("source_level", 1)
			var level := maxi(1, int(reward_service.growth_state(attack.actor).level))
			return combat.resolve_attribute_hit(damage, "physical",
				{"level": level, "base_physical_critical_percent": stats.base_physical_critical_percent},
				{"level": maxi(1, source_level)}, {}, true, 100.0, randf() * 100.0)
	return {"damage": damage}


func monster_spell_speed(id: String) -> float:
	var monster: Dictionary = combat.monsters.get(id, {})
	var factor := 1.0
	for key in ["spell_slow", "bow_slow"]:
		var slow: Dictionary = monster.get(key, {})
		if simulation_tick < int(slow.get("ends", 0)):
			factor = minf(factor, float(slow.factor))
	return factor


func settle_player_attacks(positions: Dictionary, ready: bool) -> void:
	# 双人对照等待两条独立意图，再在同一物理帧开招。
	if playable_mode:
		var chained_actors := {}
		for actor: String in sword_chain:
			var chain: Dictionary = sword_chain[actor]
			if not positions.has(actor) or not combat.monsters.has(chain.target) \
					or simulation_tick >= int(sword_ready_tick.get(actor, 0)):
				continue
			var intent: Dictionary = combat_intents.get(actor, {})
			if not intent.is_empty() and (intent.target != chain.target or not intent.skill.is_empty()):
				continue
			if not intent.is_empty():
				chain.buffered_until = simulation_tick + combat.ticks(SWORD_BUFFER_SECONDS)
			if simulation_tick >= int(chain.swing_end) and simulation_tick <= int(chain.get("buffered_until", -1)) \
					and can_target_monster(positions[actor], chain.target, actor):
				chained_actors[actor] = chain.next_source_id
		for actor: String in chained_actors:
			combat_intents[actor] = {"target": sword_chain[actor].target, "skill": ""}
		for actor: String in combat_intents:
			var chained := chained_actors.has(actor)
			if positions.has(actor) and (chained or simulation_tick >= int(sword_ready_tick.get(actor, 0))):
				var intent: Dictionary = combat_intents[actor]
				var target: String = intent.target
				if not combat.monsters.has(target) or not can_target_monster(positions[actor], target, actor):
					continue
				var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
				var offset: Vector3 = point - positions[actor]
				var skill: String = intent.skill
				if not bow_trial.is_empty() and skill == bow_trial.skill_id:
					start_bow_trial(actor, positions[actor], offset)
					continue
				var damage := -1.0
				var weapon := ""
				var bow := {}
				var skill_key := [actor, skill]
				var cooldown := 0
				var cast_rank := 0
				if not reward_service.growth_config.is_empty():
					damage = float(reward_service.stats_for(actor).attack)
					weapon = reward_service.growth_state(actor).weapon_id
					var definition: Dictionary = reward_service.weapon_definition(weapon)
					if definition.has("speed"):
						bow = definition
					if not skill.is_empty():
						cast_rank = reward_service.equipped_weapon_skill_rank(actor, skill)
						if cast_rank == 0 or simulation_tick < int(skill_ready_tick.get(skill_key, 0)):
							continue
						var rank_step: float = reward_service.skill_rank_step(weapon)
						damage *= float(definition.skill_ratio) + (cast_rank - 1) * rank_step
						cooldown = combat.ticks(definition.cooldown_seconds)
				var timing := {}
				if weapon == "W_0001" and skill.is_empty():
					timing = sword_attacks.get(chained_actors.get(actor, "101001"), {})
					if hunt_demo and not timing.is_empty():
						damage *= float(timing.apply_ratio)
				elif hunt_demo and skill.is_empty() and reward_service.growth_config.get("extra_weapons", {}).has(weapon):
					timing = reward_service.growth_config.extra_weapons[weapon]
					damage *= float(timing.apply_ratio)
				elif weapon == "W_0002" and intent.get("source_bow_basic", false) and skill.is_empty():
					bow = {"reach": bow_source.reach, "speed": bow_source.speed, "shot_gap": 0.0}
					timing = {"source_action_id": bow_source.source_id, "hit_seconds": bow_source.launch_after_act,
						"duration_seconds": BOW_BASIC_RELEASE_SECONDS}
				if chained:
					sword_chain.erase(actor)
					combat.attacks.erase(actor)
				if combat.start_attack(actor, target, Vector2(offset.x, offset.z), simulation_tick, damage, skill, weapon, bow, timing, cast_rank):
					if not skill.is_empty():
						skill_ready_tick[skill_key] = simulation_tick + cooldown
					var started := {"type": "attack_started", "actor": actor, "instance": target,
						"tick": simulation_tick, "skill_id": skill, "weapon_id": weapon}
					if regional_hunters.has(target):
						started.regional = true
					if not timing.is_empty():
						started.source_action_id = timing.source_action_id
						if timing.has("basic_impacts"):
							started.act_seconds = timing.duration_seconds
						if timing.source_action_id == "106001":
							started.act_seconds = BOW_BASIC_RELEASE_SECONDS
						# 接续猎物时会清空旧判定，角色仍要完成原收招。
						sword_ready_tick[actor] = simulation_tick + combat.ticks(timing.duration_seconds)
						if SWORD_COMBO_NEXT.has(timing.source_action_id):
							sword_chain[actor] = {"target": target,
								"next_source_id": SWORD_COMBO_NEXT[timing.source_action_id],
								"swing_end": simulation_tick + combat.ticks(timing.swing_seconds)}
					if hunt_demo and not weapon.is_empty():
						# 普通剑弓样板按本次施放动作结束帧恢复位移。独立的可移动原弓技另行处理。
						var end_tick := int(combat.attacks[actor].ends)
						for session: Dictionary in peers.values():
							if session.id == actor:
								session.attack_move_until = end_tick
								if session.has("guard_fighter"):
									session.guard_fighter.guard_facing = Vector2(offset.x, offset.z).normalized()
						started.move_lock_seconds = float(end_tick - simulation_tick) / Engine.physics_ticks_per_second
					broadcast_combat({"type": "S2C_CombatResult", "event": started})
		combat_intents.clear()
	elif ready and combat_intents.has("test_a") and combat_intents.has("test_b") and combat.attacks.is_empty():
		for id: String in positions:
			combat.start_attack(id, combat_target, Vector2.UP if world_combat else Vector2.RIGHT, simulation_tick)
		combat_intents.clear()
	var resolve := Callable()
	if world_combat:
		resolve = func(actor, target, aim, broken):
			# 破角后沿同一进攻方向改用身体高度，复验身体接续结算。
			var body_only: bool = hunt_demo or broken
			var height := monster_aim_height(combat.monsters[target].role, 2.0 if body_only else 2.55)
			var from: Vector3 = positions[actor] + Vector3.UP * height * monster_multiplier(combat.monsters[target].role)
			var direction := Vector3(aim.x, 0.0, aim.y)
			var volumes: Node3D = regional_hunters.get(target, {}).get("volume", combat_volumes)
			var capsule: Array = combat.attacks[actor].get("hit_capsule", [])
			if not capsule.is_empty():
				if not monster_size_by_tier.is_empty():
					# 缩小后的锁定目标可能低于原挥击胶囊，保留出招时序与水平覆盖并下调挥击高度。
					var lowering := minf(0.0, from.y - positions[actor].y - minf(capsule[2], capsule[5]))
					if lowering < 0.0:
						capsule = capsule.duplicate()
						capsule[2] += lowering
						capsule[5] += lowering
				return volumes.strike_capsule(positions[actor], aim, capsule, target, body_only, 1 | get_parent().CL2_LAYER)
			return volumes.strike(from, from + direction * combat.REACH, target, body_only, 1 | get_parent().CL2_LAYER)
	var trace_arrow := func(actor, target, reach, origin_height := 1.2):
		var from: Vector3 = positions[actor] + Vector3.UP * float(origin_height)
		var broken: bool = hunt_demo or combat.monsters.get(target, {}).get("broken", false)
		var point: Vector3 = combat_origin if target == combat_target else combat.monsters[target].world_position
		var height := monster_aim_height(combat.monsters[target].role, 1.7 if broken else 2.55)
		var aim := point + Vector3.UP * height * monster_multiplier(combat.monsters[target].role)
		if origin_height != 1.2 or combat.attacks[actor].bow.has("spell"):
			# 原锁定箭在离弦时按当前猎物位置计算飞行时长与环境遮挡。
			if from.distance_to(aim) > float(reach):
				return {"from": from, "to": from + from.direction_to(aim) * float(reach), "contact": -1}
			# 锁定箭指向活目标，环境射线只负责拦截。目标移动不依赖上一物理帧的胶囊位置。
			var query := PhysicsRayQueryParameters3D.create(from, aim, 1 | get_parent().CL2_LAYER | get_parent().FIXTURE_LAYER)
			var obstacle: Dictionary = get_parent().get_world_3d().direct_space_state.intersect_ray(query)
			return {"from": from, "to": aim if obstacle.is_empty() else obstacle.position,
				"contact": 0 if obstacle.is_empty() else -1}
		var to := from + (aim - from).normalized() * float(reach)
		var volumes: Node3D = regional_hunters.get(target, {}).get("volume", combat_volumes)
		return volumes.trace(from, to, target, broken, 1 | get_parent().CL2_LAYER | get_parent().FIXTURE_LAYER)
	var resolve_damage := Callable()
	if source_monster_stats or (massive_strike != null and hunt_demo) or not source_spell_ranks.is_empty():
		resolve_damage = resolve_player_hit_damage
	for event: Dictionary in combat.advance(simulation_tick, positions, resolve, trace_arrow, resolve_damage,
			resolve_source_spell_area, trace_project_bow):
		if source_monster_stats and event.type == "hit" and event.instance == combat_target and trial_actor.is_empty() and not practice_hunt:
			source_monster_engaged = true
		if reward_mode and event.type == "hit":
			apply_hit_equipment_effect(event, int(Time.get_unix_time_from_system() * 1000.0))
			apply_source_skill_hit_effect(event)
		if regional_hunters.has(event.instance):
			var hunter: Dictionary = regional_hunters[event.instance]
			if event.type == "hit":
				hunter.engaged = true
				hunter.get_or_add("contributors", {})[event.actor] = true
				if reward_mode:
					reward_service.apply_combat_event(event)
			if event.type == "death":
				var quest_notices: Array[Dictionary] = []
				var trial_owner: String = isolated_trials.get(event.instance, "")
				if not trial_owner.is_empty():
					reward_service.complete_trial(trial_owner, event.instance, int(event.monster_level))
					isolated_trials.erase(event.instance)
				elif reward_mode:
					quest_notices = reward_service.source_death_rewards(event, hunter.get("contributors", {}))
					quest_notices.append_array(reward_service.staged_death_books(event, hunter.get("contributors", {})))
					reward_service.award_kill_experience(event)
				var role: String = combat.monsters[event.instance].role
				if trial_owner.is_empty():
					regional_respawns.append({"home": hunter.ai.home, "role": role, "tick": combat.monsters[event.instance].respawn_at})
				hunter.walker.queue_free()
				regional_hunters.erase(event.instance)
				combat.monsters.erase(event.instance)
				for actor: String in hunter.get("contributors", {}):
					if not trial_owner.is_empty() or role not in ["normal", "spider03"]:
						continue
					var issued: Dictionary = reward_service.issue_source_quest_item(actor, randf() * 100.0) if role == "spider03" \
						else reward_service.issue_regional_quest_item(actor)
					if not issued.is_empty():
						quest_notices.append(issued)
				if (reward_mode or not quest_notices.is_empty()) and not commit_c3():
					return
				for issued: Dictionary in quest_notices:
					for recipient: WebSocketPeer in peers:
						if peers[recipient].id == issued.owner:
							send(recipient, issued.notice)
			if event.type == "hit" and reward_mode and not reward_service.growth_config.is_empty() and not commit_c3():
				return
			event.regional = true
			broadcast_combat({"type": "S2C_CombatResult", "event": event})
			continue
		if world_combat and event.type in ["part_break", "death"]:
			print("B2_WORLD_EVENT ", JSON.stringify(event))
		var notices: Array[Dictionary] = []
		if not trial_actor.is_empty() and event.type == "death":
			reward_service.complete_trial(trial_actor, event.instance, int(event.monster_level))
		elif practice_hunt and event.type == "death":
			for actor: String in reward_service.contributors.get(event.instance, {}):
				var extra: Dictionary = reward_service.duplicate_book_reward(actor)
				if not extra.is_empty():
					notices.append(extra)
			reward_service.award_kill_experience(event)
		elif reward_mode and ((trial_actor.is_empty() and not practice_hunt) or event.type == "hit"):
			notices = collect_reward_event(event)
		if craft_mode and event.type == "death":
			advance_workshop_wave()
			trial_actor = ""
			practice_hunt = false
		var save_mastery: bool = reward_mode and not reward_service.growth_config.is_empty() and event.type == "hit"
		var save_kill: bool = event.type == "death" and (craft_mode or (reward_mode and reward_service.early_guide_enabled))
		if (save_mastery or save_kill or not notices.is_empty()) and not commit_c3():
			return
		broadcast_combat({"type": "S2C_CombatResult", "event": event})
		for notice in notices:
			print("C1_REWARD_SERVER ", JSON.stringify(notice))
			for peer: WebSocketPeer in peers:
				if peers[peer].id == notice.owner and peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
					send(peer, notice.notice)


func start_bow_trial(actor: String, origin: Vector3, offset: Vector3) -> void:
	var aim := Vector2(offset.x, offset.z)
	var key := [actor, bow_trial.skill_id]
	var stamina: int = bow_trial_stamina.get(actor, BOW_TRIAL_STAMINA)
	var reason := ""
	if not normal_combat or not REED_HUNT.contains(terrain, origin):
		reason = "field"
	elif reward_service.growth_state(actor).weapon_id != bow_trial.weapon_id:
		reason = "weapon"
	elif combat.attacks.has(actor) or simulation_tick < int(skill_ready_tick.get(key, 0)) or monster_ai.returning:
		reason = "busy"
	elif aim.length() > float(bow_trial.reach):
		reason = "range"
	elif stamina < int(bow_trial.stamina):
		reason = "stamina"
	var event := {"type": "bow_trial_rejected", "actor": actor, "instance": combat_target,
		"reason": reason, "stamina": stamina, "tick": simulation_tick}
	if reason.is_empty():
		var timing := {"source_action_id": bow_trial.source_action_id,
			"hit_seconds": float(bow_trial.cast_seconds) + float(bow_trial.release_seconds),
			"duration_seconds": float(bow_trial.cast_seconds) + float(bow_trial.act_seconds)}
		# ApplyRate 来自原技，攻击面板仍由当前样板战斗服务统一提供。
		var damage: float = float(reward_service.stats_for(actor).attack) * float(bow_trial.apply_ratio)
		if not combat.start_attack(actor, combat_target, aim, simulation_tick, damage, bow_trial.skill_id,
				bow_trial.weapon_id, bow_trial, timing):
			return
		stamina -= int(bow_trial.stamina)
		bow_trial_stamina[actor] = stamina
		skill_ready_tick[key] = simulation_tick + combat.ticks(float(bow_trial.cast_seconds) + float(bow_trial.cooldown_seconds))
		event = {"type": "attack_started", "actor": actor, "instance": combat_target, "tick": simulation_tick,
			"source_action_id": bow_trial.source_action_id, "skill_id": bow_trial.skill_id,
			"weapon_id": bow_trial.weapon_id, "cast_seconds": bow_trial.cast_seconds,
			"act_seconds": bow_trial.act_seconds, "stamina": stamina}
	broadcast_combat({"type": "S2C_CombatResult", "event": event})


func advance_bow_trial_monster(delta: float) -> void:
	var players := {}
	for session: Dictionary in peers.values():
		if not session.id.is_empty():
			players[session.id] = session
	monster_ai.spell_speed_factor = monster_spell_speed(combat_target)
	var event: Dictionary = monster_ai.advance(get_parent(), monster_walker, players, simulation_tick, delta, step_height)
	combat_origin = monster_walker.position
	combat_volumes.position = combat_origin
	if not event.is_empty():
		event.instance = combat_target
		if event.type == "monster_return":
			var live_target := combat_target
			combat.arrows = combat.arrows.filter(func(arrow: Dictionary) -> bool:
				return arrow.target != live_target or arrow.get("source_action_id", "") != "190540")
		broadcast_combat({"type": "S2C_CombatResult", "event": event})


func reset_source_teaching_monster(role: String) -> void:
	if is_instance_valid(monster_walker):
		monster_walker.queue_free()
	var definition: Dictionary = combat.definitions[role]
	var body_size := monster_multiplier(role) * float(combat.definitions[role].get("rig_scale", 1.0))
	monster_walker = get_parent().make_walker(combat_origin, 1 | get_parent().CL2_LAYER, false, body_size)
	monster_ai = preload("res://b2_monster_ai.gd").new()
	monster_ai.home = combat_origin
	monster_ai.windup_ticks = combat.ticks(combat.params.monster_windup)
	monster_ai.damage = int(definition.damage)
	monster_ai.damage_max = int(definition.damage_max)
	monster_ai.chase_speed = float(definition.speed)
	monster_ai.physical_source_level = int(definition.source_level)
	source_monster_engaged = false


func advance_source_teaching_monster(delta: float) -> void:
	var players := {}
	for session: Dictionary in peers.values():
		if not session.id.is_empty() and REED_HUNT.contains(terrain, session.walker.position):
			players[session.id] = session
			session.combat_level = maxi(1, int(reward_service.growth_state(session.id).level))
	monster_ai.spell_speed_factor = monster_spell_speed(combat_target)
	var event: Dictionary = monster_ai.advance(get_parent(), monster_walker, players, simulation_tick, delta, step_height)
	combat_origin = monster_walker.position
	combat_volumes.position = combat_origin
	if not event.is_empty():
		event.instance = combat_target
		if event.type == "monster_resolve" and event.hit and event.hp <= 0:
			source_monster_downed[event.target] = true
			var fighter: Dictionary = players[event.target].get("guard_fighter", {})
			if not fighter.is_empty():
				guard_service.end_guard(fighter)
				fighter.erase("counter_until")
		if event.type == "monster_home":
			source_monster_engaged = false
			restore_source_monster_downed()
		broadcast_combat({"type": "S2C_CombatResult", "event": event})


func restore_source_monster_downed() -> void:
	if source_monster_downed.is_empty():
		return
	for session: Dictionary in peers.values():
		if source_monster_downed.has(session.id) and session.has("hp_max"):
			session.hp = session.hp_max
	source_monster_downed.clear()


func advance_workshop_wave() -> void:
	# 同场验收依次启用预置猎物，刷怪计时仍由 B2 专项覆盖。
	combat.monsters.erase(combat_target)
	combat.attacks.clear()
	sword_chain.clear()
	combat_intents.clear()
	combat_volumes.queue_free()
	restore_source_monster_downed()
	if not normal_combat:
		source_monster_engaged = false
		if source_monster_stats and is_instance_valid(monster_walker):
			monster_walker.queue_free()
		workshop_open = true
		combat_target = ""
		if c3_store != null and not playable_mode:
			# 留下一轮未领材料，验证奖励资格也跨进程保存。
			var fixture: String = combat.spawn("normal", Vector2.ZERO)
			for actor: String in roster():
				reward_service.apply_combat_event({"type": "hit", "actor": actor, "instance": fixture})
			reward_service.apply_combat_event({"type": "death", "instance": fixture, "source_pool": reward_service.rules.death.source_pool})
			combat.monsters.erase(fixture)
		return
	remaining_normal_wave -= 1
	if not bow_trial.is_empty() and normal_combat:
		combat_origin = monster_ai.home
		monster_walker.position = combat_origin
		monster_walker.velocity = Vector3.ZERO
		monster_ai.target_id = ""
		monster_ai.returning = false
		monster_ai.impact_tick = -1
	normal_combat = remaining_normal_wave > 0
	var role := "normal" if normal_combat else "elite"
	combat_target = combat.spawn(role, Vector2.ZERO)
	combat_volumes = load("res://b2_hit_volumes.gd").new()
	combat_volumes.position = combat_origin
	get_parent().add_child(combat_volumes)
	combat_volumes.add_capsules(combat.definitions[role], combat_target, monster_multiplier(role))
	if source_monster_stats:
		combat_origin = monster_ai.home
		combat_volumes.position = combat_origin
		reset_source_teaching_monster(role)


func handle_workshop_request(peer: WebSocketPeer, session: Dictionary, message: Dictionary) -> void:
	var smith: Vector3 = get_parent().as_vector(terrain.markers.smith.position)
	var position: Vector3 = session.walker.position
	var nearby: bool = (message.get("npc_id") == reward_service.workshop.recipe.npc_id
		and position.distance_to(smith) <= float(reward_service.workshop.interact_radius))
	if message.get("npc_id") == "N_003003":
		nearby = position.distance_to(weapon_smith) <= float(reward_service.workshop.interact_radius)
	elif outfit_smiths.has(message.get("npc_id")):
		var extra: Vector3 = get_parent().as_vector(outfit_smiths[message.npc_id].position) / 100.0
		nearby = position.distance_to(extra) <= float(reward_service.workshop.interact_radius)
	var result: Dictionary
	match message.type:
		"C2S_RecipeQuery":
			var npc: Variant = message.get("npc_id")
			var recipe_id: Variant = message.get("recipe_id")
			var choices: Array = reward_service.source_recipe_choices(npc, session.id) if nearby and npc is String else []
			if reward_service.early_guide_enabled and not choices.is_empty() and not choices.any(func(choice): return choice.recipe_id == recipe_id):
				recipe_id = choices[0].recipe_id
			result = reward_service.lookup_recipe(npc, recipe_id, nearby)
			if result.type == "S2C_Recipe" and not reward_service.source_supply.is_empty():
				result.choices = choices
		"C2S_Craft":
			result = reward_service.craft(session.id, message, nearby)
		"C2S_Equip":
			if not tutorial_mode:
				return
			result = reward_service.equip_item(session.id, message)
			if result.type == "S2C_EquipResult":
				refresh_shared_health(session)
		"C2S_QuestAction":
			if not tutorial_mode:
				return
			if message.get("action") == "accept":
				var start_z := REED_HUNT.START_Z if field_preview else combat_origin.z + 8.0
				nearby = Vector2(position.x - combat_origin.x, position.z - start_z).length() <= 2.0
			result = reward_service.quest_action(session.id, message, nearby)
	if message.type != "C2S_RecipeQuery" and not commit_c3():
		return
	print("C1_WORKSHOP_SERVER ", JSON.stringify({"actor": session.id, "result": result,
		"position_cm": position_cm(position), "gold": reward_service.gold.get(session.id, reward_service.workshop.start_gold),
		"inventory": reward_service.inventories.get(session.id, {}), "equipment": reward_service.equipment.get(session.id, {})}))
	if tutorial_mode:
		print("C1_TUTORIAL_SERVER ", JSON.stringify({"actor": session.id, "result": result,
			"slots": reward_service.slots.get(session.id, {}), "stats": reward_service.stats_for(session.id),
			"gold": reward_service.gold.get(session.id, reward_service.workshop.start_gold)}))
	send(peer, result)


func drive_workshop_client(state: Dictionary) -> void:
	if not roster_ok or not state.positions.has(identity) or (tutorial_mode and not tutorial_started):
		return
	var position: Array = state.positions[identity]
	if not state.workshop_open:
		if state.combat_ready:
			send(socket, {"type": "C2S_Attack", "target": state.combat_target})
		else:
			var dz := float(state.approach_z) - float(position[2]) / 100.0
			send(socket, {"type": "C2S_Move", "x": 0, "z": clampf(dz / 0.9, -1, 1)})
		return
	if workshop_queried:
		return
	if d1_mode:
		if state.workshop_arrivals.get(identity, false):
			workshop_queried = true
			send(socket, {"type": "C2S_RecipeQuery"}.merged(workshop_ids))
		return
	var horizontal := Vector2(position[0], position[2]) / 100.0
	while workshop_waypoint < workshop_route.size() and horizontal.distance_to(workshop_route[workshop_waypoint]) <= 0.16:
		workshop_waypoint += 1
	if workshop_waypoint == workshop_route.size():
		workshop_queried = true
		send(socket, {"type": "C2S_Move", "x": 0, "z": 0})
		send(socket, {"type": "C2S_RecipeQuery"}.merged(workshop_ids))
		return
	var direction := ((workshop_route[workshop_waypoint] - horizontal) / 0.9).limit_length()
	send(socket, {"type": "C2S_Move", "x": direction.x, "z": direction.y})


func record_workshop_reply(message: Dictionary) -> void:
	workshop_craft_messages.append(message)
	if tutorial_mode:
		advance_tutorial_client(message)
		return
	if workshop_craft_messages.size() >= 5:
		print("C1_WORKSHOP_CLIENT ", JSON.stringify({"actor": identity, "receipts": workshop_receipts.values(),
			"results": workshop_craft_messages}))
		get_tree().quit(0)


func send_tutorial_action(command_id: String, action: String) -> void:
	send(socket, {"type": "C2S_QuestAction", "command_id": command_id, "quest_id": tutorial_id, "action": action})


func advance_tutorial_client(message: Dictionary) -> void:
	match message.get("command_id", ""):
		"9100":
			tutorial_started = message.type == "S2C_QuestResult" and message.state == "active"
		"9001":
			# 工匠已在交互范围，先验证未穿戴不能交付。
			send_tutorial_action("9101", "deliver")
		"9101":
			var crafted: Array = workshop_craft_messages.filter(func(row): return row.type == "S2C_CraftResult")
			if crafted.is_empty():
				fail("教学流程缺少打造结果")
				return
			begin_tutorial_equip(crafted[0].equipment_id)
		"9103":
			if message.type == "S2C_EquipResult" and workshop_craft_messages.count(message) == 2:
				finish_tutorial_equip(message)
		"9106":
			if d1_mode:
				print("D1_CLIENT_METRICS ", JSON.stringify({"actor": identity, "rtt_ms": d1_rtt_ms, "frame_ms": d1_frame_ms}))
			print("C1_WORKSHOP_CLIENT ", JSON.stringify({"actor": identity, "receipts": workshop_receipts.values(),
				"results": workshop_craft_messages, "base_stats": tutorial_base_stats}))
			get_tree().quit(0)


func begin_tutorial_equip(equipment_id: String) -> void:
	var view := get_parent().get_node_or_null("CombatView")
	if view != null and not await capture_tutorial_view("before"):
		fail("无法保存穿戴前画面")
		return
	var other := "2" if equipment_id == "1" else "1"
	send(socket, {"type": "C2S_Equip", "command_id": "9102", "equipment_id": other})
	var request := {"type": "C2S_Equip", "command_id": "9103", "equipment_id": equipment_id}
	send(socket, request)
	send(socket, request)


func finish_tutorial_equip(message: Dictionary) -> void:
	var view := get_parent().get_node_or_null("CombatView")
	if view != null:
		if not view.apply_workshop_equipment(message) or not await capture_tutorial_view("after"):
			fail("服务端手部穿戴未落到角色模型")
			return
	send_tutorial_action("9105", "deliver")
	send_tutorial_action("9105", "deliver")
	send_tutorial_action("9106", "deliver")


func capture_tutorial_view(stage: String) -> bool:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image().save_png("res://c1_hands_%s_%s.png" % [identity, stage]) == OK


func collect_reward_event(event: Dictionary) -> Array[Dictionary]:
	var notices: Array[Dictionary] = reward_service.apply_combat_event(event)
	if event.type in ["death", "part_break"]:
		# C1 专项将同一事件再投一次，验证实际样板入口的幂等逻辑。
		if not reward_service.apply_combat_event(event).is_empty():
			fail("同一战斗事件重复签发奖励")
			return []
		print("C1_EVENT_REPLAY ", JSON.stringify({"event": event, "issued": notices.size()}))
	return notices


func restore_c3() -> bool:
	var loaded: Dictionary = c3_store.load_state()
	if not loaded.ok:
		return false
	var state: Dictionary = loaded.state
	if not state.is_empty():
		reward_service.restore_state(state)
		c3_positions = state.positions
		combat.sequence = int(state.combat_sequence)
		workshop_open = state.workshop_open
		remaining_normal_wave = int(state.remaining_normal_wave)
		normal_combat = remaining_normal_wave > 0
	return true


func commit_c3() -> bool:
	if c3_store == null:
		return true
	for session: Dictionary in peers.values():
		if session.has("walker"):
			c3_positions[session.id] = position_cm(session.walker.position)
	var state: Dictionary = reward_service.save_state()
	state.merge({"positions": c3_positions, "combat_sequence": combat.sequence, "workshop_open": workshop_open,
		"remaining_normal_wave": remaining_normal_wave})
	if c3_store.commit(state):
		return true
	fail("C3 保存失败，未确认本次请求")
	set_process(false)
	set_physics_process(false)
	return false


func c3_snapshot(session: Dictionary) -> Dictionary:
	refresh_shared_health(session)
	var actor: String = session.id
	var snapshot := {"type": "S2C_AssetSnapshot", "inventory": reward_service.inventories.get(actor, {}),
		"equipment": reward_service.equipment.get(actor, {}), "slots": reward_service.slots.get(actor, {}),
		"gold": reward_service.gold.get(actor, reward_service.workshop.start_gold), "stats": reward_service.stats_for(actor),
		"tutorial": reward_service.tutorials.get(actor, {}), "position_cm": position_cm(session.walker.position),
		"pending_rewards": reward_service.pending_rewards(actor)}
	if session.has("hp_max"):
		snapshot.health = {"current": session.hp, "maximum": session.hp_max}
	if not reward_service.growth_config.is_empty():
		var progress: Dictionary = reward_service.growth_state(actor)
		var definition: Dictionary = reward_service.growth_config.duplicate()
		definition.erase("equipment_level_by_item")
		definition.erase("wear_test_armor")
		definition.erase("source_growth_catalog")
		definition.erase("staged_book_plan")
		definition.erase("staged_book_sources")
		if not reward_service.staged_books_enabled:
			definition.erase("staged_book_ranks")
		snapshot.growth = progress.merged({"definition": definition,
			"equipment_loadout_capacity": reward_service.preset_capacity(progress)})
		if reward_service.early_guide_enabled:
			snapshot.growth.hunt_guide = reward_service.early_book_guide(actor)
			snapshot.material_sale_prices = {}
			for item: String in snapshot.inventory:
				var price := int(reward_service.source_supply.sale_prices.get(item, 0))
				if price > 0:
					snapshot.material_sale_prices[item] = price
		if reward_service.growth_config.has("equipment_level_by_item"):
			snapshot.growth.wear_levels = reward_service.weapon_wear_levels(actor)
			snapshot.growth.equipment_wear_levels = {}
			for instance: String in snapshot.equipment:
				snapshot.growth.equipment_wear_levels[instance] = reward_service.item_wear_level(snapshot.equipment[instance].item_id)
	if not reward_service.source_quest.is_empty():
		snapshot.plains_source_quest = reward_service.source_quest_state(actor)
		snapshot.plains_source_required_level = reward_service.source_quest.required_level
	elif terrain.get("plains", {}).has("quest_markers"):
		snapshot.regional_quest = reward_service.regional_quests.get(actor, "")
	return snapshot


func apply_source_skill_hit_effect(event: Dictionary) -> void:
	var ranks: Dictionary = defender_combo_ranks.get(event.get("skill_id", ""), {})
	var effect: Dictionary = ranks.get(str(int(event.get("skill_rank", 0))), {})
	var armor: Dictionary = effect.get("armor_on_hit", {})
	var target: Dictionary = combat.monsters.get(event.instance, {})
	var mark: Dictionary = target.get("source_resource_mark", {})
	if not mark.is_empty() and simulation_tick < int(mark.ends) and randf() * 100.0 < float(mark.chance_percent):
		for session: Dictionary in peers.values():
			if session.id == event.actor and session.has("guard_fighter"):
				var fighter: Dictionary = session.guard_fighter
				fighter.stamina = mini(int(fighter.stamina) + int(mark.stamina), int(fighter.resource_max.stamina))
				fighter.energy = mini(int(fighter.energy) + int(mark.energy), int(fighter.resource_max.energy))
				event.source_resource_mark_id = mark.id
				break
	var new_mark: Dictionary = effect.get("resource_mark", {})
	if not new_mark.is_empty() and int(target.get("hp", 0)) > 0 \
			and (simulation_tick >= int(mark.get("ends", 0)) or int(new_mark.power) >= int(mark.power)):
		target.source_resource_mark = new_mark.merged({"ends": simulation_tick + combat.ticks(new_mark.seconds)})
	if not armor.is_empty() and not target.is_empty() and int(target.hp) > 0:
		var previous: Dictionary = target.get("source_armor_debuff", {})
		var stacks := int(previous.get("stacks", 0)) if simulation_tick < int(previous.get("ends", 0)) else 0
		target.source_armor_debuff = {"stacks": mini(stacks + 1, int(armor.max_stacks)),
			"ends": simulation_tick + combat.ticks(float(armor.seconds)), "physical": armor.physical, "magic": armor.magic}
	var amount := int(effect.get("stamina_on_hit", 0))
	var grants_counter: bool = effect.get("counter_on_hit", false)
	if amount <= 0 and not grants_counter:
		return
	for session: Dictionary in peers.values():
		if session.id == event.actor and session.has("guard_fighter"):
			var fighter: Dictionary = session.guard_fighter
			if amount > 0:
				fighter.stamina = mini(int(fighter.stamina) + amount, int(fighter.resource_max.stamina))
			if grants_counter and massive_strike != null:
				massive_strike.grant_counter_focus(fighter, combat, simulation_tick)
			return


func apply_hit_equipment_effect(event: Dictionary, now_ms: int, roll := -1.0) -> void:
	if event.type != "hit" or float(event.get("damage", 0)) <= 0.0 or event.has("shot_tick"):
		return
	var config: Dictionary = reward_service.growth_config
	var weapon: String = event.get("weapon_id", "")
	if weapon.is_empty() or weapon == config.get("bow", {}).get("weapon_id", ""):
		return
	var actor: String = event.actor
	if config.is_empty() or weapon != reward_service.growth_state(actor).weapon_id:
		return
	var applied: String = reward_service.try_equipment_effect(actor, "melee_hit", now_ms, roll)
	if applied.is_empty():
		return
	event.equipment_effect_id = applied
	for session: Dictionary in peers.values():
		if session.id == actor:
			refresh_shared_health(session, now_ms)
			break


func refresh_expired_equipment_effects(session: Dictionary, now_ms: int) -> void:
	var expiry := int(session.get("equipment_effect_expiry", 0))
	if expiry > 0 and now_ms >= expiry:
		refresh_shared_health(session, now_ms)


func refresh_shared_health(session: Dictionary, now_ms := -1) -> void:
	if session.has("hp_max"):
		if now_ms < 0:
			now_ms = int(Time.get_unix_time_from_system() * 1000.0)
		var stats: Dictionary = reward_service.stats_for(session.id, now_ms)
		session.equipment_effect_expiry = reward_service.next_equipment_effect_expiry(session.id, now_ms)
		session.armor_points = stats.armor_points
		session.toughness_physical_reduction = stats.toughness_physical_reduction
		if session.has("guard_fighter"):
			refresh_guard_fighter(session, stats)
		var next_max: int = stats.hp_max
		if next_max != session.hp_max:
			reward_service.sync_swap_health(session, session.hp_max, next_max)
			session.hp_max = next_max


func refresh_guard_fighter(session: Dictionary, stats: Dictionary) -> void:
	var fighter: Dictionary = session.guard_fighter
	guard_service.sync_fighter(fighter, reward_service, session.id)
	fighter.resource_max = {"hp": session.hp, "stamina": stats.stamina_max, "energy": stats.energy_max}
	var buffs: Array[Dictionary] = []
	fighter.resource_rates = guard_recovery.rates(stats, buffs)
	fighter.stamina = mini(fighter.stamina, stats.stamina_max)
	fighter.energy = mini(fighter.energy, stats.energy_max)


func armor_comparison() -> Dictionary:
	var rows: Array[Dictionary] = [{"label": "空装", "ap": 0}]
	for kit: Dictionary in reward_service.flow_kits:
		var armor := 0
		for item: Array in kit.items:
			armor += int(item[7])
		rows.append({"label": kit.name + "四件套", "ap": armor})
	var categories := {"cloth": "布甲", "light": "皮甲", "medium": "锁甲", "heavy": "板甲"}
	for head: Dictionary in armor_source.heads:
		rows.append({"label": categories[head.armor_type] + "头盔", "ap": int(head.ap), "magic_ap": int(head.magic_ap)})
	var formula := preload("res://b2_combat_probe.gd")
	var level: int = armor_source.source_level
	var damage: int = armor_source.damage
	for row: Dictionary in rows:
		row.damage = formula.physical_damage_taken(damage, level, level, row.ap)
	var fire: Dictionary = armor_source.fire_resist
	return {"type": "S2C_ArmorComparison", "level": level, "damage": damage, "rows": rows,
		"fire_without": formula.fire_resist_reference(0, fire.difficulty),
		"fire_with": formula.fire_resist_reference(fire.points, fire.difficulty), "fire_points": fire.points}


func monster_aim_height(role: String, elite_height: float) -> float:
	var definition: Dictionary = combat.definitions[role]
	if not String(definition.get("rig", "")).is_empty() or (role == "elite" and not monster_size_by_tier.is_empty()):
		var body: Dictionary = definition.capsules[0]
		return (float(body.a[1]) + float(body.b[1])) * 0.5
	return 1.1 if role == "normal" else elite_height


func request_reward_replays(reward_id: String) -> void:
	# 专项服务每轮只有两份奖励，用另一份 ID 对照越权领取与命令冲突。
	var other := "2" if reward_id == "1" else "1"
	for claim: Array in [["1", reward_id], ["1", reward_id], ["2", reward_id], ["3", other], ["1", other]]:
		send(socket, {"type": "C2S_Pickup", "command_id": claim[0], "reward_id": claim[1]})


func finish_reward_client() -> bool:
	if not reward_combat_done or reward_results.size() < 5:
		return false
	print("C1_REWARD_CLIENT ", JSON.stringify({"actor": identity, "notice": reward_notice, "results": reward_results}))
	get_tree().quit(0)
	return true


func broadcast_combat(message: Dictionary) -> void:
	for peer: WebSocketPeer in peers:
		if not peers[peer].id.is_empty() and peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if playable_mode and message.get("type") == "S2C_CombatResult":
				var instance: String = message.event.get("instance", "")
				if not instance.is_empty() and not peers[peer].get("visible_monsters", {}).has(instance):
					continue
			send(peer, message)


func check_crossing(message: Dictionary) -> bool:
	var positions: Dictionary = message.positions
	if not positions.has("test_a") or not positions.has("test_b"):
		return false
	if absf(positions.test_b[2] - roundi(terrain.walk_z[0] * 100)) > 1.0:
		fail("未发送移动意图的角色意外移动")
		return true
	var at_outer_gate: bool = positions.test_a[2] <= roundi(terrain.walk_z[0] * 100)
	if crossed_gate and not returned_once and at_outer_gate:
		if absf(positions.test_a[1] - positions.test_b[1]) > 18.0:
			fail("角色返回了错误楼层")
			return true
		print("B1_RETURN ", JSON.stringify({"observer": identity, "tick": message.tick, "positions": positions}))
		if stream != null:
			returned_once = true
			return false
		get_tree().quit(0)
		return true
	if not crossed_gate and positions.test_a[2] >= roundi(terrain.walk_z[1] * 100):
		crossed_gate = true
		print("B1_CROSSING ", JSON.stringify({"observer": identity, "tick": message.tick, "positions": positions}))
		if shot_requested and identity == "test_a":
			save_stream_shot("res://b1_stream.png")
	if stream != null and returned_once and positions.test_a[2] >= roundi(terrain.walk_z[1] * 100):
		var moving := identity == "test_a"
		if stream.loads != (2 if moving else 0) or stream.unloads != (1 if moving else 0) \
				or stream.monster_mounts != (2 if moving else 0) or (moving and not stream.unload_verified) \
				or not stream.saw_pair or not stream.markers.has(identity):
			fail("客户端区块或怪物显示生命周期不符")
			return true
		print("B1_STREAM_DONE ", JSON.stringify({"observer": identity, "loads": stream.loads,
			"unloads": stream.unloads, "monster_mounts": stream.monster_mounts, "monster": stream.monster_id}))
		get_tree().quit(0)
		return true
	return false


func save_combat_shot() -> bool:
	for attempt in range(8):
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var foreground := false
		var background := image.get_pixel(0, 0)
		for y in range(100, image.get_height() - 100, 20):
			for x in range(100, image.get_width() - 100, 20):
				if not image.get_pixel(x, y).is_equal_approx(background):
					foreground = true
					break
			if foreground:
				break
		if foreground:
			var prefix := "b2_normal_" if normal_combat else "b2_network_"
			return image.save_png("res://" + prefix + identity + ".png") == OK
	return false


func save_stream_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		fail("无法保存 B1 实拍")


func position_cm(point: Vector3) -> Array:
	return [roundi(point.x * 100), roundi(point.y * 100), roundi(point.z * 100)]


func position_matches(received: Variant, expected: Array) -> bool:
	# Godot JSON 将数字解为 float，逐轴核对数值，同时拒绝字符串和小数。
	if not received is Array or received.size() != expected.size():
		return false
	for axis in range(expected.size()):
		if not (received[axis] is int or received[axis] is float) or received[axis] != expected[axis]:
			return false
	return true


func is_integer_coordinate(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floorf(float(value)) == value


func read_packet(peer: WebSocketPeer) -> Dictionary:
	var packet := peer.get_packet()
	if not peer.was_string_packet() or packet.size() > 4096:
		return {}
	var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


func send(peer: WebSocketPeer, message: Dictionary) -> void:
	if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if peer.send_text(JSON.stringify(message)) != OK:
		peer.close(-1)


func fail(reason: String) -> void:
	push_error("B0 %s" % reason)
	get_tree().quit(1)
