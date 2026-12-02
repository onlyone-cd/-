extends RefCounted

const REGION := 512
const ADDON_SHADER := "res://addons/terrain_3d/extras/shaders/minimum.gdshader"


func mount(world: Node3D) -> bool:
	if not ClassDB.class_exists("Terrain3D"):
		push_error("请通过烬石 Terrain3D 对照启动器加载本机插件")
		return false
	var terrain: Node3D = ClassDB.instantiate("Terrain3D")
	terrain.name = "EmberTerrain3D"
	terrain.free_editor_textures = false
	world.add_child(terrain)
	terrain.material.world_background = 0
	terrain.collision_mode = 0
	var heights := Image.create_empty(REGION, REGION, false, Image.FORMAT_RF)
	for z in range(REGION):
		for x in range(REGION):
			var point := Vector2(minf(x, world.SIZE), minf(z, world.SIZE))
			var height: float = world.terrain_height(point, world.road_sample(point))
			heights.set_pixel(x, z, Color(height, 0.0, 0.0))
	terrain.data.import_images([heights, null, null], Vector3.ZERO)
	var regions_per_axis := ceili(float(REGION) / float(terrain.region_size))
	if terrain.data.get_region_count() != regions_per_axis * regions_per_axis:
		push_error("烬石 Terrain3D 高程导入失败：region_size=%s count=%s" %
			[terrain.region_size, terrain.data.get_region_count()])
		return false
	for point: Vector2 in [world.MINE, world.HUNT, world.TOWER]:
		var expected: Vector3 = world.on_ground(point)
		var actual: float = terrain.data.get_height(expected)
		if not is_finite(actual) or absf(actual - expected.y) > 0.01:
			push_error("烬石 Terrain3D 导入后高程不符：" + str(expected))
			return false
	if DisplayServer.get_name() != "headless" and not apply_material(terrain, world.ember_ground_material):
		return false
	terrain.set_camera(world.camera)
	print("EMBER TERRAIN3D IMPORT PASS grid=", REGION, " regions=", terrain.data.get_region_count(), " anchors=3")
	return true


func apply_material(terrain: Node3D, source: ShaderMaterial) -> bool:
	var original := FileAccess.get_file_as_string(ADDON_SHADER)
	var source_code := source.shader.code
	var uniforms_start := source_code.find("uniform ")
	var functions_start := source_code.find("float grain(")
	var vertex_start := source_code.find("void vertex()")
	var fragment_start := original.find("void fragment()")
	var pbr_start := original.find("// Apply PBR", fragment_start)
	if mini(fragment_start, pbr_start) < 0:
		push_error("Terrain3D 插件着色器结构与已验证版本不符")
		return false
	var uniforms := source_code.substr(uniforms_start, source_code.find("varying ") - uniforms_start)
	var helpers := source_code.substr(functions_start, vertex_start - functions_start)
	var body_offset := source_code.find("{", source_code.find("void fragment()")) + 1
	var body := source_code.substr(body_offset).replace("world_position.xz", "v_vertex.xz")
	var crop := "if (any(lessThan(v_vertex.xz, vec2(0.0))) || any(greaterThan(v_vertex.xz, vec2(world_size)))) { discard; }\n"
	var shader := Shader.new()
	shader.code = original.left(fragment_start) + uniforms + helpers \
		+ original.substr(fragment_start, pbr_start - fragment_start) + crop + body
	var asset = ClassDB.instantiate("Terrain3DTextureAsset")
	var tile_array: Texture2DArray = source.get_shader_parameter("ground_tiles")
	asset.albedo_texture = ImageTexture.create_from_image(tile_array.get_layer_data(0))
	terrain.assets.set_texture_asset(0, asset)
	terrain.material.shader_override = shader
	terrain.material.shader_override_enabled = true
	for parameter: Dictionary in source.shader.get_shader_uniform_list():
		var value: Variant = source.get_shader_parameter(parameter.name)
		if value != null:
			terrain.material.set_shader_param(parameter.name, value)
	return true
