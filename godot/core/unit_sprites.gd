## 角色美术图（玩家 / NPC / 怪物共用）
## ─────────────────────────────────────────────────────────────
## 有图就用图，没图自动回退到矢量程序画。
## 所以你只要把 PNG 按名字丢进 assets/units/，下次跑就是新美术，
## 不需要改任何代码，也不用管哪些还没画完——缺的那几个继续用矢量画。
##
## 文件命名：assets/units/<key>.png
##   player.png  玩家
##   dog.png     泼皮          wilddog.png  野狗
##   bandit.png  山贼          snake.png    青环蛇
##   rogue.png   流寇          boar.png     獠牙山猪
##   blade.png   黑风刀客      bear.png     黑熊
##   elite.png   山匪教头      cutter.png   断刀客
##   chief.png   山匪头目      lord.png     黑风寨主
##   npc_smith.png / npc_herb.png / npc_elder.png / npc_inn.png / npc_master.png
##
## 尺寸约定（美术需要遵守的只有两条）：
##   1) 图片底边 = 人物脚底，脚底贴画布下沿（留 4% 内边距）
##   2) 人物朝右。朝左由代码镜像，不用画两张
class_name UnitSprites
extends RefCounted

const DIR := "res://assets/units/"

## 人形默认显示高度（世界像素）。矢量画从脚底到头顶约 86，加发型到 100 出头。
const HUMAN_H := 102.0

## 四足 / 蛇形不能按高度对齐（蛇又长又矮），按宽度定才不变形。
## Vector2(宽, 0) → 按宽度缩放；Vector2(0, 高) → 按高度缩放。
const SIZES := {
	"wilddog": Vector2(48, 0),
	"snake": Vector2(70, 0),
	# 野猪立绘按 54 宽画出来只有玩家腰那么高，实际山猪该到人胸口
	"boar": Vector2(88, 0),
	"bear": Vector2(62, 0),
}

static var _cache: Dictionary = {}

## ── 多帧动画（横条精灵表）────────────────────────────────────
## 素材来自 Pixel Frog 的 Pixel Adventure 包（免费可商用，禁 NFT）。
## 每条 PNG 是横向等宽帧序列，帧数 = 宽 / fw，不用另外记。
## left = 原图朝左。这套素材全部朝左，所以游戏里朝右时要镜像。
##
## ⚠ 默认关闭。这套像素图和玩家/野猪的水墨立绘不是一个画风，
## 混在一起像两个游戏拼起来（野狗会变成一只粉色像素兔子）。
## 关掉后统一走 MobNode 里的矢量画，至少风格自洽。
## 以后拿到水墨风的行走帧，改回 true 即可切回来。
const USE_ANIM := false

const ANIM := {
	"dog":     {"fw": 34.0, "fh": 44.0, "h": 50.0, "left": true},
	"wilddog": {"fw": 64.0, "fh": 32.0, "h": 44.0, "left": true},
	"boar":    {"fw": 36.0, "fh": 30.0, "h": 54.0, "left": true},
	"bear":    {"fw": 52.0, "fh": 34.0, "h": 66.0, "left": true},
	"snake":   {"fw": 84.0, "fh": 38.0, "h": 34.0, "left": true},
}

## 取贴图，没有就返回 null（调用方据此回退矢量画）
static func tex(key: String) -> Texture2D:
	if key == "":
		return null
	if _cache.has(key):
		return _cache[key]
	var raw: Texture2D = null
	var path := DIR + key + ".png"
	if ResourceLoader.exists(path):
		raw = ResourceLoader.load(path) as Texture2D
	elif FileAccess.file_exists(path):
		# 编辑器里刚丢进去还没导入，直接读原始文件，省得重开工程
		var img := Image.new()
		if img.load(path) == OK:
			raw = ImageTexture.create_from_image(img)
	if raw == null or raw.get_width() <= 0:
		return null
	# 自动按透明边裁剪：AI 出的图常常是 1024 方图、人物只占中间一条，
	# 不裁的话按高度缩放会让人物凭空缩小一半，脚也悬空。
	var t := _trimmed(raw)
	_cache[key] = t
	return t

static func _trimmed(src: Texture2D) -> Texture2D:
	var img := src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return src
	if used.size.x == img.get_width() and used.size.y == img.get_height():
		return src
	return ImageTexture.create_from_image(img.get_region(used))

static func has_sprite(key: String) -> bool:
	return tex(key) != null

## 绘制。已用图则返回 true，调用方直接 return。
## o 支持：scale  build  bob  face_left  tint  shadow  h_override
static func draw(ci: CanvasItem, key: String, o: Dictionary) -> bool:
	var t := tex(key)
	if t == null:
		return false

	var sc: float = o.get("scale", 1.0)
	var build: float = o.get("build", 1.0)
	var bob: float = o.get("bob", 0.0)
	var flip: bool = o.get("face_left", false)
	var tint: Color = o.get("tint", Color.WHITE)
	if tint.a < 0.02:
		return true

	var aspect := float(t.get_width()) / float(t.get_height())
	var sz: Vector2 = SIZES.get(key, Vector2(0, HUMAN_H))
	var h: float
	var w: float
	if sz.x > 0.0:
		w = sz.x * sc * build
		h = w / aspect
	elif float(o.get("h_override", 0.0)) > 0.0:
		h = float(o["h_override"]) * sc * build
		w = h * aspect
	else:
		h = sz.y * sc * build
		w = h * aspect

	# 落地阴影：美术图不画阴影（透明底带阴影很难干净），这里补一个。
	# 关键：影子不能跟着 bob 上下动。影子一动，人就变成"原地弹跳"；
	# 影子钉在地上、人起伏，才会读成"抬脚—落地"。
	if o.get("shadow", true):
		ci.draw_set_transform(Vector2(0, 4), 0.0,
			Vector2(sc * build, sc * 0.42))
		ci.draw_circle(Vector2.ZERO, w * 0.30, Color(0.09, 0.11, 0.09, 0.26))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# squash：单张静态图做不出走帧，只能用极轻微的纵向压缩模拟落地的重量。
	# 幅度必须小（3% 以内），大了整张水墨图会被看出变形。
	var sq: float = clampf(float(o.get("squash", 0.0)), 0.0, 0.06)
	var lean: float = float(o.get("lean", 0.0))
	var sx := -1.0 if flip else 1.0
	ci.draw_set_transform(Vector2(lean, bob), 0.0, Vector2(sx, 1.0 - sq))
	ci.draw_texture_rect(t, Rect2(-w * 0.5, -h, w, h), false, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

# ══════════════════════════════════════════════════════════════
#  多帧动画
# ══════════════════════════════════════════════════════════════
static func has_anim(key: String) -> bool:
	return USE_ANIM and ANIM.has(key) and anim_tex(key, "idle") != null

## act = "idle" / "run"；缺这个动作就退回 idle
static func anim_tex(key: String, act: String) -> Texture2D:
	var ck := "anim:" + key + "_" + act
	if _cache.has(ck):
		return _cache[ck]
	var path := DIR + "anim/" + key + "_" + act + ".png"
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		_cache[ck] = null
		return null
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = ResourceLoader.load(path) as Texture2D
	else:
		var img := Image.new()
		if img.load(path) == OK:
			t = ImageTexture.create_from_image(img)
	_cache[ck] = t
	return t

## 画一帧。o 支持：frame  scale  face_left  tint  bob  shadow
static func draw_anim(ci: CanvasItem, key: String, act: String, o: Dictionary) -> bool:
	if not ANIM.has(key):
		return false
	var t := anim_tex(key, act)
	if t == null:
		t = anim_tex(key, "idle")
	if t == null:
		return false
	var meta: Dictionary = ANIM[key]
	var fw: float = meta["fw"]
	var fh: float = meta["fh"]
	var frames: int = maxi(1, int(float(t.get_width()) / fw))
	var f: int = int(o.get("frame", 0)) % frames
	var sc: float = o.get("scale", 1.0)
	var h: float = float(meta["h"]) * sc
	var w := h * (fw / fh)
	var tint: Color = o.get("tint", Color.WHITE)
	if tint.a < 0.02:
		return true
	var bob: float = o.get("bob", 0.0)
	var flip: bool = o.get("face_left", false)
	# 原图朝左：游戏里朝右（flip=false）才需要镜像
	var sx := -1.0 if bool(meta.get("left", true)) == (not flip) else 1.0

	if o.get("shadow", true):
		ci.draw_set_transform(Vector2(0, 3), 0.0, Vector2(sc, sc * 0.40))
		ci.draw_circle(Vector2.ZERO, w * 0.28, Color(0.09, 0.11, 0.09, 0.26))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 像素图必须最近邻取样，否则 1.5-2 倍放大后会糊
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ci.draw_set_transform(Vector2(0, bob), 0.0, Vector2(sx, 1.0))
	ci.draw_texture_rect_region(t, Rect2(-w * 0.5, -h, w, h),
		Rect2(f * fw, 0.0, fw, fh), tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	return true
