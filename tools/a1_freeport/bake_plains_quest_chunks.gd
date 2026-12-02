extends SceneTree

const PLAINS = preload("res://plains_entry.gd")
const LAYOUT = preload("res://plains_chunk_layout.gd")
const PROPS = preload("res://plains_prop_lod.gd")


func _initialize() -> void:
	call_deferred("bake")


func bake() -> void:
	var map := Node3D.new()
	root.add_child(map)
	map.set_script(load("res://main.gd"))
	var bundle_path: String = map.playable_collision_path() if LAYOUT.inland_enabled() or LAYOUT.west_enabled() else "res://shared_collision_plains_quest.json"
	var bundle: Dictionary = map.read_shared_collision(bundle_path)
	if bundle.is_empty():
		quit(1)
		return
	var terrain: Dictionary = bundle.data.terrain
	var tiles := LAYOUT.describe(terrain)
	var output := LAYOUT.scene_directory()
	var error := DirAccess.make_dir_recursive_absolute(output)
	if error != OK:
		push_error("泰雷斯导出目录不可用：%s" % error_string(error))
		quit(1)
		return
	var meshes := PLAINS.prepare_prop_meshes(map, terrain)
	var model_lods := PROPS.prepare(meshes)
	for kind: String in meshes:
		var path := "%s/mesh_%s.res" % [output, kind]
		error = ResourceSaver.save(meshes[kind], path, ResourceSaver.FLAG_CHANGE_PATH)
		if error != OK:
			push_error("泰雷斯共享网格导出失败：%s" % path)
			quit(1)
			return
	for tile: Dictionary in tiles:
		if not bake_tile(tile, tiles, terrain, meshes, bundle.sha256):
			quit(1)
			return
	if not bake_overview(tiles, terrain, model_lods, bundle.sha256):
		quit(1)
		return
	print("PLAINS CHUNKS BAKE PASS tiles=", tiles.size(), " meshes=", meshes.size(), " digest=", bundle.sha256)
	quit()


func bake_overview(tiles: Array[Dictionary], terrain: Dictionary, models: Dictionary, digest: String) -> bool:
	var overview := Node3D.new()
	var total := Vector2i.ZERO
	for tile: Dictionary in tiles:
		var display := PLAINS.new()
		display.name = tile.id
		overview.add_child(display)
		var surface := display.new_ground_surface()
		var rect: Rect2i = tile.cells
		for row in range(rect.position.y, rect.end.y, 4):
			for col in range(rect.position.x, rect.end.x, 4):
				var end_x := mini(col + 4, rect.end.x)
				var end_y := mini(row + 4, rect.end.y)
				var a := Vector2i(col, row)
				var b := Vector2i(col, end_y)
				var c := Vector2i(end_x, row)
				var d := Vector2i(end_x, end_y)
				var border := [col == rect.position.x, end_y == rect.end.y,
					end_x == rect.end.x, row == rect.position.y]
				if true in border:
					# 边界沿用全精度顶点，使相邻的远近两块共用边线。
					var perimeter: Array[Vector2i] = []
					var corners: Array[Vector2i] = [a, b, d, c]
					for edge in range(4):
						var from := corners[edge]
						var delta := corners[(edge + 1) % 4] - from
						var steps := maxi(absi(delta.x), absi(delta.y)) if border[edge] else 1
						for step in range(steps):
							perimeter.append(from + delta * step / steps)
					var center := (a + d) / 2
					for index in range(perimeter.size()):
						add_far_triangle(display, surface, terrain, center, perimeter[index], perimeter[(index + 1) % perimeter.size()])
				else:
					add_far_triangle(display, surface, terrain, a, b, c)
					add_far_triangle(display, surface, terrain, c, b, d)
		display.finish_ground(surface, true, false)
		var terrain_mesh := display.get_child(0) as MeshInstance3D
		terrain_mesh.name = "Terrain"
		terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var placements: Array[Dictionary] = []
		for item: Dictionary in terrain.plains.placements:
			if owner_id(tiles, PROPS.point(item.position)) == tile.id:
				placements.append(item)
		var mid := PROPS.create_group("MidProps", placements, models, false)
		var far := PROPS.create_group("FarProps", placements, models, true)
		total += Vector2i(mid.get_meta("triangles"), far.get_meta("triangles"))
		display.add_child(mid)
		display.add_child(far)
		mid.hide()
		far.hide()
		display.set_script(null)
	print("PLAINS PROP LOD BAKE mid_triangles=", total.x, " far_triangles=", total.y)
	return save_stage(overview, LAYOUT.FAR_ID, "far", digest)


func add_far_triangle(display: Node3D, surface: SurfaceTool, terrain: Dictionary,
		a: Vector2i, b: Vector2i, c: Vector2i) -> void:
	for cell: Vector2i in [a, b, c]:
		var point: Vector3 = display.ground_vertex(terrain, cell.x, cell.y)
		surface.set_color(display.ground_color(terrain, point))
		surface.add_vertex(point)


func bake_tile(tile: Dictionary, tiles: Array[Dictionary], terrain: Dictionary, meshes: Dictionary, digest: String) -> bool:
	var ground := PLAINS.new()
	var surface := ground.new_ground_surface()
	ground.add_ground_cells(surface, terrain, tile.cells, true)
	ground.finish_ground(surface, true)
	# 相机需要近景碰撞。权威端及本机预测继续使用共用走面包。
	var faces: Array = terrain.plains.object_collision
	var selected := []
	for index in range(0, faces.size(), 3):
		var center: Vector3 = (ground.as_point(faces[index]) + ground.as_point(faces[index + 1]) + ground.as_point(faces[index + 2])) / 3.0
		if owner_id(tiles, center) == tile.id:
			selected.append_array(faces.slice(index, index + 3))
	ground.add_object_collision(selected)
	var result := save_stage(ground, tile.id, "ground", digest)
	if not result:
		return false
	var detail := PLAINS.new()
	for item: Dictionary in terrain.plains.placements:
		var position := detail.as_point(item.position)
		if owner_id(tiles, position) != tile.id:
			continue
		if not meshes.has(item.kind):
			push_error("泰雷斯区块 %s 缺少网格 %s" % [tile.id, item.kind])
			detail.free()
			return false
		var display := MeshInstance3D.new()
		display.name = str(item.name).replace(".", "_")
		display.mesh = meshes[item.kind]
		display.transform = PROPS.transform_for(item)
		detail.add_child(display)
	for key: String in terrain.plains.quest_markers:
		var point := detail.as_point(terrain.plains.quest_markers[key].position)
		if owner_id(tiles, point) == tile.id:
			detail.add_quest_marker(key, point)
	if owner_id(tiles, detail.ground_vertex(terrain, -2, 3)) == tile.id:
		detail.add_plains_marker(terrain)
	return save_stage(detail, tile.id, "detail", digest)


func owner_id(tiles: Array[Dictionary], point: Vector3) -> String:
	for tile: Dictionary in tiles:
		if tile.rect.has_point(Vector2(point.x, point.z)):
			return tile.id
	# 边缘上的点归最近区块，确保原裁片边界的碰撞面不会漏掉。
	var nearest := ""
	var distance := INF
	for tile: Dictionary in tiles:
		var candidate := LAYOUT.horizontal_distance(tile.rect, Vector2(point.x, point.z))
		if candidate < distance:
			nearest = tile.id
			distance = candidate
	return nearest


func save_stage(stage: Node3D, id: String, kind: String, digest: String) -> bool:
	stage.set_script(null)
	stage.name = "%s_%s" % [id, kind]
	assign_owner(stage, stage)
	var packed := PackedScene.new()
	packed.set_meta("source_sha256", digest)
	var error := packed.pack(stage)
	stage.free()
	if error == OK:
		error = ResourceSaver.save(packed, LAYOUT.scene_path(id, kind))
	if error != OK:
		push_error("泰雷斯区块保存失败：%s / %s" % [id, kind])
	return error == OK


func assign_owner(root_node: Node, parent: Node) -> void:
	for node: Node in parent.get_children():
		node.owner = root_node
		assign_owner(root_node, node)
