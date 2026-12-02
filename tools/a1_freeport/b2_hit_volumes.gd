extends Node3D

const HIT_LAYER := 512
var volumes: Array[StaticBody3D]


func add_capsules(definition: Dictionary, instance_id: String, size_multiplier := 1.0) -> void:
	for capsule: Dictionary in definition.capsules:
		# 以落地点为原点，同时缩放胶囊端点和半径。
		var start := Vector3(capsule.a[0], capsule.a[1], capsule.a[2]) * size_multiplier
		var end := Vector3(capsule.b[0], capsule.b[1], capsule.b[2]) * size_multiplier
		var body := StaticBody3D.new()
		body.collision_layer = HIT_LAYER
		body.collision_mask = 0
		body.position = (start + end) * 0.5
		var shape := CapsuleShape3D.new()
		shape.radius = float(capsule.radius) * size_multiplier
		shape.height = (end - start).length() + 2.0 * shape.radius
		var collider := CollisionShape3D.new()
		collider.shape = shape
		if not start.is_equal_approx(end):
			collider.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
		body.set_meta("instance", instance_id)
		body.set_meta("horn", capsule.horn)
		body.add_child(collider)
		add_child(body)
		volumes.append(body)


func strike(from: Vector3, to: Vector3, target: String, broken: bool, map_mask: int) -> int:
	return trace(from, to, target, broken, map_mask).contact


func strike_capsule(origin: Vector3, aim: Vector2, source: Array, target: String,
		body_only: bool, map_mask: int) -> int:
	# 奇兵角色本地坐标以负 Y 为前方，Z 为高度。
	var forward := Vector3(aim.x, 0, aim.y)
	var right := Vector3(aim.y, 0, -aim.x)
	var start := origin + right * float(source[0]) - forward * float(source[1]) + Vector3.UP * float(source[2])
	var end := origin + right * float(source[3]) - forward * float(source[4]) + Vector3.UP * float(source[5])
	var shape := CapsuleShape3D.new()
	shape.radius = float(source[6])
	shape.height = start.distance_to(end) + 2.0 * shape.radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var basis := Basis.IDENTITY if start.is_equal_approx(end) else Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	query.transform = Transform3D(basis, (start + end) * 0.5)
	query.collision_mask = HIT_LAYER
	var space := get_world_3d().direct_space_state
	var contact := -1
	for hit: Dictionary in space.intersect_shape(query, 64):
		var body: StaticBody3D = hit.collider
		if body.get_meta("instance", "") != target or (body_only and body.get_meta("horn", false)):
			continue
		var cover := PhysicsRayQueryParameters3D.create(Vector3(origin.x, start.y, origin.z), body.global_position, map_mask)
		if space.intersect_ray(cover).is_empty():
			contact = maxi(contact, 1 if body.get_meta("horn", false) else 0)
	return contact


func trace(from: Vector3, to: Vector3, target: String, broken: bool, map_mask: int) -> Dictionary:
	var exclude: Array[RID] = []
	if broken:
		for body in volumes:
			if body.get_meta("horn") and body.get_meta("instance") == target:
				exclude.append(body.get_rid())
	# 同一射线按最近交点裁定，地图墙体和其他实体都会拦截。
	var query := PhysicsRayQueryParameters3D.create(from, to, map_mask | HIT_LAYER, exclude)
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {"from": from, "to": to, "contact": -1}
	var contact := -1
	if hit.collider.get_meta("instance", "") == target:
		contact = 1 if hit.collider.get_meta("horn", false) else 0
	return {"from": from, "to": hit.position, "contact": contact}
