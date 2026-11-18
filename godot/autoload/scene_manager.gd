## 场景管理器
## ─────────────────────────────────────────────────────────────
## 这是本版最关键的一处重构。Web 原型里 tiles/props/刷怪/玩家全是
## 全局变量，物理上只能有一张图；这里拆成：
##
##   Main（常驻）
##     ├─ WorldContainer  ← 只换这里面的东西
##     ├─ Player          ← 常驻，跨场景不销毁（数据不丢、过场快）
##     └─ Hud             ← 常驻
##
## 换地图 = 卸掉 WorldContainer 的旧子节点 + 装新场景 + 把玩家挪到入口点。
## 城池、副本、洞窟、秘境全部走这一条路径，加新图只需在 WORLDS 里登记。
extends Node

signal world_loaded(world_id: String)
signal world_will_change(world_id: String)

const WORLDS := {
	"village": "res://scenes/village.tscn",
	"cave": "res://scenes/cave.tscn",
}

var current_world := ""
var pending_entry := "default"

var _container: Node = null
var _fade: ColorRect = null
var _busy := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.043, 0.055, 0.043, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	layer.add_child(_fade)

## Main 在 _ready 里调用，注册世界容器
func register_container(node: Node) -> void:
	_container = node

func world_root() -> Node:
	return _container

## 切场景。entry 对应场景里的 Marker2D 命名（Node2D 组 "entry"）。
func load_world(id: String, entry: String = "default", instant: bool = false) -> void:
	if _busy:
		push_warning("场景切换尚未完成，忽略本次请求: " + id)
		return
	if not WORLDS.has(id):
		push_error("未登记的世界 id: " + id)
		return
	var path: String = WORLDS[id]
	if not ResourceLoader.exists(path):
		push_error("世界场景文件不存在: " + path)
		return
	if _container == null:
		push_error("世界容器未注册，先调用 register_container()")
		return

	_busy = true
	world_will_change.emit(id)

	if not instant:
		await fade_out(0.22)

	for c in _container.get_children():
		c.queue_free()
	await get_tree().process_frame

	var packed: PackedScene = load(path)
	var inst: Node = packed.instantiate()
	_container.add_child(inst)
	current_world = id
	pending_entry = entry

	# 等一帧让世界的 _ready 跑完（生成地形/道具/刷怪），再放人进去
	await get_tree().process_frame
	await get_tree().process_frame

	world_loaded.emit(id)

	if not instant:
		await fade_in(0.22)
	_busy = false

func fade_out(dur: float) -> void:
	_fade.visible = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, dur)
	await tw.finished

func fade_in(dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, dur)
	await tw.finished
	_fade.visible = false

func is_busy() -> bool:
	return _busy

## 找场景里的入口点。没有对应名字就退到 entry_default，再没有就用原点。
func find_entry(world: Node, entry: String) -> Vector2:
	if world == null:
		return Vector2.ZERO
	for n in world.get_tree().get_nodes_in_group("entry"):
		if not world.is_ancestor_of(n):
			continue
		var nm: String = String(n.name)
		if nm == "entry_" + entry:
			return (n as Node2D).global_position
	for n2 in world.get_tree().get_nodes_in_group("entry"):
		if not world.is_ancestor_of(n2):
			continue
		if String(n2.name) == "entry_default":
			return (n2 as Node2D).global_position
	return Vector2.ZERO
