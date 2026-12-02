extends SceneTree

const INTEREST = preload("res://monster_interest.gd")


func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var plain: Dictionary = config.definitions.normal
	var large: Dictionary = config.definitions.elite
	var origin := Vector3(0.0, 23.0, 0.0)
	var near := Vector3(30.0, 23.0, -30.0)
	var distant := Vector3(60.0, 23.0, -60.0)
	var huge_east_limit := Vector3(240.0, 23.0, 0.0)
	var huge_west_limit := Vector3(-120.0, 23.0, 0.0)
	var ok := not bool(plain.huge) and bool(large.huge)
	ok = ok and INTEREST.contains(origin, near, plain.huge)
	ok = ok and not INTEREST.contains(origin, distant, plain.huge)
	ok = ok and INTEREST.contains(origin, distant, large.huge)
	ok = ok and INTEREST.contains(origin, huge_east_limit - Vector3(0.01, 0.0, 0.0), large.huge)
	ok = ok and not INTEREST.contains(origin, huge_east_limit, large.huge)
	ok = ok and INTEREST.contains(origin, huge_west_limit, large.huge)
	ok = ok and not INTEREST.contains(origin, huge_west_limit - Vector3(0.01, 0.0, 0.0), large.huge)
	var group := {"first": {"position": origin, "huge": false}, "second": {"position": near, "huge": false},
		"giant": {"position": distant, "huge": true}}
	var before := INTEREST.visible_instances(origin, group)
	var after := INTEREST.visible_instances(distant, group)
	ok = ok and before.size() == 3 and after.size() == 2 and after.has("second") and after.has("giant")
	print("MONSTER SECTORS ", "PASS" if ok else "FAIL", " normal=", plain.source_id, " huge=", large.source_id)
	quit(0 if ok else 1)
