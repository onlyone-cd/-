extends Node3D

const LAYOUT = preload("res://plains_chunk_layout.gd")
const PROPS = preload("res://plains_prop_lod.gd")
const MAX_REQUESTS := 1

var tiles: Array[Dictionary] = []
var states := {}
var digest: String
var requested := 0
var mounted_ground := 0
var mounted_detail := 0
var unloaded := 0
var missing_ground_frames := 0
var peak_ground := 0
var build_usec := 0
var failures := 0
var overview: Node3D
var overview_pending := false
var overview_failed := false
var overview_loads := 0
var overview_unloads := 0
var overview_tiles := {}
var lod_changes := 0
var mid_tiles_peak := 0
var far_tiles_peak := 0


func configure(terrain: Dictionary, shared_digest: String) -> void:
	tiles = LAYOUT.describe(terrain)
	digest = shared_digest


func advance(point: Vector2) -> void:
	var started := Time.get_ticks_usec()
	var candidates: Array[Dictionary] = []
	var pending := 0
	var active := 0
	var mounted_this_frame := false
	var closest := INF
	for tile: Dictionary in tiles:
		var id: String = tile.id
		var rect: Rect2 = tile.rect
		var distance := LAYOUT.horizontal_distance(rect, point)
		closest = minf(closest, distance)
		if not states.has(id):
			if distance <= LAYOUT.PRELOAD_METRES:
				candidates.append({"id": id, "distance": distance, "kind": "ground"})
			continue
		var state: Dictionary = states[id]
		var has_request: bool = state.has("path")
		if distance > LAYOUT.RELEASE_METRES:
			if state.has("ground"):
				state.ground.queue_free()
				state.erase("ground")
				unloaded += 1
				set_far_visible(id, true)
			if not has_request:
				states.erase(id)
				continue
		if has_request:
			var status := ResourceLoader.load_threaded_get_status(state.path)
			match status:
				ResourceLoader.THREAD_LOAD_LOADED:
					if distance > LAYOUT.RELEASE_METRES or not mounted_this_frame:
						var packed := ResourceLoader.load_threaded_get(state.path) as PackedScene
						state.erase("path")
						if distance > LAYOUT.RELEASE_METRES:
							states.erase(id)
							continue
						mounted_this_frame = mount_stage(id, state, packed)
					else:
						pending += 1
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					pending += 1
				_:
					mark_failed(id, state)
		if state.has("ground"):
			active += 1
			if distance <= LAYOUT.PRELOAD_METRES and not state.has("path") and not state.has("detail") and not state.has("failed"):
				candidates.append({"id": id, "distance": distance, "kind": "detail"})
	peak_ground = maxi(peak_ground, active)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.kind != b.kind:
			return a.kind == "ground"
		return float(a.distance) < float(b.distance))
	for candidate: Dictionary in candidates:
		if pending + int(overview_pending) >= MAX_REQUESTS:
			break
		var id: String = candidate.id
		var state: Dictionary = states.get_or_add(id, {})
		var path := LAYOUT.scene_path(id, candidate.kind)
		state.kind = candidate.kind
		if ResourceLoader.load_threaded_request(path, "PackedScene", false) != OK:
			mark_failed(id, state)
			continue
		state.path = path
		pending += 1
		requested += 1
	for tile: Dictionary in tiles:
		if tile.rect.has_point(point):
			if not states.get(tile.id, {}).has("ground"):
				missing_ground_frames += 1
			break
	update_overview(closest, mounted_this_frame, pending == 0)
	update_prop_lods(point)
	build_usec = maxi(build_usec, Time.get_ticks_usec() - started)


func mount_stage(id: String, state: Dictionary, packed: PackedScene) -> bool:
	if packed == null or packed.get_meta("source_sha256", "") != digest:
		mark_failed(id, state)
		return false
	var node := packed.instantiate() as Node3D
	if state.kind == "ground":
		add_child(node)
		state.ground = node
		mounted_ground += 1
		set_far_visible(id, false)
	elif state.has("ground"):
		state.ground.add_child(node)
		state.detail = true
		mounted_detail += 1
	return true


func update_overview(distance: float, near_mounted: bool, can_request: bool) -> void:
	var path := LAYOUT.scene_path(LAYOUT.FAR_ID, "far")
	if overview != null and distance > LAYOUT.FAR_RELEASE_METRES:
		overview.queue_free()
		overview = null
		overview_tiles.clear()
		overview_unloads += 1
	if overview_pending:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED and (not near_mounted or distance > LAYOUT.FAR_RELEASE_METRES):
			var packed := ResourceLoader.load_threaded_get(path) as PackedScene
			overview_pending = false
			if distance > LAYOUT.FAR_RELEASE_METRES:
				return
			if packed == null or packed.get_meta("source_sha256", "") != digest:
				mark_overview_failed()
				return
			overview = packed.instantiate() as Node3D
			add_child(overview)
			overview_loads += 1
			for root_tile: Node3D in overview.get_children():
				overview_tiles[str(root_tile.name)] = {"terrain": root_tile.get_node("Terrain"),
					"mid": root_tile.get_node("MidProps"), "far": root_tile.get_node("FarProps"), "tier": ""}
			for id: String in states:
				if states[id].has("ground"):
					set_far_visible(id, false)
		elif status in [ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE]:
			mark_overview_failed()
	elif can_request and overview == null and not overview_failed and distance <= LAYOUT.FAR_PRELOAD_METRES:
		overview_pending = ResourceLoader.load_threaded_request(path, "PackedScene", false) == OK
		if not overview_pending:
			mark_overview_failed()


func set_far_visible(id: String, visible_now: bool) -> void:
	if overview_tiles.has(id):
		overview_tiles[id].terrain.visible = visible_now


func update_prop_lods(point: Vector2) -> void:
	if overview_tiles.is_empty():
		return
	var mid_count := 0
	var far_count := 0
	for tile: Dictionary in tiles:
		var id: String = tile.id
		var proxy: Dictionary = overview_tiles[id]
		var threshold := PROPS.MID_EXIT if proxy.tier == "mid" else PROPS.MID_ENTER
		var distance := LAYOUT.horizontal_distance(tile.rect, point)
		var tier := "mid" if distance <= threshold else "far"
		if states.get(id, {}).has("detail"):
			tier = "near"
		if proxy.tier != tier:
			proxy.mid.visible = tier == "mid"
			proxy.far.visible = tier == "far"
			proxy.tier = tier
			lod_changes += 1
		mid_count += int(tier == "mid" and proxy.mid.get_meta("placements", 0) > 0)
		far_count += int(tier == "far" and proxy.far.get_meta("placements", 0) > 0)
	mid_tiles_peak = maxi(mid_tiles_peak, mid_count)
	far_tiles_peak = maxi(far_tiles_peak, far_count)


func mark_overview_failed() -> void:
	overview_pending = false
	overview_failed = true
	failures += 1
	push_error("泰雷斯远景地形加载失败。请重烘焙任务走面包。")


func mark_failed(id: String, state: Dictionary) -> void:
	state.erase("path")
	state.failed = true
	failures += 1
	push_error("泰雷斯区块加载失败：%s / %s。请重烘焙任务走面包。" % [id, state.kind])


func metrics() -> Dictionary:
	return {"requests": requested, "ground": mounted_ground, "detail": mounted_detail, "unloaded": unloaded,
		"missing_ground_frames": missing_ground_frames, "peak_ground": peak_ground, "pending_or_active": states.size(),
		"update_max_ms": build_usec / 1000.0, "failures": failures,
		"overview_loads": overview_loads, "overview_unloads": overview_unloads, "overview_visible": overview != null,
		"lod_changes": lod_changes, "mid_tiles_peak": mid_tiles_peak, "far_tiles_peak": far_tiles_peak}
