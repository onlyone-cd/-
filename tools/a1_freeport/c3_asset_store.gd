extends RefCounted

const SCHEMA := 5
const OBJECT_FIELDS := ["inventories", "equipment", "gold", "slots", "tutorials", "rewards", "commands", "resolved_events"]
const COUNTERS := ["sequence", "equipment_sequence", "combat_sequence", "remaining_normal_wave"]
var path: String
var revision := 0


func load_state() -> Dictionary:
	var first := read_copy(path)
	var second := read_copy(path + ".backup")
	if first.is_empty() and second.is_empty():
		return {"ok": not (FileAccess.file_exists(path) or FileAccess.file_exists(path + ".backup")), "state": {}}
	# 未知新版本必须停止，避免旧版本用历史镜像覆盖新数据。
	if first.get("unsupported", false) or second.get("unsupported", false):
		return {"ok": false, "state": {}}
	if not first.is_empty() and not second.is_empty() and first.revision == second.revision and first.state != second.state:
		return {"ok": false, "state": {}}
	var selected := first if first.get("revision", 0) >= second.get("revision", 0) else second
	revision = int(selected.revision)
	print("C3_SAVE_LOAD ", JSON.stringify({"revision": revision, "schema": selected.schema,
		"redundant": not first.is_empty() and not second.is_empty() and first.revision == second.revision}))
	return {"ok": true, "state": selected.state}


func read_copy(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not envelope is Dictionary or not whole_number(envelope.get("revision")) or envelope.revision < 1 \
			or not whole_number(envelope.get("schema")) or not envelope.get("payload") is String:
		return {}
	var stamp := "%d:%d:%s" % [envelope.schema, envelope.revision, envelope.payload]
	if envelope.get("sha256") != stamp.sha256_text():
		return {}
	if int(envelope.schema) > SCHEMA:
		return {"unsupported": true}
	var state: Variant = JSON.parse_string(envelope.payload)
	if not state is Dictionary or int(envelope.schema) < 1:
		return {}
	for field: String in OBJECT_FIELDS:
		if not state.get(field) is Dictionary:
			return {}
	for field: String in COUNTERS:
		if not whole_number(state.get(field)):
			return {}
	var regional_quests: Variant = state.get("regional_quests", {})
	if not regional_quests is Dictionary or not regional_quests.values().all(func(progress): return progress in ["active", "completed"]):
		return {}
	var growth: Variant = state.get("growth", {})
	if not growth is Dictionary:
		return {}
	for progress: Variant in growth.values():
		if not progress is Dictionary or not progress.get("mastery") is Dictionary \
			or not progress.get("learned") is Dictionary or not whole_number(progress.get("level")):
			return {}
		if not progress.mastery.values().all(whole_number) or not progress.learned.values().all(whole_number):
			return {}
		var skill_mastery: Variant = progress.get("skill_mastery", {})
		if not skill_mastery is Dictionary or not skill_mastery.values().all(whole_number):
			return {}
		var equipment_effects: Variant = progress.get("equipment_effects", {})
		if not equipment_effects is Dictionary:
			return {}
		for timer in equipment_effects.values():
			if not timer is Dictionary or not whole_number(timer.get("active_until_ms")) or not whole_number(timer.get("ready_at_ms")):
				return {}
		if not whole_number(progress.get("common_xp", 0)):
			return {}
		if not whole_number(progress.get("pending", 0)) or progress.get("trial_state", "") not in ["", "active", "ready", "completed"]:
			return {}
		if progress.has("owned_weapons"):
			if not progress.owned_weapons is Dictionary or not progress.has("weapons") \
					or not progress.owned_weapons.values().all(func(held): return held is bool and held):
				return {}
			if not progress.get("weapons") is Dictionary \
					or not progress.weapons.values().all(func(source): return source in ["book", "legacy"]):
				return {}
		elif progress.has("weapons") and (not progress.weapons is Dictionary \
				or not progress.weapons.values().all(func(source): return source in ["starter", "book"])):
			return {}
		if progress.has("weapons") and (not progress.weapons is Dictionary or not progress.get("weapon_id") is String \
			or not stored_weapon_valid(progress, progress.weapon_id)):
			return {}
		var presets: Variant = progress.get("equipment_presets", {})
		if not presets is Dictionary:
			return {}
		for weapon: String in presets:
			var preset: Variant = presets[weapon]
			if not progress.get("weapons", {}).has(weapon) or not preset is Dictionary \
					or not preset.values().all(func(id): return id is String and not id.is_empty()):
				return {}
		var capacity: Variant = progress.get("equipment_loadout_capacity", 3)
		var loadouts: Variant = progress.get("equipment_loadouts", {})
		var preferred: Variant = progress.get("preferred_loadouts", {})
		if not whole_number(capacity) or capacity < 3 or not loadouts is Dictionary or not preferred is Dictionary:
			return {}
		for number: String in loadouts:
			var entry: Variant = loadouts[number]
			if not number.is_valid_int() or number != str(int(number)) or int(number) < 1 or int(number) > capacity \
					or not entry is Dictionary or not entry.get("slots") is Dictionary \
					or not stored_weapon_valid(progress, entry.get("weapon_id")) \
					or not entry.slots.values().all(func(id): return id is String and not id.is_empty()):
				return {}
		for weapon: String in preferred:
			if not preferred[weapon] is String:
				return {}
	if not state.get("workshop_open") is bool:
		return {}
	if int(envelope.schema) == 1:
		state.positions = {}
	if not state.get("positions") is Dictionary:
		return {}
	for point in state.positions.values():
		if not point is Array or point.size() != 3 or not point.all(func(axis): return whole_number(absf(axis)) if axis is float or axis is int else false):
			return {}
	return {"schema": envelope.schema, "revision": envelope.revision, "state": state}


func stored_weapon_valid(progress: Dictionary, weapon: Variant) -> bool:
	if progress.has("owned_weapons"):
		return progress.owned_weapons.has(weapon)
	return progress.get("weapons", {}).has(weapon) \
		or (progress.get("flow_kits_granted") == true and weapon in ["W_0001", "W_0002"])


func commit(state: Dictionary) -> bool:
	var next := revision + 1
	var schema := SCHEMA if not state.get("growth", {}).is_empty() else 2
	var payload := JSON.stringify(state)
	var stamp := "%d:%d:%s" % [schema, next, payload]
	var encoded := JSON.stringify({"schema": schema, "revision": next, "payload": payload, "sha256": stamp.sha256_text()})
	var first := path
	var second := path + ".backup"
	# 先更新较旧或损坏的副本，第二份更新期间始终还留有已校验的副本。
	if read_copy(first).get("revision", 0) > read_copy(second).get("revision", 0):
		first = path + ".backup"
		second = path
	if not replace_copy(first, encoded, next) or not replace_copy(second, encoded, next):
		return false
	revision = next
	return true


func replace_copy(destination: String, encoded: String, expected: int) -> bool:
	var temporary := destination + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(encoded)
	file.flush()
	file.close()
	if read_copy(temporary).get("revision", 0) != expected:
		return false
	if FileAccess.file_exists(destination) and DirAccess.remove_absolute(destination) != OK:
		return false
	return DirAccess.rename_absolute(temporary, destination) == OK


func whole_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 \
		and value <= 9007199254740991 and value == floorf(value)
