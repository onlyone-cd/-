extends RefCounted

const PLAINS = preload("res://plains_entry.gd")
const CELLS := 40
const PRELOAD_METRES := 24.0
const RELEASE_METRES := 34.0
const FAR_PRELOAD_METRES := 80.0
const FAR_RELEASE_METRES := 100.0
const FAR_ID := "F_0107_01"


static func describe(terrain: Dictionary) -> Array[Dictionary]:
	var columns := PLAINS.columns_each_side(terrain)
	var rows := int(terrain.plains.rows)
	var x := float(terrain.walk_x)
	var z := PLAINS.south_edge(terrain)
	var step := Vector2(float(terrain.step_x), float(terrain.step_z))
	var tiles: Array[Dictionary] = []
	# 中间两列继续沿用旧坐标与 ID。向两侧扩出的各半块使用新列号。
	var spans := [Vector3i(-CELLS, 0, 0), Vector3i(0, CELLS, 1)]
	if columns > CELLS:
		spans.append(Vector3i(-columns, -CELLS, 2))
		spans.append(Vector3i(CELLS, columns, 3))
	for row in range(0, rows, CELLS):
		for span: Vector3i in spans:
			var count := Vector2i(span.y - span.x, mini(CELLS, rows - row))
			var cell := Rect2i(Vector2i(span.x, row), count)
			var size := Vector2(count) * step
			var rect := Rect2(Vector2(x + span.x * step.x, z - (row + count.y) * step.y), size)
			var id := "F_0107_01_C%02d_R%02d" % [span.z, row / CELLS]
			tiles.append({"id": id, "cells": cell, "rect": rect})
	return tiles


static func scene_path(id: String, stage: String) -> String:
	return "%s/%s_%s.scn" % [scene_directory(), id, stage]


static func scene_directory() -> String:
	if west_enabled():
		return "res://plains_west_chunks"
	return "res://plains_inland_chunks" if inland_enabled() else "res://plains_quest_chunks"


static func inland_enabled() -> bool:
	return "--play-plains-inland" in OS.get_cmdline_user_args()


static func west_enabled() -> bool:
	return "--play-plains-west" in OS.get_cmdline_user_args()


static func horizontal_distance(rect: Rect2, point: Vector2) -> float:
	return point.distance_to(point.clamp(rect.position, rect.end))
