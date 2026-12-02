extends Node3D

# 两区块门线与滞回仅用于自由港联机验证。服务端始终保留完整碰撞。
const PRELOAD_DISTANCE := 12.0
const RELEASE_DISTANCE := 20.0
const INNER_LAYER := 256
var world: Node3D
var seam_row: int
var seam_z: float
var inner_faces: Array = []
var inner: Node3D
var inner_ready := false
var markers := {}
var camera: Camera3D
var loads := 0
var unloads := 0
var monster_id: String
var monster_mounts := 0
var saw_pair := false
var unload_verified := false


func setup(points: Array) -> void:
	world = get_parent()
	seam_row = world.data.seam + 3
	seam_z = world.data.z_offset + seam_row * world.data.step_z
	# 横跨接缝的整三角形进入两侧，避免切面丢失墙或走面。
	var outside: Array = []
	for index in range(0, points.size(), 3):
		var face := points.slice(index, index + 3)
		if minf(face[0][2], minf(face[1][2], face[2][2])) <= seam_z:
			outside.append_array(face)
		if maxf(face[0][2], maxf(face[1][2], face[2][2])) >= seam_z:
			inner_faces.append_array(face)
	var outer := Node3D.new()
	outer.name = "OuterChunk"
	add_child(outer)
	world.add_terrain(0, seam_row, outer)
	world.add_raw_walk_collision(outside, world.CL2_LAYER, outer)
	if DisplayServer.get_name() != "headless":
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 30.0
		add_child(camera)
		camera.current = true


func update_view(positions: Dictionary, local_id: String, monster: Dictionary) -> bool:
	if not positions.has(local_id):
		return true
	var local := from_cm(positions[local_id])
	if local.z >= seam_z and not inner_ready:
		push_error("B1 区块未就绪：角色 Z=%s，接缝 Z=%s" % [local.z, seam_z])
		return false
	if inner == null and local.z >= seam_z - PRELOAD_DISTANCE:
		load_inner()
	elif inner != null and local.z < seam_z - RELEASE_DISTANCE:
		inner.queue_free()
		inner = null
		inner_ready = false
		unloads += 1
		print("B1_CHUNK_UNLOADED ", local_id)
		verify_unloaded()
	for id: String in positions:
		var point := from_cm(positions[id])
		show_marker(id, point, Color.SKY_BLUE if id == local_id else Color.GOLD, point.z < seam_z or inner_ready)
	if markers.has("test_a") and markers.has("test_b"):
		saw_pair = true
	for id: String in markers.keys():
		if id != monster_id and not positions.has(id):
			show_marker(id, Vector3.ZERO, Color.WHITE, false)
	var id: String = monster.id
	if not monster_id.is_empty() and monster_id != id:
		return false
	monster_id = id
	if inner_ready and not markers.has(id):
		monster_mounts += 1
		print("B1_MONSTER_VISIBLE ", local_id, " ", id)
	show_marker(id, from_cm(monster.position), Color.TOMATO, inner_ready)
	if camera != null:
		camera.position = local + Vector3(-14, 17, -12)
		camera.look_at(local + Vector3(0, 0, 3))
	return true


func load_inner() -> void:
	inner = Node3D.new()
	inner.name = "InnerChunk"
	var loading := inner
	add_child(inner)
	world.add_terrain(seam_row, int(world.data.height) - 1, inner)
	world.add_raw_walk_collision(inner_faces, INNER_LAYER, inner)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if inner != loading:
		return
	var hit := inner_floor_hit()
	inner_ready = not hit.is_empty() and inner.is_ancestor_of(hit.collider)
	if inner_ready:
		loads += 1
		print("B1_CHUNK_READY ", hit.position)
	else:
		push_error("B1 已挂载区块没有在门内采样点命中碰撞")


func verify_unloaded() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	unload_verified = inner == null and inner_floor_hit().is_empty()
	if unload_verified:
		print("B1_CHUNK_COLLISION_REMOVED")


func inner_floor_hit() -> Dictionary:
	var check := Vector3(world.data.walk_x, 26.0, seam_z + 2.0)
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(check, check - Vector3.UP * 7.0, INNER_LAYER))


func show_marker(id: String, point: Vector3, color: Color, shown: bool) -> void:
	if not shown:
		if markers.has(id):
			markers[id].queue_free()
			markers.erase(id)
		return
	if not markers.has(id):
		var marker := MeshInstance3D.new()
		var shape := CapsuleMesh.new()
		shape.radius = 0.35
		shape.height = 1.8
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		marker.mesh = shape
		marker.material_override = material
		add_child(marker)
		markers[id] = marker
	markers[id].position = point + Vector3.UP * 0.9


func from_cm(point: Array) -> Vector3:
	return Vector3(point[0], point[1], point[2]) / 100.0
