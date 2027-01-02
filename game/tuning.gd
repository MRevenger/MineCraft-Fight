extends RefCounted

# Key, label, minimum, maximum, increment, optional display scale.
const EXTRA := {
	"test": [],
	"bee_nest": [
		["beeHp","蜜蜂生命值",1,9999,1],["flightSpeed","采蜜飞行速度",1,3000,1],
		["attackSpeed","追击速度",1,3000,1],["gatherSeconds","采蜜时间（秒）",0.1,999,0.1],
		["workSeconds","酿蜜时间（秒）",0.1,999,0.1],["boostSeconds","加速持续（秒）",1,999,1],
		["healFraction","蜂巢回血（%）",0,100,1,100],["poisonSeconds","中毒时间（秒）",0.1,999,0.1]
	],
	"diamond_axe": [
		["range","攻击范围",1,3000,1],["tracking","索敌范围",1,3000,1],
		["charge_seconds","暴击蓄力（秒）",0,999,0.05],["critical_multiplier","暴击倍率",1,100,0.05]
	],
	"pickaxe": [
		["range","攻击范围",1,3000,1],["tracking","索敌范围",1,3000,1],
		["mineSeconds","石镐挖掘（秒）",0.05,999,0.05],["forgeSeconds","锻造时间（秒）",0.05,999,0.05]
	],
	"iron_sword": [
		["range","攻击范围",1,3000,1],["tracking","索敌范围",1,3000,1],
		["arc_degrees","横扫角度（°）",1,360,1],["attacks_per_enchant","附魔所需攻击次数",1,999,1]
	],
	"bow": [
		["arrow_speed","箭速（码/秒）",1,9999,1],["draw_seconds","蓄力（秒）",0.01,999,0.01],
		["hit_reduction","命中加速（%）",0,100,0.1,100],["min_interval","最短间隔（秒）",0.01,999,0.01],
		["push_distance","击退距离",0,1000,1]
	],
	"trident": [
		["charge_seconds","蓄力（秒）",0.01,999,0.01],["dash_seconds","冲刺时限（秒）",0.01,999,0.01],
		["min_speed","最低冲刺速度",1,9999,1],["max_speed","最高冲刺速度",1,9999,1],
		["min_damage","最低冲刺伤害",0,99999,1],["max_damage","最高冲刺伤害",0,99999,1]
	],
	"brewing_stand": [],
	"enchanting_table": [["bookSeconds","投书间隔（秒）",0.05,999,0.05],["arrow_speed","书本速度",1,9999,1]],
	"minecart": [
		["speedLimit","速度上限",1,9999,1],["damageRatio","撞击伤害（%）",0,9999,0.1,100],
		["impactVelocityRatio","击退速度（%）",0,999,0.1,100],["wallJitterDegrees","撞墙扰动 ±°",0,89,0.1],
		["centerDegrees","正撞偏转上限（°）",0,89,0.1],["edgeDegrees","擦碰偏转上限（°）",0,89,0.1],
		["inertiaSpeed","最大惯性速度",1,9999,1],["minTurnFactor","高速偏转保留（%）",0,100,0.1,100]
	]
}

static func fields(kind: String) -> Array:
	return [["radius","碰撞半径",5,150,0.5]]+EXTRA[kind]

static func validate(kind: String,stats: Dictionary,speed: float,cd: float) -> String:
	if kind=="trident":
		if stats.min_speed>=stats.max_speed:
			return "最高速度须大于最低速度"
		if stats.min_damage>stats.max_damage:
			return "最低伤害不能超过最高伤害"
	if kind=="minecart":
		if speed>stats.speedLimit:
			return "初速不能超过速度上限"
		if stats.centerDegrees>stats.edgeDegrees:
			return "正撞偏转不能超过擦碰偏转"
	if kind=="bow" and cd<stats.min_interval:
		return "射击间隔小于最短间隔"
	if kind in ["diamond_axe","iron_sword","pickaxe"] and stats.range>stats.tracking:
		return "攻击范围超过索敌范围"
	return ""

static func configPath() -> String:
	var root := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	return root.path_join("config.json")

static func migrateFire(data: Dictionary):
	if not data.has("burn") or data.has("effects"):
		return
	for key in ["bow","iron_sword"]:
		var enchant := "flame" if key=="bow" else "fire"
		var old: Dictionary = data.get(key,{}).get("enchants",{}).get(enchant,{})
		if old.get("max")==5 and old.get("bonus")==5:
			old.max = 1 if key=="bow" else 2
			old.bonus = 0
	data.erase("burn")

static func readRules() -> Dictionary:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config.json"))
	rules.erase("presets")
	if not OS.has_feature("editor") and FileAccess.file_exists(configPath()):
		var external = JSON.parse_string(FileAccess.get_file_as_string(configPath()))
		if external is Dictionary:
			migrateFire(external)
			for key in rules:
				if external.get(key) is Dictionary:
					if key=="effects":
						for id in rules.effects:
							if external.effects.get(id) is Dictionary:
								rules.effects[id].merge(external.effects[id],true)
					else:
						rules[key].merge(external[key],true)
	return rules

static func loadPresets(path: String,db) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("presets") is Array:
		return
	var ids := {}
	for p in data.presets:
		if not p is Dictionary or not p.has_all(["id","kind","name","hp","damage","cd","speed"]) or not EXTRA.has(p.kind) or ids.has(p.id):
			push_warning("配置中的预设无效，保留存档预设")
			return
		ids[p.id] = true
	db.presets = data.presets
	if data.get("presetVersion",0)<11:
		db.addDefault(db.BREWER)
		ids["brewing_stand"] = true
	if data.get("presetVersion",0)<12:
		db.addDefault(db.TABLE)
		ids["enchanting_table"] = true
	if data.get("presetVersion",0)<14:
		db.addDefault(db.PICK)
		ids["pickaxe"] = true
	if data.get("presetVersion",0)<15:
		db.addDefault(db.HIVE)
		ids["bee_nest"] = true
	for group in db.teams:
		for id in group.keys():
			if not ids.has(id):
				group.erase(id)

static func savePresets(path: String,presets: Array,rules: Dictionary) -> bool:
	if path.is_empty():
		return true
	var data = rules.duplicate(true)
	if FileAccess.file_exists(path):
		var existing = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not existing is Dictionary:
			return false
		migrateFire(existing)
		data.merge(existing,true)
	data.presetVersion = 15
	data.presets = presets
	var temp := path+".tmp"
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if not f:
		return false
	f.store_string(JSON.stringify(data,"  ",false))
	f.flush()
	var ok := f.get_error()==OK
	f.close()
	return ok and DirAccess.rename_absolute(temp,path)==OK
