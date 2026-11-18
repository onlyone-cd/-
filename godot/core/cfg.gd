## 全局常量表
## 迁移自 Web 原型 index.html 的 CFG / TILE_COLORS / playerPalette
## 用 class_name 全局访问：Cfg.TILE_W
class_name Cfg
extends RefCounted

# ── 世界尺度 ────────────────────────────────────────────────
# Web 版是斜俯视（伪等距）：世界 y 乘 0.62 压扁，但人物本身不变形。
# 因此这里直接把格高定义为压扁后的值，坐标系统一，不需要任何缩放节点。
const TILT := 0.62
const TILE_W := 64
const TILE_H := 40                      # ≈ 64 * 0.62

const MAPW := 140
const MAPH := 120
const ZOOM := 1.35

const WORLD_W := TILE_W * MAPW          # 8960
const WORLD_H := TILE_H * MAPH          # 4800

# ── 村庄 ────────────────────────────────────────────────────
const VIL_GX := 42
const VIL_GY := 74
const VIL_R := 10

# 栅栏：环带半厚与门洞
const FENCE_R := (VIL_R + 2) * TILE_W
const FENCE_HALF := 15.0
const GATE_HALF := 0.205

# ── 地面配色（全灰调水墨，饱和度压在 -40% 左右）────────────
# dark / moss 与 grass 的差距必须压得很小：差超过 0.05 就会读成"地砖"，
# 而不是"草地上的深一块浅一块"。真正拉开层次的是纹理和道具，不是色块。
const COL_GRASS_A := Color(0.678, 0.702, 0.576)
const COL_GRASS_B := Color(0.670, 0.694, 0.568)
const COL_PATH_A := Color(0.882, 0.839, 0.729)
const COL_PATH_B := Color(0.874, 0.831, 0.721)
const COL_DARK_A := Color(0.688, 0.690, 0.572)
const COL_DARK_B := Color(0.680, 0.682, 0.564)
const COL_MOSS_A := Color(0.720, 0.720, 0.594)
const COL_MOSS_B := Color(0.712, 0.712, 0.586)

const COL_INK := Color(0.180, 0.220, 0.204)
const COL_INK_SOFT := Color(0.278, 0.322, 0.298)
const COL_CINNABAR := Color(0.706, 0.275, 0.184)   # 朱红 #b4462f
const COL_ROBE := Color(0.247, 0.353, 0.408)       # 墨青 #3f5a68
const COL_PAPER := Color(0.949, 0.933, 0.898)

# ── 字体 ────────────────────────────────────────────────────
# 用系统字体，不打包 ttf。Windows 自带 KaiTi / SimSun，中文直接可用。
# 缓存实例：_draw 里每帧 new 一个 SystemFont 会把字体服务拖死。
static var _fk: SystemFont = null
static var _fu: SystemFont = null

static func font_kai() -> SystemFont:
	if _fk == null:
		_fk = SystemFont.new()
		_fk.font_names = PackedStringArray(["KaiTi", "STKaiti", "SimSun", "Microsoft YaHei", "Noto Serif CJK SC"])
		_fk.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return _fk

static func font_ui() -> SystemFont:
	if _fu == null:
		_fu = SystemFont.new()
		_fu.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Source Han Sans SC"])
		_fu.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return _fu

# ── 工具 ────────────────────────────────────────────────────
static func grid_to_world(gx: float, gy: float) -> Vector2:
	return Vector2(gx * TILE_W, gy * TILE_H)

static func in_village(wx: float, wy: float, pad: float = 0.0) -> bool:
	var dx := wx / TILE_W - VIL_GX
	var dy := wy / TILE_H - VIL_GY
	return sqrt(dx * dx + dy * dy) < VIL_R + pad

static func vc() -> Vector2:
	return Vector2(VIL_GX * TILE_W, VIL_GY * TILE_H)

## 角度差，归一到 [-PI, PI] 的绝对值
static func ang_diff(a: float, b: float) -> float:
	return abs(fposmod(a - b + PI, TAU) - PI)
