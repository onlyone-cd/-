extends RefCounted

const SourceScenery = preload("res://source_scenery.gd")
const ROCKS := ["teress_rock_k01", "teress_rock_k02", SourceScenery.ROCK]
const SHRUB := "article_bush01"
# 每组围绕坡脚、次生林或沟边布置，主路由统一距离检查留净空。
const GROVES := [
	[Vector2(217, 177), Vector2(35, 17), 19],
	[Vector2(280, 157), Vector2(35, 18), 18],
	[Vector2(326, 193), Vector2(29, 18), 13],
	[Vector2(252, 251), Vector2(33, 21), 16],
	[Vector2(164, 191), Vector2(24, 23), 10],
	[Vector2(311, 110), Vector2(90, 37), 45],
	[Vector2(218, 107), Vector2(59, 33), 29],
]
const SHOULDERS := [
	[Vector2(211, 224), Vector2(25, 7)],
	[Vector2(223, 181), Vector2(32, 8)],
	[Vector2(263, 177), Vector2(25, 8)],
	[Vector2(272, 205), Vector2(25, 9)],
	[Vector2(305, 181), Vector2(19, 14)],
	[Vector2(313, 229), Vector2(11, 17)],
]
const RETURN_GROVES := [
	[Vector2(302, 307), Vector2(23, 17), 19],
	[Vector2(266, 343), Vector2(23, 17), 15],
	[Vector2(231, 378), Vector2(28, 13), 12],
]
const RETURN_SHOULDERS := [
	[Vector2(298, 299), Vector2(15, 13)],
	[Vector2(266, 328), Vector2(18, 12)],
	[Vector2(236, 359), Vector2(18, 10)],
	[Vector2(171, 391), Vector2(20, 12)],
]
# 工坊前沿留作交互空地，木栏、柴堆摆在侧后方。
const WORKSHOP_PROPS := [
	[Vector2(151, 377), SourceScenery.CAMP_FENCE, 1.0, PI * 0.5],
	[Vector2(153, 382), "rengot_firewood_k01", 1.05, 0.55],
	[Vector2(149, 385), "rengot_firewood_k01", 0.83, -0.2],
	[Vector2(154, 370), "teress_lantern_k01", 0.82, PI * 0.5],
	[Vector2(190, 377), "teress_lantern_k01", 0.85, PI * 0.5],
	[Vector2(270, 316), "teress_lantern_k01", 0.85, PI * 0.5],
]

var placements := {}
var tree_positions: Array[Vector2] = []
var scenery: SourceScenery


func prepare(world: Node3D) -> void:
	scenery = world.source_scenery
	var random := RandomNumberGenerator.new()
	random.seed = 278941
	for tree: Array in world.RIFT_TREES:
		tree_positions.append(tree[0])
	var groves := GROVES + RETURN_GROVES if world.rift_art else GROVES
	for grove: Array in groves:
		for index in range(grove[2]):
			var point := scatter(random, grove[0], grove[1])
			var clear := true
			for occupied: Vector2 in tree_positions:
				if point.distance_squared_to(occupied) < 18.0:
					clear = false
					break
			if not clear or not off_road(world, point, 8.0):
				continue
			var kind: String = SourceScenery.TREES[random.randi_range(0, SourceScenery.TREES.size() - 1)]
			store(world, point, kind, random.randf_range(12.0, 20.0), random.randf() * TAU, true, true, 0.30)
			tree_positions.append(point)
	var shoulders := SHOULDERS + RETURN_SHOULDERS if world.rift_art else SHOULDERS
	for zone: Array in shoulders:
		for index in range(44):
			var point := scatter(random, zone[0], zone[1])
			var shrub := index % 3 == 0
			if world.rift_art:
				# 几处碎石舌从坡脚伸向路边，中间保留连片草地。
				var center: Vector2 = zone[0] + Vector2(float(index % 4) * 7.0 - 10.5, float(index % 3) * 2.0 - 2.0)
				point = scatter(random, center, Vector2(5.4, 3.4))
			if not off_road(world, point, 4.5 if shrub else 3.4):
				continue
			var kind: String = SHRUB if shrub else ROCKS[index % ROCKS.size()]
			var size := random.randf_range(0.26, 0.68) if shrub else random.randf_range(0.07, 0.26)
			var inset := 0.06
			if world.rift_art and not shrub:
				size *= 0.74 if index % 5 != 0 else 1.06
				inset = 0.22 * size
			store(world, point, kind, size, random.randf() * TAU, false, false, inset)
	for ridge: Array in [[Vector2(220, 226), -0.45, 0.77], [Vector2(243, 181), 0.25, 0.74],
			[Vector2(284, 212), 1.22, 0.90], [Vector2(314, 217), 1.62, 0.68]]:
		var point: Vector2 = ridge[0]
		if off_road(world, point, 8.5):
			store(world, point, ROCKS[0], ridge[2], ridge[1], true, false, 0.85)
	if world.rift_art:
		for prop: Array in WORKSHOP_PROPS:
			if world.road_sample(prop[0]).x >= 3.8:
				store(world, prop[0], prop[1], prop[2], prop[3], true, false, 0.10)


func scatter(random: RandomNumberGenerator, center: Vector2, radii: Vector2) -> Vector2:
	var offset := Vector2.RIGHT.rotated(random.randf() * TAU) * sqrt(random.randf())
	return center + offset * radii


func off_road(world: Node3D, point: Vector2, clearance: float) -> bool:
	return world.road_sample(point).x >= clearance and point.distance_to(world.MINE) > 9.0 \
		and point.distance_to(world.HUNT) > 10.0 and point.distance_to(world.TOWER) > 12.0 \
		and point.distance_to(world.SMITH) > 15.0


func store(world: Node3D, point: Vector2, kind: String, size: float, yaw: float,
		visible_far: bool, tree: bool, inset: float) -> void:
	var id := Vector2i((point / world.CELL).floor())
	var transform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size),
		world.on_ground(point) - Vector3.UP * inset)
	if not placements.has(id):
		placements[id] = []
	placements[id].append({"kind": kind, "transform": transform, "visible_far": visible_far, "tree": tree})


func mount(parent: Node3D, id: Vector2i, distant: bool, forest: RefCounted) -> int:
	var groups := {}
	var count := 0
	for entry: Dictionary in placements.get(id, []):
		if distant and not entry.visible_far:
			continue
		if not groups.has(entry.kind):
			groups[entry.kind] = []
		groups[entry.kind].append(entry.transform)
		if not distant and entry.tree:
			forest.add_collider(parent, entry.transform.origin + Vector3.UP * 1.5, Vector3(0.48, 3, 0.48))
		elif not distant and entry.visible_far:
			var body := scenery.make_collision(entry.kind)
			body.transform = entry.transform
			parent.add_child(body)
		count += 1
	for kind: String in groups:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = scenery.models[kind]
		instances.instance_count = groups[kind].size()
		for index in range(instances.instance_count):
			instances.set_instance_transform(index, groups[kind][index])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		if distant or kind == SHRUB:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)
	return count
