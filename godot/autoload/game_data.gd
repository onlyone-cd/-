## 全局玩家数据
## 常驻 autoload，跨场景不丢。存档只需序列化这里的字段。
extends Node

signal hp_changed(cur: float, maxv: float)
signal qi_changed(cur: int, need: int)
signal money_changed(amount: int)
signal realm_changed(level: int)
signal bag_changed()

const REALM_NAMES := ["初学", "入门", "熟稔", "精通", "化境", "宗师", "大宗师"]
const QI_STEP := [5, 15, 30, 50, 60, 80]

## 物品表。glyph 是格子里的大字——图标素材还没配齐，先用单字顶，
## 换图标只要把这里换成 texture 路径，UI 不用动。
const ITEMS := {
	"pill_hp": {"name": "疗伤丹", "kind": "use", "glyph": "丹",
		"color": "#b4462f", "desc": "服下即回复 70 点气血"},
	"pill_qi": {"name": "聚气散", "kind": "use", "glyph": "散",
		"color": "#5f7d5c", "desc": "回复 20 点元气"},
	"hide": {"name": "兽皮", "kind": "mat", "glyph": "皮",
		"color": "#8a6a3a", "desc": "寻常野兽的皮毛，铁匠收"},
	"bamboo": {"name": "青竹枝", "kind": "mat", "glyph": "竹",
		"color": "#4e7a4a", "desc": "林中折下的竹枝"},
	"stone": {"name": "碎石", "kind": "mat", "glyph": "石",
		"color": "#7a7c74", "desc": "随处可见的石块"},
}

const BAG_SIZE := 24

var hp := 100.0
var hp_max := 100.0
var qi := 0
var realm := 0
var money := 0

## 背包：固定 24 格，null 表示空格。每格 {"id": String, "n": int}
var bag: Array = []

## 记录玩家进出门的朝向：从洞窟出来时脸朝外，别一出来就背对
var last_dir := Vector2.DOWN

func _ready() -> void:
	reset()

func reset() -> void:
	hp_max = 100.0
	hp = hp_max
	qi = 0
	realm = 0
	money = 0
	last_dir = Vector2.DOWN
	bag = []
	bag.resize(BAG_SIZE)
	# 开局给两颗丹药，玩家在第一次濒死前就能体会到"背包有用"
	bag_add("pill_hp", 2)
	bag_add("pill_qi", 1)
	emit_all()

func emit_all() -> void:
	hp_changed.emit(hp, hp_max)
	qi_changed.emit(qi, qi_need())
	money_changed.emit(money)
	realm_changed.emit(realm)

func qi_need() -> int:
	return QI_STEP[clampi(realm, 0, QI_STEP.size() - 1)]

func realm_name() -> String:
	return REALM_NAMES[clampi(realm, 0, REALM_NAMES.size() - 1)]

func damage(amount: float) -> void:
	hp = maxf(0.0, hp - amount)
	hp_changed.emit(hp, hp_max)

func heal(amount: float) -> void:
	hp = minf(hp_max, hp + amount)
	hp_changed.emit(hp, hp_max)

func add_money(n: int) -> void:
	money = maxi(0, money + n)
	money_changed.emit(money)

func add_qi(n: int) -> void:
	qi += n
	while realm < QI_STEP.size() - 1 and qi >= qi_need():
		qi -= qi_need()
		realm += 1
		realm_changed.emit(realm)
	qi_changed.emit(qi, qi_need())

func money_text() -> String:
	var g := money / 1000
	var s := (money % 1000) / 10
	var c := money % 10
	if g > 0:
		return "%d两%d钱" % [g, s]
	if s > 0:
		return "%d钱%d文" % [s, c]
	return "%d文" % c

# ── 背包 ────────────────────────────────────────────────────
## 先往同类堆里塞，塞不下再占空格。返回实际装进去的数量。
func bag_add(id: String, n: int = 1) -> int:
	if n <= 0 or not ITEMS.has(id):
		return 0
	var left := n
	if bag.size() < BAG_SIZE:
		bag.resize(BAG_SIZE)
	for i in range(BAG_SIZE):
		if left <= 0:
			break
		var s = bag[i]
		if s == null:
			continue
		if String(s["id"]) != id:
			continue
		var room := 99 - int(s["n"])
		if room <= 0:
			continue
		var take := mini(room, left)
		s["n"] = int(s["n"]) + take
		left -= take
	for i in range(BAG_SIZE):
		if left <= 0:
			break
		if bag[i] != null:
			continue
		var take2 := mini(99, left)
		bag[i] = {"id": id, "n": take2}
		left -= take2
	bag_changed.emit()
	return n - left

func bag_count(id: String) -> int:
	var c := 0
	for s in bag:
		if s != null and String(s["id"]) == id:
			c += int(s["n"])
	return c

func bag_remove(id: String, n: int = 1) -> bool:
	if bag_count(id) < n:
		return false
	var left := n
	for i in range(BAG_SIZE):
		if left <= 0:
			break
		var s = bag[i]
		if s == null or String(s["id"]) != id:
			continue
		var take := mini(int(s["n"]), left)
		s["n"] = int(s["n"]) - take
		left -= take
		if int(s["n"]) <= 0:
			bag[i] = null
	bag_changed.emit()
	return true

## 用掉一格。只能对 kind=use 的生效。
func bag_use_slot(i: int) -> String:
	if i < 0 or i >= bag.size():
		return ""
	var s = bag[i]
	if s == null:
		return ""
	var id := String(s["id"])
	var info: Dictionary = ITEMS.get(id, {})
	if String(info.get("kind", "")) != "use":
		return ""
	match id:
		"pill_hp":
			if hp >= hp_max:
				return "气血已满，不必浪费。"
			heal(70.0)
		"pill_qi":
			add_qi(20)
		_:
			return ""
	bag_remove(id, 1)
	return "服下%s。" % String(info.get("name", ""))

## 第一个可用的药品格子，没有就返回 -1
func first_usable_slot() -> int:
	for i in range(bag.size()):
		var s = bag[i]
		if s == null:
			continue
		if String(ITEMS.get(String(s["id"]), {}).get("kind", "")) == "use":
			return i
	return -1
