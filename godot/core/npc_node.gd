## 村民 NPC
## 只是站着喘气 + 头顶名字，交互由玩家按 E 触发（WorldBase 提供最近 NPC 查询）。
class_name NpcNode
extends Node2D

var data: Dictionary = {}
var nname := ""
var npc_id := ""
var _t := 0.0

const LABEL_SIZE := 12

func setup(n: Dictionary) -> void:
	data = n
	position = Vector2(float(n["x"]), float(n["y"]))
	nname = String(n.get("name", "村民"))
	npc_id = String(n.get("id", ""))

func _ready() -> void:
	add_to_group("npc")
	_t = randf() * 6.0

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var look: Dictionary = data.get("look", {})
	var pal := Mobs.palette(String(data.get("pal", "merchant")))
	HumanDraw.draw(self, {
		"pal": pal,
		"look": look,
		"leg_swing": 0.0,
		"bob": sin(_t * 1.1) * 0.8,
		"sword_angle": 0.12,
		"scale": 1.0,
		"shadow_w": 16.0,
		"sprite_key": "npc_" + npc_id,
	})

	if nname != "":
		var f := Cfg.font_kai()
		var tw := f.get_string_size(nname, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
		# 名牌抬高到 -102 起：换了 102px 高的美术图后，-84 会压在头发上
		draw_rect(Rect2(-tw * 0.5 - 7.0, -102.0, tw + 14.0, 19.0),
			Color(0.149, 0.173, 0.141, 0.46))
		draw_string(f, Vector2(-tw * 0.5, -88.0), nname,
			HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color.html("#efe6d2"))
