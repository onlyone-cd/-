extends RefCounted

const CONVERSION := "res://../../.local/raiderz_conversion"
const LEAVES := "res://../../tools/a1_freeport/plains_leaves.gdshader"
const TREES := ["rengot_douglasfir", "k_teress_elmstocky_rt_2", "rengot_douglasfir", "k_teress_californiabuckeye_rt"]
const ROCK := "teress_rock_k03"
const CAMP_FENCE := "rengot_fence_k01"

var models := {}
var collisions := {}
var textures := {}


func load_models(rift_fill := false) -> bool:
	var leaf_shader := Shader.new()
	leaf_shader.code = FileAccess.get_file_as_string(ProjectSettings.globalize_path(LEAVES))
	if leaf_shader.code.is_empty():
		push_error("缺少奇兵植被着色器")
		return false
	var sets := {
		"a1_map/a1_meshes.json": ["gate", "smith_shop"],
		"a1_map/plains_meshes.json": ["teress_lantern_k01", ROCK],
		"a1_map/plains_buckeye_mesh.json": ["k_teress_californiabuckeye_rt"],
		"a1_map/plains_k_teress_elmstocky_rt_2_mesh.json": [TREES[1]],
		"ember_ground/plains_rengot_douglasfir_mesh.json": [TREES[0]],
		"ember_ground/camp_meshes.json": ["teress_house_09", "rengot_firewood_k01", CAMP_FENCE],
		"ember_ground/ember_meshes.json": ["teress_watchtower_01"],
	}
	if rift_fill:
		sets["ember_ground/rift_meshes.json"] = ["teress_rock_k01", "teress_rock_k02", "article_bush01"]
	return load_sets(sets, leaf_shader)


func load_site_buildings() -> bool:
	return load_sets({
		"a1_map/a1_meshes.json": ["gate", "smith_shop"],
		"ember_ground/ember_meshes.json": ["teress_watchtower_01"],
		"ember_site/site_meshes.json": ["grandwall_gate_01_wall", "teress_warehouse01", "teress_tent_02",
			"ingen_street_stall_wood1", "ingen_house_k05", "teress_house_09", "rengot_cavern_k01",
			"teress_lantern_k01", CAMP_FENCE, "rengot_firewood_k01"],
	}, null)


func load_site_landscape() -> bool:
	var leaves := Shader.new()
	leaves.code = FileAccess.get_file_as_string(ProjectSettings.globalize_path(LEAVES))
	return not leaves.code.is_empty() and load_sets({
		"ember_ground/plains_rengot_douglasfir_mesh.json": [TREES[0]],
		"a1_map/plains_k_teress_elmstocky_rt_2_mesh.json": [TREES[1]],
		"a1_map/plains_meshes.json": [ROCK],
		"ember_ground/rift_meshes.json": ["article_bush01"],
	}, leaves)


func load_sets(sets: Dictionary, leaf_shader: Shader) -> bool:
	var root := ProjectSettings.globalize_path(CONVERSION)
	for relative: String in sets:
		var file := root.path_join(relative)
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not source is Dictionary:
			push_error("缺少奇兵源模型转换产物：" + file)
			return false
		for kind: String in sets[relative]:
			if not source.has(kind) or not build_model(kind, source[kind], file.get_base_dir(), leaf_shader):
				push_error("奇兵源模型或材质不完整：" + kind)
				return false
	return true


func build_model(kind: String, data: Dictionary, directory: String, leaf_shader: Shader) -> bool:
	var mesh := ArrayMesh.new()
	for entry: Dictionary in data.surfaces:
		var texture_path := directory.path_join(entry.texture.trim_prefix("res://"))
		if not textures.has(texture_path):
			var image := Image.load_from_file(texture_path)
			if image == null or image.is_empty():
				return false
			image.generate_mipmaps()
			textures[texture_path] = ImageTexture.create_from_image(image)
		var material: Material
		if entry.get("leaf_card", false):
			if leaf_shader == null:
				return false
			var leaves := ShaderMaterial.new()
			leaves.shader = leaf_shader
			leaves.set_shader_parameter("leaf_texture", textures[texture_path])
			material = leaves
		else:
			var opaque := StandardMaterial3D.new()
			opaque.albedo_texture = textures[texture_path]
			opaque.roughness = 0.91
			if entry.get("alpha_cutout", false):
				opaque.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				opaque.alpha_scissor_threshold = float(entry.get("alpha_threshold", 84)) / 255.0
				opaque.cull_mode = BaseMaterial3D.CULL_DISABLED
			material = opaque
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner: Array in entry.corners:
			surface.set_uv(Vector2(corner[1][0], corner[1][1]))
			if corner.size() > 2:
				surface.set_uv2(Vector2(corner[2][0], corner[2][1]))
			surface.add_vertex(vector(corner[0]))
		surface.generate_normals()
		surface.set_material(material)
		surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return false
	models[kind] = mesh
	var faces := PackedVector3Array()
	for point: Array in data.get("collision", []):
		faces.append(vector(point))
	# 泰雷斯样段已将这 140 个可见面逐一对照 CL2。源 ELU 没有单独碰撞面。
	if faces.is_empty() and kind in [ROCK, CAMP_FENCE, "teress_rock_k01", "rengot_cavern_k01"]:
		# 伦戈特木栏和矿洞无独立源碰撞，按可见面生成贴合的碰撞。
		faces = mesh.get_faces()
		if kind == ROCK and faces.size() != 140 * 3:
			return false
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		collisions[kind] = shape
	return true


func vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func place(parent: Node3D, kind: String, instance_transform: Transform3D, distant := false) -> void:
	var container := Node3D.new()
	container.transform = instance_transform
	var model := MeshInstance3D.new()
	model.mesh = models[kind]
	if distant:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	container.add_child(model)
	if not distant and collisions.has(kind):
		container.add_child(make_collision(kind))
	parent.add_child(container)


func make_collision(kind: String) -> StaticBody3D:
	var solid := StaticBody3D.new()
	solid.add_to_group("source_prop_collision")
	solid.set_meta("source_model", kind)
	var collision := CollisionShape3D.new()
	collision.shape = collisions[kind]
	solid.add_child(collision)
	return solid
