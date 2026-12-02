extends Node3D

const ForestSet = preload("res://forest_set.gd")
const FOREST_GROUND = preload("res://forest_ground.gdshader")
const REFERENCE_GRASS = preload("res://reference_grass.gdshader")
const SourceScenery = preload("res://source_scenery.gd")
const EmberGround = preload("res://ember_ground.gd")
const TerrainPreview = preload("res://terrain3d_preview.gd")
const RiftScenery = preload("res://rift_scenery.gd")
const MeadowInstances = preload("res://meadow_instances.gd")
const REFERENCE_DIR := "res://../../.local/raiderz_conversion/ember_ground"

# 样板直接以米记录原生坐标，北为 -Z。每个地标都落在同一条道路中心线。
const SIZE := 500.0
const CELL := 62.5
const SPEED := 5.5
const GATE := Vector2(112, 328)
const MINE := Vector2(198, 241)
const HUNT := Vector2(289, 186)
const TOWER := Vector2(314, 267)
const SMITH := Vector2(139, 365)
const BRIDGE := Vector2(599, 169)
const KEEP_GATE := Vector2(650, 169)
const KEEP := Vector2(710, 169)
const WEST_EXIT := Vector2(-40, 325)
const WEST_ROAD := [GATE, Vector2(112, 350), Vector2(86, 350), Vector2(65, 325), Vector2(0, 325), WEST_EXIT]
const WEST_HEIGHTS := [18.0, 18.0, 18.0, 18.0, 16.0, 16.0]
const CAMP := Vector2(-133, 213)
const NORTH_PASS := Vector2(210, -39)
const FOREST_ROAD := [WEST_EXIT, Vector2(-92, 314), Vector2(-127, 261), CAMP,
	Vector2(-121, 140), Vector2(-95, 63), Vector2(-62, -25), Vector2(0, -39),
	NORTH_PASS, Vector2(380, -39), Vector2(545, -34), Vector2(662, -22),
	Vector2(710, 25), Vector2(710, 98), KEEP]
const FOREST_HEIGHTS := [16.0, 16.0, 18.0, 22.0, 25.0, 29.0, 34.0, 34.0,
	33.0, 31.0, 28.0, 26.0, 23.0, 19.0, 17.0]
const BORDER := Vector2(500, 205)
const RIVER_ROAD := [TOWER, Vector2(362, 254), Vector2(417, 220), Vector2(471, 205),
	BORDER, Vector2(534, 205), Vector2(576, 190), BRIDGE, KEEP_GATE, KEEP]
const RIVER_HEIGHTS := [26.0, 24.0, 19.0, 14.0, 14.0, 14.0, 15.0, 17.0, 17.0, 17.0]
const CROSSING_TURN := Vector2(501.5, 205)
const CACHE := "user://ember_chunks_v14"
const CAMP_CELL := Vector2i(-3, 3)
const STREAM_AREAS := [Rect2i(8, 0, 4, 6), Rect2i(-3, 0, 3, 6), Rect2i(-3, -1, 15, 1)]
const NO_CHUNK := Vector2i(-999, -999)
const WORLD_BOUNDS := Rect2(-186.5, -61.5, 935.5, 560.5)
const PRELOAD_DISTANCE := 45.0
const RELEASE_DISTANCE := 75.0
const ROUTE := [GATE, Vector2(112, 304), Vector2(142, 282), Vector2(168, 253), MINE, Vector2(186, 218),
	Vector2(225, 197), HUNT, Vector2(297, 216), Vector2(305, 241), TOWER,
	Vector2(279, 316), Vector2(239, 350), Vector2(198, 371), SMITH, Vector2(112, 350), GATE]
const HEIGHTS := [18.0, 18.0, 15.0, 11.0, 8.0, 6.0, 3.0, 2.0, 7.0, 16.0, 26.0,
	24.0, 20.0, 18.0, 18.0, 18.0, 18.0]
# 底图原点 (610, 980)，原图一像素为十米。高程为试制走面值。
const MAP_WEST_JUNCTION := Vector2(0, 286)
const MAP_SOUTH_JUNCTION := Vector2(410, 290)
const MAP_WEST_LINK := [GATE, Vector2(70, 280), MAP_WEST_JUNCTION]
const MAP_WEST_LINK_HEIGHTS := [18.0, 17.0, 16.0]
const MAP_WEST_TRUNK := [MAP_WEST_JUNCTION, Vector2(70, 270), Vector2(190, 310),
	Vector2(260, 370), Vector2(278, 500)]
const MAP_WEST_TRUNK_HEIGHTS := [16.0, 17.0, 18.0, 20.0, 19.0]
const MAP_SOUTH_LINK := [TOWER, Vector2(350, 280), MAP_SOUTH_JUNCTION]
const MAP_SOUTH_LINK_HEIGHTS := [26.0, 24.0, 22.0]
const MAP_SOUTH_TRUNK := [Vector2(340, 0), Vector2(360, 90), Vector2(400, 200),
	MAP_SOUTH_JUNCTION, Vector2(470, 390), Vector2(500, 435)]
const MAP_SOUTH_TRUNK_HEIGHTS := [30.0, 28.0, 25.0, 22.0, 18.0, 17.0]
const GROUND_DIVISIONS := 25
const RIFT_DETAIL_BOUNDS := Rect2(183, 155, 121, 96)
const FIRST_ROUTE_SITES := {"gate": GATE, "mine": MINE, "hunt": HUNT, "tower": TOWER, "smith": SMITH}
const SITES := {"城门": GATE, "旧矿道": MINE, "裂谷猎场": HUNT, "哨塔捷径": TOWER, "城内工坊": SMITH,
	"鸦桥关外": BRIDGE, "鸦桥关": KEEP, "幽杉林路口": WEST_EXIT, "幽杉林伐木营": CAMP, "林北山路": NORTH_PASS}
# 只登记原创摆放。模型、贴图与碰撞由奇兵转换产物提供。
const SOURCE_LANDMARKS := [
	["gate", GATE, 0.0, 0.54],
	["smith_shop", SMITH + Vector2(0, 14), 0.0, 0.78],
	["teress_watchtower_01", TOWER + Vector2(9, 13), -18.0, 1.0],
	["teress_lantern_k01", GATE + Vector2(4, -8), 0.0, 0.8],
	["teress_lantern_k01", SMITH + Vector2(4, 4), 0.0, 0.8],
	["teress_rock_k03", MINE + Vector2(9, 4), 15.0, 1.4],
	["teress_rock_k03", MINE + Vector2(12, 9), -18.0, 1.1],
	["teress_rock_k03", HUNT + Vector2(13, -10), 25.0, 1.5],
	["teress_rock_k03", HUNT + Vector2(18, -7), -35.0, 1.2],
	["teress_rock_k03", HUNT + Vector2(21, 0), 60.0, 1.45],
]
const RIFT_ROCKS := [
	[Vector2(207, 229), 18.0, 1.40], [Vector2(211, 227), -34.0, 1.05],
	[Vector2(216, 225), 76.0, 0.67], [Vector2(225, 214), 35.0, 0.84],
	[Vector2(234, 213), -24.0, 1.24], [Vector2(240, 210), 66.0, 0.70],
	[Vector2(242, 182), 55.0, 1.58], [Vector2(246, 179), -34.0, 1.15],
	[Vector2(252, 178), 18.0, 0.86], [Vector2(270, 201), 72.0, 0.70],
	[Vector2(275, 204), -44.0, 1.24], [Vector2(280, 207), 38.0, 1.12],
]
const RIFT_TREES := [
	[Vector2(202, 203), 22.0, 14.0], [Vector2(210, 197), 95.0, 19.0],
	[Vector2(220, 190), 156.0, 14.5], [Vector2(232, 179), 41.0, 17.0],
	[Vector2(248, 169), 120.0, 21.5], [Vector2(258, 170), 190.0, 15.0],
	[Vector2(270, 175), 278.0, 19.0], [Vector2(276, 169), 306.0, 16.2],
	[Vector2(233, 231), 61.0, 16.0], [Vector2(250, 226), 169.0, 19.0],
	[Vector2(257, 217), 310.0, 15.5], [Vector2(286, 213), 235.0, 18.5],
]
var terrain_material := ShaderMaterial.new()
var terrain3d_preview := false
var rift_lighting := ""
var rift_art := false
var rift_scenery: RiftScenery
var rift_detail_mounts := 0
var rift_detail_releases := 0
var rift_walk_test := false
var terrain3d_floor_delta := 0.0
var terrain3d_delta_point := Vector3.ZERO
var ember_ground_material: ShaderMaterial
var road_mask_image: Image
var road_mask_bounds: Vector4
var raiderz_ground := false
var raiderz_visual := false
var reference_grass_material: ShaderMaterial
var ember_grass_material: ShaderMaterial
var meadow_noise := FastNoiseLite.new()
var ember_grass_mounts := 0
var ember_grass_releases := 0
var meadow_instances: MeadowInstances
var reference_grass_mounts := 0
var source_scenery: SourceScenery
var source_camp_mounts := 0
var forest: ForestSet
var camp_far: Node3D
var camp_mounts := 0
var camp_releases := 0
var traveler: Node3D
var boots: Array[MeshInstance3D] = []
var gait := 0.0
var atmosphere_environment: Environment
var chunks := {}
var player: CharacterBody3D
var camera: Camera3D
var hud: Label
var yaw := 0.6
var pitch := 0.42
var overview := false
var test_route: Array = []
var map_roads := false
var map_road_test := false
var map_road_paths: Array = []
var visible_sites := SITES
var route_index := 0
var test_frames := 0
var floorless := 0
var traveled := 0.0
var loaded := 0
var unloaded := 0
var visual_frames: Array[float] = []
var previous_render_usec := 0
var peak_chunks := 0
var shots := false
var labels: Array[Label3D] = []
var crossing_test := false
var forest_test := false
var camp_test := false
var camp_detour_test := false
var camp_detour_ready_deadline := 0
var visited_camp := 0
var visited_keep := 0
var north_crossings := 0
var extension_crossings := 0
var extension_loads := 0
var extension_unloads := 0
var collision_wait_steps := 0
var seam_max_height_step := 0.0
var seam_min_speed := INF
var west_min_speed := INF
var pending := NO_CHUNK
var keep_crossings := 0
var test_frame_limit := 24000
var west_crossings := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	map_roads = "--world-map-roads" in args and "--terrain3d-preview" in args
	map_road_test = map_roads and "--test-map-roads" in args
	if map_roads:
		map_road_paths = [
			[MAP_WEST_TRUNK, MAP_WEST_TRUNK_HEIGHTS], [MAP_WEST_LINK, MAP_WEST_LINK_HEIGHTS],
			[MAP_SOUTH_TRUNK, MAP_SOUTH_TRUNK_HEIGHTS], [MAP_SOUTH_LINK, MAP_SOUTH_LINK_HEIGHTS],
		]
		visible_sites = {"城门": GATE, "旧矿道": MINE, "裂谷猎场": HUNT, "哨塔捷径": TOWER,
			"城内工坊": SMITH, "西侧林谷接头": MAP_WEST_JUNCTION, "南向主路接头": MAP_SOUTH_JUNCTION}
	rift_art = "--rift-art" in args and "--terrain3d-preview" in args
	for argument: String in args:
		if argument.begins_with("--rift-lighting="):
			rift_lighting = argument.get_slice("=", 1)
	var bake_index := args.find("--bake-ember-collision")
	if bake_index >= 0:
		set_process(false)
		set_physics_process(false)
		var output := args[bake_index + 1] if bake_index + 1 < args.size() else ""
		get_tree().quit(0 if not output.is_empty() and bake_first_route_collision(output) else 1)
		return
	terrain_material.shader = FOREST_GROUND
	terrain_material.set_shader_parameter("forest_floor", preload("res://materials/forest_floor.jpg"))
	terrain_material.set_shader_parameter("forest_path", preload("res://materials/forest_path.jpg"))
	terrain_material.set_shader_parameter("floor_normal", preload("res://materials/forest_floor_normal.jpg"))
	terrain_material.set_shader_parameter("path_normal", preload("res://materials/forest_path_normal.jpg"))
	terrain_material.set_shader_parameter("shoulder_color", preload("res://materials/forest_path.jpg"))
	terrain_material.set_shader_parameter("shoulder_normal", preload("res://materials/forest_path_normal.jpg"))
	terrain_material.set_shader_parameter("rock_color", preload("res://materials/stone.jpg"))
	terrain_material.set_shader_parameter("rock_normal", preload("res://materials/stone_normal.jpg"))
	terrain_material.set_shader_parameter("camp_center", CAMP)
	prepare_road_mask()
	forest = ForestSet.new()
	if "--bake-river" in args:
		set_process(false)
		set_physics_process(false)
		bake_river()
		return
	raiderz_visual = "--raiderz-visual" in args
	terrain3d_preview = raiderz_visual and "--terrain3d-preview" in args
	if raiderz_visual or "--raiderz-ground" in args:
		raiderz_ground = load_raiderz_ground()
		if not raiderz_ground:
			get_tree().quit(1)
			return
		ember_ground_material = EmberGround.new().build(ProjectSettings.globalize_path(REFERENCE_DIR),
			road_mask_image, road_mask_bounds, SIZE, MINE, HUNT, SMITH)
		if ember_ground_material == null:
			get_tree().quit(1)
			return
		ember_ground_material.set_shader_parameter("rift_art", rift_art)
	if raiderz_visual:
		source_scenery = SourceScenery.new()
		var fill := terrain3d_preview and "--rift-fill" in args
		if not source_scenery.load_models(fill):
			get_tree().quit(1)
			return
		if fill:
			rift_scenery = RiftScenery.new()
			rift_scenery.prepare(self)
		var atlas := load_reference_texture("Teress_Plain_grass.png")
		if atlas == null:
			get_tree().quit(1)
			return
		reference_grass_material = ShaderMaterial.new()
		reference_grass_material.shader = REFERENCE_GRASS
		reference_grass_material.set_shader_parameter("grass_atlas", atlas)
		if "--without-ember-grass" not in args:
			ember_grass_material = reference_grass_material.duplicate() as ShaderMaterial
			# 草丛用较短视距淡出，减少边缘区块挂载时的突现。
			ember_grass_material.set_shader_parameter("fade_distance", Vector2(32.0, 47.0))
			if rift_art:
				meadow_instances = MeadowInstances.new()
				meadow_instances.prepare()
				meadow_noise.seed = 6181
				meadow_noise.frequency = 0.12
				ember_grass_material.set_shader_parameter("fade_distance", Vector2(42.0, 56.0))
				ember_grass_material.set_shader_parameter("meadow_color", ember_ground_material.get_shader_parameter("world_basemap"))
				ember_grass_material.set_shader_parameter("meadow_size", SIZE)
				ember_grass_material.set_shader_parameter("instanced_atlas", true)
	player = CharacterBody3D.new()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	camera = Camera3D.new()
	hud = Label.new()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	atmosphere_environment = environment.environment
	var sky := Sky.new()
	var atmosphere := ProceduralSkyMaterial.new()
	atmosphere.sky_top_color = Color("#557184")
	atmosphere.sky_horizon_color = Color("#c4c9bf")
	atmosphere.ground_bottom_color = Color("#555d56")
	atmosphere.ground_horizon_color = Color("#b7bbab")
	sky.sky_material = atmosphere
	environment.environment.sky = sky
	environment.environment.background_mode = Environment.BG_SKY
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#bcc9d0")
	environment.environment.ambient_light_energy = 0.57
	environment.environment.fog_enabled = true
	environment.environment.fog_light_color = Color("#a9b5b2")
	environment.environment.fog_density = 0.0055
	environment.environment.fog_aerial_perspective = 0.64
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-33, 125, 0)
	sun.light_color = Color("#ffe6c6")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 115.0
	if raiderz_visual:
		apply_raiderz_daytime(environment.environment, atmosphere, sun)
	if not rift_lighting.is_empty() and rift_lighting != "current":
		apply_rift_lighting(environment.environment, atmosphere, sun)
	add_child(sun)
	for z in range(8):
		for x in range(8):
			var id := Vector2i(x, z)
			var rift_cell := Rect2(Vector2(id) * CELL, Vector2.ONE * CELL).intersects(RIFT_DETAIL_BOUNDS)
			var divisions := 125 if terrain3d_preview and rift_cell else GROUND_DIVISIONS
			if map_roads:
				divisions = maxi(divisions, 63)
			var near := terrain_mesh(id, divisions)
			var far := MeshInstance3D.new()
			far.mesh = terrain_mesh(id, 5)
			far.material_override = ember_ground_material
			far.visible = not terrain3d_preview
			add_child(far)
			# 走面来自近景顶点，常驻碰撞保证骑乘和步行过线时都有地表。
			var ground := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = near.create_trimesh_shape()
			ground.add_child(shape)
			add_child(ground)
			chunks[id] = {"mesh": near, "far": far, "near": null}
			if rift_scenery != null and rift_scenery.placements.has(id):
				var distant_detail := Node3D.new()
				rift_scenery.mount(distant_detail, id, true, forest)
				add_child(distant_detail)
				chunks[id].rift_far = distant_detail
	for id: Vector2i in streamed_cells():
		var far := MeshInstance3D.new()
		far.mesh = terrain_mesh(id, 5)
		add_child(far)
		if is_wooded(id):
			if raiderz_visual:
				place_source_trees(far, id, true)
			else:
				forest.populate(far, forest.pine_transforms(id, CELL, self), false)
		chunks[id] = {"far": far, "near": null, "ready_frame": 0}
	camp_far = Node3D.new()
	add_child(camp_far)
	if not map_roads:
		var distant_cabin := on_ground(CAMP + Vector2(-12, -5))
		if raiderz_visual:
			place_source_prop(camp_far, "teress_house_09", CAMP + Vector2(-14, -5), 25.0, 0.73, true)
			build_west_backdrop()
		else:
			forest.plank(camp_far, distant_cabin + Vector3.UP * 1.1, Vector3(6.4, 3.1, 5.7), ForestSet.TIMBER)
			var distant_roof := forest.plank(camp_far, distant_cabin + Vector3.UP * 3.1,
				Vector3(8.3, 1.2, 6.7), ForestSet.ROOF)
			distant_roof.rotation_degrees.y = -25.0
	build_landmarks()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.35
	var body := CollisionShape3D.new()
	body.shape = capsule
	body.position.y = 0.9
	player.add_child(body)
	player.floor_snap_length = 0.5
	player.floor_constant_speed = true
	add_child(player)
	player.position = on_ground(GATE) + Vector3.UP * 0.08
	build_traveler()
	add_child(camera)
	camera.current = true
	camera.far = 900.0
	if terrain3d_preview and not TerrainPreview.new().mount(self):
		get_tree().quit(1)
		return
	if "--rift-entry" in args:
		player.position = on_ground(MINE) + Vector3.UP * 0.08
		yaw = -1.0
	var overlay := CanvasLayer.new()
	add_child(overlay)
	hud.position = Vector2(22, 20)
	hud.add_theme_font_override("font", SystemFont.new())
	var font := hud.get_theme_font("font") as SystemFont
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Segoe UI"])
	hud.add_theme_font_size_override("font_size", 19)
	hud.add_theme_color_override("font_outline_color", Color("222426"))
	hud.add_theme_constant_override("outline_size", 8)
	overlay.add_child(hud)
	if "--test-route" in args:
		player.position = on_ground(GATE) + Vector3.UP * 0.08
		test_route = ROUTE.slice(1)
		var reverse := ROUTE.duplicate()
		reverse.reverse()
		test_route.append_array(reverse.slice(1))
	if map_road_test:
		player.position = on_ground(GATE) + Vector3.UP * 0.08
		test_route = [Vector2(70, 280), Vector2(1, 286), Vector2(70, 280), GATE]
		test_route.append_array(ROUTE.slice(1, ROUTE.find(TOWER) + 1))
		test_route.append_array([Vector2(350, 280), MAP_SOUTH_JUNCTION, Vector2(470, 390),
			Vector2(499, 433.5), Vector2(470, 390), MAP_SOUTH_JUNCTION, Vector2(350, 280), TOWER])
		test_route.append_array(ROUTE.slice(ROUTE.find(TOWER) + 1))
	if "--test-rift-walk" in args:
		rift_walk_test = true
		player.position = on_ground(MINE) + Vector3.UP * 0.08
		test_route = ROUTE.slice(ROUTE.find(MINE) + 1, ROUTE.find(HUNT) + 1)
		var reverse := test_route.slice(0, -1)
		reverse.reverse()
		test_route.append_array(reverse)
		test_route.append(MINE)
	if "--test-crossing" in args:
		crossing_test = true
		player.position = on_ground(TOWER) + Vector3.UP * 0.08
		var through := RIVER_ROAD.filter(func(point: Vector2) -> bool: return point != BORDER)
		var reverse := through.duplicate()
		reverse.reverse()
		test_route = through.slice(1)
		test_route.append_array(reverse.slice(1))
		test_route.append_array(through.slice(1, 4))
		test_route.append(CROSSING_TURN)
		for i in range(3, -1, -1):
			test_route.append(through[i])
		test_route.append_array(ROUTE.slice(ROUTE.find(TOWER) + 1))
		var west_return := WEST_ROAD.duplicate()
		west_return.reverse()
		test_route.append_array(WEST_ROAD.slice(1))
		test_route.append_array(west_return.slice(1))
	if "--test-west-loop" in args:
		forest_test = true
		crossing_test = true
		test_frame_limit = 52000
		var loop := [GATE]
		loop.append_array(WEST_ROAD.slice(1))
		loop.append_array(FOREST_ROAD.slice(1))
		var river_return := RIVER_ROAD.filter(func(point: Vector2) -> bool: return point != BORDER)
		river_return.reverse()
		loop.append_array(river_return.slice(1))
		loop.append_array(ROUTE.slice(ROUTE.find(TOWER) + 1))
		test_route = loop.slice(1)
		loop.reverse()
		test_route.append_array(loop.slice(1))
	if "--test-forest-camp" in args:
		camp_test = true
		crossing_test = true
		var loop := WEST_ROAD.filter(func(point: Vector2) -> bool: return point.x != 0.0)
		loop.append_array(FOREST_ROAD.slice(1, 4))
		test_route = loop.slice(1)
		loop.reverse()
		test_route.append_array(loop.slice(1))
	if raiderz_visual and "--test-camp-detour" in args:
		camp_detour_test = true
		camp_detour_ready_deadline = Engine.get_physics_frames() + 180
		player.position = on_ground(CAMP) + Vector3.UP * 0.08
		test_route = [
			Vector2(-135.8, 221.7), Vector2(-137.0, 224.0), Vector2(-136.5, 226.0),
			Vector2(-141.0, 231.9), Vector2(-146.5, 232.0), Vector2(-148.7, 232.0),
			Vector2(-148.7, 228.8), Vector2(-148.7, 224.0), Vector2(-150.0, 222.3),
			Vector2(-155.5, 220.0), Vector2(-157.0, 207.0), Vector2(-155.4, 198.8),
			Vector2(-155.5, 195.0), Vector2(-157.1, 193.6), Vector2(-160.4, 194.2),
			Vector2(-160.7, 198.5), Vector2(-158.4, 201.0), Vector2(-157.0, 207.0),
			Vector2(-155.5, 220.0), Vector2(-150.0, 222.3), Vector2(-148.7, 224.0),
			Vector2(-148.7, 232.0), Vector2(-141.0, 232.0), Vector2(-135.8, 226.3), CAMP,
		]
	if "--forest-entry" in args and test_route.is_empty():
		player.position = on_ground(Vector2(12, 325)) + Vector3.UP * 0.08
		traveler.rotation.y = PI * 0.5
		yaw = PI * 0.5
	if raiderz_visual and "--test-camp-props" in args:
		verify_camp_props.call_deferred()
	if "--forest-shot" in args:
		shots = true
		capture_forest.call_deferred()
	elif "--keep-shots" in args:
		shots = true
		capture_gateways.call_deferred()
	elif "--river-shots" in args:
		shots = true
		capture_river.call_deferred()
	elif raiderz_visual and "--ember-landmark-shots" in args:
		shots = true
		capture_ember_landmarks.call_deferred()
	elif raiderz_visual and "--rift-shots" in args:
		shots = true
		capture_rift_comparison.call_deferred()
	elif terrain3d_preview and "--map-alignment-shot" in args:
		shots = true
		capture_map_alignment.call_deferred()
	elif "--screenshots" in args:
		shots = true
		capture_views.call_deferred()


func road_sample(point: Vector2) -> Vector2:
	var main := nearest_road(point, ROUTE, HEIGHTS)
	if map_roads:
		var closest := main
		for path: Array in map_road_paths:
			var sample := nearest_road(point, path[0], path[1])
			# 两条路相邻或交叉时平滑合坡，避免最近路切换造成高程跳变。
			var blend := smoothstep(-6.0, 6.0, closest.x - sample.x)
			closest = Vector2(minf(closest.x, sample.x), lerpf(closest.y, sample.y, blend))
		return closest
	var river := nearest_road(point, RIVER_ROAD, RIVER_HEIGHTS)
	var west := nearest_road(point, WEST_ROAD, WEST_HEIGHTS)
	var closest := river if river.x < main.x else main
	if west.x < closest.x:
		closest = west
	var forest := nearest_road(point, FOREST_ROAD, FOREST_HEIGHTS)
	return forest if forest.x < closest.x else closest


func prepare_road_mask() -> void:
	# 路宽以米定义，近远景共享同一张纹理，远景无需加密地形三角形。
	var origin := WORLD_BOUNDS.position.floor() - Vector2.ONE
	var extent := Vector2i((WORLD_BOUNDS.end.ceil() - origin) + Vector2.ONE)
	road_mask_image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_L8)
	var roads := [ROUTE, RIVER_ROAD, WEST_ROAD, FOREST_ROAD]
	if map_roads:
		roads = [ROUTE]
		for path: Array in map_road_paths:
			roads.append(path[0])
	for route: Array in roads:
		for index in range(route.size() - 1):
			var start: Vector2 = route[index]
			var end: Vector2 = route[index + 1]
			var first := Vector2i((start.min(end) - origin - Vector2(8, 8)).floor())
			var last := Vector2i((start.max(end) - origin + Vector2(8, 8)).ceil())
			for z in range(maxi(0, first.y), mini(extent.y, last.y)):
				for x in range(maxi(0, first.x), mini(extent.x, last.x)):
					var point := origin + Vector2(x + 0.5, z + 0.5)
					var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
					var weight := 1.0 - smoothstep(2.0, 5.4, distance)
					if rift_art and RIFT_DETAIL_BOUNDS.has_point(point):
						var amount := rift_relief(point, Vector2(243, 204), Vector2(56, 42), 1.0)
						var width := amount * (sin(point.x * 0.18 + point.y * 0.14) * 0.82 + sin(point.x * 0.31) * 0.36)
						weight = 1.0 - smoothstep(1.65 + width * 0.5, 5.4 + width, distance)
					if weight > road_mask_image.get_pixel(x, z).r:
						road_mask_image.set_pixel(x, z, Color(weight, weight, weight))
	road_mask_bounds = Vector4(origin.x, origin.y, extent.x, extent.y)
	terrain_material.set_shader_parameter("road_mask", ImageTexture.create_from_image(road_mask_image))
	terrain_material.set_shader_parameter("road_mask_bounds", road_mask_bounds)


func add_ember_grass(parent: Node3D, id: Vector2i) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 86713 + id.x * 97 + id.y * 769
	var origin := Vector2(id) * CELL
	var clumps: Array[Transform3D] = []
	if meadow_instances != null:
		var meadow := Node3D.new()
		meadow.name = "ReferenceGrass"
		parent.add_child(meadow)
		meadow_instances.enqueue(meadow, id)
		ember_grass_mounts += 1
		return
	var rift := terrain3d_preview and Rect2(origin, Vector2.ONE * CELL).intersects(RIFT_DETAIL_BOUNDS)
	for sample in range(1250 if rift else 260):
		var point := origin + Vector2(random.randf(), random.randf()) * CELL
		var road := road_sample(point)
		if road.x < (3.5 if rift else 5.0) or road.x > 35.0:
			continue
		if point.distance_to(GATE) < 23.0 or point.distance_to(SMITH) < 12.0:
			continue
		if point.distance_to(SMITH + Vector2(0, 14)) < 10.0 or point.distance_to(TOWER) < 8.0:
			continue
		if point.distance_to(MINE) < 5.0 or point.distance_to(HUNT) < 4.0:
			continue
		var density := 0.48 + 0.22 * sin(point.dot(Vector2(0.31, 0.17)))
		if rift:
			density *= 1.25 * smoothstep(-0.30, 0.60, sin(point.x * 0.49) * cos(point.y * 0.34))
		if random.randf() > density:
			continue
		var height := terrain_height(point, road)
		var size := random.randf_range(0.65, 1.27)
		var turn := Basis(Vector3.UP, random.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
		clumps.append(Transform3D(turn, Vector3(point.x, height - 0.10, point.y)))
	mount_ember_grass(parent, clumps)


func meadow_excluded(point: Vector2) -> bool:
	return point.distance_to(GATE) < 22.0 or point.distance_to(SMITH) < 16.0 \
		or point.distance_to(SMITH + Vector2(0, 14)) < 13.0 or point.distance_to(TOWER) < 8.0 \
		or point.distance_to(MINE) < 4.0 or point.distance_to(HUNT) < 5.0


func mount_ember_grass(parent: Node3D, clumps: Array[Transform3D]) -> void:
	if clumps.is_empty():
		return
	var grass := forest.make_reference_grass(parent, clumps)
	grass.material_override = ember_grass_material
	grass.show()
	ember_grass_mounts += 1


func nearest_road(point: Vector2, path: Array, heights: Array) -> Vector2:
	var best := INF
	var elevation := 0.0
	for i in range(path.size() - 1):
		var start: Vector2 = path[i]
		var segment: Vector2 = path[i + 1] - start
		var blend := clampf((point - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
		var distance := point.distance_squared_to(start + blend * segment)
		if distance < best:
			best = distance
			elevation = lerpf(heights[i], heights[i + 1], blend)
	return Vector2(sqrt(best), elevation)


func on_ground(point: Vector2) -> Vector3:
	var road := road_sample(point)
	return Vector3(point.x, terrain_height(point, road), point.y)


func base_terrain_height(point: Vector2, road: Vector2) -> float:
	var low := 19.0 - 19.0 * exp(-point.distance_squared_to(HUNT) / 12600.0)
	var ridge := 34.0 * exp(-point.distance_squared_to(Vector2(412, 316)) / 7800.0)
	var variation := 3.5 * sin(point.x * 0.032) * cos(point.y * 0.027)
	return lerpf(road.y, low + ridge + variation, smoothstep(9.0, 41.0, road.x))


func terrain_height(point: Vector2, road: Vector2) -> float:
	var height := base_terrain_height(point, road)
	if rift_art:
		var blend := rift_relief(point, Vector2(251, 207), Vector2(67, 52), 1.0) * smoothstep(6.0, 13.0, road.x)
		if blend > 0.0:
			# 路心沿用原高程，路肩与坡面采邻域平均，削弱道路段之间的锐边。
			var nearby := height * 2.0
			for offset: Vector2 in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
				nearby += base_terrain_height(point + offset, road_sample(point + offset))
			height = lerpf(height, nearby / 6.0, blend)
	if terrain3d_preview and RIFT_DETAIL_BOUNDS.has_point(point):
		var wall := rift_relief(point, Vector2(216, 225), Vector2(32, 14), 2.8)
		wall += rift_relief(point, Vector2(245, 177), Vector2(25, 13), 2.2)
		wall += rift_relief(point, Vector2(277, 204), Vector2(21, 12), 2.4)
		var drain := (smoothstep(3.8, 5.8, road.x) - smoothstep(6.2, 8.9, road.x)) * 0.29
		var envelope := rift_relief(point, Vector2(242, 209), Vector2(57, 44), 1.0)
		var shoulder := smoothstep(5.5, 13.0, road.x) if rift_art else smoothstep(4.0, 9.0, road.x)
		height += wall * shoulder - drain * envelope * (0.55 if rift_art else 1.0)
	return height


func rift_relief(point: Vector2, center: Vector2, axes: Vector2, height: float) -> float:
	return height * (1.0 - smoothstep(0.14, 1.0, ((point - center) / axes).length()))


func terrain_mesh(id: Vector2i, divisions: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var triangles := PackedInt32Array()
	var origin := Vector2(id) * CELL
	for z in range(divisions + 1):
		for x in range(divisions + 1):
			var p := origin + Vector2(x, z) * (CELL / divisions)
			var road := road_sample(p)
			var h := terrain_height(p, road)
			points.append(Vector3(p.x, h, p.y))
			var x1 := p + Vector2.RIGHT
			var z1 := p + Vector2.DOWN
			normals.append(Vector3(h - terrain_height(x1, road_sample(x1)), 1.0,
				h - terrain_height(z1, road_sample(z1))).normalized())
			var road_mask := 1.0 - smoothstep(2.0, 5.4, road.x)
			colors.append(Color(1.0, 1.0, 1.0, road_mask))
			if x < divisions and z < divisions:
				var a := z * (divisions + 1) + x
				var b := a + divisions + 1
				triangles.append_array([a, a + 1, b, b, a + 1, b + 1])
	if divisions == 5:
		# 粗地形沿边下延，遮住与精网格相邻时的视觉缝。碰撞只使用精网格。
		var stride := divisions + 1
		for edge in [[0, 1], [divisions, stride], [divisions * stride + divisions, -1], [divisions * stride, -stride]]:
			for step in range(divisions):
				var a: int = edge[0] + step * edge[1]
				var b: int = a + edge[1]
				var skirt := points.size()
				points.append_array([points[a] - Vector3.UP * 4.0, points[b] - Vector3.UP * 4.0])
				colors.append_array([colors[a], colors[b]])
				normals.append_array([normals[a], normals[b]])
				triangles.append_array([a, skirt, b, b, skirt, skirt + 1, b, skirt, a, skirt + 1, skirt, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = triangles
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, terrain_material)
	return result


func bake_first_route_collision(output: String) -> bool:
	source_scenery = SourceScenery.new()
	if not source_scenery.load_models():
		return false
	var root := Node3D.new()
	root.name = "EmberFirstRouteCollision"
	var low := INF
	var high := -INF
	var count := int(SIZE / CELL)
	for z in range(count):
		for x in range(count):
			var mesh := terrain_mesh(Vector2i(x, z), GROUND_DIVISIONS)
			var bounds := mesh.get_aabb()
			low = minf(low, bounds.position.y)
			high = maxf(high, bounds.end.y)
			var ground := StaticBody3D.new()
			ground.name = "Ground_%d_%d" % [x, z]
			var collider := CollisionShape3D.new()
			collider.shape = mesh.create_trimesh_shape()
			ground.add_child(collider)
			add_baked_body(root, ground)
	for landmark: Array in SOURCE_LANDMARKS:
		var kind: String = landmark[0]
		if not source_scenery.collisions.has(kind):
			push_error("烬石首段缺地标碰撞：" + kind)
			root.free()
			return false
		var solid := source_scenery.make_collision(kind)
		solid.transform = source_prop_transform(landmark[1], landmark[2], landmark[3])
		solid.name = "Prop_%s" % kind
		add_baked_body(root, solid)
	var sites := {}
	for key: String in FIRST_ROUTE_SITES:
		sites[key] = on_ground(FIRST_ROUTE_SITES[key])
	root.set_meta("sites", sites)
	root.set_meta("route", PackedVector2Array(ROUTE))
	root.set_meta("ground_ray_bounds", Vector2(low - 2.0, high + 2.0))
	var scene := PackedScene.new()
	var result := scene.pack(root)
	root.free()
	if result != OK or ResourceSaver.save(scene, output) != OK:
		push_error("无法保存烬石首段双端碰撞：" + output)
		return false
	print("EMBER COLLISION BAKE PASS chunks=", count * count, " props=", SOURCE_LANDMARKS.size())
	return true


func add_baked_body(root: Node3D, body: StaticBody3D) -> void:
	root.add_child(body, true)
	body.owner = root
	body.get_child(0).owner = root


func river_path(id: Vector2i) -> String:
	return "%s/cell_%d_%d.scn" % [CACHE, id.x, id.y]


func streamed_cells() -> Array[Vector2i]:
	var ids: Array[Vector2i] = []
	if map_roads:
		return ids
	for area: Rect2i in STREAM_AREAS:
		for z in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				ids.append(Vector2i(x, z))
	return ids


func apply_raiderz_daytime(environment: Environment, atmosphere: ProceduralSkyMaterial, sun: DirectionalLight3D) -> void:
	# 泰雷斯默认晴天白昼。天空用 Godot 近似，颜色和雾距来自源配置。
	atmosphere.sky_top_color = Color(0.564706, 0.803922, 0.882353)
	atmosphere.sky_horizon_color = Color(0.858824, 0.921569, 0.921569)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color(0.066667, 0.066667, 0.058824)
	environment.ambient_light_sky_contribution = 0.74
	environment.ambient_light_energy = 0.68
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(0.325490, 0.486275, 0.537255)
	environment.fog_depth_begin = 115.89
	environment.fog_depth_end = 455.14
	environment.fog_density = 0.91
	environment.fog_aerial_perspective = 0.0
	environment.fog_sky_affect = 0.12
	sun.light_color = Color(0.874510, 0.807843, 0.694118)
	sun.light_energy = 1.15


func load_reference_texture(filename: String, normalize := false) -> ImageTexture:
	var path := ProjectSettings.globalize_path(REFERENCE_DIR.path_join(filename))
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		push_error("缺少本机奇兵对照贴图：" + path)
		return null
	image.generate_mipmaps(normalize)
	return ImageTexture.create_from_image(image)


func apply_rift_lighting(environment: Environment, atmosphere: ProceduralSkyMaterial, sun: DirectionalLight3D) -> void:
	# 隔离对照仅改光照。地形、材质贴图和植物摆放使用同一配置。
	atmosphere.sky_top_color = Color("789cb4")
	atmosphere.sky_horizon_color = Color("c1c9c6")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a8b8c5")
	environment.ambient_light_energy = 0.45
	environment.fog_light_color = Color("819496")
	sun.rotation_degrees = Vector3(-37.0, 68.0, 0.0)
	sun.light_color = Color("ffead1")
	sun.light_energy = 1.04
	if rift_lighting == "forward-ao":
		environment.ssao_enabled = true
		environment.ssao_radius = 1.8
		environment.ssao_intensity = 1.5
		environment.ssao_power = 1.35


func load_raiderz_ground() -> bool:
	# 区块缓存继续烘焙自有材质，原资源只从外部目录读取。
	var layers := {
		"forest_floor": "teress_ground_k11",
		"forest_path": "teress_ground_f06",
		"path_normal": "teress_ground_f06_nm",
		"shoulder_color": "teress_ground_f04",
		"shoulder_normal": "teress_ground_f04_nm",
		"rock_color": "teress_stone_g01",
		"rock_normal": "teress_stone_g01_nm",
	}
	for slot in layers:
		var texture := load_reference_texture(layers[slot] + ".png", slot.ends_with("normal"))
		if texture == null:
			return false
		terrain_material.set_shader_parameter(slot, texture)
	var flat_normal := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	flat_normal.fill(Color(0.5, 0.5, 1.0))
	terrain_material.set_shader_parameter("floor_normal", ImageTexture.create_from_image(flat_normal))
	terrain_material.set_shader_parameter("raiderz_preview", true)
	return true


func is_wooded(id: Vector2i) -> bool:
	return id.x < 0 and id.y >= 2


func west_backdrop_height(point: Vector2) -> float:
	var depth := maxf(0.0, -CELL * 3.0 - point.x)
	var foothills := 18.0 + 29.0 * pow(sin(point.y * 0.013 + depth * 0.012), 2.0)
	var ridge := 29.0 * exp(-pow((depth - 210.0) / 110.0, 2.0))
	var blend := smoothstep(0.0, 92.0, depth)
	return lerpf(terrain_height(point, road_sample(point)), foothills + ridge, blend)


func build_west_backdrop() -> void:
	# 从现有区块西缘继续取同一高程。纯远景，独立于可行走区块和碰撞。
	var backdrop := MeshInstance3D.new()
	backdrop.name = "WestForestBackdrop"
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 30
	const COLUMNS := 48
	const STEP := CELL / 5.0
	for row in range(ROWS + 1):
		for column in range(COLUMNS + 1):
			var point := Vector2((-CELL * 3.0) - column * STEP, row * STEP)
			surface.set_color(Color(1, 1, 1, 0))
			surface.add_vertex(Vector3(point.x, west_backdrop_height(point), point.y))
			if row < ROWS and column < COLUMNS:
				var a := row * (COLUMNS + 1) + column
				var b := a + COLUMNS + 1
				surface.add_index(a)
				surface.add_index(b)
				surface.add_index(a + 1)
				surface.add_index(b)
				surface.add_index(b + 1)
				surface.add_index(a + 1)
	surface.generate_normals()
	surface.set_material(terrain_material)
	backdrop.mesh = surface.commit()
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)
	var placement := RandomNumberGenerator.new()
	placement.seed = 30113
	for row in range(3, 26):
		for column in range(4):
			var point := Vector2(-208.0 - column * 38.0 + placement.randf_range(-13.0, 13.0),
				row * STEP + placement.randf_range(-5.0, 5.0))
			var factor := placement.randf_range(11.0, 22.0)
			var orientation := Basis(Vector3.UP, placement.randf() * TAU).scaled(Vector3.ONE * factor)
			var position := Vector3(point.x, west_backdrop_height(point), point.y)
			source_scenery.place(backdrop, "rengot_douglasfir", Transform3D(orientation, position), true)


func bake_river() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE)) != OK:
		get_tree().quit(1)
		return
	for id in streamed_cells():
		var node := StaticBody3D.new()
		var mesh_view := MeshInstance3D.new()
		mesh_view.name = "Ground"
		mesh_view.mesh = terrain_mesh(id, 25)
		node.add_child(mesh_view)
		mesh_view.owner = node
		var collision := CollisionShape3D.new()
		collision.shape = mesh_view.mesh.create_trimesh_shape()
		node.add_child(collision)
		if is_wooded(id):
			var tree_group := Node3D.new()
			tree_group.name = "AuthoredTrees"
			node.add_child(tree_group)
			forest.populate(tree_group, forest.pine_transforms(id, CELL, self), true)
			forest.dress_floor(node, id, CELL, self)
			var rock_group := Node3D.new()
			rock_group.name = "AuthoredRocks"
			node.add_child(rock_group)
			build_forest_rocks(rock_group, id)
		if id == CAMP_CELL:
			var camp_group := Node3D.new()
			camp_group.name = "AuthoredCamp"
			node.add_child(camp_group)
			build_camp(camp_group)
		# 精地形、摆件与碰撞一起保存和回收。
		for child in node.find_children("*", "Node", true, false):
			if child.owner == null:
				child.owner = node
		var pack := PackedScene.new()
		var status := pack.pack(node)
		if status == OK:
			status = ResourceSaver.save(pack, river_path(id), ResourceSaver.FLAG_COMPRESS)
		node.free()
		if status != OK:
			push_error("扩建区块写入失败：" + river_path(id))
			get_tree().quit(1)
			return
	print("EMBER RIVER BAKE PASS: ", streamed_cells().size())
	get_tree().quit()


func river_distance(point: Vector2, id: Vector2i) -> float:
	var corner := Vector2(id) * CELL
	var nearest := Vector2(clampf(point.x, corner.x, corner.x + CELL),
		clampf(point.y, corner.y, corner.y + CELL))
	return point.distance_to(nearest)


func stream_river(point: Vector2) -> void:
	if pending != NO_CHUNK:
		var path := river_path(pending)
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var entry: Dictionary = chunks[pending]
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			entry.failed = true
			push_error("河岸区块读取失败：" + path)
		else:
			var pack := ResourceLoader.load_threaded_get(path) as PackedScene
			if river_distance(point, pending) <= PRELOAD_DISTANCE:
				var node := pack.instantiate()
				if raiderz_ground:
					var ground := node.get_node("Ground") as MeshInstance3D
					ground.material_override = terrain_material
				if raiderz_visual:
					if is_wooded(pending):
						node.get_node("AuthoredTrees").free()
						place_source_trees(node, pending, false)
						node.get_node("AuthoredRocks").free()
						build_forest_rocks(node, pending)
					if pending == CAMP_CELL:
						node.get_node("AuthoredCamp").free()
						build_source_camp(node)
						source_camp_mounts += 1
					var grass_cards := node.get_node_or_null("ReferenceGrass") as MeshInstance3D
					if grass_cards != null:
						node.get_node("AuthoredGrass").hide()
						grass_cards.material_override = reference_grass_material
						grass_cards.show()
						reference_grass_mounts += 1
				if pending == CAMP_CELL:
					camp_far.hide()
					camp_mounts += 1
				add_child(node)
				entry.near = node
				entry.ready_frame = Engine.get_physics_frames() + 2
				entry.far.hide()
				extension_loads += 1
		pending = NO_CHUNK
		return
	var target := NO_CHUNK
	var nearest := PRELOAD_DISTANCE
	for id: Vector2i in chunks:
		if not chunks[id].has("ready_frame"):
			continue
		var entry: Dictionary = chunks[id]
		var distance := river_distance(point, id)
		if entry.near != null:
			if distance > RELEASE_DISTANCE:
				entry.near.queue_free()
				entry.near = null
				entry.far.show()
				if id == CAMP_CELL:
					camp_far.show()
					camp_releases += 1
				extension_unloads += 1
		elif distance < nearest and not entry.get("failed", false):
			target = id
			nearest = distance
	if target != NO_CHUNK:
		var path := river_path(target)
		if ResourceLoader.load_threaded_request(path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) == OK:
			pending = target
		else:
			chunks[target].failed = true
			push_error("请用烬石边城启动器先烘焙河岸区块：" + path)


func box(parent: Node3D, point: Vector3, dimensions: Vector3, tint: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	mesh.material = material
	var prop := MeshInstance3D.new()
	prop.mesh = mesh
	prop.position = point
	parent.add_child(prop)
	if parent == self:
		var obstacle := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var volume := BoxShape3D.new()
		volume.size = dimensions
		collision.shape = volume
		obstacle.add_child(collision)
		prop.add_child(obstacle)


func build_landmarks() -> void:
	for name: String in visible_sites:
		var label := Label3D.new()
		label.text = name
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 32
		label.pixel_size = 0.026
		label.position = on_ground(visible_sites[name]) + Vector3.UP * 6.0
		add_child(label)
		labels.append(label)
	var stone := Color("5e5c55")
	if not raiderz_visual:
		var gate := on_ground(GATE)
		for side in [-1, 1]:
			box(self, gate + Vector3(5.0 * side, 3.5, 0), Vector3(3, 8, 4), stone)
			box(self, gate + Vector3(14.0 * side, 2.2, 1), Vector3(14, 5, 2), stone)
		box(self, gate + Vector3.UP * 7.2, Vector3(12, 2.4, 3), stone)
		box(self, on_ground(SMITH + Vector2(0, 12)) + Vector3.UP * 2.6, Vector3(13, 6, 8), stone)
		box(self, on_ground(TOWER + Vector2(9, 13)) + Vector3.UP * 6.5, Vector3(8, 14, 8), stone)
		for i in range(3):
			box(self, on_ground(MINE + Vector2(11, i * 5)) + Vector3.UP, Vector3(2, 2, 2), Color("af7043"))
		for i in range(5):
			box(self, on_ground(HUNT + Vector2(16.0 + i * 3.0, -14.0 + i % 3 * 7.0)) + Vector3.UP * 1.5,
				Vector3(4, 4.0 + i, 5), stone)
	if map_roads:
		return
	for z in [BRIDGE.y - 8.0, BRIDGE.y + 8.0]:
		box(self, on_ground(Vector2(BRIDGE.x + 4.0, z)) + Vector3.UP * 4, Vector3(7, 12, 5), stone)
	for side: float in [-1.0, 1.0]:
		box(self, on_ground(KEEP_GATE + Vector2(0, 8 * side)) + Vector3.UP * 4.0, Vector3(7, 11, 6), stone)
		box(self, on_ground(KEEP_GATE + Vector2(0, 22 * side)) + Vector3.UP * 2.5, Vector3(4, 6, 23), stone)
		# 北侧两段墙分列山路两旁，南侧保留整段广场墙。
		box(self, on_ground(KEEP + Vector2(10 * side, -14)) + Vector3.UP * 3.0, Vector3(8, 7, 9), stone)
		box(self, on_ground(WEST_EXIT + Vector2(0, 7 * side)) + Vector3.UP * 2.0, Vector3(3, 5, 3), Color("545d47"))
	box(self, on_ground(KEEP + Vector2(0, 14)) + Vector3.UP * 3.0, Vector3(22, 7, 9), stone)
	box(self, on_ground(KEEP_GATE) + Vector3.UP * 8.0, Vector3(5, 2, 13), stone)


func place_source_prop(parent: Node3D, kind: String, point: Vector2, degrees: float, factor: float, distant := false) -> void:
	source_scenery.place(parent, kind, source_prop_transform(point, degrees, factor), distant)


func source_prop_transform(point: Vector2, degrees: float, factor: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)).scaled(Vector3.ONE * factor), on_ground(point))


func place_source_trees(parent: Node3D, id: Vector2i, distant: bool) -> void:
	var trees := forest.pine_transforms(id, CELL, self)
	for index in range(trees.size()):
		if distant and index % 3 == 1:
			continue
		var tree := trees[index]
		var kind: String = SourceScenery.TREES[index % SourceScenery.TREES.size()]
		tree.basis = tree.basis.scaled(Vector3.ONE * (17.0 if kind == "rengot_douglasfir" else 24.0))
		tree.origin.y += 0.32
		source_scenery.place(parent, kind, tree, distant)
		if not distant:
			forest.add_collider(parent, tree.origin + Vector3.UP * 1.3, Vector3(0.47, 3.0, 0.47))


func build_source_camp(parent: Node3D) -> void:
	place_source_prop(parent, "teress_house_09", CAMP + Vector2(-14, -5), 25.0, 0.73)
	place_source_prop(parent, "teress_house_09", CAMP + Vector2(13, -9), -24.0, 0.54)
	for offset: Vector2 in [Vector2(-9, 8), Vector2(-11.5, 7), Vector2(9, 5)]:
		place_source_prop(parent, "rengot_firewood_k01", CAMP + offset, 12.0, 1.22)
	for offset: Vector2 in [Vector2(-5, 11), Vector2(5, -3), Vector2(-5, -17)]:
		place_source_prop(parent, "teress_lantern_k01", CAMP + offset, 18.0, 0.68)
	for side: float in [-1.0, 1.0]:
		for offset: float in [-2.30, 0.0, 2.30]:
			place_source_prop(parent, SourceScenery.CAMP_FENCE, CAMP + Vector2(side * 14.5, 14.0 + offset), 90.0, 1.0)


func verify_camp_props() -> void:
	set_physics_process(false)
	player.position = on_ground(CAMP)
	for frame in range(180):
		await get_tree().physics_frame
		if chunks[CAMP_CELL].near != null and Engine.get_physics_frames() >= chunks[CAMP_CELL].ready_frame:
			break
	# physics_frame 在本步物理同步前发出，再等两步后查询。
	await get_tree().physics_frame
	await get_tree().physics_frame
	var wanted := {"teress_lantern_k01": 3, SourceScenery.CAMP_FENCE: 6, SourceScenery.ROCK: 3}
	var hits := {"teress_lantern_k01": 0, SourceScenery.CAMP_FENCE: 0, SourceScenery.ROCK: 0}
	var capsule_hits := {"teress_lantern_k01": 0, SourceScenery.CAMP_FENCE: 0, SourceScenery.ROCK: 0}
	var nearby: Array[StaticBody3D] = []
	var camp_chunk := chunks[CAMP_CELL].near as Node3D
	for entry in get_tree().get_nodes_in_group("source_prop_collision"):
		var body := entry as StaticBody3D
		var kind: String = body.get_meta("source_model")
		if camp_chunk == null or not camp_chunk.is_ancestor_of(body) or not wanted.has(kind):
			continue
		nearby.append(body)
		var hit := hit_prop_face(body)
		if hit.x:
			hits[kind] += 1
		if hit.y:
			capsule_hits[kind] += 1
	var far_ray := PhysicsRayQueryParameters3D.create(Vector3(-230, 100, 215), Vector3(-230, -10, 215))
	var backdrop_clear := get_world_3d().direct_space_state.intersect_ray(far_ray).is_empty()
	player.position = on_ground(GATE)
	for frame in range(180):
		await get_tree().physics_frame
		if chunks[CAMP_CELL].near == null and nearby.all(func(body): return not is_instance_valid(body)):
			break
	var released := nearby.all(func(body): return not is_instance_valid(body))
	var ok := hits == wanted and capsule_hits == wanted and backdrop_clear and released and camp_releases == 1
	print("EMBER CAMP PROPS ", "PASS" if ok else "FAIL", " hits=", hits, " capsule=", capsule_hits,
		" backdrop_clear=", backdrop_clear, " released=", released)
	get_tree().quit(0 if ok else 1)


func hit_prop_face(body: StaticBody3D) -> Vector2i:
	var collider := body.get_child(0) as CollisionShape3D
	var shape := collider.shape as ConcavePolygonShape3D
	var faces := shape.get_faces()
	var space := get_world_3d().direct_space_state
	var face_hit := 0
	for index in range(0, faces.size(), 3):
		var a := collider.global_transform * faces[index]
		var b := collider.global_transform * faces[index + 1]
		var c := collider.global_transform * faces[index + 2]
		var center := (a + b + c) / 3.0
		if center.y < on_ground(Vector2(center.x, center.z)).y + 0.16:
			continue
		var normal := (b - a).cross(c - a).normalized()
		if absf(normal.y) > 0.78:
			continue
		var ray := PhysicsRayQueryParameters3D.create(center + normal * 0.20, center - normal * 0.08)
		if space.intersect_ray(ray).get("collider") != body:
			continue
		face_hit = 1
		var horizontal := Vector3(normal.x, 0.0, normal.z).normalized()
		for side: float in [-1.0, 1.0]:
			var start := center + horizontal * 0.66 * side
			start.y = on_ground(Vector2(start.x, start.z)).y + 0.10
			var collision := KinematicCollision3D.new()
			if player.test_move(Transform3D(Basis.IDENTITY, start), -horizontal * 0.60 * side, collision) \
				and collision.get_collider() == body:
				return Vector2i(1, 1)
	return Vector2i(face_hit, 0)


func build_camp(parent: Node3D) -> void:
	forest.cabin(parent, on_ground(CAMP + Vector2(-12, -5)), deg_to_rad(25.0), 7.2)
	forest.cabin(parent, on_ground(CAMP + Vector2(11, -9)), deg_to_rad(-63.0), 5.15)
	forest.log_stack(parent, on_ground(CAMP + Vector2(-9, 8)), deg_to_rad(-15.0), 1.0)
	forest.log_stack(parent, on_ground(CAMP + Vector2(-12, 8)), deg_to_rad(-15.0), 0.94)
	forest.log_stack(parent, on_ground(CAMP + Vector2(9, 5)), deg_to_rad(34.0), 0.92)
	dress_camp_ground(parent)
	for offset: Vector2 in [Vector2(-5, 11), Vector2(5, -3), Vector2(-5, -17)]:
		forest.lantern(parent, on_ground(CAMP + offset))
	forest.workbench(parent, on_ground(CAMP + Vector2(9, 0)))
	for side: float in [-1.0, 1.0]:
		for index in range(4):
			var point := on_ground(CAMP + Vector2(side * 13.5, 9.0 + index * 2.15))
			forest.cylinder(parent, point + Vector3.UP * 0.75, 0.13, 1.6, ForestSet.TIMBER)
			if index < 3:
				for height: float in [0.48, 1.05]:
					forest.plank(parent, point + Vector3(0, height, 1.08), Vector3(0.13, 0.13, 2.3), ForestSet.BOARDS)


func dress_camp_ground(parent: Node3D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 31130
	var chips: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	for center: Vector2 in [Vector2(-9, 8), Vector2(9, 5)]:
		for index in range(31):
			var offset := Vector2(random.randf_range(-2.2, 2.2), random.randf_range(-2.8, 2.6))
			var size := Vector3(random.randf_range(0.035, 0.17), random.randf_range(0.02, 0.05), 0.04)
			chips.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(size),
				on_ground(CAMP + center + offset) - Vector3.UP * 0.006))
	for center: Vector2 in [Vector2(-12, -2), Vector2(11, -6)]:
		for index in range(18):
			var offset := Vector2(random.randf_range(-4.0, 4.0), random.randf_range(-1.9, 2.2))
			var size := random.randf_range(0.065, 0.18)
			stones.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * 0.58, size)),
				on_ground(CAMP + center + offset) - Vector3.UP * 0.008))
	var wood_chip := BoxMesh.new()
	wood_chip.material = forest.material(Color("#ad8861"))
	forest.batch(parent, wood_chip, chips, Vector3.ZERO)
	forest.batch(parent, forest.rubble, stones, Vector3.ZERO)


func build_forest_rocks(parent: Node3D, id: Vector2i) -> void:
	var groups := {
		Vector2i(-3, 3): [Vector2(-158, 196), Vector2(-154, 201), Vector2(-162, 192)],
		Vector2i(-2, 3): [Vector2(-105, 222), Vector2(-100, 224), Vector2(-103, 227)],
		Vector2i(-2, 4): [Vector2(-82, 267), Vector2(-78, 270), Vector2(-84, 271), Vector2(-80, 275)],
		Vector2i(-2, 5): [Vector2(-104, 330), Vector2(-110, 327), Vector2(-106, 335)],
	}
	var locations: Array = groups.get(id, [])
	for index in range(locations.size()):
		if raiderz_visual:
			place_source_prop(parent, "teress_rock_k03", locations[index], index * 68.0, 0.9 if index == 0 else 0.43)
			continue
		var size := Vector3(2.65, 4.4, 2.4) if index == 0 else Vector3(1.6, 1.8, 1.55)
		forest.boulder(parent, on_ground(locations[index]), size, index * 1.48 + 0.22)


func build_traveler() -> void:
	traveler = Node3D.new()
	player.add_child(traveler)
	var leather := Color("#3e3229")
	var cloth := Color("#47483f")
	var cloak := Color("#6a4a36")
	var torso := CapsuleMesh.new()
	torso.radius = 0.25
	torso.height = 0.67
	forest.piece(traveler, torso, Vector3(0, 1.21, 0), cloth).scale.z = 0.68
	var hood := SphereMesh.new()
	hood.radius = 0.175
	hood.height = 0.42
	forest.piece(traveler, hood, Vector3(0, 1.64, -0.025), cloak)
	forest.plank(traveler, Vector3(0, 1.01, 0), Vector3(0.50, 0.105, 0.39), leather)
	var mantle := CylinderMesh.new()
	mantle.top_radius = 0.19
	mantle.bottom_radius = 0.35
	mantle.height = 0.88
	mantle.radial_segments = 15
	var caped_back := forest.piece(traveler, mantle, Vector3(0, 1.0, 0.14), cloak)
	caped_back.scale.z = 0.55
	caped_back.rotation.x = 0.17
	var bedroll := forest.cylinder(traveler, Vector3(0, 1.37, 0.31), 0.11, 0.46, Color("#807464"))
	bedroll.rotation.z = PI * 0.5
	for side: float in [-1.0, 1.0]:
		forest.cylinder(traveler, Vector3(0.28 * side, 1.14, 0), 0.095, 0.53, leather).rotation.z = side * 0.13
		boots.append(forest.cylinder(traveler, Vector3(0.125 * side, 0.39, 0), 0.10, 0.74, leather))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.007
		pitch = clampf(pitch + event.relative.y * 0.006, 0.08, 1.35)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			overview = not overview
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()


func _physics_process(delta: float) -> void:
	var flat := Vector2(player.position.x, player.position.z)
	var motion := Vector2.ZERO
	if not test_route.is_empty():
		if camp_detour_test and test_frames == 0:
			var entry: Dictionary = chunks[CAMP_CELL]
			if entry.near == null or Engine.get_physics_frames() < entry.ready_frame:
				if Engine.get_physics_frames() >= camp_detour_ready_deadline:
					push_error("伐木营贴边走测等待区块超时")
					finish_camp_detour()
				return
		if route_index == test_route.size():
			if camp_detour_test:
				finish_camp_detour()
			elif crossing_test:
				if extension_unloads == extension_loads and pending == NO_CHUNK:
					finish_crossing()
				else:
					test_frames += 1
					if test_frames > test_frame_limit:
						finish_crossing()
			else:
				finish_test()
			return
		var remainder: Vector2 = test_route[route_index] - flat
		if remainder.length() <= 0.11:
			visited_camp += int(test_route[route_index] == CAMP)
			visited_keep += int(test_route[route_index] == KEEP)
			route_index += 1
		motion = remainder.limit_length(SPEED * delta) / delta
		test_frames += 1
	elif not shots:
		var keys := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
			int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
		motion = keys.normalized().rotated(-yaw) * SPEED
	var next := flat + motion * delta
	var cell := Vector2i(floori(next.x / CELL), floori(next.y / CELL))
	if not chunks.has(cell) or not WORLD_BOUNDS.has_point(next):
		motion = Vector2.ZERO
	elif chunks[cell].has("ready_frame") and (chunks[cell].near == null or Engine.get_physics_frames() < chunks[cell].ready_frame):
		motion = Vector2.ZERO
		if crossing_test:
			collision_wait_steps += 1
	var before_y := player.position.y
	player.velocity.x = motion.x
	player.velocity.z = motion.y
	player.velocity.y = -0.2 if player.is_on_floor() else player.velocity.y - 24.0 * delta
	player.move_and_slide()
	var movement := player.get_real_velocity()
	if movement.length_squared() > 0.2 and player.is_on_floor():
		traveler.rotation.y = atan2(-movement.x, -movement.z)
		gait += delta * 12.0
		boots[0].rotation.x = sin(gait) * 0.38
		boots[1].rotation.x = -boots[0].rotation.x
	else:
		for boot in boots:
			boot.rotation.x = 0.0
	if not test_route.is_empty():
		if test_frames > 8 and not player.is_on_floor():
			floorless += 1
		if terrain3d_preview and test_frames > 8 and player.is_on_floor():
			var terrain := get_node("EmberTerrain3D")
			# 对照插值后的可见地表，避免陡坡处用整米格点读数。
			var draw_height: float = terrain.data.get_surface_height(player.position) if map_roads \
				else terrain.data.get_height(player.position)
			if is_finite(draw_height):
				var difference := absf(player.position.y - draw_height)
				if difference > terrain3d_floor_delta:
					terrain3d_floor_delta = difference
					terrain3d_delta_point = player.position
			else:
				terrain3d_floor_delta = INF
		traveled += flat.distance_to(Vector2(player.position.x, player.position.z))
		if crossing_test:
			var moved := Vector2(player.position.x, player.position.z)
			if (flat.y < 0.0) != (moved.y < 0.0):
				north_crossings += 1
			if moved.y >= 0.0 and ((flat.x < 625.0) != (moved.x < 625.0)):
				keep_crossings += 1
			if moved.y >= 0.0 and ((flat.x < 0.0) != (moved.x < 0.0)):
				west_crossings += 1
				west_min_speed = minf(west_min_speed, moved.distance_to(flat) / delta)
			if moved.y >= 0.0 and ((flat.x < SIZE) != (moved.x < SIZE)):
				extension_crossings += 1
				seam_max_height_step = maxf(seam_max_height_step, absf(player.position.y - before_y))
				seam_min_speed = minf(seam_min_speed, moved.distance_to(flat) / delta)
		if test_frames > test_frame_limit or player.position.y < -5:
			if camp_detour_test:
				finish_camp_detour()
			elif crossing_test:
				finish_crossing()
			else:
				finish_test()


func _process(_delta: float) -> void:
	var flat := Vector2(player.position.x, player.position.z)
	if meadow_instances != null:
		meadow_instances.advance(self, flat)
	stream_river(flat)
	var nearest := NO_CHUNK
	var best := 94.0
	var active := 0
	for id: Vector2i in chunks:
		var chunk: Dictionary = chunks[id]
		if chunk.has("ready_frame"):
			active += int(chunk.near != null)
			continue
		var distance: float = flat.distance_to((Vector2(id) + Vector2(0.5, 0.5)) * CELL)
		if chunk.near != null:
			if distance > 120:
				ember_grass_releases += int(chunk.near.has_node("ReferenceGrass"))
				chunk.near.queue_free()
				chunk.near = null
				chunk.far.visible = not terrain3d_preview
				if chunk.has("rift_far"):
					chunk.rift_far.show()
					rift_detail_releases += 1
				unloaded += 1
			else:
				active += 1
		elif distance < best:
			nearest = id
			best = distance
	if chunks.has(nearest):
		var entry: Dictionary = chunks[nearest]
		var high := MeshInstance3D.new()
		if not terrain3d_preview:
			high.mesh = entry.mesh
		high.material_override = ember_ground_material
		if raiderz_visual:
			for landmark: Array in SOURCE_LANDMARKS:
				var point: Vector2 = landmark[1]
				if Vector2i((point / CELL).floor()) == nearest:
					place_source_prop(high, landmark[0], point, landmark[2], landmark[3])
		if terrain3d_preview:
			for rock: Array in RIFT_ROCKS:
				var point: Vector2 = rock[0]
				if Vector2i((point / CELL).floor()) == nearest:
					var transform := source_prop_transform(point, rock[1], rock[2])
					transform.origin.y -= 0.36 * float(rock[2])
					source_scenery.place(high, SourceScenery.ROCK, transform)
			for index in range(RIFT_TREES.size()):
				var tree: Array = RIFT_TREES[index]
				var point: Vector2 = tree[0]
				if Vector2i((point / CELL).floor()) == nearest:
					var transform := source_prop_transform(point, tree[1], tree[2])
					transform.origin.y -= 0.25
					var kind: String = SourceScenery.TREES[index % SourceScenery.TREES.size()]
					source_scenery.place(high, kind, transform)
					forest.add_collider(high, transform.origin + Vector3.UP * 1.5, Vector3(0.46, 3.0, 0.46))
		if ember_grass_material != null:
			add_ember_grass(high, nearest)
		if entry.has("rift_far"):
			rift_scenery.mount(high, nearest, false, forest)
			entry.rift_far.hide()
			rift_detail_mounts += 1
		add_child(high)
		entry.near = high
		entry.far.hide()
		loaded += 1
		active += 1
	peak_chunks = maxi(peak_chunks, active)
	if not test_route.is_empty() and DisplayServer.get_name() != "headless":
		var now := Time.get_ticks_usec()
		if previous_render_usec > 0:
			visual_frames.append((now - previous_render_usec) / 1000.0)
		previous_render_usec = now
	update_camera()
	for label in labels:
		label.pixel_size = 0.46 if overview else 0.018
		label.visible = overview or label.position.distance_to(camera.position) > 14.0
	var closest := ""
	var distance := INF
	for name: String in visible_sites:
		var current := flat.distance_to(visible_sites[name])
		if current < distance:
			closest = name
			distance = current
	var region := "烬石边城"
	if flat.y < 0.0:
		region = "林北山路"
	elif flat.x >= 625.0:
		region = "鸦桥关"
	elif flat.x >= SIZE:
		region = "河岸主道"
	elif flat.x < 0.0:
		region = "幽杉林"
	var comparison := " · 奇兵地表对照" if raiderz_ground else ""
	if raiderz_visual:
		comparison = " · 奇兵环境对照"
	hud.text = "%s%s\nWASD 行走   右键拖动镜头   Tab 俯瞰\n%s %.0f 米  ·  近景区块 %d / %d" % [
		region, comparison, closest, distance, active, chunks.size()]


func update_camera() -> void:
	atmosphere_environment.fog_enabled = not overview
	if overview:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 645.0
		var center := Vector3(281, 0, 219)
		camera.position = center + Vector3(0, 460, 140)
		camera.look_at(center)
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		var focus := player.position + Vector3.UP * 1.5
		camera.position = focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * 5.0
		camera.look_at(focus)


func capture_views() -> void:
	overview = true
	for frame in range(15):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map")
	DirAccess.make_dir_recursive_absolute(output)
	var first := get_viewport().get_texture().get_image().save_png(output.path_join("ember_overview.png"))
	player.position = on_ground(TOWER) + Vector3.UP * 0.08
	overview = false
	yaw = -0.35
	for frame in range(15):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var second := get_viewport().get_texture().get_image().save_png(output.path_join("ember_watchtower.png"))
	get_tree().quit(int(first != OK or second != OK))


func capture_ember_landmarks() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map")
	DirAccess.make_dir_recursive_absolute(output)
	var sites := [
		["gate", GATE + Vector2(0, 25), 0.0],
		["smith", SMITH + Vector2(-8, -8), -2.8],
		["tower", TOWER + Vector2(-12, 0), -2.1],
	]
	var ok := true
	for site: Array in sites:
		player.position = on_ground(site[1]) + Vector3.UP * 0.08
		yaw = site[2]
		for frame in range(32):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var screenshot := output.path_join("ember_source_%s.png" % site[0])
		ok = get_viewport().get_texture().get_image().save_png(screenshot) == OK and ok
	get_tree().quit(0 if ok else 1)


func capture_map_alignment() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map/world_alignment")
	if map_roads:
		output = output.path_join("world_roads")
	DirAccess.make_dir_recursive_absolute(output)
	player.position = on_ground(Vector2(SIZE, SIZE) * 0.5) + Vector3.UP * 0.08
	set_physics_process(false)
	for frame in range(40):
		await get_tree().process_frame
	set_process(false)
	hud.hide()
	traveler.hide()
	for label in labels:
		label.hide()
	atmosphere_environment.fog_enabled = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 520.0
	camera.position = Vector3(SIZE * 0.5, 460, SIZE * 0.5)
	camera.look_at(Vector3(SIZE * 0.5, 0, SIZE * 0.5), Vector3.FORWARD)
	for frame in range(12):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var result := image.save_png(output.path_join("terrain_top.png"))
	var sites := {"城门": GATE, "旧矿道": MINE, "裂谷猎场": HUNT, "哨塔": TOWER, "工坊": SMITH,
		"东侧河岸出口": BORDER, "西侧林道出口": Vector2(0, WEST_EXIT.y)}
	var roads := [ROUTE, RIVER_ROAD, WEST_ROAD]
	if map_roads:
		sites = visible_sites
		roads = [ROUTE]
		for path: Array in map_road_paths:
			roads.append(path[0])
	var data := {"size": SIZE, "sites": {}, "roads": [], "bounds": [],
		"viewport": [image.get_width(), image.get_height()]}
	for name: String in sites:
		var ground := on_ground(sites[name])
		data.sites[name] = alignment_point(sites[name])
		data.sites[name].append(ground.y)
	for route: Array in roads:
		var points := []
		for point: Vector2 in route:
			points.append(alignment_point(point))
		data.roads.append(points)
	for point: Vector2 in [Vector2.ZERO, Vector2(SIZE, SIZE)]:
		data.bounds.append(alignment_point(point))
	var file := FileAccess.open(output.path_join("alignment.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()
	var ok := result == OK and file != null
	if map_roads:
		ok = await capture_map_road_connections(output) and ok
	print("EMBER MAP ALIGNMENT ", "PASS" if ok else "FAIL", " sites=", sites.size())
	get_tree().quit(0 if ok else 1)


func capture_map_road_connections(output: String) -> bool:
	traveler.show()
	var ok := true
	for view: Array in [["west", Vector2(11, 285), Vector2(70, 274)],
			["south", Vector2(393, 287), MAP_SOUTH_JUNCTION]]:
		player.position = on_ground(view[1]) + Vector3.UP * 0.08
		var delta: Vector2 = view[1] - view[2]
		yaw = atan2(delta.x, delta.y)
		traveler.rotation.y = yaw
		pitch = 0.37
		update_camera()
		set_process(true)
		for frame in range(95):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		ok = get_viewport().get_texture().get_image().save_png(output.path_join(view[0] + ".png")) == OK and ok
	return ok


func alignment_point(point: Vector2) -> Array:
	var screen := camera.unproject_position(on_ground(point))
	return [point.x, point.y, screen.x, screen.y]


func capture_rift_comparison() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map/terrain3d_compare")
	var mode := "terrain3d" if terrain3d_preview else "baseline"
	if not rift_lighting.is_empty():
		output = output.path_join("lighting")
		mode = rift_lighting
		hud.hide()
		for label in labels:
			label.hide()
	if "--rift-fill-shots" in OS.get_cmdline_user_args():
		output = ProjectSettings.globalize_path("res://../../.local/ember_map/terrain3d_compare/fill")
		mode = "filled" if rift_scenery != null else "base"
		if rift_art:
			mode = "dense_meadow"
	DirAccess.make_dir_recursive_absolute(output)
	var sites := [["mine", Vector2(193, 231), Vector2(219, 218)],
		["rift", Vector2(256, 192), Vector2(290, 188)],
		["tower", TOWER, Vector2(255, 191)]]
	if "--rift-fill-shots" in OS.get_cmdline_user_args():
		sites.append_array([["return_road", Vector2(278, 317), Vector2(242, 346)],
			["workshop", Vector2(152, 363), Vector2(144, 379)]])
	var ok := true
	for site: Array in sites:
		player.position = on_ground(site[1]) + Vector3.UP * 0.08
		var delta: Vector2 = site[1] - site[2]
		yaw = atan2(delta.x, delta.y)
		pitch = 0.55 if site[0] == "tower" else 0.30
		for frame in range(155 if meadow_instances != null else 36):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := output.path_join("%s_%s.png" % [site[0], mode])
		ok = get_viewport().get_texture().get_image().save_png(path) == OK and ok
	get_tree().quit(0 if ok else 1)


func capture_river() -> void:
	player.position = on_ground(Vector2(480, 205)) + Vector3.UP * 0.08
	yaw = -PI / 2.0
	for frame in range(25):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map")
	DirAccess.make_dir_recursive_absolute(output)
	var result := get_viewport().get_texture().get_image().save_png(output.path_join("ember_river_crossing.png"))
	get_tree().quit(int(result != OK))


func capture_gateways() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map")
	DirAccess.make_dir_recursive_absolute(output)
	player.position = on_ground(Vector2(688, 169)) + Vector3.UP * 0.08
	yaw = -PI / 2.0
	for frame in range(25):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var keep_shot := get_viewport().get_texture().get_image().save_png(output.path_join("ember_keep.png"))
	player.position = on_ground(Vector2(30, 326.4)) + Vector3.UP * 0.08
	yaw = PI / 2.0
	for frame in range(25):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var west_shot := get_viewport().get_texture().get_image().save_png(output.path_join("ember_west.png"))
	get_tree().quit(int(keep_shot != OK or west_shot != OK))


func finish_crossing() -> void:
	visual_frames.sort()
	var p95 := 0.0 if visual_frames.is_empty() else visual_frames[floori((visual_frames.size() - 1) * 0.95)]
	var counts_ok := extension_crossings == 4 and keep_crossings == 2 and west_crossings == 2
	if forest_test:
		counts_ok = extension_crossings == 2 and keep_crossings == 2 and west_crossings == 2 \
			and north_crossings == 4 and visited_camp == 2 and visited_keep == 2
	if camp_test:
		counts_ok = west_crossings == 2 and visited_camp == 1 and west_min_speed >= 5.45 \
			and camp_mounts > 0 and camp_mounts == camp_releases
		if raiderz_visual:
			counts_ok = counts_ok and reference_grass_mounts > 0 and source_camp_mounts > 0
	var ok := route_index == test_route.size() and counts_ok and floorless == 0 and collision_wait_steps == 0 \
		and extension_loads >= 4 and extension_loads == extension_unloads \
		and (camp_test or (seam_max_height_step < 0.03 and seam_min_speed >= 5.45))
	var result_label := "EMBER WEST LOOP " if forest_test else "EMBER CROSSING "
	if camp_test:
		result_label = "EMBER FOREST CAMP "
	print(result_label, "PASS" if ok else "FAIL", " crossings=", extension_crossings, " waypoints=",
		route_index, " distance=", snappedf(traveled, 0.1), " floorless=", floorless, " wait_steps=", collision_wait_steps,
		" loaded=", extension_loads, " unloaded=", extension_unloads, " seam_height=", snappedf(seam_max_height_step, 0.001),
		" river_speed=", 0.0 if camp_test else snappedf(seam_min_speed, 0.01), " keep=", keep_crossings, " west=", west_crossings,
		" west_speed=", snappedf(west_min_speed, 0.01) if west_crossings > 0 else 0.0,
		" north=", north_crossings, " camp_visits=", visited_camp, " keep_visits=", visited_keep,
		" camp_mounts=", camp_mounts, " camp_releases=", camp_releases, " reference_grass=", reference_grass_mounts,
		" source_camp=", source_camp_mounts, " frame_p95_ms=", snappedf(p95, 0.01))
	if not ok:
		print("EMBER CROSSING POSITION ", player.position, " next=", test_route[route_index] if route_index < test_route.size() else "complete")
	get_tree().quit(0 if ok else 1)


func finish_camp_detour() -> void:
	var ok := route_index == test_route.size() and floorless == 0 and source_camp_mounts == 1
	print("EMBER CAMP DETOUR ", "PASS" if ok else "FAIL", " waypoints=", route_index,
		"/", test_route.size(), " distance=", snappedf(traveled, 0.1), " floorless=", floorless,
		" position=", player.position)
	get_tree().quit(0 if ok else 1)


func capture_forest() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map")
	DirAccess.make_dir_recursive_absolute(output)
	set_physics_process(false)
	player.position = on_ground(Vector2(-133, 231)) + Vector3.UP * 0.08
	yaw = -0.07
	pitch = 0.30
	for frame in range(40):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var camp_name := "ember_ground_raiderz.png" if raiderz_ground else "ember_ground_authored.png"
	if raiderz_visual:
		camp_name = "ember_raiderz_source_camp.png"
	var result := get_viewport().get_texture().get_image().save_png(output.path_join(camp_name))
	if raiderz_visual:
		var grass_result := await capture_reference_grass(output)
		var prop_result := await capture_source_props(output)
		get_tree().quit(int(result != OK or grass_result != OK or prop_result != OK))
		return
	if raiderz_ground:
		get_tree().quit(int(result != OK))
		return
	player.position = on_ground(Vector2(-92, 311)) + Vector3.UP * 0.08
	yaw = 0.63
	traveler.rotation.y = yaw
	for frame in range(40):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var trail_result := get_viewport().get_texture().get_image().save_png(output.path_join("ember_forest_style_trail.png"))
	overview = true
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var overview_result := get_viewport().get_texture().get_image().save_png(output.path_join("ember_west_loop.png"))
	var detail_result := await capture_camp_details(output)
	get_tree().quit(int(result != OK or trail_result != OK or overview_result != OK or detail_result != OK))


func capture_reference_grass(output: String) -> Error:
	set_process(false)
	hud.hide()
	traveler.hide()
	for label in labels:
		label.hide()
	camera.position = on_ground(CAMP + Vector2(-5, 15)) + Vector3.UP * 0.70
	camera.look_at(on_ground(CAMP + Vector2(-8, 8)) + Vector3.UP * 0.30)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image().save_png(output.path_join("ember_raiderz_grass_detail.png"))


func capture_source_props(output: String) -> Error:
	var views := [
		["lamp", Vector2(-1.0, 14.5), 1.9, Vector2(-5.0, 11.0), 2.10],
		["fence", Vector2(-10.0, 16.0), 1.75, Vector2(-14.5, 14.0), 0.75],
		["rock", Vector2(-20.5, -13.0), 1.8, Vector2(-25.0, -17.0), 1.05],
	]
	for view in views:
		camera.position = on_ground(CAMP + view[1]) + Vector3.UP * float(view[2])
		camera.look_at(on_ground(CAMP + view[3]) + Vector3.UP * float(view[4]))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result := get_viewport().get_texture().get_image().save_png(output.path_join("ember_raiderz_%s_check.png" % view[0]))
		if result != OK:
			return result
	return OK


func capture_camp_details(output: String) -> Error:
	overview = false
	player.position = on_ground(CAMP + Vector2(0, 10))
	for frame in range(48):
		await get_tree().process_frame
	set_process(false)
	hud.hide()
	traveler.hide()
	for label in labels:
		label.hide()
	var views := [
		["house", Vector2(-137, 215), 2.9, Vector2(-145, 208), 2.32],
		["timber", Vector2(-138.5, 225.5), 1.65, Vector2(-142, 221), 0.63],
		["lantern", Vector2(-136.4, 225.3), 2.17, Vector2(-137.43, 224), 2.17],
	]
	for view in views:
		camera.position = on_ground(view[1]) + Vector3.UP * float(view[2])
		camera.look_at(on_ground(view[3]) + Vector3.UP * float(view[4]))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result := get_viewport().get_texture().get_image().save_png(output.path_join("ember_camp_%s_detail.png" % view[0]))
		if result != OK:
			return result
	return OK


func finish_test() -> void:
	if map_road_test:
		visual_frames.sort()
		var p95 := 0.0 if visual_frames.is_empty() else visual_frames[floori((visual_frames.size() - 1) * 0.95)]
		var passed := route_index == test_route.size() and floorless == 0 and terrain3d_floor_delta <= 0.18
		print("EMBER MAP ROADS ", "PASS" if passed else "FAIL", " paths=", route_index, "/", test_route.size(),
			" distance=", snappedf(traveled, 0.1), " floorless=", floorless,
			" visual_floor_delta=", snappedf(terrain3d_floor_delta, 0.001), " frame_p95_ms=", snappedf(p95, 0.01))
		if not passed:
			print("EMBER MAP ROADS POSITION ", player.position, " floor_delta_point=", terrain3d_delta_point)
		get_tree().quit(0 if passed else 1)
		return
	if rift_walk_test:
		visual_frames.sort()
		var p95 := 0.0 if visual_frames.is_empty() else visual_frames[floori((visual_frames.size() - 1) * 0.95)]
		var p99 := 0.0 if visual_frames.is_empty() else visual_frames[floori((visual_frames.size() - 1) * 0.99)]
		var passed := route_index == test_route.size() and floorless == 0 \
			and terrain3d_floor_delta <= 0.18
		print("EMBER RIFT WALK ", "PASS" if passed else "FAIL", " paths=", route_index,
			" distance=", snappedf(traveled, 0.1), " floorless=", floorless,
			" visual_floor_delta=", snappedf(terrain3d_floor_delta, 0.001), " point=", terrain3d_delta_point,
			" frame_p95_ms=", snappedf(p95, 0.01), " frame_p99_ms=", snappedf(p99, 0.01))
		if rift_scenery != null:
			var counts := {}
			for bucket: Array in rift_scenery.placements.values():
				for item: Dictionary in bucket:
					counts[item.kind] = counts.get(item.kind, 0) + 1
			print("EMBER RIFT FILL assets=", counts, " near_mounts=", rift_detail_mounts, " near_releases=", rift_detail_releases)
		get_tree().quit(0 if passed else 1)
		return
	var distance := 0.0
	var outward := 0.0
	var shortcut := 0.0
	for i in range(1, ROUTE.size()):
		var segment: float = ROUTE[i - 1].distance_to(ROUTE[i])
		distance += segment
		if i <= ROUTE.find(HUNT):
			outward += segment
		elif i <= ROUTE.find(SMITH):
			shortcut += segment
	visual_frames.sort()
	var p95 := 0.0 if visual_frames.is_empty() else visual_frames[floori((visual_frames.size() - 1) * 0.95)]
	var ok := route_index == test_route.size() and absf(traveled - distance * 2) < 8.0 \
		and shortcut < outward + GATE.distance_to(SMITH) and floorless == 0 and loaded > 10 and unloaded > 0
	if meadow_instances != null:
		ok = ok and meadow_instances.stable and meadow_instances.repeat_checks > 0
	print("EMBER ROUTE ", "PASS" if ok else "FAIL", " paths=", route_index, " distance=", snappedf(traveled, 0.1),
		" physics_seconds=", test_frames / 60.0, " floorless=", floorless, " loaded=", loaded,
		" unloaded=", unloaded, " peak_near=", peak_chunks, " frame_p95_ms=", snappedf(p95, 0.01),
		" return_shortcut=", snappedf(shortcut, 0.1), " return_via_mine=", snappedf(outward + GATE.distance_to(SMITH), 0.1))
	if ember_grass_material != null:
		print("EMBER GRASS mounts=", ember_grass_mounts, " releases=", ember_grass_releases)
		if meadow_instances != null:
			print("EMBER MEADOW instanced_clumps_mounted=", meadow_instances.clumps_mounted,
				" repeated_tiles=", meadow_instances.repeat_checks, " stable=", meadow_instances.stable)
	if route_index < test_route.size():
		var obstacles: Array = []
		for i in range(player.get_slide_collision_count()):
			var collider: Object = player.get_slide_collision(i).get_collider()
			obstacles.append(collider.get_meta("source_model", "地形或灰盒"))
		print("EMBER ROUTE BLOCKED position=", player.position, " waypoint=", test_route[route_index], " obstacles=", obstacles)
	get_tree().quit(0 if ok else 1)
