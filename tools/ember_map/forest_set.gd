extends RefCounted

# 地形区块根节点位于原点，营地和林木使用统一世界坐标。
const PINES := [Color("#9ea788"), Color("#b2b293"), Color("#8e9c82")]
const BARK := Color("#594432")
const TIMBER := Color("#543529")
const BOARDS := Color("#916445")
const STONE := Color("#67645b")
const ROOF := Color("#3b4142")
const LOG_CABIN = preload("res://materials/camp/log_cabin.glb")
const WEATHERED_CABIN = preload("res://materials/camp/log_cabin_weathered.jpg")
const CUT_LOG = preload("res://materials/camp/cut_log.glb")
const LANTERN = preload("res://materials/camp/lantern/Lantern_01_1k.gltf")
const PINE_BRANCH = preload("res://materials/pine_branch.png")
const BARK_TEXTURE = preload("res://materials/bark.jpg")
const BARK_NORMAL = preload("res://materials/bark_normal.jpg")
const WOOD_TEXTURE = preload("res://materials/planks.jpg")
const WOOD_NORMAL = preload("res://materials/planks_normal.jpg")
const STONE_TEXTURE = preload("res://materials/stone.jpg")
const STONE_NORMAL = preload("res://materials/stone_normal.jpg")

var materials := {}
var pine_crowns: Array[ArrayMesh] = []
var distant_pine: ArrayMesh
var grass: ArrayMesh
var rubble: ArrayMesh


func _init() -> void:
	for variant in range(3):
		pine_crowns.append(make_pine(variant, 10, 7))
	distant_pine = make_pine(1, 6, 4)
	grass = make_grass()
	rubble = make_rock()


func material(tint: Color) -> StandardMaterial3D:
	if not materials.has(tint):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = tint
		surface.roughness = 0.95
		match tint:
			BARK:
				apply_texture(surface, BARK_TEXTURE, BARK_NORMAL, Color("#c9b49f"), 0.7)
			TIMBER, BOARDS:
				apply_texture(surface, WOOD_TEXTURE, WOOD_NORMAL, tint.lightened(0.37), 0.55)
			ROOF, STONE:
				apply_texture(surface, STONE_TEXTURE, STONE_NORMAL, tint.lightened(0.27), 0.76)
		materials[tint] = surface
	return materials[tint]


func apply_texture(surface: StandardMaterial3D, albedo: Texture2D, normal: Texture2D, tint: Color, tiling: float) -> void:
	surface.albedo_color = tint
	surface.albedo_texture = albedo
	surface.normal_texture = normal
	surface.normal_enabled = true
	surface.normal_scale = 0.53
	surface.uv1_triplanar = true
	surface.uv1_scale = Vector3.ONE * tiling
	surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func piece(parent: Node3D, model: PrimitiveMesh, point: Vector3, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	model.material = material(tint)
	node.mesh = model
	node.position = point
	parent.add_child(node)
	return node


func plank(parent: Node3D, point: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var model := BoxMesh.new()
	model.size = size
	return piece(parent, model, point, tint)


func cylinder(parent: Node3D, point: Vector3, radius: float, length: float, tint: Color) -> MeshInstance3D:
	var model := CylinderMesh.new()
	model.radial_segments = 14
	model.rings = 0
	model.top_radius = radius * 0.87
	model.bottom_radius = radius
	model.height = length
	return piece(parent, model, point, tint)


func make_pine(variant: int, tiers: int, branches: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 819 + variant
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in range(tiers):
		var progress := float(tier) / (tiers - 1)
		var spread := lerpf(2.6, 0.35, pow(progress, 1.3))
		for branch in range(branches):
			var angle := TAU * branch / branches + tier * 0.73 + random.randf_range(-0.17, 0.17)
			var radial := Vector3(cos(angle), 0, sin(angle))
			var lateral := radial.cross(Vector3.UP)
			var root := Vector3.UP * (2.2 + progress * 6.4 + random.randf_range(-0.23, 0.23))
			var reach := radial * spread * random.randf_range(0.83, 1.19) + Vector3.UP * lerpf(-0.38, 0.65, progress)
			var tint: Color = PINES[variant].lightened(random.randf_range(-0.09, 0.13))
			branch_card(surface, root, root + reach, lateral * spread * 0.63, tint)
			branch_card(surface, root + reach * 0.21, root + reach * 1.02 + Vector3.UP * 0.16,
				(Vector3.UP * 0.38 + lateral * 0.32) * spread, tint)
			if branches > 4 and tier < tiers - 1:
				var fork := root + reach * 0.38
				branch_card(surface, fork, fork + reach * 0.62 + lateral * spread * 0.34 + Vector3.UP * 0.36,
					lateral * spread * 0.35, tint)
	surface.generate_normals()
	var foliage := StandardMaterial3D.new()
	foliage.albedo_texture = PINE_BRANCH
	foliage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	foliage.alpha_scissor_threshold = 0.32
	foliage.vertex_color_use_as_albedo = true
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage.roughness = 0.94
	foliage.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	surface.set_material(foliage)
	return surface.commit()


func branch_card(surface: SurfaceTool, root: Vector3, tip: Vector3, side: Vector3, tint: Color) -> void:
	var corners := [root - side, root + side, tip + side, tip - side]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for index in [0, 1, 2, 0, 2, 3]:
		surface.set_color(tint)
		surface.set_uv(uvs[index])
		surface.add_vertex(corners[index])


func make_grass() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(11):
		var angle := TAU * index / 11.0
		var direction := Vector3(sin(angle), 0, cos(angle))
		var root := direction * (0.03 + 0.015 * (index % 4))
		var edge := direction.cross(Vector3.UP) * 0.032
		var tip := root + direction * (0.13 + 0.035 * (index % 5)) + Vector3.UP * (0.38 + 0.045 * (index % 3))
		for vertex: Vector3 in [root - edge, tip, root + edge]:
			surface.set_color(Color("#82915b") if vertex == tip else Color("#414a30"))
			surface.add_vertex(vertex)
	surface.generate_normals()
	var foliage := StandardMaterial3D.new()
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage.vertex_color_use_as_albedo = true
	surface.set_material(foliage)
	return surface.commit()


func make_rock() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for index in range(7):
		var angle := TAU * index / 7.0
		lower.append(Vector3(cos(angle), -0.12, sin(angle) * 0.77))
		upper.append(Vector3(cos(angle) * 0.68, 0.55 + 0.1 * sin(index * 6.4), sin(angle) * 0.55))
	for index in range(7):
		var next := (index + 1) % 7
		var tint := STONE.lightened(0.09 * sin(index * 9.0))
		for vertex: Vector3 in [lower[index], upper[index], lower[next], lower[next], upper[index], upper[next],
				upper[index], Vector3(0.19, 0.77, -0.11), upper[next]]:
			surface.set_color(tint)
			surface.add_vertex(vertex)
	surface.generate_normals()
	var surface_material := material(STONE)
	surface.set_material(surface_material)
	return surface.commit()


func boulder(parent: Node3D, point: Vector3, size: Vector3, angle: float) -> void:
	var rock := MeshInstance3D.new()
	rock.mesh = rubble
	rock.position = point - Vector3.UP * 0.26
	rock.scale = size
	rock.rotation.y = angle
	parent.add_child(rock)
	add_collider(parent, point + Vector3.UP * size.y * 0.25, size * Vector3(1.34, 0.60, 1.12))


func dress_floor(parent: Node3D, id: Vector2i, cell: float, world: Node3D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 4719 + id.x * 83 + id.y * 577
	var origin := Vector2(id) * cell
	var grass_transforms: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	for sample in range(330):
		var point := origin + Vector2(random.randf_range(0, cell), random.randf_range(0, cell))
		var size := random.randf_range(0.61, 1.32)
		var angle := random.randf_range(0, TAU)
		var distance: float = world.road_sample(point).x
		var transform := Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size),
			world.on_ground(point) - Vector3.UP * 0.12)
		if distance > 4.7 and distance < 25.0:
			grass_transforms.append(transform)
		if sample % 12 == 0 and distance > 5.5:
			transform.basis = transform.basis.scaled(Vector3(0.49, 0.56, 0.52))
			stones.append(transform)
	if not grass_transforms.is_empty():
		var authored_grass := batch(parent, grass, grass_transforms, Vector3.ZERO)
		authored_grass.name = "AuthoredGrass"
		authored_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		make_reference_grass(parent, grass_transforms)
	if not stones.is_empty():
		batch(parent, rubble, stones, Vector3.ZERO)


func make_reference_grass(parent: Node3D, clumps: Array[Transform3D]) -> MeshInstance3D:
	# 原图集的紫花、细草和枯草分别取格。摆放坐标来自原创区域。
	var cells := [Vector2(2, 1), Vector2(2, 0), Vector2(6, 0), Vector2(5, 0)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(clumps.size()):
		var grass_cell: Vector2 = cells[index % (cells.size() - 1)]
		if index % 11 == 4:
			grass_cell = cells[3]
		var transform := clumps[index].translated_local(Vector3.UP * 0.10)
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			var edge: Vector3 = axis * (0.28 + (index % 3) * 0.08)
			var tip := Vector3.UP * (0.42 + (index % 4) * 0.05)
			var corners := [-edge, edge, edge + tip, -edge + tip]
			var uvs := [Vector2(0.007, 0.993), Vector2(0.993, 0.993), Vector2(0.993, 0.007), Vector2(0.007, 0.007)]
			for corner in [0, 1, 2, 0, 2, 3]:
				var uv: Vector2 = uvs[corner]
				surface.set_uv((grass_cell + uv) / Vector2(8.0, 2.0))
				surface.set_uv2(Vector2(0, 1.0 - uv.y))
				surface.add_vertex(transform * corners[corner])
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "ReferenceGrass"
	node.mesh = surface.commit()
	node.hide()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func add_collider(parent: Node3D, point: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	collision.shape = volume
	body.position = point
	body.add_child(collision)
	parent.add_child(body)


func pine_transforms(id: Vector2i, cell: float, world: Node3D) -> Array[Transform3D]:
	var trees: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 201701 + id.x * 971 + id.y * 2539
	var origin := Vector2(id) * cell
	for sample in range(46):
		var point := origin + Vector2(random.randf_range(2.0, cell - 2.0), random.randf_range(2.0, cell - 2.0))
		var size := random.randf_range(0.68, 1.56)
		var angle := random.randf_range(0.0, TAU)
		if (point.x > -53.0 and point.y > 295.0) or world.road_sample(point).x < 7.0:
			continue
		if point.distance_to(world.CAMP) < 24.0 or point.distance_to(world.WEST_EXIT) < 10.0:
			continue
		var position: Vector3 = world.on_ground(point) - Vector3.UP * 0.38
		trees.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), position))
	return trees


func populate(parent: Node3D, trees: Array[Transform3D], detailed: bool) -> void:
	if trees.is_empty():
		return
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.27
	trunk.height = 5.5
	trunk.rings = 0
	trunk.radial_segments = 7
	trunk.material = material(BARK)
	if detailed:
		batch(parent, trunk, trees, Vector3.UP * 2.5)
		for index in range(3):
			var batch_trees: Array[Transform3D] = []
			for tree_index in range(index, trees.size(), 3):
				var tree := trees[tree_index]
				batch_trees.append(tree)
				add_collider(parent, tree.origin + Vector3.UP * 1.3, Vector3(0.47, 3.0, 0.47))
			if not batch_trees.is_empty():
				batch(parent, pine_crowns[index], batch_trees, Vector3.ZERO)
	else:
		batch(parent, trunk, trees, Vector3.UP * 2.5)
		batch(parent, distant_pine, trees, Vector3.ZERO)


func batch(parent: Node3D, mesh: Mesh, transforms: Array[Transform3D], offset: Vector3) -> MeshInstance3D:
	# 无界面烘焙时合并顶点，避免依赖渲染后端保存实例缓冲。
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for transform in transforms:
		surface.append_from(mesh, 0, transform.translated_local(offset))
	surface.set_material(mesh.surface_get_material(0))
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	parent.add_child(node)
	return node


func cabin(parent: Node3D, point: Vector3, angle: float, width: float) -> void:
	var building := Node3D.new()
	building.position = point
	building.rotation.y = angle
	parent.add_child(building)
	var factor := width / 1.93
	# 原模型以几何中心为原点，屋脚向下留少量地基余量。
	var imported := LOG_CABIN.instantiate() as Node3D
	var source := imported.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var shell := MeshInstance3D.new()
	shell.mesh = source.mesh
	var surface := source.get_active_material(0).duplicate() as StandardMaterial3D
	surface.albedo_texture = WEATHERED_CABIN
	surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	shell.material_override = surface
	imported.free()
	shell.scale = Vector3.ONE * factor
	shell.position.y = 0.785 * factor - 0.16
	building.add_child(shell)
	add_collider(building, Vector3(0, width * 0.21, 0), width * Vector3(0.88, 0.46, 0.79))


func workbench(parent: Node3D, point: Vector3) -> void:
	for x in [-1.04, 1.04]:
		for z in [-0.36, 0.36]:
			plank(parent, point + Vector3(x, 0.50, z), Vector3(0.19, 1.06, 0.17), TIMBER)
	plank(parent, point + Vector3.UP * 0.96, Vector3(2.55, 0.16, 1.13), BOARDS)
	var stock := cylinder(parent, point + Vector3(0, 1.18, -0.10), 0.145, 1.95, BARK)
	stock.rotation.z = PI * 0.5
	add_collider(parent, point + Vector3.UP * 0.5, Vector3(2.55, 1.0, 1.13))


func log_stack(parent: Node3D, point: Vector3, angle: float, scale_factor: float) -> void:
	var stack := Node3D.new()
	stack.position = point
	stack.rotation.y = angle
	stack.scale = Vector3.ONE * scale_factor
	parent.add_child(stack)
	for row in range(2):
		for index in range(3 - row):
			var log := CUT_LOG.instantiate() as Node3D
			log.position = Vector3((index + 0.5 * row - 1.0) * 0.49,
				0.21 + row * 0.38, sin(index * 7.3 + row) * 0.22)
			var yaw := Basis(Vector3.UP, PI * 0.5 + 0.06 * sin(index * 4.2))
			var roll := Basis(Vector3.RIGHT, 0.4 * (index - row))
			log.basis = yaw * roll * Basis.from_scale(Vector3(1.95 + 0.17 * cos(index * 5.2), 0.56, 0.54))
			stack.add_child(log)
	# 物理形状以堆叠底层为准，给突出的木梢保留绕行空间。
	add_collider(stack, Vector3(0, 0.40, 0), Vector3(1.38, 0.80, 3.70))


func lantern(parent: Node3D, point: Vector3) -> void:
	var post := cylinder(parent, point + Vector3.UP * 1.17, 0.105, 2.42, BARK)
	post.rotation.z = -0.045
	var bracket := plank(parent, point + Vector3(0.30, 2.13, 0), Vector3(0.59, 0.065, 0.07), Color("#45403a"))
	bracket.rotation.z = 0.53
	plank(parent, point + Vector3(0.31, 2.39, 0), Vector3(0.64, 0.075, 0.095), Color("#45403a"))
	var lamp := LANTERN.instantiate() as Node3D
	lamp.scale = Vector3.ONE * 1.66
	lamp.position = point + Vector3(0.57, 1.91, 0)
	parent.add_child(lamp)
	var flame := SphereMesh.new()
	flame.radius = 0.023
	flame.height = 0.075
	var glow := piece(parent, flame, point + Vector3(0.57, 2.063, 0), Color("#ffc47c"))
	var emissive := glow.mesh.material.duplicate() as StandardMaterial3D
	emissive.emission_enabled = true
	emissive.emission = Color("#ffc16b")
	emissive.emission_energy_multiplier = 1.6
	glow.material_override = emissive
	var light := OmniLight3D.new()
	light.position = point + Vector3(0.57, 2.06, 0)
	light.light_color = Color("#ffa056")
	light.light_energy = 0.69
	light.omni_range = 6.0
	parent.add_child(light)
