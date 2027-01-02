extends RefCounted

const DEFAULT_SAVE := "user://fight.json"
var path := DEFAULT_SAVE
const Terrain = preload("res://game/terrain.gd")
var maps := []
const TEST := {"id":"test","kind":"test","name":"盔甲架","hp":3000,"damage":0,"cd":45.0,"speed":300}
const AXE := {"id":"diamond_axe","kind":"diamond_axe","name":"钻石斧","hp":1000,"damage":200,"cd":2.0,"speed":100}
const SWORD := {"id":"iron_sword","kind":"iron_sword","name":"铁剑","hp":1000,"damage":100,"cd":2.0,"speed":100}
const BOW := {"id":"bow","kind":"bow","name":"弓","hp":1000,"damage":50,"cd":1.5,"speed":100}
const TRIDENT := {"id":"trident","kind":"trident","name":"三叉戟","hp":1000,"damage":0,"cd":3.0,"speed":100}
const CART := {"id":"minecart","kind":"minecart","name":"矿车","hp":500,"damage":0,"cd":0.0,"speed":50}
const BREWER := {"id":"brewing_stand","kind":"brewing_stand","name":"酿造台","hp":1000,"damage":0,"cd":5.0,"brewSeconds":3.0,"speed":100}
const TABLE := {"id":"enchanting_table","kind":"enchanting_table","name":"附魔台","hp":1500,"damage":100,"cd":5.0,"speed":100}
const PICK := {"id":"pickaxe","kind":"pickaxe","name":"矿镐","hp":1500,"damage":50,"cd":2.0,"speed":100}
const HIVE := {"id":"bee_nest","kind":"bee_nest","name":"蜂巢","hp":1500,"damage":20,"cd":3.0,"speed":50}
var presets := [TEST.duplicate(),AXE.duplicate(),SWORD.duplicate(),BOW.duplicate(),TRIDENT.duplicate(),CART.duplicate(),BREWER.duplicate(),TABLE.duplicate(),PICK.duplicate(),HIVE.duplicate()]
var teams := [{"diamond_axe":2},{"iron_sword":2}]
var writable := true

func _init():
	presets[0].cd = preload("res://game/simulation.gd").rules.test.timeout_seconds
	for i in Terrain.THEMES.size():
		maps.append(Terrain.template(i))
	maps.append_array(Terrain.portraitMaps())

func load_data():
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("maps") is Array or not data.get("presets") is Array or not data.get("teams") is Array:
		writable = false
		return
	maps = data.maps
	for m in maps:
		m.environment = Terrain.environment(m)
		m.texts = m.get("texts",[])
	if data.get("combat_version",0)<7:
		for i in range(8,Terrain.THEMES.size()):
			maps.append(Terrain.template(i))
	if data.get("combat_version",0)<13:
		maps.append_array(Terrain.portraitMaps())
	presets = data.presets
	if data.get("combat_version",0)<6:
		var trident := TRIDENT.duplicate()
		for p in presets:
			if p.name==trident.name:
				trident.name = "三叉戟 · 默认"
		presets.append(trident)
	if data.get("combat_version",0)<5:
		var bow := BOW.duplicate()
		for p in presets:
			if p.name==bow.name:
				bow.name = "弓 · 默认"
		presets.append(bow)
	if data.get("combat_version",0)<4:
		for p in presets:
			if p.id=="diamond_axe" and p.cd==1.0:
				p.cd = AXE.cd
	if data.get("combat_version",0)<3:
		var sword := SWORD.duplicate()
		for p in presets:
			if p.name==sword.name:
				sword.name = "铁剑 · 默认"
		presets.append(sword)
	if data.get("combat_version",0)<2:
		var axe := AXE.duplicate()
		for p in presets:
			if p.name==axe.name:
				axe.name = "钻石斧 · 默认"
		presets.append(axe)
	teams = data.teams
	if data.get("combat_version",0)<9:
		for p in presets:
			p.hp = 3000 if p.get("kind","test")=="test" else 1000
	if data.get("combat_version",0)<8:
		for p in presets:
			if p.id=="test" and p.name=="Test":
				p.name = TEST.name
				if p.damage in [0,2] and p.speed==300 and p.cd==1:
					p.hp = TEST.hp
					p.damage = TEST.damage

	if data.get("combat_version",0)<10:
		var cart := CART.duplicate()
		for p in presets:
			if p.get("kind","test")=="test" and p.cd<=1:
				p.cd = preload("res://game/simulation.gd").rules.test.timeout_seconds
			if p.name==cart.name:
				cart.name = "矿车 · 默认"
		presets.append(cart)

	if data.get("combat_version",0)<11:
		addDefault(BREWER)
	if data.get("combat_version",0)<12:
		addDefault(TABLE)
	if data.get("combat_version",0)<14:
		addDefault(PICK)
	if data.get("combat_version",0)<15:
		addDefault(HIVE)

func addDefault(template: Dictionary):
	var item := template.duplicate()
	for p in presets:
		if p.get("kind","")==item.kind or p.id==item.id:
			return
		if p.name==item.name:
			item.name += " · 默认"
	presets.append(item)

func save() -> bool:
	if not writable:
		return false
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify({"combat_version":15,"maps":maps,"presets":presets,"teams":teams}))
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	return ok and DirAccess.rename_absolute(path+".tmp",path)==OK

func lineup() -> Array:
	var result := []
	for i in teams.size():
		for preset in presets:
			var count := int(teams[i].get(preset.id,0))
			for j in count:
				var unit = preset.duplicate()
				unit.team = i
				result.append(unit)
	return result

