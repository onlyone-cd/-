extends Control

const REED_HUNT = preload("res://reed_hunt.gd")
const PLAINS_ENTRY = preload("res://plains_entry.gd")

const ITEMS := {"I_00058170": "甲壳", "I_00050850": "精英角", "I_62134900": "龙骑兵板甲手套",
	"I_00010019": "苔蜘蛛毒腺", "I_00050011": "铜矿石", "I_00050061": "粗布", "I_00050111": "粗皮革",
	"I_00050151": "榆木", "I_00050152": "白蜡木", "I_00050153": "橡木", "I_00073000": "海盗剑", "I_60810600": "草原弓",
	"I_62010600": "朝圣者之弓", "I_62710600": "民兵之弓",
	"I_00073003": "海盗匕首", "I_60810500": "草原匕首", "I_62010500": "朝圣者匕首", "I_62710500": "民兵匕首",
	"I_91012100": "穿刺打击一阶书", "I_91012101": "穿刺打击二阶书", "I_91012102": "穿刺打击三阶书",
	"I_91010901": "混沌打击一阶书", "I_91010902": "混沌打击二阶书", "I_91010903": "混沌打击三阶书",
	"I_90000018": "单手钝器入门书", "I_90000019": "双手剑入门书", "I_90000020": "双手钝器入门书",
	"I_90000021": "法杖入门书", "I_90000022": "双持刺击入门书"}
const REGIONAL_QUEST_ID := "Q_0003"
const REGIONAL_ITEM_ID := "I_90000015"
const SOURCE_PLAINS_QUEST_ID := "Q_107081"
const SOURCE_PLAINS_ITEM_ID := "I_00010019"
const SKILL_NAMES := {"S_0001": "试炼斩", "S_0002": "连射", "S_0003": "坚韧",
	"S_94001": "出血箭", "S_94002": "穿透箭", "S_94003": "缚足射击", "S_94004": "疾风射击", "S_94005": "散射",
	"S_11601": "破灭打击", "S_10801": "震击", "S_12100": "穿刺打击", "S_10901": "混沌打击",
	"S_10701": "突进", "S_12600": "猛击", "S_10601": "重击", "S_12000": "反击许可",
	"S_20401": "压制", "S_20501": "蛮牛冲撞", "S_20701": "闪避打击", "S_21901": "粉碎",
	"S_22300": "歼灭", "S_22400": "上挑", "S_21201": "末日重击",
	"S_50501": "火焰箭", "S_52760": "冰箭", "S_50601": "冰球", "S_52000": "火球",
	"S_52770": "冰刺", "S_52720": "连环爆破", "S_53000": "火焰冲击", "S_53700": "魔法亲和",
	"S_33600": "混沌毒刺", "S_33700": "风暴之刃", "S_33800": "升龙", "S_33900": "劈砍", "S_34000": "致命突刺",
	"S_31400": "耐力训练", "S_31700": "锋刃", "S_34500": "龙跃"}
const WEAPON_NAMES := {"W_0001": "单手剑", "W_0002": "弓", "W_0003": "单手钝器", "W_0004": "单手刺击武器",
	"W_0005": "双手剑", "W_0006": "法杖", "W_0007": "双手钝器", "W_0008": "双持刺击武器"}
const ERRORS := {"npc_out_of_range": "请靠近对应的工匠或商人", "quest_out_of_range": "请到任务交互点",
	"quest_incomplete": "请完成狩猎、领取、制作并穿戴", "insufficient_materials": "材料不足",
	"quest_level_required": "魔躯境界尚未达到任务接取条件",
	"craft_level_required": "魔躯总重数未达到制作条件", "gather_out_of_range": "请走近泰雷斯采集点",
	"gather_cooling_down": "采集点正在恢复，可以去另一处",
	"material_sale_unavailable": "该材料无法出售或数量不足", "invalid_sale": "请选择可出售材料",
	"insufficient_gold": "金币不足",
	"skill_mastery_required": "学习所需熟练度不足", "skill_book_required": "缺少对应书籍",
	"skill_common_xp_required": "通用技能经验不足",
	"skill_already_learned": "已经学过这阶技能", "invalid_skill": "技能或书籍阶数不正确",
	"weapon_locked": "需要先使用武器入门书", "weapon_not_owned": "尚未持有这把武器", "weapon_switch_busy": "等待攻击收招或切换冷却",
	"equipment_preset_unavailable": "预配有装备不可用，请检查穿戴重数与装备归属",
	"equipment_preset_required": "请先为目标武器保存一套合法预配",
	"equipment_wear_level_required": "当前武器的穿戴重数不足",
	"equipment_preset_weapon_changed": "武器已变更，请重新保存当前预配",
	"invalid_equipment_preset_slot": "该装备预配格不可用",
	"weapon_already_unlocked": "这类武器已入门",
	"skill_previous_rank": "请先修习上一阶",
	"trial_progress_required": "到十重后还需要一份新进度",
	"trial_not_complete": "先完成当前突破试炼",
	"book_fragments_required": "技能书碎片不足", "book_keep_first_copy": "保留尚未学习的唯一一本书",
	"book_compose_pending": "这本阶书的合成规则尚未开放",
	"invalid_resume_key": "测试凭证无效", "probe_full": "此角色已在线", "inventory_full": "背包已满"}
const MAP_SCALE := 5.0
const SOURCE_UI := "res://hunt_interface/"
const SOURCE_STYLE_NAMES := {"defender": "守卫", "berserker": "狂战士", "assassin": "刺客",
	"ranger": "游侠", "sorcerer": "法师", "cleric": "牧师", "common": "通用"}
const SOURCE_WEAPON_NAMES := {"1hs": "单手剑", "1hb": "单手钝器", "2hd": "双手剑",
	"2hb": "双手钝器", "dwp": "双匕首", "sta": "法杖", "bow": "弓", "arc": "弓",
	"1hp": "单手刺击武器", "dwd": "普通双持"}
const SKILL_TREE_PAGES := {"1hs": "单手剑", "1hb": "单手钝器", "2hd": "双手剑", "2hb": "双手钝器",
	"dwp": "双匕首", "sta": "法杖", "bow": "弓", "1hp": "单手刺击", "dwd": "普通双持",
	"common": "通用", "pending": "武器待确认"}
const PALETTE_SAVE := "user://hunt_palette.cfg"
const PALETTE_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
const MASSIVE_STRIKE_ID := "S_10601"
const DEFENDER_SKILLS := {
	"S_11601": ["破灭打击", "t_11601"], "S_10801": ["震击", "t_10801_1"], "S_11001": ["盾击", "t_10801_2"],
	"S_10901": ["混沌打击", "t_10901_1"], "S_12100": ["穿刺打击", "t_12100"],
	"S_10701": ["突进", "t_10701"], "S_12600": ["猛击", "t_12600"],
}
const HEAVY_SKILLS := {
	"S_20401": "t_20401", "S_20501": "t_20501", "S_20701": "t_20701", "S_21901": "t_21901",
	"S_22300": "t_22300", "S_22400": "t_22400", "S_21201": "t_21201",
}
const SPELL_ICONS := {"S_50501": "t_50501", "S_52760": "t_52760", "S_50601": "t_50601", "S_52000": "t_52000",
	"S_52770": "t_52770", "S_52720": "t_52720", "S_53000": "t_53000"}
const SWORD_AREA_SPELLS := ["S_52720", "S_53000", "S_52770"]
const DUAL_PIERCE_ICONS := {"S_33600": "t_33600", "S_33700": "t_33700", "S_33800": "t_33800",
	"S_33900": "t_33900", "S_34000": "t_34000", "S_34500": "t_34500"}
var guard_enabled := false
var guard_held := false
const TEST_WAYPOINT_TOLERANCE := 0.075
const SNAPSHOT_TEST_BRAKE_DISTANCE := 0.80
var socket := WebSocketPeer.new()
var terrain: Dictionary
var terrain_texture: Texture2D
var terrain_rect: Rect2
var route: Array[Vector2]
var identity := ""
var key := ""
var digest := ""
var hello_sent := false
var last_ping := 0
var move_elapsed := 0.0
var wants_prediction := false
var predicted_walker: CharacterBody3D
var prediction_step_height: float
var move_sequence := 0
var move_history: Array[Dictionary] = []
var authoritative_move := {}
var last_authoritative_move := {}
var predicted_direction := Vector2.ZERO
var state := {}
var assets := {}
var recipe := {}
var workshop := {}
var quest_id := ""
var status: Label
var start_screen: Panel
var start_status: Label
var npc_dialog: Window
var quest_journal: Window
var quest_journal_text: Label
var quest_journal_status: Label
var guide_stage: OptionButton
var guide_armor: OptionButton
var craft_stages: Dictionary
var npc_dialog_heading: Label
var inventory_window: Window
var armor_comparison_dialog: AcceptDialog
var source_bow_basic := false
var source_bow_held := false
var source_bow_ready_at := 0
var equipment_preset_capture_started := false
var inventory_text: Label
var inventory_list: ItemList
var inventory_preset: Button
var inventory_preset_picker: OptionButton
var inventory_preset_load: Button
var inventory_preset_status: Label
var inventory_preset_weapon: OptionButton
var inventory_preset_assign: Button
var inventory_preset_drafts := {}
var inventory_equip: Button
var inventory_selection: Label
var craft_window: Window
var craft_recipe_name: Label
var craft_recipe_picker: OptionButton
var sale_items: OptionButton
var sell_one: Button
var sell_stack: Button
var craft_heading: Label
var craft_category: Label
var craft_icon: TextureRect
var copper_route: Dictionary
var starter_hunt_position: Array = []
var craft_materials: Label
var craft_feedback: Label
var craft_make: Button
var craft_equip: Button
var craft_deliver: Button
var npc_text: Label
var npc_buttons := {}
var active_npc := ""
var smith_radius := 0.0
var npc_seen := {}
var info: Label
var objective_label: Label
var recipe_label: Label
var actions := {}
var world_layer: Control
var source_ui := {}
var source_maps := {}
var source_minimap: Control
var source_minimap_image: TextureRect
var source_map_pin: Texture2D
var source_minimap_arrow: TextureRect
var source_minimap_heading := Vector2.ZERO
var attack_move_until := 0
var interest_attack_anchor := Vector2.INF
var interest_attack_start_tick := 0
var interest_attack_end_tick := 0
var interest_locked_samples := 0
var interest_lock_displacement := 0.0
var palette_buttons: Array[Button] = []
var palette_layout := ConfigFile.new()
var source_skill_catalog := {}
var source_learning_status: Label
var source_learning_button: Button
var source_learning_request := {}
var catalog_textures := {}
var skill_tree_window: Window
var skill_tree_style: TabBar
var skill_tree_scroll: ScrollContainer
var skill_tree_branches: VBoxContainer
var skill_tree_detail: VBoxContainer
var skill_tree_selected := ""
var skill_tree_nodes := {}
var palette_icons := {}
var captured_source_maps := {}
var seam_captured := false
var world_3d_view: Control
var view_button: Button
var orbit_dragging := false
var test_mode := false
var test_solo := false
var test_growth := false
var bow_preview := false
var bow_trial := false
var bow_trial_verified_range := false
var bow_trial_started := -1
var bow_trial_arrows := 0
var bow_trial_hits := 0
var bow_trial_casts := 0
var bow_trial_stamina := -1
var bow_trial_busy := false
var bow_trial_moved := false
var bow_trial_returned := false
var bow_trial_home := false
var bow_trial_returns := 0
var bow_trial_target := ""
var bow_trial_shots := {}
var trial_preview := false
var books_preview := false
var field_preview := false
var hunt_demo := false
var plains_source_preview := false
var plains_waypoint := 0
var plains_roundtrip := PackedFloat32Array()
var plains_quest_points := PackedVector2Array()
var plains_quest_releases := 0
var selected_regional_target := ""
var player_health_bar: ProgressBar
var player_health_text: Label
var character_window: Window
var character_stats: Label
var regional_test_targets: Array[String] = []
var regional_test_hits := {}
var regional_test_deaths := {}
var regional_test_started := 0
var regional_test_home := false
var regional_test_moved := false
var regional_test_reload := false
var plains_entries := 0
var plains_exits := 0
var in_plains := false
var plains_memory: Array[Dictionary] = []
var measure_frame_times := false
var area_heading: Label
var inside_hunt := false
var field_entries := 0
var field_exits := 0
var field_book_seen := false
var field_captured := false
var test_recycled := 0
var test_composed := false
var test_trial_blocked := false
var test_trial_requested := false
var study_window: Window
var study_rows: VBoxContainer
var bow_hit_checked := false
var bow_skill_hits := 0
var bow_returned_to_sword := false
var bow_shot_from_range := false
var bow_captured := false
const SWORD_HIT_TICKS := {"101001": 35, "101002": 25, "101003": 25, "101004": 41, "101005": 59}
const SWORD_PREVIOUS_STAGE := {"101002": "101001", "101003": "101002", "101004": "101003", "101005": "101004"}
const SWORD_SWING_TICKS := {"101001": 36, "101002": 38, "101003": 38, "101004": 44}
const SWORD_TOTAL_TICKS := {"101001": 76, "101002": 78, "101003": 88, "101004": 84, "101005": 120}
var sword_attack_started: Dictionary
var sword_hits: Dictionary
var sword_fastest_combo: Dictionary
const SWORD_TEST_RATIOS := {"101001": 0.9, "101002": 1.0, "101003": 1.2, "101004": 1.0, "101005": 1.5}
var sword_test_hp := {}
var sword_damage_verified := {}
var sword_mastery_hits := 0
var sword_damage_captured := false
var sword_fifth_captured := false
var check_bow_starter := false
var start_weapon := "W_0001"
var server_address := ""
var check_growth_reload := false
var growth_damage_checked := false
var growth_skill_checked := false
var test_waypoint := 0
var trial_route: Array[Vector2] = []
var test_trial_waypoint := 0
var test_action_at := 0
var test_captured := false
var test_battle_captured := false
var connect_check := false
var connect_check_started := false
var check_monster_interest := false
var interest_stage := 0
var interest_id := ""
var interest_initial_hp := 0.0
var interest_hit_hp := -1.0
var interest_enters := 0
var interest_leaves := 0
var interest_released := false
var interest_restored := false
var interest_reused := false
var interest_hidden_snapshot := false
var interest_second_id := ""
var interest_second_model: Node3D
var interest_shared_snapshot := false
var interest_independent_snapshot := false


func setup(bundle: Dictionary) -> void:
	terrain = bundle.data.terrain
	digest = bundle.sha256
	var args := OS.get_cmdline_user_args()
	test_mode = "--play-check" in args
	test_solo = "--play-check-solo" in args
	test_growth = "--play-check-growth" in args
	bow_preview = "--play-bow" in args
	bow_trial = "--play-bow-trial" in args
	trial_preview = "--play-trial" in args
	books_preview = "--play-books" in args
	field_preview = "--play-field" in args
	hunt_demo = "--play-hunt-demo" in args
	plains_source_preview = "--play-plains-source-quest" in args
	if hunt_demo:
		load_skill_catalog()
		var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
		if config is Dictionary:
			smith_radius = float(config.get("workshop", {}).get("interact_radius", 0))
		var ui_path := SOURCE_UI + "layout.json"
		if FileAccess.file_exists(ui_path):
			var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(ui_path))
			if layout is Dictionary:
				source_ui = layout
				for name in ["freeport", "teress"]:
					source_maps[name] = load(SOURCE_UI + name + ".jpg")
				source_map_pin = load(SOURCE_UI + "minimap_player.png")
				if not test_mode:
					palette_layout.load(PALETTE_SAVE)
	measure_frame_times = field_preview and test_mode and "--play-frame-times" in args
	check_bow_starter = "--play-start-bow-check" in args
	check_growth_reload = "--play-growth-reload" in args
	connect_check = "--play-connect-check" in args
	check_monster_interest = "--play-monster-interest-check" in args
	regional_test_reload = "--play-regional-reload-check" in args
	wants_prediction = "--play-predict" in args and not connect_check
	prediction_step_height = float(bundle.data.source_step_height)
	server_address = value_after(args, "--play-client")
	if "--play-start-bow" in args:
		start_weapon = "W_0002"
	key = OS.get_environment("YUANLIE_PLAY_KEY")
	route = get_parent().smith_route_points(terrain)
	route.push_front(Vector2(terrain.walk_x, -8.0))
	if field_preview:
		route.push_front(Vector2(terrain.walk_x, float(terrain.z_offset) + 0.4))
		trial_route = get_parent().smith_return_points(terrain)
		trial_route.append(Vector2(terrain.walk_x, -8.0))
		trial_route.append(route[0])
	if terrain.has("plains"):
		var seam := REED_HUNT.south_edge(terrain)
		var far_point := seam - int(terrain.plains.rows) * float(terrain.step_z) + 4.0
		plains_roundtrip = PackedFloat32Array([seam + 37.0, far_point, seam + 37.0, far_point, seam + 37.0])
		if terrain.plains.has("quest_markers"):
			plains_quest_points = PLAINS_ENTRY.quest_walk_points(terrain, 37.0)
			plains_quest_points.append_array(PLAINS_ENTRY.quest_walk_points(terrain, 37.0))
	if ResourceLoader.exists("res://terrain.png"):
		terrain_texture = load("res://terrain.png")
	terrain_rect = Rect2(terrain.x_offset, terrain.z_offset, (terrain.width - 1) * terrain.step_x, (terrain.height - 1) * terrain.step_z)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_interface()
	if bow_preview and not test_mode and not check_growth_reload and not "--play-start-bow" in args:
		show_start_choice()
	else:
		connect_to_test_server()


func connect_to_test_server() -> void:
	if server_address.is_empty() or key.is_empty() or socket.connect_to_url(server_address) != OK:
		set_connection_status("连接失败。请检查测试服地址和角色凭证。")
		set_process(false)
	else:
		set_connection_status("正在连接测试服…")
		set_process(true)


func show_start_choice() -> void:
	set_process(false)
	status.text = "选择起始武器"
	var chooser: Container = GridContainer.new() if hunt_demo else HBoxContainer.new()
	var choices := ["W_0001", "W_0002"]
	if hunt_demo:
		chooser.columns = 4
		var sex := "female" if "--play-female" in OS.get_cmdline_user_args() else "male"
		var manifest := "res://extra_weapons_%s.json" % sex
		if FileAccess.file_exists(manifest):
			var extra: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
			if extra is Array:
				choices.append_array(extra)
		build_start_screen(chooser)
	else:
		status.get_parent().add_child(chooser)
		status.get_parent().move_child(chooser, status.get_index() + 1)
	for weapon: String in choices:
		var button := Button.new()
		button.text = WEAPON_NAMES[weapon]
		if hunt_demo:
			button.custom_minimum_size = Vector2(128, 48)
			button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(func():
			chooser.hide()
			start_weapon = weapon
			chooser.queue_free()
			connect_to_test_server())
		chooser.add_child(button)
	if hunt_demo:
		var first_button: Button = chooser.get_child(0)
		first_button.grab_focus()


func build_start_screen(chooser: Container) -> void:
	get_window().title = "渊猎 · 单人试玩"
	start_screen = Panel.new()
	start_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("182321")
	start_screen.add_theme_stylebox_override("panel", background)
	add_child(start_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	start_screen.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var title := add_label(column, "渊猎")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	start_status = add_label(column, "选择起始武器，进入自由港")
	start_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_status.add_theme_font_size_override("font_size", 19)
	start_status.add_theme_color_override("font_color", Color("f1d098"))
	chooser.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chooser.add_theme_constant_override("h_separation", 12)
	chooser.add_theme_constant_override("v_separation", 12)
	column.add_child(chooser)


func set_connection_status(message: String) -> void:
	status.text = message
	if start_status != null:
		start_status.text = message


func finish_start_screen() -> void:
	# 首个角色坐标和资产都收到后再让出开场页，避免看到尚无镜头的视口。
	if start_screen == null or assets.is_empty() or not state.get("positions", {}).has(identity):
		return
	start_screen.queue_free()
	start_screen = null
	start_status = null
	status.text = "已进入自由港"


func build_interface() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	var view_area := Control.new()
	view_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_area.gui_input.connect(select_monster_at_pointer.bind(view_area))
	row.add_child(view_area)
	world_layer = Control.new()
	world_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_layer.clip_contents = true
	world_layer.draw.connect(draw_world)
	view_area.add_child(world_layer)
	if DisplayServer.get_name() != "headless" and not "--play-map" in OS.get_cmdline_user_args():
		var female := "--play-female" in OS.get_cmdline_user_args()
		var player_rig := "res://rig_female.json" if female else "res://rig_probe.json"
		if bow_trial or hunt_demo:
			player_rig = "res://rig_bow_trial_%s.json" % ("female" if female else "male")
		var have_rigs := true
		for path in [player_rig, "res://b2_creepwarrior_rig.json", "res://b2_darkbinder_rig.json"]:
			have_rigs = have_rigs and FileAccess.file_exists(path)
		if (female or hunt_demo) and not have_rigs:
			push_error("当前试玩缺少 Godot 骨骼资源")
			get_tree().quit(1)
			return
		if have_rigs:
			world_3d_view = load("res://playable_world.gd").new()
			world_3d_view.plains_digest = digest
			world_3d_view.local_player_rig_path = player_rig
			world_3d_view.frame_times_enabled = measure_frame_times
			world_3d_view.render_timers_enabled = "--play-render-timers" in OS.get_cmdline_user_args()
			world_3d_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			view_area.add_child(world_3d_view)
			world_3d_view.setup(get_parent(), terrain)
			world_layer.hide()
	var sidebar := PanelContainer.new()
	sidebar.custom_minimum_size.x = 284
	var background := StyleBoxFlat.new()
	background.bg_color = Color("182321")
	background.content_margin_left = 18
	background.content_margin_right = 18
	background.content_margin_top = 15
	background.content_margin_bottom = 15
	sidebar.add_theme_stylebox_override("panel", background)
	row.add_child(sidebar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	sidebar.add_child(column)
	area_heading = Label.new()
	area_heading.text = "渊猎 · 自由港"
	area_heading.add_theme_font_size_override("font_size", 24)
	column.add_child(area_heading)
	status = add_label(column, "正在连接测试服…")
	info = add_label(column, "等待角色数据")
	objective_label = add_label(column, "")
	objective_label.add_theme_color_override("font_color", Color("f1d098"))
	recipe_label = add_label(column, "")
	var study_button: Button
	for entry: Array in [["accept", "接取教学"], ["attack", "攻击 · 空格"], ["pickup", "领取材料"],
			["recipe", "查看工匠配方"], ["craft", "打造手套"], ["equip", "穿戴手套"], ["deliver", "交付教学"]]:
		var button := Button.new()
		button.text = entry[1]
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(perform_action.bind(entry[0]))
		if entry[0] == "attack":
			button.button_down.connect(func(): begin_source_bow())
			button.button_up.connect(func(): end_source_bow("release"))
		column.add_child(button)
		actions[entry[0]] = button
	if world_3d_view != null:
		view_button = Button.new()
		view_button.text = "查看地图 · Tab"
		view_button.focus_mode = Control.FOCUS_NONE
		view_button.pressed.connect(toggle_map)
		column.add_child(view_button)
	var growth_button := Button.new()
	growth_button.focus_mode = Control.FOCUS_NONE
	growth_button.hide()
	growth_button.disabled = true
	growth_button.pressed.connect(perform_action.bind("growth"))
	column.add_child(growth_button)
	actions.growth = growth_button
	if bow_trial:
		var button := Button.new()
		button.text = "快速箭 · 2"
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = true
		button.pressed.connect(perform_action.bind("bow_trial"))
		column.add_child(button)
		column.move_child(button, info.get_index() + 1)
		actions.bow_trial = button
	if bow_preview:
		var button := Button.new()
		button.text = "切换武器 · Q"
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = true
		button.pressed.connect(perform_action.bind("weapon"))
		column.move_child(growth_button, info.get_index() + 1)
		column.add_child(button)
		column.move_child(button, growth_button.get_index() + 1)
		actions.weapon = button
	if trial_preview:
		var button := Button.new()
		study_button = button
		button.text = "魔躯修习与试炼"
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func():
			refresh_study()
			study_window.popup_centered(Vector2i(420, 445) if books_preview else Vector2i(380, 320)))
		column.add_child(button)
		column.move_child(button, info.get_index() + 1)
		study_window = Window.new()
		study_window.title = "魔躯修习与试炼"
		study_window.visible = false
		study_window.close_requested.connect(study_window.hide)
		add_child(study_window)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "top", "right", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 14)
		study_window.add_child(margin)
		study_rows = VBoxContainer.new()
		margin.add_child(study_rows)
	if hunt_demo:
		build_hunt_hud(view_area, sidebar, study_button)
		build_npc_dialog()
		build_quest_journal()
		build_craft_window()
	else:
		add_label(column, "WASD 移动 · 空格攻击\n按住右键拖动旋转视角\n地图金线通往板甲工匠。")


func hunt_panel(fill: Color) -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = fill
	panel.border_color = Color("876d47")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 8
	panel.content_margin_bottom = 8
	return panel


func build_hunt_hud(view_area: Control, sidebar: PanelContainer, study_button: Button) -> void:
	var hunt_theme := Theme.new()
	hunt_theme.default_font_size = 15
	hunt_theme.set_stylebox("normal", "Button", hunt_panel(Color("25282d")))
	hunt_theme.set_stylebox("hover", "Button", hunt_panel(Color("45392a")))
	hunt_theme.set_stylebox("pressed", "Button", hunt_panel(Color("5a462c")))
	hunt_theme.set_stylebox("disabled", "Button", hunt_panel(Color("202126")))
	hunt_theme.set_color("font_color", "Button", Color("f3e5ca"))
	theme = hunt_theme
	sidebar.reparent(view_area, false)
	sidebar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	sidebar.offset_left = -310
	sidebar.offset_right = -18
	sidebar.offset_top = 18
	sidebar.offset_bottom = 18
	sidebar.add_theme_stylebox_override("panel", hunt_panel(Color("182027e8")))
	var health_panel := PanelContainer.new()
	health_panel.position = Vector2(18, 18)
	health_panel.custom_minimum_size.x = 245
	health_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_panel.add_theme_stylebox_override("panel", hunt_panel(Color("182027e8")))
	view_area.add_child(health_panel)
	var health_column := VBoxContainer.new()
	health_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_panel.add_child(health_column)
	player_health_text = add_label(health_column, "生命 · 等待同步")
	player_health_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_health_bar = ProgressBar.new()
	player_health_bar.custom_minimum_size.y = 12
	player_health_bar.show_percentage = false
	player_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_health_bar.add_theme_stylebox_override("background", hunt_panel(Color("422a30")))
	player_health_bar.add_theme_stylebox_override("fill", hunt_panel(Color("c84b50")))
	health_column.add_child(player_health_bar)
	area_heading.add_theme_font_size_override("font_size", 19)
	status.add_theme_color_override("font_color", Color("aab2b6"))
	info.hide()
	recipe_label.hide()
	for action in ["accept", "recipe", "craft", "equip", "deliver"]:
		actions[action].hide()
	var anchor := CenterContainer.new()
	view_area.add_child(anchor)
	anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -74
	anchor.offset_bottom = -18
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", hunt_panel(Color("182027e8")))
	anchor.add_child(panel)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	panel.add_child(bar)
	if not source_ui.is_empty():
		anchor.offset_top = -132
		anchor.offset_bottom = -66
		build_source_palette(view_area)
		build_source_minimap(view_area)
		sidebar.offset_top = 197
		sidebar.offset_bottom = 197
		actions.growth.hide()
	for action in (["attack", "weapon", "pickup"] if not source_ui.is_empty() else ["attack", "growth", "weapon", "pickup"]):
		actions[action].reparent(bar, false)
	var bag_button := Button.new()
	bag_button.text = "背包 · I"
	# 工具栏已有独立快捷键，点击后不保留会响应空格确认的键盘焦点。
	bag_button.focus_mode = Control.FOCUS_NONE
	bag_button.pressed.connect(open_hunt_inventory)
	bar.add_child(bag_button)
	var character_button := Button.new()
	character_button.text = "角色 · C"
	character_button.focus_mode = Control.FOCUS_NONE
	character_button.pressed.connect(toggle_character_window)
	bar.add_child(character_button)
	if not source_skill_catalog.is_empty():
		var tree_button := Button.new()
		tree_button.text = "技能树 · K"
		tree_button.focus_mode = Control.FOCUS_NONE
		tree_button.pressed.connect(open_skill_tree)
		bar.add_child(tree_button)
		build_skill_tree()
	var journal_button := Button.new()
	journal_button.text = "指引 · J" if "--play-early-guide" in OS.get_cmdline_user_args() else "任务 · J"
	journal_button.focus_mode = Control.FOCUS_NONE
	journal_button.pressed.connect(toggle_quest_journal)
	bar.add_child(journal_button)
	if study_button != null:
		study_button.text = "魔躯"
		study_button.reparent(bar, false)
	if view_button != null:
		view_button.text = "地图 · Tab"
		view_button.reparent(bar, false)
	build_equipment_window()
	build_character_window()


func build_character_window() -> void:
	character_window = Window.new()
	character_window.title = "角色属性"
	character_window.visible = false
	character_window.transient = true
	character_window.unresizable = true
	character_window.close_requested.connect(character_window.hide)
	add_child(character_window)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", hunt_panel(Color("182027")))
	character_window.add_child(panel)
	character_stats = add_label(panel, "")
	character_stats.add_theme_constant_override("line_spacing", 7)
	character_window.window_input.connect(close_character_from_key)


func toggle_character_window() -> void:
	if character_window.visible:
		character_window.hide()
	else:
		refresh_character_window()
		character_window.popup_centered(Vector2i(370, 404))


func close_character_from_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_C, KEY_ESCAPE]:
		character_window.hide()


func refresh_character_window() -> void:
	var stats: Dictionary = assets.get("stats", {})
	if stats.is_empty():
		character_stats.text = "等待角色数据"
		return
	var growth: Dictionary = assets.get("growth", {})
	var health: Dictionary = state.get("health", assets.get("health", {}))
	var maximum := int(health.get("maximum", stats.get("hp_max", 0)))
	var resists: Dictionary = stats.get("resists", {})
	var rows := [
		"魔躯 %d 重   ·   %s" % [growth.get("level", 0), WEAPON_NAMES.get(growth.get("weapon_id", ""), "未持武器")],
		"生命 %d / %d   ·   耐力上限 %d   ·   能量上限 %d" % [
			health.get("current", maximum), maximum, stats.get("stamina_max", 0), stats.get("energy_max", 0)],
		"",
		"力量 %d   ·   敏捷 %d" % [stats.get("strength", 0), stats.get("dexterity", 0)],
		"智力 %d   ·   体质 %d" % [stats.get("intelligence", 0), stats.get("constitution", 0)],
		"",
		"物理攻击 %.2f   ·   法术攻击 %.2f–%.2f" % [
			stats.get("attack", 0), stats.get("magic_attack_min", 0), stats.get("magic_attack_max", 0)],
		"物理暴击 %.2f%%   ·   法术暴击 %.2f%%" % [
			stats.get("base_physical_critical_percent", 0), stats.get("base_magic_critical_percent", 0)],
		"物理护甲 %d   ·   法术护甲 %d" % [stats.get("armor_points", 0), stats.get("magic_armor_points", 0)],
		"额外物理减伤 %.1f%%   ·   额外法术减伤 %.1f%%" % [
			float(stats.get("toughness_physical_reduction", 0)) * 100.0,
			float(stats.get("dual_magic_reduction", 0)) * 100.0],
		"",
		"火抗 %d   ·   冰抗 %d   ·   雷抗 %d" % [resists.get("FR", 0), resists.get("CR", 0), resists.get("LR", 0)],
		"毒抗 %d   ·   神圣抗性 %d   ·   邪恶抗性 %d" % [resists.get("PR", 0), resists.get("HR", 0), resists.get("UR", 0)],
	]
	character_stats.text = "\n".join(rows)


func build_equipment_window() -> void:
	inventory_window = Window.new()
	inventory_window.title = "猎人背包"
	inventory_window.visible = false
	inventory_window.transient = true
	inventory_window.unresizable = true
	inventory_window.close_requested.connect(inventory_window.hide)
	add_child(inventory_window)
	add_source_window_skin(inventory_window, "inventory")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32 if side == "top" else 16)
	inventory_window.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	add_source_window_heading(column, "inventory", "背包")
	inventory_list = ItemList.new()
	inventory_list.max_columns = 0
	inventory_list.fixed_column_width = 54
	inventory_list.icon_mode = ItemList.ICON_MODE_TOP
	inventory_list.fixed_icon_size = Vector2i(36, 36)
	inventory_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	apply_source_list_background(inventory_list)
	column.add_child(inventory_list)
	inventory_list.item_selected.connect(func(_index: int): refresh_inventory_selection())
	inventory_selection = add_label(column, "")
	inventory_text = add_label(column, "")
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	inventory_equip = Button.new()
	inventory_equip.text = "穿戴所选"
	inventory_equip.disabled = true
	inventory_equip.pressed.connect(equip_inventory_selection)
	buttons.add_child(inventory_equip)
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(inventory_window.hide)
	buttons.add_child(close)
	var compare := Button.new()
	compare.text = "承伤对照"
	compare.visible = "--play-flow-kits" in OS.get_cmdline_user_args()
	compare.pressed.connect(func(): send({"type": "C2S_ArmorComparison"}))
	buttons.add_child(compare)
	armor_comparison_dialog = AcceptDialog.new()
	armor_comparison_dialog.title = "40 级护甲与火抗对照"
	add_child(armor_comparison_dialog)
	var presets := HBoxContainer.new()
	column.add_child(presets)
	inventory_preset_picker = OptionButton.new()
	inventory_preset_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_preset_picker.clip_text = true
	inventory_preset_picker.item_selected.connect(func(_index: int): select_preset_weapon())
	presets.add_child(inventory_preset_picker)
	inventory_preset = Button.new()
	inventory_preset.text = "保存"
	inventory_preset.tooltip_text = "保存所选预配格的武器和装备"
	inventory_preset.pressed.connect(save_current_equipment_preset)
	presets.add_child(inventory_preset)
	inventory_preset_load = Button.new()
	inventory_preset_load.text = "载入"
	inventory_preset_load.pressed.connect(load_selected_equipment_preset)
	presets.add_child(inventory_preset_load)
	inventory_preset_status = add_label(column, "")
	inventory_preset_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var editor := HBoxContainer.new()
	column.add_child(editor)
	inventory_preset_weapon = OptionButton.new()
	inventory_preset_weapon.add_item("剑")
	inventory_preset_weapon.add_item("弓")
	inventory_preset_weapon.item_selected.connect(func(_index: int): refresh_equipment_preset_selection())
	editor.add_child(inventory_preset_weapon)
	inventory_preset_assign = Button.new()
	inventory_preset_assign.text = "将所选装备加入或移出预配"
	inventory_preset_assign.pressed.connect(toggle_preset_item)
	editor.add_child(inventory_preset_assign)


func build_source_palette(view_area: Control) -> void:
	var palette := Control.new()
	view_area.add_child(palette)
	palette.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	palette.offset_left = -232
	palette.offset_right = 232
	palette.offset_top = -54
	palette.offset_bottom = -6
	palette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for right: bool in [false, true]:
		var flourish := TextureRect.new()
		flourish.texture = load(SOURCE_UI + "wings.png")
		flourish.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flourish.position = Vector2(430 if right else -81, -35)
		flourish.size = Vector2(115, 120)
		flourish.flip_h = right
		flourish.mouse_filter = Control.MOUSE_FILTER_IGNORE
		palette.add_child(flourish)
	var styles := {}
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxTexture.new()
		var variant: String = {"hover": "focus", "pressed": "focus", "disabled": "disable"}.get(state_name, state_name)
		style.texture = load(SOURCE_UI + "slot_" + variant + ".png")
		styles[state_name] = style
	palette_icons = {"W_0001": load(SOURCE_UI + "sword.png"), "W_0002": load(SOURCE_UI + "bow.png")}
	for slot: Array in source_ui.slots:
		var index := int(slot[0])
		var button := Button.new()
		button.position = Vector2(float(slot[1]), 0)
		button.size = Vector2.ONE * float(slot[2])
		button.focus_mode = Control.FOCUS_NONE
		button.expand_icon = true
		for state_name: String in styles:
			button.add_theme_stylebox_override(state_name, styles[state_name])
		button.pressed.connect(use_palette_slot.bind(index))
		button.set_drag_forwarding(func(_point: Vector2): return palette_drag(index),
			func(_point: Vector2, payload: Variant): return can_assign_palette(payload),
			func(_point: Vector2, payload: Variant): assign_palette(index, payload))
		palette.add_child(button)
		var key_label := Label.new()
		key_label.text = str((index + 1) % 10)
		key_label.position = Vector2(4, 1)
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_label.add_theme_font_size_override("font_size", 10)
		button.add_child(key_label)
		palette_buttons.append(button)


func palette_slot(weapon: String) -> int:
	return clampi(int(palette_layout.get_value("weapon_slots", weapon, 0)), 0, PALETTE_KEYS.size() - 1)


func massive_strike_slot() -> int:
	var growth: Dictionary = assets.get("growth", {})
	var weapon: String = growth.get("weapon_id", "")
	if guard_enabled and weapon in ["W_0001", "W_0003"] and growth.get("learned", {}).has(MASSIVE_STRIKE_ID):
		return (palette_slot(weapon) + 1) % PALETTE_KEYS.size()
	return -1


func refresh_massive_strike_slot() -> void:
	var slot := massive_strike_slot()
	if slot < 0 or slot >= palette_buttons.size():
		return
	var button := palette_buttons[slot]
	var counter := int(state.get("counter_ticks", 0))
	var cooldown := int(state.get("massive_strike_cooldown_ticks", 0))
	var rank := int(assets.growth.learned[MASSIVE_STRIKE_ID])
	var detail := "需要反击"
	if cooldown > 0:
		detail = "冷却 %d 秒" % ceili(float(cooldown) / Engine.physics_ticks_per_second)
	elif counter > 0:
		detail = "反击剩余 %d 秒" % ceili(float(counter) / Engine.physics_ticks_per_second)
	button.tooltip_text = "重击 · %d 阶 · %s" % [rank, detail]
	button.self_modulate = Color.WHITE if cooldown == 0 and counter > 0 else Color(0.7, 0.7, 0.7)


func refresh_palette() -> void:
	if palette_buttons.is_empty() or assets.is_empty():
		return
	var growth: Dictionary = assets.get("growth", {})
	var weapon: String = growth.get("weapon_id", "")
	var slot := palette_slot(weapon)
	var skill_id: String = equipped_skill().get("skill_id", "")
	var icon := catalog_texture(source_skill_catalog.get("shortcut_icons", {}).get(skill_id, ""))
	var strike_slot := massive_strike_slot()
	var defender_slots := defender_palette_slots(weapon)
	for index in range(palette_buttons.size()):
		var button := palette_buttons[index]
		button.self_modulate = Color.WHITE
		button.text = ""
		button.icon = (icon if icon != null else palette_icons.get(weapon)) if index == slot else null
		if index == slot and not growth.get("learned", {}).has(skill_id):
			button.icon = null
		button.tooltip_text = actions.growth.text if index == slot else "空槽位"
		if index == strike_slot:
			button.icon = catalog_texture("t_10601")
			if button.icon == null:
				button.text = "重击"
		elif defender_slots.has(index):
			var defender_skill: String = defender_slots[index]
			var icon_id: String = DUAL_PIERCE_ICONS.get(defender_skill, SPELL_ICONS.get(defender_skill,
				HEAVY_SKILLS.get(defender_skill, DEFENDER_SKILLS.get(defender_skill, ["", ""])[1])))
			var skill_name: String = SKILL_NAMES.get(defender_skill, "招式")
			button.icon = catalog_texture(icon_id)
			if button.icon == null:
				button.text = skill_name
			button.tooltip_text = "%s · %d 阶" % [skill_name, int(growth.learned[defender_skill])]
	refresh_massive_strike_slot()


func defender_palette_slots(weapon: String) -> Dictionary:
	var slots := {}
	if weapon == "W_0002":
		var progress: Dictionary = assets.get("growth", {})
		if not progress.has("hunt_guide"):
			return slots
		var index := palette_slot(weapon) + 1
		for skill: String in progress.definition.get("project_bow_skills", {}):
			if skill == "S_0002":
				continue
			if progress.learned.has(skill):
				slots[index % PALETTE_KEYS.size()] = skill
			index += 1
		return slots
	if guard_enabled and weapon in ["W_0001", "W_0003", "W_0005", "W_0006", "W_0007", "W_0008"]:
		var learned: Dictionary = assets.get("growth", {}).get("learned", {})
		var index := palette_slot(weapon) + 2
		var skills := HEAVY_SKILLS.keys() if weapon in ["W_0005", "W_0007"] else DEFENDER_SKILLS.keys()
		if weapon == "W_0006":
			skills = SPELL_ICONS.keys()
		elif weapon == "W_0008":
			skills = DUAL_PIERCE_ICONS.keys()
		for skill: String in skills:
			if learned.has(skill):
				slots[index % PALETTE_KEYS.size()] = skill
			index += 1
		if weapon == "W_0001":
			var free_slots := []
			for offset in range(2, PALETTE_KEYS.size()):
				var slot := (palette_slot(weapon) + offset) % PALETTE_KEYS.size()
				if not slots.has(slot):
					free_slots.append(slot)
			for skill: String in SWORD_AREA_SPELLS:
				if learned.has(skill) and not free_slots.is_empty():
					slots[free_slots.pop_front()] = skill
	return slots


func use_palette_slot(index: int) -> void:
	if assets.is_empty():
		return
	var weapon: String = assets.get("growth", {}).get("weapon_id", "")
	if index == massive_strike_slot():
		send({"type": "C2S_Attack", "target": attack_target(), "skill_id": MASSIVE_STRIKE_ID})
	elif index == palette_slot(weapon):
		perform_action("growth")
	else:
		var skill: String = defender_palette_slots(weapon).get(index, "")
		if not skill.is_empty():
			send({"type": "C2S_Attack", "target": attack_target(), "skill_id": skill})


func palette_drag(index: int) -> Variant:
	var weapon: String = assets.get("growth", {}).get("weapon_id", "")
	if weapon.is_empty() or index != palette_slot(weapon):
		return null
	var skill: String = equipped_skill().get("skill_id", "")
	return {"weapon": weapon, "skill": skill} if assets.growth.learned.has(skill) else null


func can_assign_palette(payload: Variant) -> bool:
	if not payload is Dictionary or assets.is_empty():
		return false
	var growth: Dictionary = assets.get("growth", {})
	return payload.get("weapon") == growth.get("weapon_id") and payload.get("skill") == equipped_skill().get("skill_id") \
		and growth.get("learned", {}).has(payload.get("skill"))


func assign_palette(index: int, payload: Dictionary) -> void:
	if not can_assign_palette(payload):
		return
	palette_layout.set_value("weapon_slots", payload.weapon, index)
	if not test_mode and palette_layout.save(PALETTE_SAVE) != OK:
		push_warning("技能快捷栏配置未能保存")
	refresh_palette()


func build_source_minimap(view_area: Control) -> void:
	source_minimap = Control.new()
	view_area.add_child(source_minimap)
	source_minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	source_minimap.offset_left = -186
	source_minimap.offset_right = -18
	source_minimap.offset_top = 18
	source_minimap.offset_bottom = 186
	source_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	source_minimap_image = TextureRect.new()
	source_minimap_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	source_minimap_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	source_minimap.add_child(source_minimap_image)
	source_minimap_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mask := Shader.new()
	mask.code = """shader_type canvas_item;
uniform vec2 map_center = vec2(0.5);
void fragment() {
	float edge = 1.0 - smoothstep(0.46, 0.472, length(UV - vec2(0.5)));
	vec2 sample_point = map_center + (UV - vec2(0.5)) * 0.16;
	COLOR = vec4(texture(TEXTURE, clamp(sample_point, vec2(0.0), vec2(1.0))).rgb, edge);
}
"""
	var material := ShaderMaterial.new()
	material.shader = mask
	source_minimap_image.material = material
	for part in ["border", "player"]:
		var picture := TextureRect.new()
		picture.texture = source_map_pin if part == "player" else load(SOURCE_UI + "minimap_border.png")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		source_minimap.add_child(picture)
		if part == "border":
			picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		else:
			source_minimap_arrow = picture
			picture.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			picture.offset_left = -9
			picture.offset_right = 9
			picture.offset_top = -9
			picture.offset_bottom = 9
			picture.pivot_offset = Vector2(9, 9)


func source_map_uv(point: Vector2, map_name: String) -> Vector2:
	var units := float(source_ui.units)
	var source := Vector2(float(source_ui.origin[0]) + point.x * units, float(source_ui.origin[1]) - point.y * units)
	if map_name == "teress":
		var entry: Array = source_ui.entry
		var east := point.x - float(terrain.walk_x)
		var south := REED_HUNT.south_edge(terrain) - point.y
		source = Vector2(entry[0], entry[1]) + units * Vector2(south * entry[2] + east * entry[3],
			south * entry[3] - east * entry[2])
	var bounds: Array = source_ui.maps[map_name]
	return Vector2((source.x - bounds[0]) / (bounds[2] - bounds[0]), (bounds[3] - source.y) / (bounds[3] - bounds[1]))


func update_source_minimap() -> void:
	var points: Dictionary = state.get("positions", {})
	if not points.has(identity):
		return
	var map_name := "teress" if in_plains else "freeport"
	source_minimap_image.texture = source_maps[map_name]
	var point := flat_point(points[identity])
	if predicted_walker != null:
		point = Vector2(predicted_walker.position.x, predicted_walker.position.z)
	var uv := source_map_uv(point, map_name)
	source_minimap_image.material.set_shader_parameter("map_center", uv)
	if source_minimap_heading.length_squared() > 0.001:
		var map_heading := source_map_uv(point + source_minimap_heading, map_name) - uv
		source_minimap_arrow.rotation = map_heading.angle() + PI * 0.5


func draw_source_field_map(point: Vector2) -> void:
	var map_name := "teress" if in_plains else "freeport"
	var texture: Texture2D = source_maps[map_name]
	var extent := maxf(160.0, minf(world_layer.size.x - 90.0, world_layer.size.y - 105.0))
	var frame := Rect2((world_layer.size - Vector2.ONE * extent) / 2, Vector2.ONE * extent)
	world_layer.draw_texture_rect(texture, frame, false)
	world_layer.draw_rect(frame, Color("b39c70"), false, 2)
	draw_marker(frame.position + source_map_uv(point, map_name) * frame.size, Color("ffe5a6"), "你", 5)
	if map_name == "freeport":
		var path := PackedVector2Array()
		for waypoint: Vector2 in route:
			path.append(frame.position + source_map_uv(waypoint, map_name) * frame.size)
		world_layer.draw_polyline(path, Color("eed5a5"), 2.0, true)
		var smith: Array = terrain.markers.smith.position
		draw_marker(frame.position + source_map_uv(Vector2(smith[0], smith[2]), map_name) * frame.size,
			Color("f6bc6a"), "板甲工匠", 5, Vector2(10, -8))
		if not copper_route.is_empty():
			draw_marker(frame.position + source_map_uv(flat_point(copper_route.smith), map_name) * frame.size,
				Color("efb960"), "武器工匠", 5, Vector2(-64, -10))
			if copper_route.has("vendor"):
				draw_marker(frame.position + source_map_uv(flat_point(copper_route.vendor), map_name) * frame.size,
					Color("efd78c"), "商人", 4, Vector2(9, 12))
			for smith_entry: Dictionary in copper_route.get("outfit_smiths", {}).values():
				var smith_uv := source_map_uv(flat_point(smith_entry.position), map_name)
				draw_marker(frame.position + smith_uv * frame.size, Color("efb960"), smith_entry.title, 4)
	elif plains_source_preview:
		var points: Dictionary = terrain.plains.quest_markers
		for key: String in ["quest_npc", "objective"]:
			var coordinates: Array = points[key].position
			var mark := frame.position + source_map_uv(Vector2(coordinates[0], coordinates[2]), map_name) * frame.size
			draw_marker(mark, Color("f6bc6a"), "兰迪" if key == "quest_npc" else "苔蜘蛛猎区", 5, Vector2(10, -8))
		if not starter_hunt_position.is_empty():
			var starter_uv := source_map_uv(flat_point(starter_hunt_position), map_name)
			draw_marker(frame.position + starter_uv * frame.size, Color("9bd883"), "开荒猎区", 5, Vector2(10, -8))
		for site: String in copper_route.get("sites", {}):
			var point_cm: Array = copper_route.sites[site]
			var mark := frame.position + source_map_uv(flat_point(point_cm), map_name) * frame.size
			var title: String = copper_route.get("titles", {}).get(site, "泰雷斯矿点")
			draw_marker(mark, Color("ed9f55"), title.substr(3, 1), 4, Vector2(5, -5))
		var growth: Dictionary = assets.get("growth", {})
		if growth.get("trial_state") == "active" and early_hunt_guide() and int(growth.level) <= 30:
			var trial_point: Array = points.objective.position
			var trial_uv := source_map_uv(Vector2(trial_point[0], trial_point[2] + 6.0), map_name)
			draw_marker(frame.position + trial_uv * frame.size, Color("ff865d"), "突破试炼", 6, Vector2(10, 16))


func open_hunt_inventory() -> void:
	if assets.is_empty():
		return
	update_hunt_inventory()
	show_source_window(inventory_window, "inventory", Vector2i(356, 600))


func update_hunt_inventory() -> void:
	var growth: Dictionary = assets.get("growth", {})
	var definition: Dictionary = growth.get("definition", {})
	var names := ITEMS.duplicate()
	var intro_weapons := {}
	for weapon: Dictionary in [definition, definition.get("bow", {})] + definition.get("extra_weapons", {}).values():
		if weapon.has("intro_id"):
			names[weapon.intro_id] = WEAPON_NAMES.get(weapon.weapon_id, "武器") + "入门"
			if not growth.weapons.has(weapon.weapon_id):
				intro_weapons[weapon.intro_id] = weapon.weapon_id
		if weapon.has("book_id"):
			names[weapon.book_id] = SKILL_NAMES.get(weapon.skill_id, "技能") + " · 一阶"
	for rank: Dictionary in definition.get("trial", {}).get("ranks", []):
		names[rank.book_id] = "%s · %d阶" % [SKILL_NAMES.get(rank.skill_id, "技能"), rank.rank]
	for ranks: Dictionary in definition.get("staged_book_ranks", {}).values():
		for rank: Dictionary in ranks.values():
			names[rank.book_id] = book_label_for(rank)
	var fragment: String = definition.get("books", {}).get("fragment_id", "")
	names[fragment] = "技能书碎片"
	var selected := selected_inventory_id()
	inventory_list.clear()
	for item: String in assets.inventory:
		var index := add_inventory_item(item, "", names.get(item, item_display_name(item)), str(assets.inventory[item]), false, intro_weapons.get(item, ""))
		if item == selected:
			inventory_list.select(index)
	for equipment_id: String in assets.equipment:
		var item: Dictionary = assets.equipment[equipment_id]
		var equipped: bool = assets.get("slots", {}).values().has(equipment_id)
		var title: String = item.get("label", names.get(item.item_id, item_display_name(item.item_id)))
		var tile := ""
		if item.has("flow_stats"):
			tile = "%s%s" % [title.left(1), {"head": "头", "body": "胸", "leg": "腿", "hands": "手"}.get(item.slot, "")]
		var index := add_inventory_item(item.item_id, equipment_id, title,
			"已穿戴" if equipped else "1", equipped, "", tile)
		if equipment_id == selected:
			inventory_list.select(index)
	var stats: Dictionary = assets.get("stats", {})
	inventory_text.text = "金币 %d  ·  攻击 %d  ·  防御 %d" % [assets.get("gold", 0), stats.get("attack", 0), stats.get("defense", 0)]
	if stats.has("strength"):
		inventory_text.text = "金币 %d  ·  攻击 %.2f" % [assets.get("gold", 0), stats.attack]
		inventory_text.text += "\n力量 %d  敏捷 %d  智力 %d  体质 %d" % [stats.strength, stats.dexterity, stats.intelligence, stats.constitution]
		var health: Dictionary = assets.get("health", {})
		inventory_text.text += "\n生命 %d / %d  ·  护甲 %d" % [health.get("current", 0), stats.hp_max, stats.armor_points]
		var toughness := float(stats.get("toughness_physical_reduction", 0.0))
		if toughness > 0.0:
			inventory_text.text += "\n额外物理减伤 %.1f%%" % (toughness * 100.0)
		if float(stats.get("dual_physical_critical_percent", 0.0)) > 0.0:
			inventory_text.text += "\n锋刃 · 物理与法术暴击 +%d%%" % int(stats.dual_physical_critical_percent)
		if float(stats.get("dual_physical_reduction", 0.0)) > 0.0:
			inventory_text.text += "\n耐力训练 · 耐力上限 %d" % int(stats.stamina_max)
	var selected_preset := maxi(0, inventory_preset_picker.selected)
	var presets: Dictionary = growth.get("equipment_loadouts", {})
	var capacity := int(growth.get("equipment_loadout_capacity", 0))
	inventory_preset_picker.clear()
	for index in range(1, capacity + 1):
		var entry: Dictionary = presets.get(str(index), {})
		var label: String = "空" if entry.is_empty() else entry.get("label", "%s · %d 件" % [WEAPON_NAMES.get(entry.weapon_id, "武器"), entry.slots.size()])
		inventory_preset_picker.add_item("预配 %d · %s" % [index, label])
	if capacity > 0:
		inventory_preset_picker.select(mini(selected_preset, capacity - 1))
	refresh_equipment_preset_selection()
	refresh_inventory_selection()


func add_inventory_item(item_id: String, equipment_id: String, title: String, count: String, equipped: bool, intro_weapon := "", tile := "") -> int:
	var icon := interface_texture(item_id)
	var text := count if icon != null else "%s ×%s" % [title, count]
	if not tile.is_empty() and icon == null:
		text = tile + (" ✓" if equipped else "")
	var index := inventory_list.add_item(text, icon)
	inventory_list.set_item_tooltip(index, "%s   %s" % [title, count])
	inventory_list.set_item_metadata(index, {"id": equipment_id if not equipment_id.is_empty() else item_id,
		"title": "%s   %s" % [title, count], "can_equip": not equipment_id.is_empty() or not intro_weapon.is_empty(),
		"equipped": equipped, "intro_weapon": intro_weapon})
	return index


func selected_inventory_id() -> String:
	var selected := inventory_list.get_selected_items()
	return "" if selected.is_empty() else inventory_list.get_item_metadata(selected[0]).id


func refresh_inventory_selection() -> void:
	var selected := inventory_list.get_selected_items()
	var item: Dictionary = {} if selected.is_empty() else inventory_list.get_item_metadata(selected[0])
	inventory_equip.disabled = not item.get("can_equip", false)
	inventory_equip.text = "阅读入门书" if not item.get("intro_weapon", "").is_empty() else ("卸下所选" if item.get("equipped", false) else "穿戴所选")
	inventory_selection.text = item.get("title", "背包空着" if inventory_list.item_count == 0 else "选择物品查看名称")
	refresh_equipment_preset_selection()


func equip_inventory_selection() -> void:
	if not inventory_equip.disabled:
		var selected := inventory_list.get_selected_items()
		var metadata: Dictionary = inventory_list.get_item_metadata(selected[0])
		if not metadata.intro_weapon.is_empty():
			command({"type": "C2S_UnlockWeapon", "weapon_id": metadata.intro_weapon})
			return
		command({"type": "C2S_Equip", "equipment_id": selected_inventory_id(),
			"unequip": metadata.equipped})


func save_current_equipment_preset() -> void:
	var weapon: String = assets.get("growth", {}).get("weapon_id", "")
	if not inventory_preset.disabled:
		var request := {"type": "C2S_SaveEquipmentPreset", "weapon_id": weapon,
			"preset_slot": str(inventory_preset_picker.selected + 1)}
		if assets.get("growth", {}).has("wear_levels"):
			request.weapon_id = edited_preset_weapon()
			request.slots = edited_preset_slots()
		command(request)


func edited_preset_weapon() -> String:
	return "W_0001" if inventory_preset_weapon.selected == 0 else "W_0002"


func preset_draft_key() -> String:
	return "%d:%s" % [inventory_preset_picker.selected, edited_preset_weapon()]


func edited_preset_slots() -> Dictionary:
	var entry := selected_equipment_preset()
	var original: Dictionary = entry.get("slots", {}) if entry.get("weapon_id") == edited_preset_weapon() else {}
	return inventory_preset_drafts.get(preset_draft_key(), original)


func select_preset_weapon() -> void:
	var weapon: String = selected_equipment_preset().get("weapon_id", assets.get("growth", {}).get("weapon_id", ""))
	inventory_preset_weapon.select(1 if weapon == "W_0002" else 0)
	refresh_equipment_preset_selection()


func toggle_preset_item() -> void:
	var instance := selected_inventory_id()
	var item: Dictionary = assets.get("equipment", {}).get(instance, {})
	if inventory_preset_assign.disabled or item.is_empty():
		return
	var draft := edited_preset_slots().duplicate()
	if draft.get(item.slot) == instance:
		draft.erase(item.slot)
	else:
		draft[item.slot] = instance
	inventory_preset_drafts[preset_draft_key()] = draft
	refresh_equipment_preset_selection()


func refresh_equipment_preset_selection() -> void:
	if inventory_preset_assign == null:
		return
	var valid := inventory_preset_picker.selected >= 0
	var entry := selected_equipment_preset()
	inventory_preset.disabled = not valid or assets.get("growth", {}).get("weapon_id", "").is_empty()
	inventory_preset_load.disabled = entry.is_empty()
	var growth: Dictionary = assets.get("growth", {})
	var enabled := growth.has("wear_levels")
	inventory_preset_weapon.visible = enabled
	inventory_preset_assign.visible = enabled
	inventory_preset_status.text = "Q 换装"
	if not enabled:
		return
	var weapon := edited_preset_weapon()
	var owned: bool = growth.get("owned_weapons", {}).has(weapon)
	var level := int(growth.wear_levels.get(weapon, 0))
	var slots := edited_preset_slots()
	var instance := selected_inventory_id()
	var item: Dictionary = assets.get("equipment", {}).get(instance, {})
	var required := int(growth.equipment_wear_levels.get(instance, 0))
	var matches: bool = item.get("slot") != "rweapon" or item.get("weapon_id",
		"W_0001" if item.get("item_id") == "I_00073000" else "") == weapon
	var removing: bool = not item.is_empty() and slots.get(item.slot) == instance
	inventory_preset_assign.disabled = not valid or not owned or item.is_empty() or (not removing and (required > level or not matches))
	inventory_preset.disabled = not valid or not owned
	inventory_preset_load.disabled = entry.is_empty() or entry.get("weapon_id") != weapon
	inventory_preset_status.text = "魔躯 %d 重  ·  %s穿戴 %d 重  ·  已配置 %d 件" % [
		growth.level, "剑" if weapon == "W_0001" else "弓", level, slots.size()]
	var contents := PackedStringArray()
	for equipped_id: String in slots.values():
		var equipped: Dictionary = assets.get("equipment", {}).get(equipped_id, {})
		contents.append(equipped.get("label", item_display_name(equipped.get("item_id", "")) if not equipped.is_empty() else "装备已缺失"))
	inventory_preset_status.tooltip_text = "\n".join(contents)
	if not item.is_empty():
		inventory_preset_status.text += "  ·  所选需 %d 重%s" % [required, "（不足）" if required > level else ""]
	inventory_preset_assign.text = "从预配移出" if removing else "加入预配"


func selected_equipment_preset() -> Dictionary:
	return assets.get("growth", {}).get("equipment_loadouts", {}).get(str(inventory_preset_picker.selected + 1), {})


func load_selected_equipment_preset() -> void:
	var entry := selected_equipment_preset()
	if not entry.is_empty():
		command({"type": "C2S_SwitchWeapon", "weapon_id": entry.weapon_id,
			"preset_slot": str(inventory_preset_picker.selected + 1)})


func build_npc_dialog() -> void:
	npc_dialog = Window.new()
	npc_dialog.visible = false
	npc_dialog.exclusive = true
	npc_dialog.transient = true
	npc_dialog.unresizable = true
	npc_dialog.close_requested.connect(npc_dialog.hide)
	add_child(npc_dialog)
	add_source_window_skin(npc_dialog, "dialog")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40 if side == "bottom" else 20)
	npc_dialog.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	npc_dialog_heading = add_label(column, "")
	npc_dialog_heading.add_theme_color_override("font_color", Color("f3d195"))
	npc_text = add_label(column, "")
	npc_text.custom_minimum_size.y = 70
	for action: String in ["accept", "recipe", "deliver"]:
		var button := Button.new()
		button.text = "打开工匠制作" if action == "recipe" else actions[action].text
		button.pressed.connect(perform_action.bind(action))
		column.add_child(button)
		npc_buttons[action] = button
	sale_items = OptionButton.new()
	sale_items.fit_to_longest_item = false
	sale_items.hide()
	column.add_child(sale_items)
	sell_one = Button.new()
	sell_one.text = "卖出 1 件"
	sell_one.pressed.connect(sell_selected_material.bind(false))
	sell_one.hide()
	column.add_child(sell_one)
	sell_stack = Button.new()
	sell_stack.text = "卖出这一项全部"
	sell_stack.pressed.connect(sell_selected_material.bind(true))
	sell_stack.hide()
	column.add_child(sell_stack)
	var close_button := Button.new()
	close_button.text = "结束对话"
	close_button.pressed.connect(npc_dialog.hide)
	column.add_child(close_button)


func add_source_window_skin(window: Window, key: String) -> void:
	var panels: Dictionary = source_ui.get("panels", {})
	var texture_path := SOURCE_UI + key + "_frame.png"
	if not panels.has(key) or not ResourceLoader.exists(texture_path):
		return
	window.borderless = true
	var frame := NinePatchRect.new()
	frame.texture = load(texture_path)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margins: Array = panels[key].margin
	frame.patch_margin_left = margins[0]
	frame.patch_margin_top = margins[1]
	frame.patch_margin_right = margins[2]
	frame.patch_margin_bottom = margins[3]
	window.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func interface_texture(key: String) -> Texture2D:
	var path := SOURCE_UI + key + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	var icon := catalog_texture(source_skill_catalog.get("item_icons", {}).get(key, ""))
	if icon == null and key in ["I_60810600", "I_62010600", "I_62710600"] and ResourceLoader.exists(SOURCE_UI + "bow.png"):
		return load(SOURCE_UI + "bow.png")
	return icon


func refresh_material_sale() -> void:
	var selected: Variant = sale_items.get_selected_metadata() if sale_items.selected >= 0 else ""
	sale_items.clear()
	var prices: Dictionary = assets.get("material_sale_prices", {})
	for item: String in prices:
		sale_items.add_item("%s ×%d · %d 金币/件" % [item_display_name(item), assets.inventory[item], prices[item]])
		sale_items.set_item_metadata(sale_items.item_count - 1, item)
		if selected == item:
			sale_items.select(sale_items.item_count - 1)
	if prices.is_empty():
		sale_items.add_item("背包中没有可出售材料")
	sale_items.disabled = prices.is_empty()
	sell_one.disabled = prices.is_empty() or nearby_npc() != "vendor"
	sell_stack.disabled = sell_one.disabled


func sell_selected_material(all_items: bool) -> void:
	var item: Variant = sale_items.get_selected_metadata()
	if item is String:
		command({"type": "C2S_MaterialSale", "item_id": item, "all": all_items})


func item_display_name(item_id: String) -> String:
	if item_id.begins_with("I_91") or item_id.begins_with("I_94000"):
		for ranks: Dictionary in assets.get("growth", {}).get("definition", {}).get("staged_book_ranks", {}).values():
			for book: Dictionary in ranks.values():
				if book.book_id == item_id:
					return book_label_for(book)
	return ITEMS.get(item_id, source_skill_catalog.get("item_names", {}).get(item_id, "物品（%s）" % item_id.trim_prefix("I_")))


func load_skill_catalog() -> void:
	var path := SOURCE_UI + "skill_catalog.json"
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			source_skill_catalog = data


func catalog_texture(key: String) -> Texture2D:
	if key.is_empty():
		return null
	if not catalog_textures.has(key):
		var path := SOURCE_UI + "catalog_icons/" + key + ".png"
		catalog_textures[key] = load(path) if ResourceLoader.exists(path) else null
	return catalog_textures[key]


func build_skill_tree() -> void:
	skill_tree_window = Window.new()
	skill_tree_window.title = "技能树"
	skill_tree_window.visible = false
	skill_tree_window.transient = true
	skill_tree_window.close_requested.connect(skill_tree_window.hide)
	skill_tree_window.min_size = Vector2i(620, 370)
	add_child(skill_tree_window)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	skill_tree_window.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	skill_tree_style = TabBar.new()
	skill_tree_style.clip_tabs = true
	for page in SKILL_TREE_PAGES:
		skill_tree_style.add_tab(SKILL_TREE_PAGES[page])
		skill_tree_style.set_tab_metadata(skill_tree_style.tab_count - 1, page)
	column.add_child(skill_tree_style)
	skill_tree_style.tab_changed.connect(func(_index: int):
		skill_tree_scroll.scroll_vertical = 0
		skill_tree_scroll.scroll_horizontal = 0
		refresh_skill_tree())
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	skill_tree_scroll = ScrollContainer.new()
	skill_tree_scroll.custom_minimum_size.x = 360
	skill_tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(skill_tree_scroll)
	skill_tree_branches = VBoxContainer.new()
	skill_tree_branches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_tree_branches.add_theme_constant_override("separation", 14)
	skill_tree_scroll.add_child(skill_tree_branches)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.custom_minimum_size.x = 275
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(detail_scroll)
	skill_tree_detail = VBoxContainer.new()
	skill_tree_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(skill_tree_detail)


func open_skill_tree() -> void:
	if skill_tree_window.visible:
		skill_tree_window.hide()
		return
	refresh_skill_tree()
	skill_tree_window.popup_centered_clamped(Vector2i(946, 590), 0.92)


func refresh_skill_tree() -> void:
	for child: Node in skill_tree_branches.get_children():
		skill_tree_branches.remove_child(child)
		child.queue_free()
	skill_tree_nodes.clear()
	var page: String = skill_tree_style.get_tab_metadata(skill_tree_style.current_tab)
	var entries := {}
	if page == "bow":
		add_skill_branch("已核弓动作", source_skill_catalog.get("bow_actions", []), entries)
		add_skill_branch("渊猎弓技", project_bow_tree(), entries)
	for style: String in SOURCE_STYLE_NAMES:
		var branch: Array = []
		for entry: Dictionary in source_skill_catalog.get("trees", {}).get(style, []):
			var forms := skill_tree_weapon_forms(entry)
			if style == "common":
				if page == "common":
					branch.append(entry)
			elif page in forms or (forms.is_empty() and (page == "pending" or (page == "bow" and style == "ranger"))):
				branch.append(entry)
		var heading: String = SOURCE_STYLE_NAMES[style]
		if style == "ranger" and page in ["bow", "pending"]:
			heading += " · 原资料参考"
		add_skill_branch(heading, branch, entries)
	if entries.is_empty():
		add_label(skill_tree_branches, "原表暂无明确归属该武器的技能。")
		show_skill_tree_details({})
	else:
		show_skill_tree_details(entries.get(skill_tree_selected, entries.values()[0]))


func skill_tree_weapon_forms(entry: Dictionary) -> PackedStringArray:
	var forms := PackedStringArray()
	for variants: Array in entry.ranks.values():
		for variant: Dictionary in variants:
			for form: String in variant.weapons:
				var page := "bow" if form == "arc" else form
				if page not in forms:
					forms.append(page)
	return forms


func project_bow_tree() -> Array[Dictionary]:
	var progress: Dictionary = assets.get("growth", {})
	var entries: Array[Dictionary] = []
	if not progress.has("hunt_guide"):
		return entries
	for skill: String in progress.definition.get("project_bow_skills", {}):
		var profile: Dictionary = progress.definition.project_bow_skills[skill]
		var ranks := {}
		for rank: String in profile.ranks:
			ranks[rank] = [{"icon": "item_arrowhead01" if skill == "S_0002" else "", "weapons": ["bow"],
				"prerequisite": "", "cooldown": str(profile.ranks[rank].cooldown)}]
		entries.append({"line": skill.trim_prefix("S_"), "name": profile.name, "ranks": ranks, "project_bow": skill})
	return entries


func add_skill_branch(heading: String, branch: Array, entries: Dictionary) -> void:
	if branch.is_empty():
		return
	var label := add_label(skill_tree_branches, heading)
	label.add_theme_font_size_override("font_size", 19)
	var graph := Control.new()
	skill_tree_branches.add_child(graph)
	var parents := {}
	var depths := {}
	for entry: Dictionary in branch:
		parents[entry.line] = []
		depths[entry.line] = 0
		entries[entry.line] = entry
	for entry: Dictionary in branch:
		for variants: Array in entry.ranks.values():
			for variant: Dictionary in variants:
				var parent: String = variant.get("prerequisite_line", "")
				if parent != entry.line and parents.has(parent) and parent not in parents[entry.line]:
					parents[entry.line].append(parent)
	for _pass in branch.size():
		var changed := false
		for id: String in parents:
			for parent: String in parents[id]:
				var next_depth := int(depths[parent]) + 1
				if next_depth > int(depths[id]) and next_depth < branch.size():
					depths[id] = next_depth
					changed = true
		if not changed:
			break
	var rows := {}
	var positions := {}
	var extent := Vector2.ZERO
	for entry: Dictionary in branch:
		var depth: int = depths[entry.line]
		var row := int(rows.get(depth, 0))
		rows[depth] = row + 1
		var point := Vector2(35 + depth * 128, 8 + row * 78)
		positions[entry.line] = point
		extent = extent.max(point + Vector2(86, 74))
		var node := Button.new()
		node.position = point
		node.size = Vector2(48, 48)
		node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		node.add_theme_constant_override("icon_max_width", 34)
		node.icon = skill_tree_node_icon(entry)
		for state: String in ["normal", "hover", "pressed"]:
			var texture := interface_texture("talent_slot_" + {"normal": "normal", "hover": "focus", "pressed": "down"}[state])
			if texture != null:
				var border := StyleBoxTexture.new()
				border.texture = texture
				node.add_theme_stylebox_override(state, border)
		var rank := skill_tree_learned_rank(entry)
		var maximum: int = entry.ranks.size()
		var weapon_action: bool = entry.line in ["106001", "190540"]
		node.tooltip_text = entry.name + (" · 被动" if entry.get("passive", false) else "")
		if node.icon == null:
			node.text = "被动" if entry.get("passive", false) else "招式"
			node.add_theme_font_size_override("font_size", 12)
			node.tooltip_text += "\n原图未收录"
		if entry.get("reference_only", false):
			node.tooltip_text += "\n原资料参考"
		elif not weapon_action:
			node.tooltip_text += "\n已学 %d/%d 阶" % [rank, maximum]
			node.tooltip_text += "\n下一阶：%d 阶" % (rank + 1) if rank < maximum else "\n已满阶"
			var badge := add_label(node, "%d/%d" % [rank, maximum])
			badge.name = "RankBadge"
			badge.position = Vector2(15, 29)
			badge.size = Vector2(30, 16)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_font_size_override("font_size", 11)
			badge.add_theme_constant_override("outline_size", 5)
			badge.add_theme_color_override("font_outline_color", Color.BLACK)
		var caption := add_label(node, entry.name)
		caption.position = Vector2(-34, 48)
		caption.size = Vector2(116, 20)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size", 12)
		node.toggle_mode = true
		node.pressed.connect(show_skill_tree_details.bind(entry))
		graph.add_child(node)
		skill_tree_nodes[entry.line] = node
	graph.custom_minimum_size = extent
	graph.draw.connect(func(): draw_skill_branches(graph, parents, positions))


func skill_tree_node_icon(entry: Dictionary) -> Texture2D:
	var rank := maxi(1, skill_tree_learned_rank(entry))
	for variant: Dictionary in entry.ranks.get(str(rank), []):
		var icon := catalog_texture(variant.icon)
		if icon != null:
			return icon
	for variants: Array in entry.ranks.values():
		for variant: Dictionary in variants:
			var icon := catalog_texture(variant.icon)
			if icon != null:
				return icon
	return null


func skill_tree_learned_rank(entry: Dictionary) -> int:
	return int(assets.get("growth", {}).get("learned", {}).get("S_" + String(entry.line), 0))


func draw_skill_branches(graph: Control, parents: Dictionary, positions: Dictionary) -> void:
	var color := Color("#a98a56")
	for id: String in parents:
		for parent: String in parents[id]:
			var start: Vector2 = positions[parent] + Vector2(48, 24)
			var finish: Vector2 = positions[id] + Vector2(0, 24)
			if finish.x <= start.x:
				continue
			var elbow := (start.x + finish.x) * 0.5
			graph.draw_polyline(PackedVector2Array([start, Vector2(elbow, start.y), Vector2(elbow, finish.y), finish]), color, 1.5, true)
			graph.draw_colored_polygon(PackedVector2Array([finish, finish + Vector2(-5, -4), finish + Vector2(-5, 4)]), color)


func show_project_bow_details(skill_id: String) -> void:
	var progress: Dictionary = assets.growth
	var profile: Dictionary = progress.definition.project_bow_skills[skill_id]
	var learned := int(progress.learned.get(skill_id, 0))
	add_label(skill_tree_detail, "已学 %d/%d 阶" % [learned, profile.ranks.size()])
	add_label(skill_tree_detail, {"S_0002":"连续发出两箭，平分整招伤害。",
		"S_94001":"先造成直伤，随后每秒出血一次，共三次。",
		"S_94002":"直线贯穿最多三个目标，伤害按 70%、20%、10% 分配。",
		"S_94003":"命中后减速三秒。", "S_94004":"连续发出三箭，平分整招伤害。",
		"S_94005":"八米内发出三支扇形箭，单支为整招伤害的三分之一。"}.get(skill_id, ""))
	for rank: String in profile.ranks:
		var row: Dictionary = profile.ranks[rank]
		add_label(skill_tree_detail, "%s 阶 · 整招倍率 %d%% · 耐力 %d · 冷却 %d 秒" % [
			rank, roundi(float(row.ratio) * 100), row.stamina, row.cooldown])
	add_label(skill_tree_detail, "阶书来源 · 泰雷斯开荒猎区和苔蜘蛛，按书籍品质掉落")
	if learned >= profile.ranks.size():
		return
	var rank := learned + 1
	var book: Dictionary = progress.definition.get("staged_book_ranks", {}).get(skill_id, {}).get(str(rank), {})
	if skill_id == "S_0002":
		for candidate: Dictionary in study_definitions():
			if candidate.skill_id == skill_id and int(candidate.rank) == rank:
				book = candidate
				break
	if book.is_empty():
		return
	var blocked := study_blocked(book) if progress.weapon_id == "W_0002" else "需要切换到弓"
	var learn := Button.new()
	learn.text = "使用阶书修习" if blocked.is_empty() else blocked
	learn.disabled = not blocked.is_empty()
	learn.pressed.connect(func():
		command({"type":"C2S_LearnSkill","skill_id":skill_id,"rank":rank}))
	skill_tree_detail.add_child(learn)


func show_skill_tree_details(entry: Dictionary) -> void:
	for child: Node in skill_tree_detail.get_children():
		skill_tree_detail.remove_child(child)
		child.queue_free()
	skill_tree_selected = entry.get("line", "")
	for id: String in skill_tree_nodes:
		skill_tree_nodes[id].set_pressed_no_signal(id == skill_tree_selected)
	if entry.is_empty():
		return
	var title := add_label(skill_tree_detail, entry.name)
	title.add_theme_font_size_override("font_size", 22)
	if entry.has("project_bow"):
		show_project_bow_details(entry.project_bow)
		return
	add_label(skill_tree_detail, "原技能线 %s  ·  共 %d 阶" % [entry.line, entry.ranks.size()])
	if skill_tree_node_icon(entry) == null:
		add_label(skill_tree_detail, "原图未收录")
	if entry.line not in ["106001", "190540"] and not entry.get("reference_only", false):
		var learned_rank := skill_tree_learned_rank(entry)
		add_label(skill_tree_detail, "已学 %d/%d 阶" % [learned_rank, entry.ranks.size()])
		add_label(skill_tree_detail, "下一阶：%d 阶" % (learned_rank + 1) if learned_rank < entry.ranks.size() else "已满阶")
	for rank: String in entry.ranks:
		var variants: Array = entry.ranks[rank]
		var first: Dictionary = variants[0]
		var detail := "%s 阶" % rank
		if not String(first.cooldown).is_empty():
			detail += "  ·  冷却 %s 秒" % first.cooldown
		if not String(first.prerequisite).is_empty():
			var prerequisite: String = first.get("prerequisite_name", "")
			detail += "  ·  前置 %s" % (prerequisite if not prerequisite.is_empty() else "技能（%s）" % first.prerequisite)
		if variants.size() > 1:
			detail += "  ·  %d 条源记录" % variants.size()
		add_label(skill_tree_detail, detail)
	var weapons := PackedStringArray()
	for variants: Array in entry.ranks.values():
		for variant: Dictionary in variants:
			for form: String in variant.weapons:
				var name: String = SOURCE_WEAPON_NAMES.get(form, "未识别武器（%s）" % form)
				if name not in weapons:
					weapons.append(name)
	add_label(skill_tree_detail, "原表未填写武器限制" if weapons.is_empty() else "原表武器： " + "、".join(weapons))
	if entry.line in ["106001", "190540"]:
		add_label(skill_tree_detail, "弓普攻已接统一试玩。" if entry.line == "106001" else "原版由临时拾取武器授予，当前可在独立弓专项试射。")
	elif entry.get("reference_only", false):
		add_label(skill_tree_detail, "同版资料缺少武器绑定和施放动作，暂无可学阶书。")
		if entry.line == "40901":
			add_label(skill_tree_detail, "可在「渊猎弓技」查看当前可学的连射。")
		return
	else:
		add_label(skill_tree_detail, "原表资料，可在这里查看阶数与前置。")
		source_learning_status = add_label(skill_tree_detail, "正在查询修习条件…")
		source_learning_button = Button.new()
		source_learning_button.text = "使用阶书修习"
		source_learning_button.hide()
		source_learning_button.pressed.connect(func():
			if not source_learning_request.is_empty():
				command(source_learning_request.duplicate()))
		skill_tree_detail.add_child(source_learning_button)
		source_learning_request.clear()
		send({"type": "C2S_SourceSkillQuery", "line": entry.line})
		var spell_id: String = "S_" + String(entry.line)
		var growth: Dictionary = assets.get("growth", {})
		if SPELL_ICONS.has(spell_id) and growth.get("learned", {}).has(spell_id) and growth.weapon_id in ["W_0001", "W_0006"]:
			var cast := Button.new()
			cast.text = "施放" + SKILL_NAMES[spell_id]
			cast.pressed.connect(func():
				skill_tree_window.hide()
				send({"type": "C2S_Attack", "target": attack_target(), "skill_id": spell_id}))
			skill_tree_detail.add_child(cast)
	var active := equipped_skill()
	var weapon: String = assets.get("growth", {}).get("weapon_id", "")
	var skill_id: String = active.get("skill_id", "")
	var shown_weapon: String = skill_tree_style.get_tab_metadata(skill_tree_style.current_tab)
	if skill_id.is_empty() or palette_buttons.is_empty() or shown_weapon != {"W_0001": "1hs", "W_0002": "bow"}.get(weapon, ""):
		return
	var divider := HSeparator.new()
	skill_tree_detail.add_child(divider)
	add_label(skill_tree_detail, "当前武器快捷栏")
	var controls := HBoxContainer.new()
	skill_tree_detail.add_child(controls)
	var skill := Button.new()
	skill.text = SKILL_NAMES.get(skill_id, skill_id)
	skill.custom_minimum_size = Vector2(112, 34)
	skill.add_theme_constant_override("icon_max_width", 28)
	var icon := catalog_texture(source_skill_catalog.get("shortcut_icons", {}).get(skill_id, ""))
	skill.icon = icon if icon != null else palette_icons.get(weapon)
	var payload := {"weapon": weapon, "skill": skill_id}
	skill.disabled = not can_assign_palette(payload)
	skill.tooltip_text = "当前武器的试玩技能，可拖到快捷栏" if not skill.disabled else "先在魔躯页面学会该技能"
	skill.set_drag_forwarding(func(_point: Vector2): return payload if can_assign_palette(payload) else null,
		Callable(), Callable())
	controls.add_child(skill)
	var keys := OptionButton.new()
	for slot in PALETTE_KEYS.size():
		keys.add_item("键 %d" % ((slot + 1) % 10))
	keys.select(palette_slot(weapon))
	keys.disabled = skill.disabled
	keys.item_selected.connect(func(slot: int): assign_palette(slot, payload))
	controls.add_child(keys)
	for definition: Dictionary in study_definitions():
		if definition.skill_id != skill_id or int(definition.rank) != int(assets.growth.learned.get(skill_id, 0)) + 1:
			continue
		var learn := Button.new()
		var blocked := study_blocked(definition)
		learn.text = "修习试玩技能 %d 阶" % int(definition.rank) if blocked.is_empty() else blocked
		learn.disabled = not blocked.is_empty()
		learn.pressed.connect(learn_definition.bind(definition))
		skill_tree_detail.add_child(learn)
		break


func show_source_window(window: Window, key: String, fallback: Vector2i) -> void:
	var size: Array = source_ui.get("panels", {}).get(key, {}).get("size", [fallback.x, fallback.y])
	window.popup_centered_clamped(Vector2i(size[0], size[1]), 0.92)


func add_source_window_heading(column: VBoxContainer, key: String, title: String) -> Label:
	var row := HBoxContainer.new()
	column.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = interface_texture(key + "_icon")
	row.add_child(icon)
	var heading := add_label(row, title)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_theme_font_size_override("font_size", 19)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return heading


func apply_source_list_background(control: Control) -> void:
	var texture := interface_texture("quest_content")
	if texture == null:
		return
	var style := StyleBoxTexture.new()
	style.texture = texture
	control.add_theme_stylebox_override("panel", style)


func build_craft_window() -> void:
	craft_window = Window.new()
	craft_window.title = "板甲工匠 · 制作"
	craft_window.visible = false
	craft_window.transient = true
	craft_window.unresizable = true
	craft_window.close_requested.connect(craft_window.hide)
	add_child(craft_window)
	add_source_window_skin(craft_window, "craft")
	var margin := MarginContainer.new()
	craft_window.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	craft_heading = add_source_window_heading(column, "craft", "板甲工匠 · 制作")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	var list := PanelContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_source_list_background(list)
	row.add_child(list)
	var recipes := VBoxContainer.new()
	recipes.add_theme_constant_override("separation", 14)
	list.add_child(recipes)
	craft_category = add_label(recipes, "防具  ›  手部")
	craft_recipe_picker = OptionButton.new()
	craft_recipe_picker.fit_to_longest_item = false
	craft_recipe_picker.hide()
	craft_recipe_picker.item_selected.connect(func(index: int):
		send({"type": "C2S_RecipeQuery", "npc_id": recipe.npc_id,
			"recipe_id": craft_recipe_picker.get_item_metadata(index)}))
	recipes.add_child(craft_recipe_picker)
	var recipe_row := HBoxContainer.new()
	recipes.add_child(recipe_row)
	var output_icon := TextureRect.new()
	craft_icon = output_icon
	output_icon.custom_minimum_size = Vector2(36, 36)
	output_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	output_icon.texture = interface_texture("I_62134900")
	recipe_row.add_child(output_icon)
	craft_recipe_name = add_label(recipe_row, "")
	craft_recipe_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft_recipe_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	craft_recipe_name.add_theme_color_override("font_color", Color("f3d195"))
	var details := PanelContainer.new()
	var source_width: int = source_ui.get("panels", {}).get("craft", {}).get("details_width", 370)
	details.custom_minimum_size.x = source_width
	var paper := interface_texture("craft_paper")
	if paper != null:
		var style := StyleBoxTexture.new()
		style.texture = paper
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(side, 22.0)
		details.add_theme_stylebox_override("panel", style)
	row.add_child(details)
	craft_materials = add_label(details, "")
	craft_materials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	craft_materials.add_theme_color_override("font_color", Color("302317") if paper != null else Color("f3d195"))
	craft_materials.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	craft_feedback = add_label(column, "")
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for entry: Array in [["craft", "打造手套"], ["equip", "穿戴手套"], ["deliver", "交付教学"]]:
		var button := Button.new()
		button.text = entry[1]
		button.pressed.connect(perform_action.bind(entry[0]))
		buttons.add_child(button)
		match entry[0]:
			"craft": craft_make = button
			"equip": craft_equip = button
			"deliver": craft_deliver = button
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(craft_window.hide)
	buttons.add_child(close)


func refresh_craft_window() -> void:
	if craft_window == null or not craft_window.visible:
		return
	craft_feedback.text = status.text
	craft_make.disabled = actions.craft.disabled
	craft_equip.disabled = actions.equip.disabled
	craft_deliver.disabled = actions.deliver.disabled
	if recipe.is_empty():
		return
	craft_recipe_name.text = item_display_name(recipe.item_id)
	var sword: bool = recipe.item_id == "I_00073000"
	var weapon_smith_recipe: bool = recipe.npc_id == "N_003003"
	var smith_title: String = copper_route.get("outfit_smiths", {}).get(recipe.npc_id, {}).get("title", "")
	if smith_title.is_empty():
		smith_title = "武器工匠" if weapon_smith_recipe else "板甲工匠"
	craft_heading.text = smith_title + " · 制作"
	craft_window.title = craft_heading.text
	craft_category.text = "工匠配方" if recipe.has("quantity") else ("武器  ›  单手剑" if sword else "防具  ›  手部")
	craft_icon.texture = interface_texture(recipe.item_id)
	craft_make.text = "制作" if recipe.has("quantity") else ("打造海盗剑" if sword else "打造手套")
	craft_equip.text = "装备成品" if recipe.has("quantity") else ("装备海盗剑" if sword else "穿戴手套")
	craft_equip.visible = not String(recipe.slot).is_empty()
	craft_deliver.visible = recipe.item_id == "I_62134900" and not early_hunt_guide()
	var lines := PackedStringArray(["所需材料  ·  持有 / 需求", ""])
	for item_id: String in recipe.materials:
		lines.append("%s   %d / %d" % [item_display_name(item_id), assets.inventory.get(item_id, 0), recipe.materials[item_id]])
		if recipe.has("material_sources"):
			var sources: Dictionary = recipe.material_sources[item_id]
			lines.append("  " + ("、".join(sources.active) if not sources.active.is_empty() else "本机来源待开放"))
	lines.append("\n制作费用   %d 金币\n持有金币   %d" % [recipe.cost_gold, assets.gold])
	if recipe.has("material_sources"):
		var progress: Dictionary = assets.get("growth", {})
		var effective: int = progress.get("wear_levels", {}).get(progress.get("weapon_id", ""), 0)
		lines.append("\n制作需总第 %d 重\n穿戴需有效第 %d 重（当前 %d）" %
			[recipe.required_level, recipe.wear_level, effective])
		if int(progress.get("level", 0)) < int(recipe.required_level):
			craft_make.disabled = true
		if effective < int(recipe.wear_level):
			craft_equip.disabled = true
		if int(assets.gold) < int(recipe.cost_gold):
			lines.append("金币不足。可到自由港找诺亚出售多余材料。")
	elif sword:
		lines.append("\n来源：泰雷斯矿脉。进泰雷斯后按 Tab 查看矿点，靠近按 F 采集。\n打造与装备需要魔躯总第 %d 重。" % recipe.required_level)
	if assets.get("slots", {}).has(recipe.slot):
		lines.append("\n已装备")
	craft_materials.text = "\n".join(lines)


func build_quest_journal() -> void:
	quest_journal = Window.new()
	quest_journal.title = "任务日志"
	quest_journal.visible = false
	quest_journal.transient = true
	quest_journal.unresizable = true
	quest_journal.close_requested.connect(quest_journal.hide)
	add_child(quest_journal)
	add_source_window_skin(quest_journal, "journal")
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	quest_journal.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	margin.add_child(stack)
	var guide_mode := "--play-early-guide" in OS.get_cmdline_user_args()
	add_label(stack, "狩猎与打造指引" if guide_mode else "任务日志")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(row)
	var list := PanelContainer.new()
	row.add_child(list)
	var panels: Dictionary = source_ui.get("panels", {})
	list.custom_minimum_size.x = float(panels.get("journal", {}).get("list_width", 435)) * 0.72
	if ResourceLoader.exists(SOURCE_UI + "quest_content.png"):
		var style := StyleBoxTexture.new()
		style.texture = load(SOURCE_UI + "quest_content.png")
		list.add_theme_stylebox_override("panel", style)
	var list_inset := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		list_inset.add_theme_constant_override("margin_" + side, 14)
	list.add_child(list_inset)
	quest_journal_status = add_label(list_inset, "")
	quest_journal_status.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(content)
	var choices := HBoxContainer.new()
	content.add_child(choices)
	guide_stage = OptionButton.new()
	guide_stage.hide()
	for entry: Array in [[0, "狩猎与突破"], [10, "10 重装备"], [20, "20 重装备"], [30, "30 重装备"]]:
		guide_stage.add_item(entry[1], entry[0])
	guide_stage.item_selected.connect(func(_index: int): refresh_quest_journal())
	choices.add_child(guide_stage)
	guide_armor = OptionButton.new()
	guide_armor.hide()
	for entry: Array in [["light", "皮甲"], ["cloth", "布甲"], ["medium", "锁甲"], ["heavy", "板甲"]]:
		guide_armor.add_item(entry[1])
		guide_armor.set_item_metadata(guide_armor.item_count - 1, entry[0])
	guide_armor.item_selected.connect(func(_index: int): refresh_quest_journal())
	choices.add_child(guide_armor)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	quest_journal_text = add_label(scroll, "")
	quest_journal_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_journal_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	quest_journal_text.add_theme_color_override("font_color", Color("f3d195"))
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(quest_journal.hide)
	stack.add_child(close)


func refresh_quest_journal() -> void:
	if early_hunt_guide():
		quest_journal.title = "狩猎与打造指引"
		guide_stage.visible = not craft_stages.is_empty()
		var stage := guide_stage.get_selected_id()
		guide_armor.visible = guide_stage.visible and stage > 0
		if guide_armor.visible:
			refresh_craft_guide(stage)
			return
		quest_journal_status.text = "前 30 重\n\n技能书\n\n突破\n\n装备打造"
		var progress: Dictionary = assets.growth
		var book: String = progress.hunt_guide.book_id
		var book_line := hunt_book_hint(progress.hunt_guide) if not book.is_empty() or not String(progress.hunt_guide.get("common_book_id", "")).is_empty() else "可在修习界面查看持有的书和修习条件。"
		quest_journal_text.text = (
			"零重可先去泰雷斯开荒猎区。按 Tab 查看位置，击杀可以取得入门书和阶书。%s\n\n" % book_line
			+ "到 10、20 或 30 重并积累一份待结算进度后，可在魔躯修习开启试炼。"
			+ "按 Tab 看试炼标记，击败目标后回修习面板突破。\n\n"
			+ "按 Tab 找泰雷斯采集点和自由港工匠，靠近后按 F。"
			+ "配方会列出材料来源和需求。金币不足时可找武器商人诺亚出售材料。")
		return
	if plains_source_preview and (in_plains or not assets.get("plains_source_quest", "").is_empty()):
		var progress: String = assets.get("plains_source_quest", "")
		quest_journal_status.text = "泰雷斯 · 苔蜘蛛毒腺\n\n" + str({"active": "进行中", "completed": "已完成"}.get(progress, "待接取"))
		quest_journal_text.text = "找兰迪接取及交付。\n\n苔蜘蛛毒腺 %d / %d" % [
			assets.get("inventory", {}).get(SOURCE_PLAINS_ITEM_ID, 0), terrain.plains.source_hunt.collection.required]
		if progress == "completed":
			quest_journal_text.text = "已向兰迪交付。"
		return
	var tutorial: Dictionary = assets.get("tutorial", {})
	var task_state: String = tutorial.get("state", "")
	quest_journal_status.text = "芦石猎场委托\n\n" + str({"active": "进行中", "completed": "已完成"}.get(task_state, "待接取"))
	quest_journal_text.text = objective_label.text
	var progress: Dictionary = tutorial.get("progress", {})
	if not progress.is_empty():
		var elite_key := "elite_kill" if hunt_demo else "part_break"
		for step: Array in [["kill", "击败普通猎物"], [elite_key, "击败精英猎物"],
				["pickup", "领取狩猎材料"], ["craft", "打造板甲手套"], ["equip", "穿戴板甲手套"]]:
			var check := "已完成" if progress.get(step[0], false) else "待完成"
			quest_journal_text.text += "\n\n%s  ·  %s" % [check, step[1]]


func refresh_craft_guide(level: int) -> void:
	var stage: Dictionary = craft_stages.get(str(level), {})
	var growth: Dictionary = assets.growth
	var weapon: String = growth.weapon_id
	var armor: String = guide_armor.get_selected_metadata()
	var effective: int = growth.get("wear_levels", {}).get(weapon, 0)
	quest_journal_status.text = "%d 重装备\n\n当前总重数  %d\n%s有效重数  %d" % [
		level, growth.level, WEAPON_NAMES[weapon], effective]
	var rows := PackedStringArray()
	var sources := {}
	var needed := {}
	var total_cost := 0
	var groups: Array = [stage.weapons.get(weapon, {}), stage.armor.get(armor, {})]
	if groups[0].is_empty():
		rows.append("可继续使用训练弓。进阶弓暂无已核实的供应来源。" if weapon == "W_0002"
			else "当前武器暂无已核实的本机打造来源。")
	if groups[1].is_empty():
		rows.append("这一档可先用布甲或皮甲。")
	for group: Dictionary in groups:
		for slot: String in ["rweapon", "head", "body", "leg", "hands", "feet"]:
			if not group.has(slot):
				continue
			var recipe: Dictionary = group[slot]
			var smith: String = copper_route.get("outfit_smiths", {}).get(recipe.npc_id, {}).get("title",
				"武器工匠" if recipe.npc_id == "N_003003" else "板甲工匠")
			rows.append("%s · %d 重 · %s" % [item_display_name(recipe.item_id), recipe.level, smith])
			total_cost += int(recipe.gold)
			for item: String in recipe.materials:
				needed[item] = int(needed.get(item, 0)) + int(recipe.materials[item])
				sources[item] = recipe.sources[item].active
	if not needed.is_empty():
		rows.append("\n全单材料（持有／需求）")
		for item: String in needed:
			rows.append("%s  %d／%d · %s" % [item_display_name(item), assets.inventory.get(item, 0),
				needed[item], "、".join(sources[item])])
		rows.append("\n总价 %d 金币 · 持有 %d" % [total_cost, assets.gold])
		if int(assets.gold) < total_cost:
			rows.append("可把泰雷斯苔蜘蛛掉落的多余材料卖给自由港武器商人诺亚。")
	quest_journal_text.text = "\n".join(rows)


func toggle_quest_journal() -> void:
	if quest_journal.visible:
		quest_journal.hide()
		return
	refresh_quest_journal()
	var panels: Dictionary = source_ui.get("panels", {})
	var dims: Array = panels.get("journal", {}).get("size", [849, 555])
	quest_journal.popup_centered_clamped(Vector2i(dims[0], dims[1]), 0.9)


func nearby_npc() -> String:
	var point: Array = state.get("positions", {}).get(identity, [])
	if point.is_empty():
		return ""
	var position: Vector3 = get_parent().as_vector(point) / 100.0
	if plains_source_preview and in_plains:
		var randy: Vector3 = get_parent().as_vector(terrain.plains.quest_markers.quest_npc.position)
		return "randy" if position.distance_to(randy) <= 3.0 else ""
	if copper_route.has("vendor") and position.distance_to(get_parent().as_vector(copper_route.vendor) / 100.0) <= smith_radius:
		return "vendor"
	var smith: Vector3 = get_parent().as_vector(terrain.markers.smith.position)
	if position.distance_to(smith) <= smith_radius:
		return "smith"
	if not copper_route.is_empty() and position.distance_to(get_parent().as_vector(copper_route.smith) / 100.0) <= smith_radius:
		return "weapon_smith"
	var closest := ""
	var distance := smith_radius
	for npc: String in copper_route.get("outfit_smiths", {}):
		var smith_entry: Dictionary = copper_route.outfit_smiths[npc]
		var range_to_npc: float = position.distance_to(get_parent().as_vector(smith_entry.position) / 100.0)
		if range_to_npc <= distance:
			closest = npc
			distance = range_to_npc
	if not closest.is_empty():
		return closest
	if Vector2(position.x - float(terrain.walk_x), position.z - REED_HUNT.START_Z).length() <= 2.0:
		return "guide"
	return ""


func talk_to_npc() -> void:
	if assets.is_empty():
		return
	active_npc = nearby_npc()
	if active_npc.is_empty():
		if not copper_route.is_empty() and in_plains:
			var point: Vector3 = get_parent().as_vector(state.positions[identity]) / 100.0
			for site: String in copper_route.sites:
				if point.distance_to(get_parent().as_vector(copper_route.sites[site]) / 100.0) <= 3.0:
					command({"type": "C2S_Gather", "site_id": site})
					return
		status.text = "按 Tab 找兰迪或矿脉，靠近后按 F。" if plains_source_preview and in_plains else "按 Tab 找工匠，靠近后按 F。"
		return
	var titles := {"smith": "板甲工匠", "guide": "城门向导", "randy": "兰迪", "weapon_smith": "武器工匠 · 艾因德尔",
		"vendor": "武器商人 · 诺亚"}
	npc_dialog.title = titles.get(active_npc, copper_route.get("outfit_smiths", {}).get(active_npc, {}).get("title", "工匠"))
	npc_dialog_heading.text = npc_dialog.title
	update_npc_dialog()
	npc_seen[active_npc] = true
	if DisplayServer.get_name() != "headless":
		var height: int = {"smith": 468, "guide": 264, "vendor": 360}.get(active_npc, 315)
		npc_dialog.popup_centered(Vector2i(430, height))


func update_npc_dialog() -> void:
	var trading := active_npc == "vendor"
	for control: Control in [sale_items, sell_one, sell_stack]:
		control.visible = trading
	if trading:
		for action: String in npc_buttons:
			npc_buttons[action].hide()
		npc_text.text = "可以把用不上的材料卖给我。\n当前持有 %d 金币。" % int(assets.gold)
		refresh_material_sale()
		return
	if active_npc == "weapon_smith" or (early_hunt_guide() and (active_npc == "smith" or active_npc.begins_with("N_"))):
		npc_text.text = ("打开配方查看材料来源、费用和穿戴重数。" if early_hunt_guide()
			else "我能用一份铜矿石打造海盗剑。到泰雷斯后，按 Tab 可以查看矿脉。")
		for action: String in npc_buttons:
			npc_buttons[action].visible = action == "recipe"
			npc_buttons[action].disabled = actions[action].disabled
		return
	if active_npc == "randy":
		npc_text.text = "帮我带回四份苔蜘蛛毒腺。蜘蛛在西南边的猎区。"
		var progress: String = assets.get("plains_source_quest", "")
		if progress == "completed":
			npc_text.text = "毒腺已经收到了，多谢帮忙。"
		var required: int = assets.get("plains_source_required_level", 0)
		if progress.is_empty() and int(assets.get("growth", {}).get("level", 0)) < required:
			npc_text.text += "\n接取要求：魔躯总第 %d 重。" % required
		for action: String in npc_buttons:
			npc_buttons[action].visible = (action == "accept" and progress.is_empty()) or (action == "deliver" and progress == "active")
			npc_buttons[action].text = actions[action].text
			npc_buttons[action].disabled = actions[action].disabled
		return
	var at_workshop := active_npc == "smith"
	if at_workshop:
		npc_text.text = "把猎场带回的甲壳和精英角交给我，我可以做成一副护手。"
	else:
		npc_text.text = "出城沿路往芦石猎场走。打倒猎物，带上材料，然后去找城里的板甲工匠。"
	for action: String in npc_buttons:
		var button: Button = npc_buttons[action]
		if action != "recipe":
			button.text = "接取教学" if action == "accept" else "交付教学"
		button.visible = (action != "accept") if at_workshop else action == "accept"
		button.disabled = actions[action].disabled


func add_label(parent: Control, content: String) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _process(delta: float) -> void:
	var sample_timing: bool = measure_frame_times and world_3d_view != null and world_3d_view.frame_times_enabled
	var network_started := Time.get_ticks_usec() if sample_timing else 0
	socket.poll()
	var connection := socket.get_ready_state()
	if connection == WebSocketPeer.STATE_OPEN and not hello_sent:
		hello_sent = true
		send({"type": "C2S_Hello", "version": "1.0", "collision_sha256": digest, "resume_key": key,
			"move_prediction": wants_prediction, "start_weapon_id": start_weapon,
			"hunt_layout": REED_HUNT.LAYOUT_VERSION if field_preview else ""})
	while socket.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(socket.get_packet().get_string_from_utf8())
		if message is Dictionary:
			var handler_started := Time.get_ticks_usec() if sample_timing else 0
			handle_message(message)
			if sample_timing:
				world_3d_view.sample_server_message(message, Time.get_ticks_usec() - handler_started)
	if sample_timing:
		world_3d_view.frame_network_usec += Time.get_ticks_usec() - network_started
	if connection == WebSocketPeer.STATE_CLOSED:
		if not identity.is_empty():
			set_connection_status("连接已断开")
		elif status.text == "正在连接测试服…":
			set_connection_status("未能连接测试服")
		for button: Button in actions.values():
			button.disabled = true
		set_process(false)
		set_physics_process(false)
		return
	if identity.is_empty():
		return
	if connect_check:
		if not connect_check_started and not assets.is_empty() and state.get("positions", {}).size() == 2:
			connect_check_started = true
			finish_connect_check()
		return
	var now := Time.get_ticks_msec()
	if now - last_ping >= 3000:
		last_ping = now
		send({"type": "C2S_Ping"})
	move_elapsed += delta
	if move_elapsed >= 0.05:
		move_elapsed = 0.0
		if predicted_walker == null:
			send_move(drive_test(SNAPSHOT_TEST_BRAKE_DISTANCE) if test_mode else read_move_direction())


func read_move_direction() -> Vector2:
	if not DisplayServer.window_is_focused():
		return Vector2.ZERO
	var direction := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	if world_3d_view != null and world_3d_view.visible:
		direction = world_3d_view.screen_move(direction)
	return direction.limit_length()


func _physics_process(delta: float) -> void:
	if predicted_walker == null:
		return
	var sample_timing: bool = measure_frame_times and world_3d_view != null and world_3d_view.frame_times_enabled
	var started := Time.get_ticks_usec() if sample_timing else 0
	var correction := reconcile_move(delta)
	var previous := predicted_walker.position
	var map := get_parent()
	if move_history.size() < map.MOVE_HISTORY_LIMIT:
		var direction: Vector2
		if test_mode:
			direction = drive_test(map.WALK_SPEED * delta) if wants_prediction else predicted_direction
		else:
			direction = read_move_direction()
		move_sequence += 1
		send({"type": "C2S_Move", "sequence": move_sequence, "x": direction.x, "z": direction.y})
		if Time.get_ticks_msec() < attack_move_until:
			direction = Vector2.ZERO
		map.move_probe_walker(predicted_walker, direction * map.WALK_SPEED, delta, prediction_step_height)
		move_history.append({"sequence": move_sequence, "direction": direction, "position": predicted_walker.position,
			"vertical_speed": predicted_walker.velocity.y, "grounded": predicted_walker.is_on_floor()})
	if world_3d_view != null:
		world_3d_view.sync_predicted_move(previous, predicted_walker.position, correction)
	if source_minimap != null:
		var travel := Vector2(predicted_walker.position.x - previous.x, predicted_walker.position.z - previous.z)
		if travel.length_squared() >= 0.00001:
			source_minimap_heading = travel.normalized()
		update_source_minimap()
	if sample_timing:
		world_3d_view.frame_physics_steps += 1
		world_3d_view.frame_physics_usec += Time.get_ticks_usec() - started


func reconcile_move(delta: float) -> Vector3:
	if authoritative_move.is_empty():
		return Vector3.ZERO
	var sample := authoritative_move
	authoritative_move = {}
	var checkpoint := last_authoritative_move
	while not move_history.is_empty() and move_history.front().sequence <= sample.sequence:
		checkpoint = move_history.pop_front()
	last_authoritative_move = sample
	# 权威坐标按厘米传输。允许正常量化舍入，避免每个快照都重放。
	if not checkpoint.is_empty() and checkpoint.position.distance_to(sample.position) <= 0.01 \
		and absf(checkpoint.vertical_speed - sample.vertical_speed) <= 0.01 and checkpoint.grounded == sample.grounded:
		return Vector3.ZERO
	var before := predicted_walker.position
	predicted_walker.position = sample.position
	predicted_walker.velocity = Vector3(0, sample.vertical_speed, 0)
	var grounded: bool = sample.grounded
	var map := get_parent()
	for input: Dictionary in move_history:
		map.move_probe_walker(predicted_walker, input.direction * map.WALK_SPEED, delta, prediction_step_height, grounded)
		grounded = predicted_walker.is_on_floor()
		input.position = predicted_walker.position
		input.vertical_speed = predicted_walker.velocity.y
		input.grounded = grounded
	return before - predicted_walker.position


func _unhandled_key_input(event: InputEvent) -> void:
	if start_screen != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_G and guard_enabled:
			guard_held = true
			send({"type": "C2S_Guard", "held": true})
		elif event.physical_keycode == KEY_B and guard_enabled:
			send({"type": "C2S_Attack", "skill_id": "S_11501"})
		elif event.physical_keycode == KEY_SPACE:
			if not begin_source_bow():
				perform_action("attack")
		elif not palette_buttons.is_empty() and event.physical_keycode in PALETTE_KEYS:
			use_palette_slot(PALETTE_KEYS.find(event.physical_keycode))
		elif event.physical_keycode == KEY_1:
			var definition := equipped_skill()
			if assets.get("growth", {}).get("learned", {}).has(definition.get("skill_id")):
				perform_action("growth")
		elif event.physical_keycode == KEY_Q and bow_preview:
			perform_action("weapon", event.shift_pressed and not assets.get("growth", {}).has("wear_levels"))
		elif event.physical_keycode == KEY_K and skill_tree_window != null:
			open_skill_tree()
		elif event.physical_keycode == KEY_F and hunt_demo:
			talk_to_npc()
		elif event.physical_keycode == KEY_I and hunt_demo:
			open_hunt_inventory()
		elif event.physical_keycode == KEY_C and character_window != null:
			toggle_character_window()
		elif event.physical_keycode == KEY_J and hunt_demo:
			toggle_quest_journal()
		elif event.physical_keycode == KEY_2 and bow_trial:
			perform_action("bow_trial")
		elif event.physical_keycode == KEY_E and uses_regional_hunt():
			var targets := regional_targets()
			if not targets.is_empty():
				targets.sort()
				selected_regional_target = targets[(targets.find(attack_target()) + 1) % targets.size()]
				refresh_objective()
		elif event.physical_keycode == KEY_TAB and world_3d_view != null:
			toggle_map()


func _input(event: InputEvent) -> void:
	if guard_held and event is InputEventKey and not event.pressed and event.physical_keycode == KEY_G:
		release_guard()
	if source_bow_held and event is InputEventKey and not event.pressed and event.physical_keycode == KEY_SPACE:
		end_source_bow("release")
	if start_screen != null or world_3d_view == null or not world_3d_view.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		orbit_dragging = event.pressed and world_3d_view.get_global_rect().has_point(event.position)
	elif event is InputEventMouseMotion and orbit_dragging:
		world_3d_view.orbit(event.relative)


func select_monster_at_pointer(event: InputEvent, view_area: Control) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and start_screen == null and world_3d_view != null and world_3d_view.visible and uses_regional_hunt():
		var point: Vector2 = view_area.get_global_transform_with_canvas() * event.position
		selected_regional_target = world_3d_view.pick_monster(point, regional_targets())
		refresh_objective()


func use_source_bow() -> bool:
	return source_bow_basic and assets.get("growth", {}).get("weapon_id", "") == "W_0002"


func begin_source_bow() -> bool:
	if not use_source_bow():
		return false
	if not source_bow_held and not actions.attack.disabled:
		source_bow_held = true
		send({"type": "C2S_Attack", "bow_phase": "aim", "target": attack_target()})
	return true


func end_source_bow(phase: String) -> void:
	if not source_bow_held:
		return
	source_bow_held = false
	send({"type": "C2S_Attack", "target": attack_target(), "bow_phase": phase})


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		end_source_bow("cancel")
		release_guard()


func release_guard() -> void:
	if guard_held:
		guard_held = false
		send({"type": "C2S_Guard", "held": false})


func toggle_map() -> void:
	orbit_dragging = false
	world_layer.visible = not world_layer.visible
	world_3d_view.visible = not world_layer.visible
	view_button.text = "返回 3D · Tab" if world_layer.visible else "查看地图 · Tab"
	world_layer.queue_redraw()


func send_move(direction: Vector2) -> void:
	direction = direction.limit_length()
	send({"type": "C2S_Move", "x": direction.x, "z": direction.y})


func perform_action(action: String, ignore_preset := false) -> void:
	if actions[action].disabled:
		return
	match action:
		"attack":
			if not use_source_bow():
				send({"type": "C2S_Attack", "target": attack_target()})
		"bow_trial":
			send({"type": "C2S_Attack", "target": state.combat_target, "skill_id": "S_190540"})
		"growth":
			var growth: Dictionary = assets.growth
			var definition := equipped_skill()
			if definition.is_empty():
				return
			if not hunt_demo and definition.has("intro_id") and not growth.weapons.has(definition.weapon_id):
				command({"type": "C2S_UnlockWeapon", "weapon_id": definition.weapon_id})
			elif not growth.learned.has(definition.skill_id):
				command({"type": "C2S_LearnSkill", "skill_id": definition.skill_id, "rank": 1})
			else:
				send({"type": "C2S_Attack", "target": attack_target(), "skill_id": definition.skill_id})
		"weapon":
			var growth: Dictionary = assets.growth
			var other := "W_0002" if growth.weapon_id == "W_0001" else "W_0001"
			command({"type": "C2S_SwitchWeapon",
				"weapon_id": other, "ignore_preset": ignore_preset})
		"accept", "deliver":
			var target_quest := quest_id
			if uses_regional_hunt():
				target_quest = SOURCE_PLAINS_QUEST_ID if plains_source_preview else REGIONAL_QUEST_ID
			command({"type": "C2S_QuestAction", "action": action, "quest_id": target_quest})
		"pickup":
			command({"type": "C2S_Pickup", "reward_id": assets.pending_rewards[0].reward_id})
		"recipe":
			var ids := workshop
			var npc := nearby_npc()
			if npc == "weapon_smith":
				ids = {"npc_id": copper_route.recipe.npc_id, "recipe_id": copper_route.recipe.recipe_id}
			elif npc.begins_with("N_"):
				ids = {"npc_id": npc, "recipe_id": ""}
			if early_hunt_guide() and guide_stage.get_selected_id() > 0:
				var stage: Dictionary = craft_stages.get(str(guide_stage.get_selected_id()), {})
				var weapon: String = assets.growth.weapon_id
				var armor: String = guide_armor.get_selected_metadata()
				var groups: Array = [stage.get("weapons", {}).get(weapon, {}), stage.get("armor", {}).get(armor, {})]
				for group: Dictionary in groups:
					for suggested: Dictionary in group.values():
						if suggested.npc_id == ids.npc_id:
							ids = {"npc_id": suggested.npc_id, "recipe_id": suggested.recipe_id}
							break
			send({"type": "C2S_RecipeQuery"}.merged(ids))
		"craft":
			command({"type": "C2S_Craft", "recipe_version": recipe.recipe_version,
				"npc_id": recipe.npc_id, "recipe_id": recipe.recipe_id})
		"equip":
			command({"type": "C2S_Equip", "equipment_id": unequipped_item()})


func handle_message(message: Dictionary) -> void:
	match message.get("type"):
		"S2C_SourceSkillQuery":
			if (message.line != skill_tree_selected or not is_instance_valid(source_learning_status)
					or source_learning_status.get_parent() != skill_tree_detail):
				return
			var definition: Dictionary = message.definition
			var learned := int(definition.get("learned", 0))
			var next: Dictionary = definition.get("ranks", {}).get(str(learned + 1), {})
			source_learning_request.clear()
			source_learning_button.hide()
			if definition.is_empty():
				source_learning_status.text = "暂无服务端修习配置。"
			elif next.is_empty():
				source_learning_status.text = "已达到当前最高阶。"
			elif next.book_id.is_empty():
				source_learning_status.text = "第 %d 阶的正式阶书尚未配置。" % (learned + 1)
			else:
				source_learning_status.text = "第 %d 阶阶书 · 持有 %d 本" % [learned + 1, next.owned_books]
				for source: Dictionary in next.get("sources", []):
					var tag := " · 掉落待开放" if not source.available else ""
					if source.has("rate") and source.available:
						var quality: String = {"white":"白色", "green":"绿色", "blue":"蓝色",
							"purple":"紫色", "orange":"橙色"}.get(source.quality, "")
						tag = " · %s · %s%%" % [quality, str(source.rate)]
					if int(source.min_level) > 0:
						tag += " · %d 重起" % int(source.min_level)
					source_learning_status.text += "\n" + String(source.title) + tag
				if int(next.owned_books) > 0:
					source_learning_request = {"type": "C2S_LearnSkill", "skill_id": definition.skill_id, "rank": learned + 1}
					source_learning_button.show()
		"S2C_Welcome":
			if message.collision_sha256 != digest or not message.has("workshop"):
				set_connection_status("测试服地图或版本不匹配")
				socket.close()
				return
			if world_3d_view != null:
				world_3d_view.monster_size_multiplier = float(message.get("monster_size_multiplier", 1.0))
			copper_route = message.get("copper_route", {})
			starter_hunt_position = message.get("starter_hunt_position", [])
			craft_stages = message.get("craft_stages", {})
			if world_3d_view != null and not copper_route.is_empty():
				world_3d_view.setup_copper_route(copper_route)
			identity = message.id
			source_bow_basic = message.get("source_bow_basic", false)
			guard_enabled = message.get("guard_enabled", false)
			if wants_prediction and message.get("move_prediction") == true:
				var point: Vector3 = get_parent().as_vector(message.position_cm) / 100.0
				predicted_walker = get_parent().make_walker(point - Vector3.UP * 0.03, 1 | get_parent().CL2_LAYER, true)
			quest_id = message.quest_id
			workshop = message.workshop
			set_connection_status("正在进入自由港…" if start_screen != null else "已进入自由港")
			send({"type": "C2S_AssetQuery"})
		"S2C_StateSync":
			if source_minimap != null and predicted_walker == null:
				var old_points: Dictionary = state.get("positions", {})
				var new_points: Dictionary = message.get("positions", {})
				if old_points.has(identity) and new_points.has(identity):
					var travel := flat_point(new_points[identity]) - flat_point(old_points[identity])
					if travel.length_squared() >= 0.00001:
						source_minimap_heading = travel.normalized()
			state = message
			refresh_massive_strike_slot()
			if check_monster_interest:
				var visible: Dictionary = state.get("visible_monsters", {})
				if int(state.tick) >= interest_attack_start_tick and int(state.tick) < interest_attack_end_tick \
						and state.positions.has(identity):
					var point := flat_point(state.positions[identity])
					# 基准只取锁内快照，避免把攻击开始前最后一物理步算进位移。
					if interest_attack_anchor == Vector2.INF:
						interest_attack_anchor = point
					elif interest_hit_hp >= 0.0:
						interest_locked_samples += 1
						interest_lock_displacement = maxf(interest_lock_displacement, point.distance_to(interest_attack_anchor))
				var second_unchanged: bool = visible.get(interest_second_id, {}).get("monster_hp") == interest_initial_hp
				interest_shared_snapshot = interest_shared_snapshot or (visible.has(interest_id) and second_unchanged)
				if interest_leaves > 0 and state.get("combat_target", "").is_empty():
					interest_hidden_snapshot = not state.has("monster_position_cm") and not state.has("monster_hp") and not visible.has(interest_id)
					interest_independent_snapshot = interest_independent_snapshot or second_unchanged
			if field_preview:
				var field: String = state.get("fields", {}).get(identity, "")
				var next_in_plains := field == PLAINS_ENTRY.PLAINS_FIELD_ID
				if next_in_plains != in_plains:
					plains_entries += int(next_in_plains)
					plains_exits += int(not next_in_plains)
					in_plains = next_in_plains
				var now_inside := field == REED_HUNT.FIELD_ID
				if now_inside != inside_hunt:
					field_entries += int(now_inside)
					field_exits += int(not now_inside)
					inside_hunt = now_inside
				var place := "芦石猎场" if inside_hunt else "自由港"
				if field == PLAINS_ENTRY.PLAINS_FIELD_ID:
					place = "泰雷斯平原"
				var heading := "渊猎 · " + place
				if area_heading.text != heading:
					area_heading.text = heading
			if predicted_walker != null and state.has("move_ack") and state.positions.has(identity):
				authoritative_move = state.move_ack.duplicate()
				authoritative_move.position = get_parent().as_vector(state.positions[identity]) / 100.0
			if world_3d_view != null:
				world_3d_view.sync_state(state, identity)
			refresh_buttons()
			refresh_objective()
			world_layer.queue_redraw()
			if source_minimap != null:
				update_source_minimap()
				if test_mode and world_3d_view != null and not measure_frame_times and not assets.is_empty():
					var map_name := "teress" if in_plains else "freeport"
					if not captured_source_maps.has(map_name):
						captured_source_maps[map_name] = true
						capture_source_map(map_name)
			if (test_mode and world_3d_view != null and hunt_demo and not seam_captured
					and not measure_frame_times and state.positions.has(identity)):
				if absf(flat_point(state.positions[identity]).y - float(terrain.z_offset)) <= 2.0:
					seam_captured = true
					capture_port_seam()
			finish_start_screen()
		"S2C_MonsterIn":
			if world_3d_view != null:
				world_3d_view.sync_monster(message)
			observe_monster_interest(message)
		"S2C_MonsterOut":
			if world_3d_view != null:
				world_3d_view.remove_monster_view(message.instance, message.reason == "removed")
			observe_monster_interest(message)
		"S2C_ArmorComparison":
			var lines := PackedStringArray(["双方 %d 级 · 原物理伤害 %d" % [message.level, message.damage], ""])
			for row: Dictionary in message.rows:
				var magic := " · MagicAP %d" % row.magic_ap if row.has("magic_ap") else ""
				lines.append("%s · AP %d · 扣血 %d%s" % [row.label, row.ap, row.damage, magic])
			lines.append("\n火抗 +%d · 效果抵抗率 %.2f%% → %.2f%%" % [message.fire_points, message.fire_without, message.fire_with])
			lines.append("火抗为公式对照。MagicAP 显示原字段。")
			armor_comparison_dialog.dialog_text = "\n".join(lines)
			inventory_window.hide()
			armor_comparison_dialog.popup_centered()
		"S2C_GuardState":
			status.text = "格挡中 · 耐力 %d" % int(message.stamina) if message.guarding \
				else ("已松开格挡" if message.accepted else "当前无法格挡")
		"S2C_BastionResult":
			if message.result == "started":
				status.text = "堡垒 %d 阶 · 持续 %d 秒 · 能量 %d" % [message.rank, message.duration, message.energy]
			else:
				status.text = {"unlearned": "尚未修习堡垒", "weapon": "当前武器无法施放堡垒",
					"cooldown": "堡垒冷却中", "resource": "能量不足", "stance": "需要战斗姿态",
					"busy": "当前动作结束后才能施放堡垒"}.get(message.result, "无法施放堡垒")
		"S2C_SourceSpellResult":
			if message.result == "started":
				status.text = "%s · 能量 %d" % [SKILL_NAMES[message.skill_id], message.energy]
			else:
				status.text = {"cooldown": "法术冷却中", "energy": "能量不足", "range": "目标超出施法距离",
					"target": "请选择可攻击的目标", "weapon": "当前武器无法施法",
					"unlearned": "尚未修习该法术", "combo_required": "连环爆破后才能衔接火焰冲击",
					"skill_buff_required": "需要连环爆破的连招资格"}.get(message.result, "当前无法施法")
		"S2C_DefenderSkillResult":
			var name: String = SKILL_NAMES.get(message.skill_id, "招式")
			if message.result == "started":
				status.text = "%s · %d 阶 · 耐力 %d" % [name, message.rank, message.stamina]
			else:
				status.text = {"cooldown": "招式冷却中", "combo_required": "需要前置连招",
					"action_busy": "当前无法衔接", "resource": "资源不足", "counter": "需要反击资格",
					"skill_buff_required": "需要先施放对应起手招式",
					"target": "请选择可攻击目标"}.get(message.result, "无法施放该招式")
		"S2C_BowSkillResult":
			status.text = "%s · 耐力 %d" % [SKILL_NAMES.get(message.skill_id, message.skill_id), message.stamina] \
				if message.result == "started" else {"range":"目标超出弓技射程", "cooldown":"弓技冷却中",
					"resource":"耐力不足", "target":"请选择可攻击目标", "weapon":"需要装备弓",
					"unlearned":"尚未修习弓技", "busy":"等待当前动作结束"}.get(message.result, "无法施放弓技")
		"S2C_MassiveStrikeResult":
			if message.result == "started":
				status.text = "重击施放 · 耐力 %d" % int(message.stamina)
			else:
				status.text = {"unlearned": "尚未修习重击", "weapon": "当前武器无法施放重击",
					"cooldown": "重击冷却中", "stamina": "耐力不足", "counter": "需要反击资格",
					"target": "请选择可攻击目标", "busy": "当前动作结束后才能施放重击"}.get(message.result, "无法施放重击")
		"S2C_CombatResult":
			if message.event.type == "monster_resolve" and message.event.get("target") == identity \
					and message.event.has("guard"):
				status.text = {"partial": "部分格挡", "perfect": "完美格挡",
					"absolute": "绝对格挡"}.get(message.event.guard, "")
			if hunt_demo and message.event.type == "hit" and message.event.actor == identity:
				var hit: Dictionary = message.event
				sword_mastery_hits += int(test_mode and hit.get("weapon_id") == "W_0001" and hit.skill_id.is_empty())
				if world_3d_view != null:
					var damage_label: Label3D = world_3d_view.show_hit_damage(hit)
					if test_mode and hit.get("source_action_id") == "101005" and not sword_damage_captured:
						if damage_label == null or damage_label.text != str(int(hit.damage)):
							push_error("单手剑第五段飘字与服务端命中不同")
							get_tree().quit(1)
							return
						sword_damage_captured = true
						capture_sword_damage()
			if message.event.get("actor") == identity and message.event.type == "bow_basic_aim":
				source_bow_ready_at = Time.get_ticks_msec() + roundi(float(message.event.cast_seconds) * 1000.0)
				status.text = "弓瞄准中 · 按住空格"
			elif message.event.get("actor") == identity and message.event.type == "bow_basic_aim_end":
				source_bow_ready_at = 0
				status.text = "松开太早 · 按住空格，瞄准完成后再松开" if message.event.get("released_early", false) else ""
			if message.event.type == "attack_started" and message.event.actor == identity and message.event.has("move_lock_seconds"):
				attack_move_until = Time.get_ticks_msec() + roundi(float(message.event.move_lock_seconds) * 1000.0)
				if check_monster_interest:
					interest_attack_start_tick = int(message.event.tick)
					interest_attack_end_tick = interest_attack_start_tick + roundi(
						float(message.event.move_lock_seconds) * Engine.physics_ticks_per_second)
					interest_attack_anchor = Vector2.INF
			if message.event.get("regional", false):
				var event: Dictionary = message.event
				if event.type == "hit" and event.actor == identity:
					regional_test_hits[event.instance] = event.hp
				if event.type == "death":
					regional_test_deaths[event.instance] = true
				if event.type == "monster_home" and not regional_test_targets.is_empty() and event.instance == regional_test_targets[0]:
					regional_test_home = true
					regional_test_moved = event.get("distance_cm", 0) <= 8 and regional_test_moved
				if world_3d_view != null:
					world_3d_view.combat_event(event)
				if assets.has("growth") and (event.type == "death" or (event.type == "hit" and event.actor == identity)):
					send({"type": "C2S_AssetQuery"})
				return
			if check_monster_interest and message.event.type == "hit" and message.event.get("actor") == identity:
				interest_hit_hp = float(message.event.hp)
			if bow_trial:
				check_bow_trial_event(message.event)
				if message.event.type == "bow_trial_rejected":
					return
			if test_growth and wants_prediction:
				check_sword_event(message.event)
			if assets.has("growth") and message.event.type == "death":
				send({"type": "C2S_AssetQuery"})
			if test_growth and bow_preview:
				if message.event.type == "arrow_fired":
					bow_shot_from_range = bow_shot_from_range or world_point_distance(message.event.from_cm, message.event.to_cm) > 3.0
					if bow_shot_from_range and not bow_captured and world_3d_view != null and not measure_frame_times:
						bow_captured = true
						capture_bow_test()
				elif message.event.type == "hit" and message.event.actor == identity and message.event.get("weapon_id") == "W_0002":
					bow_hit_checked = true
					bow_skill_hits += int(message.event.skill_id == "S_0002")
			if assets.has("growth") and message.event.type == "hit" and message.event.actor == identity:
				var basic_ratio := float(SWORD_TEST_RATIOS.get(message.event.get("source_action_id"), 1.0)) if hunt_demo else 1.0
				var base_damage := 48.0 if bow_preview else 44.0
				if assets.growth.level >= (2 if bow_preview else 1) and message.event.damage == floori(base_damage * basic_ratio):
					growth_damage_checked = growth_damage_checked or message.event.skill_id == ""
				if assets.growth.level >= (2 if bow_preview else 1) and message.event.damage == floori(base_damage * 1.25):
					growth_skill_checked = growth_skill_checked or message.event.skill_id == assets.growth.definition.skill_id
				send({"type": "C2S_AssetQuery"})
			if hunt_demo and test_mode and message.event.type == "hit":
				sword_test_hp[message.event.instance] = float(message.event.hp)
			if world_3d_view != null:
				world_3d_view.combat_event(message.event)
				var capture_event := "death" if hunt_demo else "part_break"
				var capture_target: bool = not hunt_demo or state.get("monster_role") == "elite"
				if test_mode and message.event.type == capture_event and capture_target \
						and not test_battle_captured and not measure_frame_times:
					test_battle_captured = true
					capture_test_battle()
		"S2C_AssetSnapshot":
			assets = message
			if hunt_demo and "--play-check-equipment-preset" in OS.get_cmdline_user_args():
				if inventory_window.visible:
					update_hunt_inventory()
				elif not equipment_preset_capture_started:
					equipment_preset_capture_started = true
					call_deferred("check_equipment_preset_window")
				return
			if regional_test_reload:
				var restored: bool = assets.get("regional_quest") == "completed" and not assets.inventory.has(REGIONAL_ITEM_ID) \
					and assets.pending_rewards.is_empty()
				print("PLAYABLE REGIONAL QUEST RELOAD ", "PASS" if restored else "FAIL")
				get_tree().quit(0 if restored else 1)
				return
			if check_bow_starter:
				var progress: Dictionary = assets.get("growth", {})
				var ok: bool = progress.get("level") == 0 and progress.get("weapon_id") == "W_0002" \
					and progress.get("owned_weapons", {}) == {"W_0002": true} and progress.get("weapons", {}).is_empty() \
					and progress.get("mastery", {}).is_empty()
				print("PLAYABLE BOW STARTER ", "PASS" if ok else "FAIL")
				get_tree().quit(0 if ok else 1)
				return
			if check_growth_reload:
				var growth: Dictionary = assets.get("growth", {})
				var definition: Dictionary = growth.get("definition", {})
				var expected_level := 4 if bow_preview else 1
				if trial_preview:
					expected_level = 11
				var expected_attack := 55 + 4 * expected_level + (4 if trial_preview else 0)
				var ok: bool = growth.get("level") == expected_level and growth.get("learned", {}).get("S_0001") == 1 \
					and int(growth.get("mastery", {}).get("W_0001", 0)) >= int(definition.mastery_required) and assets.stats.attack == expected_attack \
					and not assets.inventory.has("I_90000001") and assets.tutorial.get("state") == "completed"
				if trial_preview:
					ok = growth.get("level") == 11 and growth.get("trial_state") == "completed" and growth.get("pending") == 0 \
						and int(growth.get("common_xp", 0)) >= int(definition.common_xp_per_kill) \
						and int(growth.mastery.get("W_0001", 0)) >= int(definition.mastery_required) \
						and assets.stats.attack == expected_attack and assets.stats.defense == 31 and assets.tutorial.get("state") == "completed"
				if books_preview and ok:
					var books: Dictionary = growth.definition.books
					ok = assets.inventory.get(books.compose_only_sample) == 1 and not assets.inventory.has(books.fragment_id)
				if bow_preview and ok:
					ok = int(growth.learned.get("S_0002", 0)) >= 1 and growth.weapons == {"W_0001": "book", "W_0002": "book"} \
						and growth.owned_weapons == {"W_0001": true, "W_0002": true} \
						and int(growth.mastery.get("W_0002", 0)) >= int(definition.bow.mastery_required) and growth.weapon_id == "W_0001" \
						and not assets.inventory.has("I_90000002") and not assets.inventory.has("I_90000003")
				print("PLAYABLE GROWTH RELOAD ", "PASS" if ok else "FAIL")
				get_tree().quit(0 if ok else 1)
				return
			refresh_assets()
			finish_start_screen()
		"S2C_RewardAvailable":
			if field_preview and inside_hunt and message.item_id == "I_90000001":
				field_book_seen = true
				if test_mode and not field_captured and world_3d_view != null and not measure_frame_times:
					field_captured = true
					capture_hunt_test()
			status.text = "有可领取的狩猎掉落"
			send({"type": "C2S_AssetQuery"})
		"S2C_Recipe":
			recipe = message
			if is_instance_valid(craft_recipe_picker):
				craft_recipe_picker.clear()
				var choices: Array = message.get("choices", []).duplicate()
				if not choices.any(func(choice): return choice.recipe_id == message.recipe_id):
					choices.push_front({"recipe_id": message.recipe_id, "item_id": message.item_id})
				for choice: Dictionary in choices:
					var index := craft_recipe_picker.item_count
					var label := item_display_name(choice.item_id)
					if choice.has("wear_level"):
						label = "%d重 · %s%s" % [choice.wear_level, label, "" if choice.local_materials else " · 缺本机来源"]
					craft_recipe_picker.add_item(label)
					craft_recipe_picker.set_item_metadata(index, choice.recipe_id)
					if choice.recipe_id == message.recipe_id:
						craft_recipe_picker.select(index)
				craft_recipe_picker.visible = choices.size() > 1
			var costs: PackedStringArray = []
			for item_id: String in recipe.materials:
				costs.append("%s ×%d" % [item_display_name(item_id), recipe.materials[item_id]])
			recipe_label.text = "%s\n%s · %d 金币" % [item_display_name(recipe.item_id), " / ".join(costs), recipe.cost_gold]
			status.text = "已打开工匠配方"
			if hunt_demo and npc_dialog.visible and (active_npc in ["smith", "weapon_smith"] or active_npc == message.npc_id):
				npc_dialog.hide()
				if DisplayServer.get_name() != "headless":
					show_source_window(craft_window, "craft", Vector2i(870, 580))
					if test_mode and not measure_frame_times:
						capture_workshop_dialog()
			refresh_buttons()
			refresh_objective()
		"S2C_AssetGranted", "S2C_CraftResult", "S2C_EquipResult", "S2C_QuestResult":
			status.text = {"S2C_AssetGranted": "材料已入包", "S2C_CraftResult": "手套已入包",
				"S2C_EquipResult": "手套已穿戴", "S2C_QuestResult": "教学已交付" if message.get("state") == "completed" else "已接取教学"}[message.type]
			if message.get("item_id") == "I_00073000":
				status.text = "海盗剑已入包" if message.type == "S2C_CraftResult" else "海盗剑已装备"
			elif message.has("item_id") and message.item_id != "I_62134900":
				var item_name := item_display_name(message.item_id)
				if message.type == "S2C_CraftResult":
					status.text = item_name + "已制作"
				elif message.type == "S2C_EquipResult":
					status.text = item_name + "已穿戴"
			if message.get("quest_id") == REGIONAL_QUEST_ID:
				status.text = "巡查已交付" if message.state == "completed" else "已接取泰雷斯巡查"
			elif message.get("quest_id") == SOURCE_PLAINS_QUEST_ID:
				status.text = "已交付苔蜘蛛毒腺" if message.state == "completed" else "已接取苔蜘蛛毒腺"
				npc_dialog.hide()
			elif message.type == "S2C_QuestResult" and hunt_demo:
				npc_dialog.hide()
				craft_window.hide()
			refresh_craft_window()
			send({"type": "C2S_AssetQuery"})
		"S2C_GatherResult":
			if message.has("items"):
				var found := PackedStringArray()
				for item_id: String in message.items:
					found.append("%s ×%d" % [item_display_name(item_id), message.items[item_id]])
				status.text = "获得 " + "、".join(found) if not found.is_empty() else "这次未采到材料，可以换一个采集点。"
			else:
				status.text = "获得铜矿石 ×%d" % message.quantity if message.quantity > 0 else "这次未采到铜矿，可以去另一处矿脉"
			send({"type": "C2S_AssetQuery"})
		"S2C_MaterialSale":
			status.text = "卖出%s ×%d，获得 %d 金币" % [item_display_name(message.item_id), message.quantity, message.proceeds]
			send({"type": "C2S_AssetQuery"})
		"S2C_Error":
			if test_mode and trial_preview and message.code == "trial_progress_required":
				test_trial_blocked = true
			set_connection_status(ERRORS.get(message.code, "操作失败 · " + message.code))
			refresh_craft_window()
		"S2C_LearnSkillResult":
			status.text = "%s已学会 · %s" % [SKILL_NAMES.get(message.skill_id, "招式"), growth_stage(int(message.level))]
			send({"type": "C2S_AssetQuery"})
		"S2C_UnlockWeaponResult", "S2C_SwitchWeaponResult":
			status.text = ("%s已入门" if message.type == "S2C_UnlockWeaponResult" else "已切换%s") % WEAPON_NAMES[message.weapon_id]
			if message.get("equipment_preset_applied", false):
				status.text += "并载入预配装备"
			send({"type": "C2S_AssetQuery"})
		"S2C_SaveEquipmentPresetResult":
			inventory_preset_drafts.erase("%d:%s" % [int(message.get("preset_slot", "0")) - 1, message.weapon_id])
			status.text = "已保存预配 %s · %s（%d 件）" % [message.get("preset_slot", ""), WEAPON_NAMES[message.weapon_id], message.item_count]
			send({"type": "C2S_AssetQuery"})
		"S2C_GrowthTrialResult":
			status.text = ("试炼目标已出现，可在泰雷斯地图查看。" if early_hunt_guide()
				else "已接取突破试炼") if message.state == "active" else "突破成功 · " + growth_stage(int(message.level))
			send({"type": "C2S_AssetQuery"})
		"S2C_SkillBookCraftResult":
			var recycling: bool = message.action == "recycle"
			var selected_book: String = book_label(message.item_id)
			status.text = ("已分解%s，获得 %d 碎片" % [selected_book, message.quantity]) if recycling else ("已合成：" + selected_book)
			if test_mode and books_preview:
				test_recycled += int(recycling)
				test_composed = test_composed or not recycling
			send({"type": "C2S_AssetQuery"})


func growth_stage(level: int) -> String:
	if level == 0:
		return "尚未淬炼"
	var stages := ["淬血", "铭骨", "铸躯", "凝核", "燃魂", "蜕形", "真魔", "渊魔"]
	if level > stages.size() * 10:
		return "总第%d重" % level
	return "%s第%d重" % [stages[floori((level - 1) / 10.0)], (level - 1) % 10 + 1]


func study_definitions() -> Array:
	var progress: Dictionary = assets.get("growth", {})
	var definitions: Dictionary = progress.get("definition", {})
	if not definitions.has("trial"):
		return []
	var entries: Array = [definitions.merged({"rank": 1}), definitions.bow.merged({"rank": 1})] + definitions.trial.ranks
	return entries.filter(func(entry: Dictionary): return entry.get("skill_id") != "S_0001") \
		if progress.has("hunt_guide") else entries


func study_blocked(definition: Dictionary) -> String:
	var progress: Dictionary = assets.growth
	if not definition.weapon_id.is_empty() and not progress.weapons.has(definition.weapon_id):
		return "缺武器入门"
	var mastery := skill_mastery_points(progress, definition)
	if definition.weapon_id.is_empty():
		if int(progress.get("common_xp", 0)) < int(progress.definition.common_xp_required):
			return "通用经验不足"
	elif mastery < int(definition.mastery_required):
		return "熟练度 %d/%d" % [mastery, definition.mastery_required]
	return "" if assets.inventory.has(definition.book_id) else "缺对应阶书"


func skill_mastery_points(progress: Dictionary, definition: Dictionary) -> int:
	if int(definition.get("rank", 1)) == 1 or definition.get("uses_weapon_mastery", false):
		return int(progress.mastery.get(definition.weapon_id, 0))
	return int(progress.get("skill_mastery", {}).get(definition.skill_id, 0))


func refresh_study() -> void:
	if study_rows == null:
		return
	for child: Node in study_rows.get_children():
		study_rows.remove_child(child)
		child.queue_free()
	var progress: Dictionary = assets.get("growth", {})
	if not progress.get("definition", {}).has("trial"):
		add_label(study_rows, "等待角色数据")
		return
	var pending := int(progress.get("pending", 0))
	add_label(study_rows, "%s · 待结算 %d 份" % [growth_stage(int(progress.level)), pending])
	add_label(study_rows, "通用经验 %d/%d" % [progress.get("common_xp", 0), progress.definition.common_xp_required])
	if early_hunt_guide():
		var hint := hunt_book_hint(progress.hunt_guide)
		if not hint.is_empty():
			add_label(study_rows, "泰雷斯开荒猎区\n" + hint)
	for definition: Dictionary in study_definitions():
		if int(progress.learned.get(definition.skill_id, 0)) + 1 != int(definition.rank):
			continue
		var button := Button.new()
		var blocked := study_blocked(definition)
		button.text = "%s · %d阶%s" % [SKILL_NAMES[definition.skill_id], definition.rank, "" if blocked.is_empty() else " · " + blocked]
		button.disabled = not blocked.is_empty()
		button.pressed.connect(learn_definition.bind(definition))
		study_rows.add_child(button)
	var trial_state: String = progress.get("trial_state", "")
	var trial: Dictionary = current_breakthrough(progress)
	if not early_hunt_guide() and state.get("workshop_open", false) and state.get("combat_target", "").is_empty() and trial_state != "active":
		var training := Button.new()
		training.text = "召出练习目标"
		training.pressed.connect(func():
			send({"type": "C2S_TrainingHunt"})
			study_window.hide())
		study_rows.add_child(training)
	if trial_state == "active":
		var guide := "前往泰雷斯苔蜘蛛猎区，" if early_hunt_guide() and int(progress.level) <= 30 else ""
		add_label(study_rows, guide + "击败%s试炼目标。" % trial.get("stage", "当前"))
	elif trial_state == "completed":
		add_label(study_rows, "已完成最近一次突破")
	elif not trial.is_empty():
		var button := Button.new()
		button.text = ("突破%s" if trial_state == "ready" else ("开启%s试炼" if early_hunt_guide() else "接取%s试炼")) % trial.stage
		button.disabled = trial_state.is_empty() and pending < 1
		button.pressed.connect(trial_command.bind("breakthrough" if trial_state == "ready" else "accept"))
		study_rows.add_child(button)
	if progress.definition.has("books"):
		add_book_workbench(progress)


func add_book_workbench(progress: Dictionary) -> void:
	var books: Dictionary = progress.definition.books
	var balance := int(assets.inventory.get(books.fragment_id, 0))
	add_label(study_rows, "技能书碎片 %d · 分解 +%d · 合成 −%d" % [balance, books.recycle_yield, books.compose_cost])
	var recyclable: Array[Dictionary] = []
	var missing: Array[Dictionary] = []
	for definition: Dictionary in study_definitions():
		var count := int(assets.inventory.get(definition.book_id, 0))
		var learned: bool = int(progress.learned.get(definition.skill_id, 0)) >= int(definition.rank)
		if count >= 2 or (count == 1 and learned):
			recyclable.append(definition)
		if not learned and count == 0:
			missing.append(definition)
	add_book_picker("分解", "recycle", recyclable, true)
	add_book_picker("合成", "compose", missing, balance >= int(books.compose_cost))


func add_book_picker(label: String, action: String, definitions: Array[Dictionary], ready: bool) -> void:
	var row := HBoxContainer.new()
	study_rows.add_child(row)
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for definition in definitions:
		picker.add_item(book_label_for(definition))
		picker.set_item_metadata(picker.item_count - 1, definition.book_id)
	if definitions.is_empty():
		picker.add_item("暂无可分解的重复书" if action == "recycle" else "暂无缺少的阶书")
		picker.disabled = true
	row.add_child(picker)
	var button := Button.new()
	button.text = label
	button.disabled = definitions.is_empty() or not ready
	button.pressed.connect(func():
		book_command(action, picker.get_selected_metadata()))
	row.add_child(button)


func book_label(item: String) -> String:
	for definition: Dictionary in study_definitions():
		if definition.book_id == item:
			return book_label_for(definition)
	return "技能书"


func book_label_for(definition: Dictionary) -> String:
	return "%s · %d阶书" % [SKILL_NAMES[definition.skill_id], definition.rank]


func book_command(action: String, item: String) -> void:
	command({"type": "C2S_SkillBookCraft", "action": action, "item_id": item})


func learn_definition(definition: Dictionary) -> void:
	command({"type": "C2S_LearnSkill", "skill_id": definition.skill_id, "rank": definition.rank})


func trial_command(action: String) -> void:
	var trial := current_breakthrough(assets.growth)
	if not trial.is_empty():
		command({"type": "C2S_GrowthTrial", "quest_id": trial.quest_id, "action": action})


func current_breakthrough(progress: Dictionary) -> Dictionary:
	return progress.definition.trial.get("breakthroughs", {}).get(str(int(progress.level)), {})


func equipped_skill() -> Dictionary:
	var growth: Dictionary = assets.get("growth", {})
	var definition: Dictionary = growth.get("definition", {})
	match growth.get("weapon_id", ""):
		"W_0001": return {} if growth.has("hunt_guide") else definition
		"W_0002": return definition.get("bow", {})
	return {}


func world_point_distance(from: Array, to: Array) -> float:
	return Vector3(from[0] - to[0], from[1] - to[1], from[2] - to[2]).length() / 100.0


func capture_bow_test() -> void:
	await get_tree().create_timer(0.11).timeout
	await RenderingServer.frame_post_draw
	var path := "res://hunt_demo_original_bow.png" if hunt_demo else "res://playable_bow_test.png"
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("无法保存弓试玩画面")


func capture_workshop_dialog() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://hunt_demo_workshop_dialog.png")


func capture_port_seam() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://hunt_demo_port_seam.png")


func capture_source_map(map_name: String) -> void:
	toggle_map()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png("res://hunt_source_map_" + map_name + ".png")
	toggle_map()
	if result != OK:
		push_error("无法保存原地图验收画面")
		get_tree().quit(1)


func capture_hunt_test() -> void:
	await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png("res://playable_hunt.png") != OK:
		push_error("无法保存芦石猎场画面")


func refresh_assets() -> void:
	var task: String = {"active": "进行中", "completed": "已交付"}.get(assets.tutorial.get("state"), "待接取")
	info.text = "教学  %s\n金币 %d   攻击 %d   防御 %d\n甲壳 %d   精英角 %d   待领 %d" % [task, assets.gold,
		assets.stats.attack, assets.stats.defense, assets.inventory.get("I_00058170", 0),
		assets.inventory.get("I_00050850", 0), assets.pending_rewards.size()]
	if assets.slots.has("hands"):
		info.text += "\n手部  龙骑兵板甲手套"
	if assets.has("growth"):
		var growth: Dictionary = assets.growth
		var definition := equipped_skill()
		var stage := growth_stage(int(growth.level))
		info.text += "\n魔躯  %s" % stage
		if not definition.is_empty() and not growth.learned.has(definition.skill_id):
			info.text += "  %s普攻熟练 %d/%d" % [WEAPON_NAMES[definition.weapon_id],
				skill_mastery_points(growth, definition), definition.mastery_required]
	refresh_buttons()
	refresh_objective()
	refresh_palette()
	if skill_tree_window != null and skill_tree_window.visible:
		refresh_skill_tree()
	if quest_journal != null and quest_journal.visible:
		refresh_quest_journal()
	if hunt_demo and inventory_window.visible:
		update_hunt_inventory()
	if npc_dialog != null and npc_dialog.visible and active_npc == "vendor":
		update_npc_dialog()
	if study_window != null and study_window.visible:
		refresh_study()
	world_layer.queue_redraw()


func refresh_objective() -> void:
	if assets.is_empty():
		return
	var objective := "回猎场入口，点击「接取教学」。入口在地图金线的起点。"
	if field_preview:
		objective = "靠近城门向导，按 F 接取委托。" if hunt_demo else "在自由港城门内接取教学，再沿道路出城前往芦石猎场。"
	if assets.tutorial.get("state") == "completed":
		objective = "教学完成 · 手套已穿戴"
		if field_preview and assets.get("growth", {}).get("trial_state") == "active":
			objective = "击败当前突破试炼目标。"
	elif not assets.tutorial.is_empty():
		if not assets.pending_rewards.is_empty():
			objective = "点击「领取材料」，把狩猎奖励放进背包。"
		elif state.get("monster_role") == "elite":
			if hunt_demo:
				objective = "靠近精英，按空格攻击。击败后领取精英角。"
			else:
				objective = "精英已破角，继续攻击完成狩猎。" if state.get("monster_broken", false) else "朝精英靠近，按空格攻击打破它的角。"
		elif state.get("hunt_available", not state.get("combat_target", "").is_empty()):
			objective = "继续沿路寻找猎物。" if state.get("combat_target", "").is_empty() else "靠近普通怪，按空格攻击。击杀后领取甲壳。"
			if field_preview and not inside_hunt:
				objective = "沿城门外主路前往芦石猎场，狩猎取得技能书。"
		elif state.get("workshop_open", false):
			if assets.slots.has("hands"):
				objective = "在工匠处点击「交付教学」。"
			elif not unequipped_item().is_empty():
				objective = "点击「穿戴手套」。"
			elif recipe.is_empty():
				objective = "按 Tab 沿金线去板甲工匠，靠近后按 F。" if hunt_demo else "按 Tab 沿金线去板甲工匠，点击「查看工匠配方」。"
			elif actions.craft.disabled:
				objective = "查看配方所需材料和金币。"
			else:
				objective = "点击「打造手套」。"
	if uses_regional_hunt():
		var target := attack_target()
		var hp: int = state.get("regional_hp", {}).get(identity, 0)
		var marks := int(assets.inventory.get(REGIONAL_ITEM_ID, 0))
		match assets.get("regional_quest", ""):
			"active": objective = "泰雷斯巡查 · 印记 %d/2。" % marks
			"completed": objective = "泰雷斯巡查已交付。"
			_: objective = "靠近巡查点，接取泰雷斯巡查。"
		if world_3d_view != null:
			world_3d_view.select_monster(target)
		if hp <= 0:
			objective += "\n已倒地，脱战后恢复生命。"
		elif not target.is_empty():
			var view: Dictionary = state.visible_monsters[target]
			objective += "\n你的生命 %d · 猎物 %s · %d HP\nE 切换，空格攻击。" % [hp, target, view.monster_hp]
		if marks >= 2:
			objective += "\n带印记回巡查点交付。"
		if plains_source_preview:
			var glands: int = assets.inventory.get(SOURCE_PLAINS_ITEM_ID, 0)
			var need: int = terrain.plains.source_hunt.collection.required
			match assets.get("plains_source_quest", ""):
				"active": objective = "苔蜘蛛毒腺 %d/%d。%s" % [glands, need, "回兰迪处交付。" if glands >= need else "狩猎苔蜘蛛并领取掉落。"]
				"completed": objective = "苔蜘蛛毒腺已交付。"
				_: objective = "按 Tab 查看矿脉与兰迪位置。" if not copper_route.is_empty() else "找兰迪接取泰雷斯任务。"
			objective += "\n生命 %d · E 切换猎物，空格攻击。" % hp
	if early_hunt_guide():
		var progress: Dictionary = assets.growth
		objective = "自由港工匠可打造装备。按 Tab 查看工匠和采集点。"
		if progress.get("trial_state") == "active" and int(progress.level) <= 30:
			objective = "泰雷斯苔蜘蛛猎区 · 击败突破试炼目标。"
		elif progress.get("trial_state") == "ready":
			objective = "试炼已完成，打开修习面板突破。"
		elif not hunt_book_hint(progress.hunt_guide).is_empty():
			objective += "\n泰雷斯开荒猎区 · " + hunt_book_hint(progress.hunt_guide)
		if uses_regional_hunt():
			var target := attack_target()
			if not target.is_empty():
				var view: Dictionary = state.visible_monsters[target]
				var distance := regional_origin().distance_to(flat_point(view.monster_position_cm))
				var name: String = view.get("monster_title", "")
				if name.is_empty():
					name = "苔蜘蛛" if view.monster_role == "spider03" else "猎物"
				var controls := "左键选怪 · E 切换 · 按住空格瞄准" if use_source_bow() else "左键选怪 · E 切换 · 空格攻击"
				objective += "\n目标 %s · %.1f 米 · %d HP\n%s" % [name, distance, view.monster_hp, controls]
	if objective_label.text != objective:
		objective_label.text = objective
		if quest_journal != null and quest_journal.visible:
			refresh_quest_journal()


func hunt_book_hint(guide: Dictionary) -> String:
	var lines: Array[String] = []
	var weapon: String = guide.get("book_id", "")
	var common: String = guide.get("common_book_id", "")
	if not weapon.is_empty():
		var chance := "" if guide.get("intro", false) else " · %s%%" % str(guide.get("weapon_rate", 0.0))
		lines.append("《%s》%s" % [item_display_name(weapon), chance])
	if not common.is_empty():
		lines.append("《%s》 · %s%%" % [item_display_name(common), str(guide.common_rate)])
	return "\n".join(lines)


func early_hunt_guide() -> bool:
	return assets.get("growth", {}).has("hunt_guide")


func regional_targets() -> Array[String]:
	var targets: Array[String] = []
	var visible: Dictionary = state.get("visible_monsters", {})
	for id: String in visible:
		var view: Dictionary = visible[id]
		if view.get("regional", false) and view.monster_hp > 0:
			targets.append(id)
	if plains_source_preview and (predicted_walker != null or state.get("positions", {}).has(identity)):
		var position := regional_origin()
		targets.sort_custom(func(first: String, second: String):
			return flat_point(visible[first].monster_position_cm).distance_squared_to(position) \
				< flat_point(visible[second].monster_position_cm).distance_squared_to(position))
	return targets


func regional_origin() -> Vector2:
	if predicted_walker != null:
		return Vector2(predicted_walker.position.x, predicted_walker.position.z)
	return flat_point(state.get("positions", {}).get(identity, [0, 0, 0]))


func uses_regional_hunt() -> bool:
	return in_plains and terrain.get("plains", {}).has("quest_markers")


func attack_target() -> String:
	if not uses_regional_hunt():
		return state.get("combat_target", "")
	var targets := regional_targets()
	if targets.has(selected_regional_target):
		return selected_regional_target
	selected_regional_target = ""
	return "" if targets.is_empty() else targets[0]


func refresh_buttons() -> void:
	if assets.is_empty():
		return
	if character_window != null and character_window.visible:
		refresh_character_window()
	if player_health_bar != null:
		var health: Dictionary = state.get("health", assets.get("health", {}))
		var maximum := int(health.get("maximum", assets.get("stats", {}).get("hp_max", 0)))
		if maximum > 0:
			var current := int(health.get("current", state.get("regional_hp", {}).get(identity, maximum)))
			player_health_bar.max_value = maximum
			player_health_bar.value = current
			player_health_text.text = "生命  %d / %d" % [current, maximum]
	actions.attack.text = "按住瞄准 · 空格" if use_source_bow() else "攻击 · 空格"
	if source_bow_held and source_bow_ready_at > 0 and Time.get_ticks_msec() >= source_bow_ready_at:
		actions.attack.text = "松开射击 · 空格"
		status.text = "瞄准完成 · 松开空格射击"
	if assets.has("growth") and not equipped_skill().is_empty():
		var growth: Dictionary = assets.growth
		var definition := equipped_skill()
		var skill_name: String = SKILL_NAMES[definition.skill_id]
		var has_book: bool = assets.inventory.has(definition.book_id)
		var ready: bool = skill_mastery_points(growth, definition) >= int(definition.mastery_required)
		if palette_buttons.is_empty():
			actions.growth.show()
		if growth.learned.has(definition.skill_id):
			actions.growth.text = skill_name + " · 1"
			actions.growth.disabled = attack_target().is_empty()
		else:
			var needs_intro: bool = definition.has("intro_id") and not growth.weapons.has(definition.weapon_id)
			if needs_intro:
				var can_read_intro: bool = not hunt_demo and assets.inventory.has(definition.intro_id)
				actions.growth.text = "阅读武器入门书" if can_read_intro else "缺武器入门"
				actions.growth.disabled = not can_read_intro
			else:
				actions.growth.text = "学习" + skill_name if has_book and ready else ("缺%s一阶书" % skill_name if not has_book else "熟练度不足")
				actions.growth.disabled = not has_book or not ready
	else:
		actions.growth.disabled = true
	if assets.has("growth") and actions.has("weapon") and assets.growth.definition.has("bow"):
		var other := "W_0002" if assets.growth.weapon_id == "W_0001" else "W_0001"
		var held: bool = assets.growth.owned_weapons.has(other)
		actions.weapon.text = ("切换%s · Q" if held else "尚未持有%s") % WEAPON_NAMES[other]
		actions.weapon.disabled = not held
	actions.accept.disabled = not assets.tutorial.is_empty()
	actions.attack.disabled = attack_target().is_empty()
	if bow_trial:
		actions.bow_trial.disabled = actions.attack.disabled or assets.get("growth", {}).get("weapon_id") != "W_0002"
	actions.pickup.disabled = assets.pending_rewards.is_empty()
	actions.recipe.disabled = false
	actions.craft.disabled = recipe.is_empty() or assets.gold < recipe.cost_gold \
		or not recipe.materials.keys().all(func(item_id): return assets.inventory.get(item_id, 0) >= recipe.materials[item_id])
	actions.equip.disabled = unequipped_item().is_empty()
	actions.deliver.disabled = assets.tutorial.get("state") != "active"
	actions.accept.text = "接取教学"
	actions.deliver.text = "交付教学"
	if hunt_demo:
		var npc := nearby_npc()
		actions.accept.disabled = actions.accept.disabled or npc != "guide"
		actions.recipe.disabled = npc not in ["smith", "weapon_smith"] and not npc.begins_with("N_")
		var recipe_npc: String = recipe.get("npc_id", "")
		var matching_smith: bool = npc == {"N_003003": "weapon_smith", "N_003021": "smith"}.get(recipe_npc, recipe_npc)
		actions.craft.disabled = actions.craft.disabled or not matching_smith \
			or int(assets.get("growth", {}).get("level", 0)) < int(recipe.get("required_level", 0))
		actions.deliver.disabled = actions.deliver.disabled or npc != "smith"
		if npc_dialog.visible and active_npc not in ["randy", "vendor"]:
			update_npc_dialog()
		refresh_craft_window()
	if uses_regional_hunt():
		var marker: Array = terrain.plains.quest_markers.quest_npc.position
		var point: Array = state.get("positions", {}).get(identity, [])
		var nearby: bool = not point.is_empty() and (get_parent().as_vector(point) / 100.0).distance_to(get_parent().as_vector(marker)) <= 3.0
		var progress: String = assets.get("regional_quest", "")
		actions.accept.text = "接取巡查"
		actions.deliver.text = "交付巡查"
		actions.accept.disabled = not nearby or not progress.is_empty()
		actions.deliver.disabled = not nearby or progress != "active" or int(assets.inventory.get(REGIONAL_ITEM_ID, 0)) < 2
		if plains_source_preview:
			progress = assets.get("plains_source_quest", "")
			actions.accept.text = "接取任务"
			actions.deliver.text = "交付毒腺"
			actions.accept.disabled = not nearby or not progress.is_empty() or int(assets.get("growth", {}).get("level", 0)) \
				< int(assets.get("plains_source_required_level", 0))
			actions.deliver.disabled = not nearby or progress != "active" \
				or int(assets.inventory.get(SOURCE_PLAINS_ITEM_ID, 0)) < int(terrain.plains.source_hunt.collection.required)
			if npc_dialog.visible and active_npc == "randy":
				update_npc_dialog()
		if state.get("regional_hp", {}).get(identity, 0) <= 0:
			actions.attack.disabled = true
			if assets.get("growth", {}).get("learned", {}).has(equipped_skill().get("skill_id")):
				actions.growth.disabled = true


func unequipped_item() -> String:
	for item_id: String in assets.get("equipment", {}):
		if craft_window != null and craft_window.visible and assets.equipment[item_id].item_id != recipe.get("item_id"):
			continue
		if not assets.slots.values().has(item_id):
			return item_id
	return ""


func draw_world() -> void:
	world_layer.draw_rect(Rect2(Vector2.ZERO, world_layer.size), Color("243330"))
	var positions: Dictionary = state.get("positions", {})
	if not positions.has(identity):
		return
	var center := flat_point(positions[identity])
	if not source_ui.is_empty():
		draw_source_field_map(center)
		return
	var origin := world_layer.size / 2 - center * MAP_SCALE
	if terrain_texture != null:
		world_layer.draw_texture_rect(terrain_texture, Rect2(origin + terrain_rect.position * MAP_SCALE, terrain_rect.size * MAP_SCALE), false, Color(0.68, 0.73, 0.69))
	if field_preview:
		var half_width := REED_HUNT.COLUMNS_EACH_SIDE * float(terrain.step_x)
		var length := REED_HUNT.ROWS * float(terrain.step_z)
		var boundary := Vector2(float(terrain.walk_x) - half_width, float(terrain.z_offset) - length)
		world_layer.draw_rect(Rect2(origin + boundary * MAP_SCALE, Vector2(2 * half_width, length) * MAP_SCALE), Color("4e614e"))
		draw_marker(origin + Vector2(float(terrain.walk_x), REED_HUNT.FIGHT_Z) * MAP_SCALE, Color("efdcac"), "芦石猎场", 6)
	var points := PackedVector2Array()
	for point in route:
		points.append(origin + point * MAP_SCALE)
	world_layer.draw_polyline(points, Color("eed5a5"), 2, true)
	var smith: Array = terrain.markers.smith.position
	draw_marker(origin + Vector2(smith[0], smith[2]) * MAP_SCALE, Color("edcf8c"), "板甲工匠", 8, Vector2(12, -22))
	var monsters: Array = state.get("visible_monsters", {}).values() if state.has("visible_monsters") else [state]
	for target: Dictionary in monsters:
		var point: Array = target.get("monster_position_cm", [])
		if not point.is_empty():
			var title := "精英 · 角已破" if target.get("monster_broken", false) else "狩猎目标"
			draw_marker(origin + flat_point(point) * MAP_SCALE, Color("f67866"), "%s  %d HP" % [title, target.monster_hp], 9)
	for actor: String in positions:
		var local := actor == identity
		var tint := Color("76eccb") if local else Color("9db9ff")
		var title := "你" if local else "队友"
		if local and assets.get("slots", {}).has("hands"):
			title += " · 板甲手套"
		draw_marker(origin + flat_point(positions[actor]) * MAP_SCALE, tint, title, 6, Vector2(12, 12 if local else 32))


func draw_marker(point: Vector2, tint: Color, title: String, radius: float, label_offset := Vector2(12, -8)) -> void:
	world_layer.draw_circle(point, radius + 2.0, Color("15201e"), true, -1, true)
	world_layer.draw_circle(point, radius, tint, true, -1, true)
	world_layer.draw_string(ThemeDB.fallback_font, point + label_offset, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, tint)


func flat_point(point: Array) -> Vector2:
	return Vector2(point[0], point[2]) / 100.0


func command(message: Dictionary) -> void:
	# 取 63 位随机值，用十进制字符串传输，重连后也可独立生成。
	var bytes := Crypto.new().generate_random_bytes(8)
	message.command_id = str(maxi(1, bytes.decode_s64(0) & 0x7fffffffffffffff))
	send(message)


func send(message: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message))


func value_after(args: PackedStringArray, flag: String) -> String:
	var index := args.find(flag)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""


func drive_test(step_distance: float) -> Vector2:
	if assets.is_empty() or not state.get("positions", {}).has(identity):
		return Vector2.ZERO
	var now := Time.get_ticks_msec()
	var can_act := now >= test_action_at
	var confirmed_position := flat_point(state.positions[identity])
	var position := confirmed_position
	if predicted_walker != null:
		position = Vector2(predicted_walker.position.x, predicted_walker.position.z)
	if check_monster_interest:
		return drive_monster_interest(position, confirmed_position, step_distance)
	if not plains_quest_points.is_empty():
		return drive_plains_quest_test(position, confirmed_position, step_distance)
	if bow_trial:
		return drive_bow_trial(position, can_act)
	if assets.tutorial.get("state") == "completed" and (not field_preview or assets.get("growth", {}).get("trial_state") == "completed"):
		if plains_waypoint < plains_roundtrip.size():
			return drive_plains_test(position, confirmed_position, step_distance)
		if not test_captured:
			test_captured = true
			finish_test()
		return Vector2.ZERO
	if not actions.accept.disabled:
		if can_act:
			if hunt_demo and not npc_seen.has("guide"):
				talk_to_npc()
			press_test_button("accept")
		return Vector2.ZERO
	if not actions.pickup.disabled and can_act:
		press_test_button("pickup")
	if test_mode and books_preview and can_act and drive_book_test():
		test_action_at = now + 200
		return Vector2.ZERO
	if test_growth and can_act and not growth_skill_checked:
		var sword: Dictionary = assets.growth.definition
		if bow_preview and not assets.growth.weapons.has(sword.weapon_id) and assets.inventory.has(sword.intro_id) \
				and int(assets.growth.mastery.get(sword.weapon_id, 0)) > 0:
			command({"type": "C2S_UnlockWeapon", "weapon_id": sword.weapon_id})
			test_action_at = now + 200
			return Vector2.ZERO
		if not actions.growth.disabled and not assets.growth.learned.has(sword.skill_id):
			press_test_button("growth")
	if test_growth and bow_preview and growth_skill_checked and not bow_returned_to_sword:
		var growth: Dictionary = assets.growth
		if growth.weapon_id == "W_0002":
			return drive_bow_test(position, can_act)
		if bow_skill_hits >= 2:
			bow_returned_to_sword = true
		elif can_act and not actions.weapon.disabled:
			press_test_button("weapon")
			return Vector2.ZERO
	if test_growth and trial_preview and bow_returned_to_sword and can_act and drive_trial_test():
		test_action_at = now + 200
		return Vector2.ZERO
	if state.get("hunt_available", not state.get("combat_target", "").is_empty()):
		if field_preview and assets.tutorial.get("state") == "completed":
			while test_trial_waypoint < trial_route.size() and position.distance_to(trial_route[test_trial_waypoint]) <= TEST_WAYPOINT_TOLERANCE:
				test_trial_waypoint += 1
			if test_trial_waypoint < trial_route.size():
				return test_waypoint_direction(trial_route[test_trial_waypoint] - position, step_distance)
		if test_growth and trial_preview and bow_returned_to_sword:
			var practice := test_practice_skill()
			if not practice.is_empty() or assets.growth.weapon_id == "W_0002":
				return drive_test_practice(position, can_act, practice)
		var dz := float(state.approach_z) - position.y
		if absf(float(state.approach_z) - confirmed_position.y) <= 0.16 and now >= test_action_at:
			press_test_button("growth" if test_growth and growth_damage_checked and not growth_skill_checked and not actions.growth.disabled else "attack")
		return Vector2(0, clampf(dz / 0.9, -1.0, 1.0))
	while test_waypoint < route.size() and position.distance_to(route[test_waypoint]) <= TEST_WAYPOINT_TOLERANCE:
		test_waypoint += 1
	if test_waypoint < route.size():
		return test_waypoint_direction(route[test_waypoint] - position, step_distance)
	if now >= test_action_at:
		if recipe.is_empty():
			if hunt_demo and not npc_seen.has("smith"):
				talk_to_npc()
			press_test_button("recipe")
		elif not actions.equip.disabled:
			press_test_button("equip")
		elif assets.slots.has("hands"):
			press_test_button("deliver")
		else:
			press_test_button("craft")
	return Vector2.ZERO


func observe_monster_interest(message: Dictionary) -> void:
	if not check_monster_interest:
		return
	if message.type == "S2C_MonsterIn":
		if not message.get("primary", true):
			if interest_second_id.is_empty():
				interest_second_id = message.combat_target
				if world_3d_view != null:
					interest_second_model = world_3d_view.monster_model(interest_second_id)
			return
		interest_enters += 1
		if interest_id.is_empty():
			interest_id = message.combat_target
			interest_initial_hp = float(message.monster_hp)
		else:
			interest_restored = message.combat_target == interest_id and is_equal_approx(float(message.monster_hp), interest_hit_hp)
			if interest_enters == 2:
				interest_reused = world_3d_view == null or world_3d_view.monster_reuses == 1
	elif message.reason == "aoi" and message.instance == interest_id:
		interest_leaves += 1
		interest_released = world_3d_view == null or world_3d_view.monster_id.is_empty()


func drive_monster_interest(position: Vector2, confirmed: Vector2, step_distance: float) -> Vector2:
	if not state.has("approach_z"):
		return Vector2.ZERO
	var hunt_z := float(state.approach_z) - 0.65
	var targets := [hunt_z, -21.0, -35.0, -12.0, hunt_z]
	if interest_stage >= targets.size():
		return Vector2.ZERO
	var destination := Vector2(float(terrain.walk_x), targets[interest_stage])
	if position.distance_to(destination) > TEST_WAYPOINT_TOLERANCE:
		return test_waypoint_direction(destination - position, step_distance)
	if confirmed.distance_to(destination) > 0.18:
		return Vector2.ZERO
	match interest_stage:
		0:
			if interest_hit_hp >= 0.0:
				interest_stage = 1
			elif Time.get_ticks_msec() >= test_action_at and not actions.attack.disabled:
				perform_action("attack")
				test_action_at = Time.get_ticks_msec() + 2500
		1:
			if interest_released and state.get("combat_target", "").is_empty():
				interest_stage = 2
		2:
			if interest_restored:
				interest_stage = 3
		3:
			if interest_leaves == 2 and (world_3d_view == null or world_3d_view.monster_releases == 1):
				interest_stage = 4
		4:
			interest_stage = 5
			finish_monster_interest()
	return Vector2.ZERO


func finish_monster_interest() -> void:
	var ok := interest_hidden_snapshot and interest_enters == 3 and interest_leaves == 2 and interest_released \
		and interest_reused and interest_restored and interest_hit_hp > 0.0 and interest_hit_hp < interest_initial_hp
	ok = ok and interest_shared_snapshot and interest_independent_snapshot
	if hunt_demo:
		ok = ok and interest_locked_samples > 0 and interest_lock_displacement <= 0.05
		print("PLAYABLE ATTACK MOVE samples=", interest_locked_samples, " displacement=", interest_lock_displacement)
	if world_3d_view != null:
		ok = ok and world_3d_view.monster_id == interest_id and world_3d_view.monster_reuses == 1 and world_3d_view.monster_releases == 1
		ok = ok and is_instance_valid(interest_second_model) and world_3d_view.monster_model(interest_second_id) == interest_second_model
		if measure_frame_times:
			world_3d_view.report_frame_times()
		await RenderingServer.frame_post_draw
		ok = get_viewport().get_texture().get_image().save_png("res://monster_interest_return.png") == OK and ok
	print("PLAYABLE MONSTER INTEREST ", "PASS" if ok else "FAIL", " instance=", interest_id,
		" enter=", interest_enters, " leave=", interest_leaves, " initial_hp=", interest_initial_hp,
		" restored_hp=", interest_hit_hp, " hidden=", interest_hidden_snapshot, " reused=", interest_reused,
		" second=", interest_second_id, " shared=", interest_shared_snapshot, " independent=", interest_independent_snapshot)
	get_tree().quit(0 if ok else 1)


func drive_bow_trial(position: Vector2, can_act: bool) -> Vector2:
	if not state.has("ranged_z") or not state.get("hunt_available", false) or state.get("monster_role", "normal") != "normal":
		return Vector2.ZERO
	var retreat_after_hits := [1, 4, 7]
	var retreating := bow_trial_returns < retreat_after_hits.size() and bow_trial_hits >= int(retreat_after_hits[bow_trial_returns])
	var desired_z := float(state.ranged_z) + (8.4 if not bow_trial_verified_range or retreating else 2.5)
	var offset := desired_z - position.y
	if absf(offset) > 0.12:
		return Vector2(0, clampf(offset / 0.9, -1.0, 1.0))
	if can_act and not retreating:
		perform_action("bow_trial")
		test_action_at = Time.get_ticks_msec() + 1750
	return Vector2.ZERO


func check_bow_trial_event(event: Dictionary) -> void:
	bow_trial_moved = bow_trial_moved or state.get("bow_trial_monster_moving", false)
	if event.type == "monster_return":
		bow_trial_returned = true
	elif event.type == "monster_home" and bow_trial_returned:
		bow_trial_home = true
		bow_trial_returned = false
		bow_trial_returns += 1
	if event.get("actor") == identity and event.type == "bow_trial_rejected":
		actions.bow_trial.text = "快速箭 · 2 | 体力 %d" % int(event.stamina)
		var reasons := {"range": "超出射程（15 米）", "busy": "正在出招或冷却",
			"field": "仅在芦石猎场对普通怪使用", "weapon": "需装备弓", "stamina": "体力不足"}
		status.text = reasons.get(event.reason, "无法施放")
		bow_trial_verified_range = bow_trial_verified_range or (event.reason == "range" and event.stamina == 60)
		bow_trial_busy = bow_trial_busy or event.reason == "busy"
	if event.get("actor") == identity and event.get("source_action_id") == "190540":
		match event.type:
			"attack_started":
				bow_trial_target = event.instance
				bow_trial_started = int(event.tick)
				bow_trial_casts += 1
				bow_trial_stamina = int(event.stamina)
				actions.bow_trial.text = "快速箭 · 2 | 体力 %d" % bow_trial_stamina
				if test_mode and bow_trial_casts == 1:
					perform_action("bow_trial")
					if world_3d_view != null:
						capture_bow_trial()
			"arrow_fired":
				if test_mode and int(event.tick) - bow_trial_started != 43:
					push_error("原弓发箭时点偏离 43 个物理步")
					get_tree().quit(1)
				bow_trial_arrows += 1
				bow_trial_shots[int(event.tick)] = false
			"hit":
				if test_mode and bow_trial_shots.get(int(event.shot_tick), true):
					push_error("原弓命中没有对应的唯一发箭帧")
					get_tree().quit(1)
				bow_trial_shots[int(event.shot_tick)] = true
				bow_trial_hits += 1
	if test_mode and event.type == "death" and event.instance == bow_trial_target:
		var ok := bow_trial_verified_range and bow_trial_busy and bow_trial_casts == bow_trial_arrows \
			and bow_trial_hits == bow_trial_arrows and bow_trial_hits > 0 and bow_trial_stamina == 60 - 5 * bow_trial_casts \
			and bow_trial_moved and bow_trial_home
		print("PLAYABLE BOW 190540 ", "PASS" if ok else "FAIL", " casts=", bow_trial_casts,
			" arrows=", bow_trial_arrows, " hits=", bow_trial_hits, " stamina=", bow_trial_stamina,
			" range=", bow_trial_verified_range, " busy=", bow_trial_busy,
			" moving=", bow_trial_moved, " home=", bow_trial_home)
		get_tree().quit(0 if ok else 1)


func capture_bow_trial() -> void:
	await get_tree().create_timer(0.46).timeout
	await RenderingServer.frame_post_draw
	var sex := "female" if "--play-female" in OS.get_cmdline_user_args() else "male"
	get_viewport().get_texture().get_image().save_png("res://bow_trial_%s_cast.png" % sex)
	await get_tree().create_timer(0.38).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://bow_trial_%s_arrow.png" % sex)


func drive_bow_test(position: Vector2, can_act: bool) -> Vector2:
	if bow_skill_hits >= 2:
		if can_act:
			press_test_button("weapon")
		return Vector2.ZERO
	var offset := float(state.get("ranged_z", -9.0)) - position.y
	if absf(offset) > 0.12:
		return Vector2(0.0, clampf(offset / 0.9, -1.0, 1.0))
	var bow: Dictionary = assets.growth.definition.bow
	if can_act and bow_hit_checked and not assets.growth.weapons.has(bow.weapon_id) and assets.inventory.has(bow.intro_id):
		command({"type": "C2S_UnlockWeapon", "weapon_id": bow.weapon_id})
		test_action_at = Time.get_ticks_msec() + 200
	elif can_act and not actions.growth.disabled:
		press_test_button("growth")
	elif can_act:
		press_test_button("attack")
	return Vector2.ZERO


func drive_trial_test() -> bool:
	var progress: Dictionary = assets.growth
	var trial_state: String = progress.get("trial_state", "")
	if trial_state == "completed" or trial_state == "active":
		return false
	if trial_state == "ready":
		trial_command("breakthrough")
		return true
	if int(progress.level) == 10:
		if not test_trial_requested:
			test_trial_requested = true
			trial_command("accept")
			return true
		if not test_trial_blocked:
			return true
		if int(progress.get("pending", 0)) == 1:
			trial_command("accept")
			return true
	var common_left := 3 - int(progress.learned.get(progress.definition.trial.passive_id, 0))
	for definition: Dictionary in study_definitions():
		# 走测保留合成的弓四阶书，并用三阶坚韧验证三档通用经验。
		if definition.skill_id == "S_0002" and int(definition.rank) == 4:
			continue
		# 剑弓都计首次入门，仍需为三阶通用学习留到突破前的进度份数。
		if not definition.weapon_id.is_empty() and common_left > 0 and int(progress.level) + common_left >= 11:
			continue
		if int(progress.learned.get(definition.skill_id, 0)) + 1 == int(definition.rank) and study_blocked(definition).is_empty():
			learn_definition(definition)
			return true
	if (state.get("workshop_open", false) and not state.get("hunt_available", false)
			and (not field_preview or assets.tutorial.get("state") == "completed")):
		send({"type": "C2S_TrainingHunt"})
		return true
	return false


func test_practice_skill() -> Dictionary:
	var progress: Dictionary = assets.growth
	if progress.get("trial_state", "") in ["ready", "active", "completed"]:
		return {}
	var common_left := 3 - int(progress.learned.get(progress.definition.trial.passive_id, 0))
	if common_left > 0 and int(progress.level) + common_left >= 11:
		return {}
	for definition: Dictionary in study_definitions():
		var rank := int(definition.rank)
		if definition.weapon_id.is_empty() or rank <= 1 or (definition.skill_id == "S_0002" and rank == 4):
			continue
		if int(progress.learned.get(definition.skill_id, 0)) + 1 == rank and assets.inventory.has(definition.book_id):
			if skill_mastery_points(progress, definition) < int(definition.mastery_required):
				return definition
	return {}


func drive_test_practice(position: Vector2, can_act: bool, practice: Dictionary) -> Vector2:
	var weapon: String = practice.get("weapon_id", "W_0001")
	if assets.growth.weapon_id != weapon:
		if can_act:
			press_test_button("weapon")
		return Vector2.ZERO
	var target_z := float(state.get("ranged_z", -9.0) if weapon == "W_0002" else state.approach_z)
	var offset := target_z - position.y
	if absf(offset) > 0.12:
		return Vector2(0.0, clampf(offset / 0.9, -1.0, 1.0))
	if can_act:
		press_test_button("growth")
	return Vector2.ZERO


func drive_book_test() -> bool:
	if test_composed or not assets.has("growth"):
		return false
	var progress: Dictionary = assets.growth
	var books: Dictionary = progress.definition.books
	if int(assets.inventory.get(books.fragment_id, 0)) >= int(books.compose_cost):
		book_command("compose", books.compose_only_sample)
		return true
	for definition: Dictionary in study_definitions():
		if int(progress.learned.get(definition.skill_id, 0)) >= int(definition.rank) and assets.inventory.has(definition.book_id):
			book_command("recycle", definition.book_id)
			return true
	return false


func press_test_button(action: String) -> void:
	test_action_at = Time.get_ticks_msec() + 200
	var button: Button = actions[action]
	if npc_dialog != null and npc_dialog.visible and npc_buttons.has(action):
		button = npc_buttons[action]
	if craft_window != null and craft_window.visible:
		button = {"craft": craft_make, "equip": craft_equip, "deliver": craft_deliver}.get(action, button)
	button.pressed.emit()


static func test_waypoint_direction(offset: Vector2, step_distance: float) -> Vector2:
	# 本机预测每个物理步换向，只限制最后一步，避免越过路点。
	return (offset / step_distance).limit_length()


func drive_plains_quest_test(position: Vector2, confirmed_position: Vector2, step_distance: float) -> Vector2:
	if plains_waypoint >= plains_quest_points.size():
		return Vector2.ZERO
	var target := plains_quest_points[plains_waypoint]
	var round_size := plains_quest_points.size() / 2
	if plains_waypoint == 3 and not regional_test_home and not regional_test_hits.is_empty():
		var first := regional_test_targets[0]
		var view: Dictionary = state.get("visible_monsters", {}).get(first, {})
		if not view.is_empty():
			var home := target + Vector2(-1.65, -1.25)
			regional_test_moved = regional_test_moved or flat_point(view.monster_position_cm).distance_to(home) > 1.0
		# 撤向进场路线，等权威怪物回到原位，再重返目标点。
		target = target.move_toward(plains_quest_points[2], 18.0)
	if position.distance_to(target) > TEST_WAYPOINT_TOLERANCE:
		return test_waypoint_direction(target - position, step_distance)
	if confirmed_position.distance_to(target) > 0.18:
		return Vector2.ZERO
	if plains_waypoint == 1 and assets.get("regional_quest") != "active":
		if Time.get_ticks_msec() >= test_action_at:
			perform_action("accept")
			test_action_at = Time.get_ticks_msec() + 500
		return Vector2.ZERO
	if plains_waypoint == 3 and not finish_regional_test():
		return Vector2.ZERO
	if plains_waypoint == round_size - 3 and assets.get("regional_quest") != "completed":
		if Time.get_ticks_msec() >= test_action_at:
			perform_action("deliver")
			test_action_at = Time.get_ticks_msec() + 500
		return Vector2.ZERO
	if plains_waypoint == round_size + 3:
		var fresh := regional_targets()
		if fresh.size() != 2 or fresh.any(func(id: String): return regional_test_targets.has(id) or state.visible_monsters[id].monster_hp != 400):
			push_error("泰雷斯区域刷新未恢复两只满血的新实例")
			get_tree().quit(1)
			return Vector2.ZERO
		print("PLAYABLE REGIONAL RESPAWN PASS targets=", fresh)
	plains_waypoint += 1
	if world_3d_view != null and plains_waypoint == 2 and not measure_frame_times:
		capture_plains_chunk_test()
	if plains_waypoint % int(round_size) == 0 and (world_3d_view == null or world_3d_view.plains_chunks.states.is_empty()):
		plains_quest_releases += 1
	if plains_waypoint == plains_quest_points.size():
		var streaming: Dictionary = {} if world_3d_view == null else world_3d_view.plains_chunks.metrics()
		var displayed: bool = streaming.is_empty() or (streaming.ground >= 3 and streaming.ground == streaming.unloaded
			and streaming.detail == streaming.ground and streaming.pending_or_active == 0
			and streaming.missing_ground_frames == 0 and streaming.failures == 0
			and streaming.mid_tiles_peak > 0 and streaming.far_tiles_peak > 0 and streaming.lod_changes > 0)
		var quest_ok: bool = assets.get("regional_quest") == "completed" and not assets.inventory.has(REGIONAL_ITEM_ID) \
			and assets.pending_rewards.is_empty()
		var ok := plains_entries == 2 and plains_exits == 2 and plains_quest_releases == 2 and displayed and quest_ok
		print("PLAYABLE REGIONAL QUEST ", "PASS" if quest_ok else "FAIL")
		print("PLAYABLE PLAINS QUEST ROUTE ", "PASS" if ok else "FAIL", " points=", plains_waypoint,
			" entries=", plains_entries, " exits=", plains_exits, " released=", displayed)
		print("PLAYABLE PLAINS CHUNKS ", JSON.stringify(streaming))
		if measure_frame_times:
			world_3d_view.report_frame_times()
		get_tree().quit(0 if ok else 1)
	return Vector2.ZERO


func finish_regional_test() -> bool:
	var now := Time.get_ticks_msec()
	if regional_test_started == 0:
		regional_test_started = now
	if now - regional_test_started > 45000:
		push_error("泰雷斯多怪未完成：命中 %s，击杀 %s，可见 %s" % [regional_test_hits, regional_test_deaths, regional_targets()])
		get_tree().quit(1)
		return false
	if regional_test_targets.is_empty():
		regional_test_targets = regional_targets()
		if regional_test_targets.size() != 2:
			regional_test_targets.clear()
			return false
		if world_3d_view != null:
			capture_regional_hunt()
	if regional_test_deaths.size() == 2 and regional_targets().is_empty():
		if not regional_test_home or not regional_test_moved:
			push_error("泰雷斯猎物未验证位移与回位")
			get_tree().quit(1)
			return false
		if int(assets.inventory.get(REGIONAL_ITEM_ID, 0)) < 2:
			if not actions.pickup.disabled and now >= test_action_at:
				perform_action("pickup")
				test_action_at = now + 500
			return false
		print("PLAYABLE REGIONAL HUNT PASS targets=", regional_test_targets, " chase=true home=true")
		return true
	var first := regional_test_targets[0]
	var second := regional_test_targets[1]
	if not regional_test_home and regional_test_hits.has(first):
		return false
	selected_regional_target = second if regional_test_deaths.has(first) else first
	if now >= test_action_at:
		perform_action("attack")
		test_action_at = now + 350
	return false


func capture_regional_hunt() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://plains_regional_hunt.png")


func capture_plains_chunk_test() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://plains_chunks_playable.png")


func drive_plains_test(position: Vector2, confirmed_position: Vector2, step_distance: float) -> Vector2:
	var target := Vector2(float(terrain.walk_x), plains_roundtrip[plains_waypoint])
	if position.distance_to(target) > TEST_WAYPOINT_TOLERANCE:
		return test_waypoint_direction(target - position, step_distance)
	if confirmed_position.distance_to(target) > 0.18:
		return Vector2.ZERO
	if world_3d_view != null:
		plains_memory.append({
			"z_m": target.y,
			"loaded": world_3d_view.plains_ready,
			"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
			"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		})
	plains_waypoint += 1
	return Vector2.ZERO


func finish_test() -> void:
	if not palette_buttons.is_empty():
		var payload: Variant = palette_drag(palette_slot("W_0001"))
		if not can_assign_palette(payload):
			push_error("已学剑技未出现在原版快捷栏")
			get_tree().quit(1)
			return
		assign_palette(3, payload)
		if palette_slot("W_0001") != 3 or palette_slot("W_0002") != 0 or palette_buttons[3].icon == null:
			push_error("剑弓快捷栏槽位未独立更新")
			get_tree().quit(1)
			return
		print("PLAYABLE SOURCE PALETTE PASS")
	if hunt_demo:
		if not npc_seen.has_all(["guide", "smith"]):
			push_error("主试玩未走完城门向导与板甲工匠对话")
			get_tree().quit(1)
			return
		print("PLAYABLE HUNT NPC PASS")
	if not plains_roundtrip.is_empty():
		if (plains_entries != 2 or plains_exits != 2
			or (world_3d_view != null and (world_3d_view.plains != null or world_3d_view.plains_loads < 2
				or world_3d_view.plains_unloads < 2))):
			push_error("泰雷斯入口实际往返或外景释放未通过")
			get_tree().quit(1)
			return
		print("PLAYABLE PLAINS PASS entries=", plains_entries, " exits=", plains_exits,
			" memory=", JSON.stringify(plains_memory))
	var expected_attack := 71 if test_growth and bow_preview else (59 if test_growth else 55)
	if trial_preview:
		expected_attack = 103
	if assets.stats.attack != expected_attack or assets.stats.defense != (31 if trial_preview else 28) or assets.gold != 300 or not assets.slots.has("hands"):
		push_error("最终样板属性或教学资产不符合预期：%s" % JSON.stringify({
			"stats": assets.stats, "learned": assets.get("growth", {}).get("learned", {}), "gold": assets.gold,
			"slots": assets.slots}))
		get_tree().quit(1)
		return
	if test_growth:
		if wants_prediction:
			if sword_hits.size() != SWORD_HIT_TICKS.size():
				push_error("单手剑连击未验证全部五段权威命中")
				get_tree().quit(1)
				return
			print("PLAYABLE SWORD COMBO PASS hits=", sword_hits, " fastest_ticks=", sword_fastest_combo)
			if hunt_demo:
				var mastery: int = assets.growth.mastery.get("W_0001", 0)
				if sword_damage_verified.size() != SWORD_TEST_RATIOS.size() or mastery != sword_mastery_hits \
						or (world_3d_view != null and not sword_damage_captured):
					push_error("单手剑五段实际扣血、飘字或每次命中熟练度验收未通过")
					get_tree().quit(1)
					return
				print("PLAYABLE SWORD DAMAGE PASS ratios=", sword_damage_verified, " mastery=", mastery,
					" visual=", sword_damage_captured)
		var expected_level := 11 if trial_preview else (4 if bow_preview else 1)
		if not growth_damage_checked or not growth_skill_checked or assets.get("growth", {}).get("level", 0) != expected_level:
			push_error("成长样板未确认升重普攻与技能伤害")
			get_tree().quit(1)
			return
		print("PLAYABLE GROWTH PASS normal=", 48 if bow_preview else 44, " skill=", 60 if bow_preview else 55)
		if bow_preview:
			if not bow_hit_checked or bow_skill_hits < 2 or not bow_shot_from_range or not bow_returned_to_sword:
				push_error("缺少远程箭击、连射或剑弓切换结果")
				get_tree().quit(1)
				return
			print("PLAYABLE BOW PASS ranged=true burst_hits=", bow_skill_hits, " level=", expected_level)
		if trial_preview:
			if not test_trial_blocked or assets.growth.get("trial_state") != "completed" or int(assets.growth.get("pending", 0)) != 0:
				push_error("未验证十重门槛或铭骨突破")
				get_tree().quit(1)
				return
			print("PLAYABLE TRIAL PASS level=11 attack=103 defense=31")
			if int(assets.growth.get("common_xp", 0)) < int(assets.growth.definition.common_xp_per_kill):
				push_error("试炼击杀后未收到通用经验")
				get_tree().quit(1)
				return
			print("PLAYABLE COMMON XP PASS remaining=", assets.growth.common_xp)
		if books_preview:
			if test_recycled != 2 or not test_composed or assets.inventory.get(assets.growth.definition.books.compose_only_sample) != 1:
				push_error("未验证重复书分解及指定合成")
				get_tree().quit(1)
				return
			print("PLAYABLE BOOKS PASS recycled=2 composed=1")
		if field_preview:
			if field_entries < 2 or field_exits < 1 or not field_book_seen:
				push_error("未验证猎场往返与书籍来源")
				get_tree().quit(1)
				return
			if world_3d_view != null and (world_3d_view.hunt_loads < 2 or world_3d_view.hunt_unloads < 1):
				push_error("未验证猎场渲染加载与卸载")
				get_tree().quit(1)
				return
			print("PLAYABLE FIELD PASS entries=", field_entries, " exits=", field_exits)
	if wants_prediction:
		if predicted_walker == null or int(last_authoritative_move.get("sequence", 0)) == 0:
			push_error("本机移动预测缺少服务端输入确认")
			get_tree().quit(1)
			return
		print("PLAYABLE MOVE PREDICTION PASS")
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.35).timeout
		if world_3d_view == null or not world_3d_view.verified(not test_solo, not hunt_demo):
			push_error("3D 试玩缺少角色动作、战斗或穿戴状态")
			get_tree().quit(1)
			return
		if hunt_demo:
			var entry: Dictionary = world_3d_view.actors[identity]
			var model: Node3D = entry.model
			if not world_3d_view.saw_local_source_bow or entry.weapon != "W_0001" \
					or model.trial_bow == null or model.trial_bow.visible or model.sword == null or not model.sword.visible:
				push_error("主试玩未确认奇兵弓模型及切回单手剑")
				get_tree().quit(1)
				return
			print("PLAYABLE HUNT DEMO WEAPON MODELS PASS")
		if "--play-female" in OS.get_cmdline_user_args():
			var female_model: Node3D = world_3d_view.actors[identity].model
			var female_path := "res://rig_bow_trial_female.json" if hunt_demo else "res://rig_female.json"
			if female_model.player_rig_path != female_path \
					or not female_model.armor_parts.hands.visible:
				push_error("女角色骨骼或手甲未在单人场景生效")
				get_tree().quit(1)
				return
			print("PLAYABLE FEMALE RIG PASS")
		if measure_frame_times:
			world_3d_view.report_frame_times()
	if DisplayServer.get_name() != "headless" and not measure_frame_times:
		if hunt_demo and quest_journal != null:
			toggle_quest_journal()
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://hunt_demo_quest_journal.png")
			quest_journal.hide()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if trial_preview:
			refresh_study()
			study_window.popup_centered(Vector2i(420, 445) if books_preview else Vector2i(380, 320))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		var capture := "field_final" if field_preview else ("books" if books_preview else ("trial" if trial_preview else identity))
		if get_viewport().get_texture().get_image().save_png("res://playable_%s.png" % capture) != OK:
			get_tree().quit(1)
			return
	print("PLAYABLE PASS ", identity)
	get_tree().quit(0)


func check_equipment_preset_window() -> void:
	open_hunt_inventory()
	var flow_preview: bool = assets.growth.get("flow_kits_granted", false)
	if flow_preview:
		if use_source_bow():
			inventory_preset_picker.select(1)
			refresh_equipment_preset_selection()
		inventory_preset_load.pressed.emit()
	else:
		inventory_preset.pressed.emit()
	var deadline := Time.get_ticks_msec() + 5000
	while not assets.growth.get("equipment_loadouts", {}).has("1") and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while flow_preview and assets.slots != selected_equipment_preset().get("slots", {}) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not assets.growth.get("equipment_loadouts", {}).has("1") or inventory_preset_picker.item_count != 3 \
			or (flow_preview and (assets.equipment.size() != 12 or assets.slots.size() != 4)):
		push_error("背包装备预配未收到权威保存结果")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	RenderingServer.force_draw()
	var bag_view := get_viewport() if get_viewport().gui_embed_subwindows else inventory_window
	var capture := bag_view.get_texture().get_image().save_png("res://hunt_demo_equipment_presets.png")
	if flow_preview and capture == OK:
		send({"type": "C2S_ArmorComparison"})
		deadline = Time.get_ticks_msec() + 5000
		while not armor_comparison_dialog.visible and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		if not armor_comparison_dialog.visible:
			push_error("承伤对照未收到服务端结果")
			get_tree().quit(1)
			return
		await get_tree().process_frame
		RenderingServer.force_draw()
		var comparison_view := get_viewport() if get_viewport().gui_embed_subwindows else armor_comparison_dialog
		capture = comparison_view.get_texture().get_image().save_png("res://hunt_demo_armor_comparison.png")
		if capture == OK and use_source_bow():
			capture = await capture_source_bow_preview()
	print("PLAYABLE EQUIPMENT PRESET SAVE ", "PASS" if capture == OK else "FAIL")
	get_tree().quit(0 if capture == OK else 1)


func capture_source_bow_preview() -> Error:
	armor_comparison_dialog.hide()
	if world_3d_view == null:
		return FAILED
	send({"type": "C2S_Attack", "bow_phase": "aim", "target": attack_target()})
	var deadline := Time.get_ticks_msec() + 4000
	while not world_3d_view.actors.get(identity, {}).has("bow_basic_aim") and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not world_3d_view.actors.get(identity, {}).has("bow_basic_aim"):
		push_error("弓普攻图形验收未收到瞄准动作")
		return FAILED
	await get_tree().create_timer(0.25).timeout
	RenderingServer.force_draw()
	var captured := get_viewport().get_texture().get_image().save_png("res://hunt_demo_source_bow_aim.png")
	send({"type": "C2S_Attack", "bow_phase": "cancel"})
	return captured


func check_sword_event(event: Dictionary) -> void:
	var source_id: String = event.get("source_action_id", "")
	if not SWORD_HIT_TICKS.has(source_id) or event.actor != identity:
		return
	if event.type == "attack_started":
		if source_id == "101001" and sword_attack_started.get("source") == "101005" \
				and int(event.tick) - int(sword_attack_started.tick) < int(SWORD_TOTAL_TICKS["101005"]):
			push_error("单手剑第五段未完成收招就回到首段")
			get_tree().quit(1)
			return
		if SWORD_PREVIOUS_STAGE.has(source_id):
			var previous: String = SWORD_PREVIOUS_STAGE[source_id]
			var elapsed := int(event.tick) - int(sword_attack_started.get("tick", -1))
			if sword_attack_started.get("source") != previous or sword_attack_started.get("target") != event.instance \
					or elapsed < int(SWORD_SWING_TICKS[previous]) or elapsed >= int(SWORD_TOTAL_TICKS[previous]):
				push_error("单手剑连击越过前段时序或跨目标衔接")
				get_tree().quit(1)
				return
			sword_fastest_combo[source_id] = mini(sword_fastest_combo.get(source_id, elapsed), elapsed)
		sword_attack_started = {"source": source_id, "target": event.instance, "tick": int(event.tick), "hit": false}
	elif event.type == "hit":
		if sword_attack_started.get("source") != source_id or sword_attack_started.get("target") != event.instance \
				or sword_attack_started.get("hit", true) or int(event.tick) - int(sword_attack_started.tick) != int(SWORD_HIT_TICKS[source_id]):
			push_error("单手剑普攻命中时点与来源不符，或同一挥击重复命中")
			get_tree().quit(1)
			return
		sword_attack_started.hit = true
		if hunt_demo:
			var ratio: float = SWORD_TEST_RATIOS[source_id]
			var damage := int(event.damage)
			if event.damage != floori(float(assets.stats.attack) * ratio):
				push_error("单手剑普攻伤害与原倍率不符：" + source_id)
				get_tree().quit(1)
				return
			if sword_test_hp.has(event.instance):
				var expected_hp := maxf(0.0, float(sword_test_hp[event.instance]) - damage)
				if not is_equal_approx(expected_hp, float(event.hp)):
					push_error("单手剑普攻伤害与实际扣血不符：" + source_id)
					get_tree().quit(1)
					return
				if expected_hp > 0.0:
					sword_damage_verified[source_id] = ratio
		sword_hits[source_id] = int(sword_hits.get(source_id, 0)) + 1
		if source_id == "101005" and world_3d_view != null and not sword_fifth_captured and not measure_frame_times:
			sword_fifth_captured = true
			capture_sword_fifth_recovery()


func capture_sword_damage() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://hunt_demo_sword_damage.png")


func capture_sword_fifth_recovery() -> void:
	var entry: Dictionary = world_3d_view.actors.get(identity, {})
	if entry.is_empty():
		return
	var player: AnimationPlayer = entry.model.player
	# 等实际播放进度进入收招，低帧率下也不依赖计时器推测渲染进度。
	while player.current_animation == "attack_fifth":
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "res://playable_female_sword_recovery.png" if "--play-female" in OS.get_cmdline_user_args() \
			else "res://playable_sword_fifth_recovery.png"
	if player.current_animation != "attack_fifth_recovery" \
			or get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("单手剑试玩未进入原版收招或无法保存画面")
		get_tree().quit(1)


func capture_test_battle() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var filename := "hunt_demo_elite.png" if hunt_demo else "playable_battle_%s.png" % identity
	if get_viewport().get_texture().get_image().save_png("res://" + filename) != OK:
		push_error("无法保存 3D 狩猎画面")
		get_tree().quit(1)


func finish_connect_check() -> void:
	await get_tree().create_timer(1.5).timeout
	if assets.tutorial.is_empty() and assets.equipment.is_empty() and state.get("hunt_available", not state.combat_target.is_empty()):
		print("PLAYABLE CONNECT PASS ", identity)
		get_tree().quit(0)
	else:
		get_tree().quit(1)
