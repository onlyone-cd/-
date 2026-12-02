extends RefCounted

const SECTOR_METRES := 30.0
const HUGE_SECTORS := 4
const NAME_METRES := 25.0
const FADE_SECONDS := 3.0
const RELEASE_SECONDS := 5.0


static func sector(point: Vector3) -> Vector2i:
	# 参考服的 XY 地面对应样板 X／-Z，连续世界固定使用同一网格原点。
	return Vector2i(floori(point.x / SECTOR_METRES), floori(-point.z / SECTOR_METRES))


static func contains(observer: Vector3, target: Vector3, huge: bool) -> bool:
	var delta := sector(target) - sector(observer)
	var span := HUGE_SECTORS if huge else 1
	# 对应参考服 GetDeltaSectorsImpl 的左闭右开格区间。
	return delta.x >= -span and delta.x < span * 2 and delta.y >= -span and delta.y < span * 2


static func visible_instances(observer: Vector3, instances: Dictionary) -> Dictionary:
	var visible := {}
	for id: String in instances:
		var instance: Dictionary = instances[id]
		if contains(observer, instance.position, instance.huge):
			visible[id] = instance
	return visible
