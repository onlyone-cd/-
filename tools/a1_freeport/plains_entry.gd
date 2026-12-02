extends "res://reed_hunt.gd"

const PLAINS_FIELD_ID := "F_0107_01"
const PRELOAD_DISTANCE := 24.0
const RELEASE_DISTANCE := 34.0
const PROPS_PER_FRAME := 4
const TREE_MESH_SOURCES := {
	"k_teress_californiabuckeye_rt": "res://plains_buckeye_mesh.json",
	"k_teress_elmstocky_rt": "res://plains_k_teress_elmstocky_rt_mesh.json",
	"k_teress_elmstocky_rt_2": "res://plains_k_teress_elmstocky_rt_2_mesh.json",
}

var prop_meshes := {}
var props_mounted := 0


static func prepare_prop_meshes(map: Node3D, terrain: Dictionary) -> Dictionary:
	var meshes := {}
	var sources := ["res://plains_meshes.json"]
	var placements: Array = terrain.plains.get("placements", [])
	for kind: String in TREE_MESH_SOURCES:
		if placements.any(func(item: Dictionary) -> bool: return item.kind == kind):
			sources.append(TREE_MESH_SOURCES[kind])
	for path: String in sources:
		if not FileAccess.file_exists(path):
			push_warning("缺少泰雷斯摆件资源：%s" % path)
			continue
		var models: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not models is Dictionary:
			push_warning("泰雷斯摆件资源无效：%s" % path)
			continue
		for kind: String in models:
			meshes[kind] = map.build_source_mesh(models[kind].surfaces)
	return meshes


static func contains_plains(terrain: Dictionary, point: Vector3) -> bool:
	if not terrain.has("plains"):
		return false
	var seam := south_edge(terrain)
	return point.z < seam and point.z >= seam - int(terrain.plains.rows) * float(terrain.step_z) \
		and absf(point.x - float(terrain.walk_x)) <= columns_each_side(terrain) * float(terrain.step_x)


static func columns_each_side(terrain: Dictionary) -> int:
	return int(terrain.plains.get("columns_each_side", COLUMNS_EACH_SIDE))


static func quest_walk_points(terrain: Dictionary, return_depth: float) -> PackedVector2Array:
	var markers: Dictionary = terrain.plains.quest_markers
	var npc := Vector2(markers.quest_npc.position[0], markers.quest_npc.position[2])
	var objective := Vector2(markers.objective.position[0], markers.objective.position[2])
	var x := float(terrain.walk_x)
	var seam := south_edge(terrain)
	var road := Vector2(x, seam - 70.0)
	# 绕过原榆树北侧，保留树干与粗枝碰撞。
	var elm_pass := Vector2(x - 24.0, seam - 101.0)
	var points := PackedVector2Array([road, npc, elm_pass, objective])
	if int(terrain.plains.rows) > 96:
		# 从采集点先向东绕过凹凸地形，预测与权威端用同一条验收路径。
		var bypass := objective + Vector2(4.0, 0.0)
		points.append(bypass)
		var inland := Vector2(bypass.x, seam - 184.0)
		points.append(inland)
		if columns_each_side(terrain) > 40:
			var bend := Vector2(bypass.x, seam - 224.0)
			points.append_array(PackedVector2Array([bend, Vector2(x - 75.0, bend.y), bend, inland]))
		points.append(bypass)
		points.append(objective)
	points.append_array(PackedVector2Array([elm_pass, npc, road, Vector2(x, seam + return_depth)]))
	return points


func build_collision(terrain: Dictionary) -> void:
	var surface := new_ground_surface()
	var rows := int(terrain.plains.rows)
	var columns := columns_each_side(terrain)
	add_ground_rows(surface, terrain, 0, rows, false, columns)
	finish_ground(surface, false)
	add_source_collision(terrain)
	var left := ground_vertex(terrain, -columns, rows)
	var right := ground_vertex(terrain, columns, rows)
	var length := south_edge(terrain) - left.z
	add_boundary(Vector3(left.x, 23.0, left.z + length / 2.0), Vector3(0.25, 24.0, length))
	add_boundary(Vector3(right.x, 23.0, right.z + length / 2.0), Vector3(0.25, 24.0, length))
	add_boundary(Vector3((left.x + right.x) / 2.0, 23.0, left.z), Vector3(right.x - left.x, 24.0, 0.25))
	if columns > COLUMNS_EACH_SIDE:
		var shoulder_width := (columns - COLUMNS_EACH_SIDE) * float(terrain.step_x)
		var shoulder_center := (columns + COLUMNS_EACH_SIDE) * float(terrain.step_x) / 2.0
		for side: float in [-1.0, 1.0]:
			add_boundary(Vector3(float(terrain.walk_x) + side * shoulder_center, 23.0, south_edge(terrain)),
				Vector3(shoulder_width, 24.0, 0.25))


func advance_scenery(terrain: Dictionary) -> bool:
	var rows := int(terrain.plains.rows)
	if next_row < rows:
		if ground_surface == null:
			ground_surface = new_ground_surface()
		var end := mini(next_row + ROWS_PER_FRAME, rows)
		add_ground_rows(ground_surface, terrain, next_row, end, true, columns_each_side(terrain))
		next_row = end
		return false
	if ground_surface != null:
		finish_ground(ground_surface, true)
		ground_surface = null
		add_source_collision(terrain)
		add_plains_marker(terrain)
		add_quest_markers(terrain)
		return false
	var placements: Array = terrain.plains.get("placements", [])
	if prop_meshes.is_empty():
		return true
	var last := mini(props_mounted + PROPS_PER_FRAME, placements.size())
	for index in range(props_mounted, last):
		var item: Dictionary = placements[index]
		var mesh: ArrayMesh = prop_meshes.get(item.kind)
		if mesh == null:
			continue
		var display := MeshInstance3D.new()
		display.name = str(item.name).replace(".", "_")
		display.mesh = mesh
		display.transform = Transform3D(Basis(as_point(item.basis[0]), as_point(item.basis[1]), as_point(item.basis[2])),
			as_point(item.position))
		add_child(display)
	props_mounted = last
	return props_mounted == placements.size()


func add_source_collision(terrain: Dictionary) -> void:
	add_object_collision(terrain.plains.get("object_collision", []))


func add_object_collision(points: Array) -> void:
	if points.is_empty():
		return
	var faces := PackedVector3Array()
	for xyz: Array in points:
		faces.append(as_point(xyz))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = "SourceObjects"
	body.add_child(collider)
	add_child(body)


func as_point(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])


func add_plains_marker(terrain: Dictionary) -> void:
	var marker := Label3D.new()
	marker.text = "泰雷斯平原"
	marker.position = ground_vertex(terrain, -2, 3) + Vector3.UP * 2.2
	marker.font_size = 42
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color("efdcac")
	add_child(marker)


func add_quest_markers(terrain: Dictionary) -> void:
	var markers: Dictionary = terrain.plains.get("quest_markers", {})
	for key: String in markers:
		add_quest_marker(key, as_point(markers[key].position))


func add_quest_marker(key: String, point: Vector3) -> void:
	var marker := Label3D.new()
	marker.text = "任务接取／交付点" if key == "quest_npc" else "猎物区"
	marker.position = point + Vector3.UP * (2.2 if key == "quest_npc" else 4.4)
	marker.font_size = 32
	marker.pixel_size = 0.008
	marker.outline_size = 5
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color("efdcac")
	add_child(marker)


func ground_vertex(terrain: Dictionary, offset: int, row: int) -> Vector3:
	var point := super.ground_vertex(terrain, clampi(offset, -COLUMNS_EACH_SIDE, COLUMNS_EACH_SIDE), ROWS)
	point.x = float(terrain.walk_x) + offset * float(terrain.step_x)
	var columns := columns_each_side(terrain)
	var stride := columns * 2 + 1
	var source_height := float(terrain.plains.heights[row * stride + offset + columns])
	# 第一排与猎场共顶点，之后平滑过渡到原入口高程。
	point.y = lerpf(point.y, 23.0 + source_height, smoothstep(0.0, 7.0, row))
	point.z -= row * float(terrain.step_z)
	return point
