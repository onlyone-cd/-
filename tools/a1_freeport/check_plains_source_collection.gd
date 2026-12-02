extends SceneTree

const COLLECTION = preload("res://plains_source_collection.gd")


func _initialize() -> void:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://shared_collision_plains_inland.json"))
	var payload: Dictionary = JSON.parse_string(file.payload)
	var hunt: Dictionary = payload.terrain.plains.source_hunt
	var rule: Dictionary = hunt.collection
	var ids := {}
	var beyond_old_edge := 0
	var seam := float(payload.terrain.z_offset) - 25 * float(payload.terrain.step_z)
	for spawn: Dictionary in hunt.spawns:
		ids[spawn.source_id] = true
		beyond_old_edge += int(seam - float(spawn.position[2]) > 150.0)
	var ok: bool = hunt.quest_id == "Q_107081" and hunt.loot_id == "107003" and rule.destroy_item == "10019" \
		and rule.required == 4 and rule.rate == 90 and rule.quantity == 1 and ids.size() == hunt.spawns.size() and beyond_old_edge > 0
	ok = ok and COLLECTION.drop_quantity(rule, false, true, 0, 0, 0.0) == 0
	ok = ok and COLLECTION.drop_quantity(rule, true, false, 0, 0, 0.0) == 0
	ok = ok and COLLECTION.drop_quantity(rule, true, true, 3, 0, 90.0) == 1
	ok = ok and COLLECTION.drop_quantity(rule, true, true, 3, 0, 90.01) == 0
	ok = ok and COLLECTION.drop_quantity(rule, true, true, 3, 1, 0.0) == 0
	ok = ok and COLLECTION.drop_quantity(rule, true, true, 4, 0, 0.0) == 0
	var inventory := {"I_00010019": 3, "I_00058170": 1}
	ok = ok and not COLLECTION.consume_on_delivery(rule, inventory) and inventory.I_00010019 == 3
	inventory.I_00010019 = 4
	ok = ok and COLLECTION.consume_on_delivery(rule, inventory) and inventory == {"I_00058170": 1}
	print("PLAINS SOURCE COLLECTION ", "PASS" if ok else "FAIL", " spawns=", ids.size(), " inland=", beyond_old_edge)
	quit(0 if ok else 1)
