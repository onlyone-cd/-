## 怪物数据表
## 迁移自 Web 原型 MOBS：body 分 human / beast 两套骨架，
## look 只做"一眼能认出是谁"的最小改动（斗笠、蒙面、披风、体型、兵器）。
class_name Mobs
extends RefCounted

const ORDER := ["dog", "wilddog", "bandit", "snake", "rogue", "boar",
	"blade", "elite", "bear", "cutter", "chief", "lord"]

static var TABLE := {
	"dog": {
		"name": "泼皮", "tier": "普通", "lvl": 1, "realm": 0, "body": "human",
		"hp": 300.0, "atk": 30.0, "def": 12.0, "spd": 132.0, "scale": 0.86,
		"pal": "dog", "poise": 3.0,
		"look": {"weapon": "club", "rag": true},
		"prof": 45, "coin": [0.60, 16, 44],
	},
	"wilddog": {
		"name": "野狗", "tier": "普通", "lvl": 1, "realm": 0, "body": "beast",
		"species": "wilddog",
		"hp": 240.0, "atk": 26.0, "def": 8.0, "spd": 168.0, "scale": 0.92,
		"pal": "dog", "poise": 2.0,
		"look": {},
		"prof": 40, "coin": [0.55, 14, 38],
	},
	"bandit": {
		"name": "山贼", "tier": "普通", "lvl": 2, "realm": 0, "body": "human",
		"hp": 600.0, "atk": 34.0, "def": 20.0, "spd": 118.0, "scale": 1.02,
		"pal": "bandit", "poise": 4.0,
		"look": {"weapon": "dao", "scarf": true, "blade": [32.0, "#b8bcc0", 4.2]},
		"prof": 117, "coin": [0.65, 22, 60],
	},
	"snake": {
		"name": "青环蛇", "tier": "普通", "lvl": 2, "realm": 0, "body": "beast",
		"species": "snake",
		"hp": 380.0, "atk": 38.0, "def": 14.0, "spd": 142.0, "scale": 0.85,
		"pal": "rogue", "poise": 2.0,
		"look": {},
		"prof": 130, "coin": [0.62, 20, 55],
	},
	"rogue": {
		"name": "流寇", "tier": "普通", "lvl": 3, "realm": 1, "body": "human",
		"hp": 1000.0, "atk": 40.0, "def": 28.0, "spd": 122.0, "scale": 1.04,
		"pal": "rogue", "poise": 5.0,
		"look": {"weapon": "dao", "mask": true, "blade": [30.0, "#a9b3b9", 4.0]},
		"prof": 240, "coin": [0.70, 36, 96],
	},
	"boar": {
		"name": "獠牙山猪", "tier": "普通", "lvl": 3, "realm": 1, "body": "beast",
		"species": "boar",
		"hp": 1100.0, "atk": 46.0, "def": 30.0, "spd": 104.0, "scale": 1.05,
		"pal": "dog", "poise": 6.0,
		"look": {},
		"prof": 260, "coin": [0.72, 40, 100],
	},
	"blade": {
		"name": "黑风刀客", "tier": "普通", "lvl": 4, "realm": 2, "body": "human",
		"hp": 1600.0, "atk": 50.0, "def": 36.0, "spd": 126.0, "scale": 1.06,
		"pal": "blade", "poise": 6.0,
		"look": {"weapon": "dao", "hat": "dou", "blade": [42.0, "#e6edf2", 4.8]},
		"prof": 456, "coin": [0.75, 65, 170],
	},
	"elite": {
		"name": "山匪教头", "tier": "精英", "lvl": 5, "realm": 3, "body": "human",
		"hp": 2400.0, "atk": 60.0, "def": 44.0, "spd": 112.0, "scale": 1.18,
		"pal": "elite", "poise": 9.0, "elite": true,
		"look": {"weapon": "gun", "build": 1.14},
		"prof": 792, "coin": [0.80, 140, 360],
	},
	"bear": {
		"name": "黑熊", "tier": "精英", "lvl": 5, "realm": 3, "body": "beast",
		"species": "bear",
		"hp": 3200.0, "atk": 66.0, "def": 48.0, "spd": 110.0, "scale": 1.26,
		"pal": "dog", "poise": 13.0, "elite": true,
		"look": {},
		"prof": 820, "coin": [0.82, 150, 380],
	},
	"cutter": {
		"name": "断刀客", "tier": "精英", "lvl": 6, "realm": 4, "body": "human",
		"hp": 3600.0, "atk": 70.0, "def": 52.0, "spd": 104.0, "scale": 1.24,
		"pal": "cutter", "poise": 11.0, "elite": true,
		"look": {"weapon": "broken", "hat": "dou", "cape": "#34424a"},
		"prof": 1350, "coin": [0.85, 260, 640],
	},
	"chief": {
		"name": "山匪头目", "tier": "头目", "lvl": 7, "realm": 5, "body": "human",
		"hp": 5600.0, "atk": 80.0, "def": 60.0, "spd": 100.0, "scale": 1.42,
		"pal": "chief", "poise": 16.0, "boss": true,
		"look": {"weapon": "dao", "build": 1.18, "cape": "#5c2a30",
			"blade": [48.0, "#f2f7fa", 6.0]},
		"prof": 2352, "coin": [1.00, 480, 1100],
	},
	"lord": {
		"name": "黑风寨主", "tier": "头目", "lvl": 9, "realm": 6, "body": "human",
		"hp": 9000.0, "atk": 90.0, "def": 68.0, "spd": 96.0, "scale": 1.52,
		"pal": "lord", "poise": 22.0, "boss": true,
		"look": {"weapon": "dao", "build": 1.22, "hat": "helmet", "cape": "#3a2440",
			"blade": [52.0, "#f6fafc", 6.4]},
		"prof": 4185, "coin": [1.00, 760, 1700],
	},
}

static func get_mob(key: String) -> Dictionary:
	if TABLE.has(key):
		return TABLE[key]
	return TABLE["bandit"]

## 人形配色：robe 主袍 / fold 褶皱阴影 / sash 束带 / pants 裤 / shoe 鞋
##              skin 肤色 / hair 发色 / band 头巾
static func palette(key: String) -> Dictionary:
	match key:
		"dog":
			return {"robe": Color.html("#7a7052"), "fold": Color(0.173, 0.157, 0.102, 0.45),
				"sash": Color.html("#5c543a"), "pants": Color.html("#4e4832"),
				"shoe": Color.html("#332e22"), "skin": Color.html("#d6b494"),
				"hair": Color.html("#2b2620"), "band": Color.html("#a89a70")}
		"rogue":
			return {"robe": Color.html("#5e6a52"), "fold": Color(0.118, 0.157, 0.102, 0.45),
				"sash": Color.html("#4a4331"), "pants": Color.html("#3f4a3a"),
				"shoe": Color.html("#2c3026"), "skin": Color.html("#cfae8a"),
				"hair": Color.html("#241f1c"), "band": Color.html("#b9b18c")}
		"blade":
			return {"robe": Color.html("#3f5560"), "fold": Color(0.071, 0.118, 0.141, 0.5),
				"sash": Color.html("#2f4650"), "pants": Color.html("#2c3c46"),
				"shoe": Color.html("#1d262c"), "skin": Color.html("#c9a583"),
				"hair": Color.html("#1b1f22"), "band": Color.html("#8fa9b5")}
		"elite":
			return {"robe": Color.html("#6b4a2a"), "fold": Color(0.141, 0.086, 0.039, 0.5),
				"sash": Color.html("#8a6a2a"), "pants": Color.html("#4a3320"),
				"shoe": Color.html("#2b1e12"), "skin": Color.html("#d3a87f"),
				"hair": Color.html("#241a12"), "band": Color.html("#e0b060")}
		"cutter":
			return {"robe": Color.html("#34424a"), "fold": Color(0.047, 0.078, 0.094, 0.58),
				"sash": Color.html("#5c6e78"), "pants": Color.html("#26323a"),
				"shoe": Color.html("#161e24"), "skin": Color.html("#c09a78"),
				"hair": Color.html("#14181c"), "band": Color.html("#7e97a6")}
		"chief":
			return {"robe": Color.html("#6b3230"), "fold": Color(0.11, 0.043, 0.043, 0.55),
				"sash": Color.html("#b8912f"), "pants": Color.html("#4a2220"),
				"shoe": Color.html("#2a1214"), "skin": Color.html("#cfa07c"),
				"hair": Color.html("#1a1414"), "band": Color.html("#e0b060")}
		"lord":
			return {"robe": Color.html("#3a2440"), "fold": Color(0.063, 0.031, 0.086, 0.55),
				"sash": Color.html("#b8912f"), "pants": Color.html("#2a1a30"),
				"shoe": Color.html("#1a1020"), "skin": Color.html("#c99b78"),
				"hair": Color.html("#151216"), "band": Color.html("#f0cf6a")}
		"merchant":
			return {"robe": Color.html("#7a6038"), "fold": Color(0.157, 0.11, 0.055, 0.5),
				"sash": Color.html("#a8843c"), "pants": Color.html("#4a3a22"),
				"shoe": Color.html("#2a1e12"), "skin": Color.html("#d8b18e"),
				"hair": Color.html("#2a2422"), "band": Color.html("#c9a45c")}
		_:
			# bandit 兜底
			return {"robe": Color.html("#5c5040"), "fold": Color(0.157, 0.129, 0.094, 0.45),
				"sash": Color.html("#4a3f2a"), "pants": Color.html("#3e3626"),
				"shoe": Color.html("#2a2418"), "skin": Color.html("#d2ae8c"),
				"hair": Color.html("#231f1a"), "band": Color.html("#9a8b62")}

## 玩家配色：墨青袍 + 朱红束带
static func player_palette() -> Dictionary:
	return {"robe": Cfg.COL_ROBE, "fold": Color(0.071, 0.110, 0.129, 0.5),
		"sash": Cfg.COL_CINNABAR, "pants": Color.html("#2f444f"),
		"shoe": Color.html("#1c2a30"), "skin": Color.html("#d8b492"),
		"hair": Color.html("#1e1c1a"), "band": Cfg.COL_CINNABAR}
