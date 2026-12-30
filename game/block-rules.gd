extends RefCounted

# Fields are percentages in the editor and the map file.
const FIELDS = ["honey_block","magma_block","ice","soul_sand"]
const SOLIDS = ["slime_block","magma_block","tnt","glass","piston"]
const COLORS = {"slime_block":"98ff80","honey_block":"ffbf45","magma_block":"ff7139","tnt":"ff5943","glass":"bfefff","ice":"7aeaff","soul_sand":"a29bff","piston":"ffdb89"}
const SPECS = {
	"slime_block":[["bounce","反弹增速（%）",50,0,500]],
	"honey_block":[["slow","减速（%）",50,0,95]],
	"magma_block":[["dps","每秒伤害",15,1,9999],["duration","灼烧时间（秒）",3,1,60]],
	"tnt":[["damage","爆炸伤害",150,0,9999],["radius","爆炸半径（码）",110,1,999],["push","爆炸推力",300,0,5000]],
	"glass":[["hits","破碎所需撞击",1,1,100]],
	"ice":[["boost","移速增加（%）",50,0,300]],
	"soul_sand":[["slow","减速（%）",35,0,95]],
	"piston":[["push","弹出推力",350,0,5000],["cooldown","冷却（毫秒）",500,100,10000]]
}
const TIPS = {
	"slime_block":"反弹时提高速度，保留增速。","honey_block":"经过时减速，离开后恢复。",
	"magma_block":"接触点燃，持续接触刷新灼烧时间。","tnt":"首次撞击时爆炸并推开范围内的角色。",
	"glass":"达到撞击次数后破碎，本局移除。","ice":"经过时加速，离开后恢复。",
	"soul_sand":"经过时减速，离开后恢复。","piston":"沿木质面方向弹出，放置时按 R 旋转。"
}
static func values(map: Dictionary,id: String) -> Dictionary:
	var result := {}
	for spec in SPECS[id]:
		result[spec[0]] = clampf(map.get("blockRules",{}).get(id,{}).get(spec[0],spec[2]),spec[3],spec[4])
	return result

static func direction(turns: int) -> Vector2:
	return [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT][turns%4]

static func fieldShadow(target,box: Rect2,edges: Array):
	var u := box.size.x/16.0
	for side in edges:
		for i in 3:
			var line := Rect2(box.position,Vector2(box.size.x,u))
			if side==Vector2i.LEFT or side==Vector2i.RIGHT:
				line.size = Vector2(u,box.size.y)
			if side==Vector2i.RIGHT or side==Vector2i.DOWN:
				line.position += box.size-line.size
			line.position -= Vector2(side)*i*u
			target.draw_rect(line,Color(Color("121620"),0.28/(1+i)))

const LIGHTS = {
	"glowstone":"ffce67","sea_lantern":"7ffaff","shroomlight":"ff8731",
	"amethyst_cluster":"e19aff","lantern":"ffb844","soul_lantern":"54f5ff",
	"torch":"ffae35","magma_block":"ff551b","jack_o_lantern":"ffb135",
	"soul_torch":"54faff","copper_torch":"4ffda7","redstone_torch":"ff382d",
	"redstone_lamp":"ffa84e","end_rod":"fff3cc","glow_lichen":"91e7ac",
	"beacon":"8dffff","ochre_froglight":"fff19a","verdant_froglight":"95ffae",
	"pearlescent_froglight":"f6acff","copper_lantern":"5bffac",
	"exposed_copper_lantern":"55ffb6","weathered_copper_lantern":"39fdd3",
	"oxidized_copper_lantern":"35eddc","small_amethyst_bud":"bd82ff",
	"medium_amethyst_bud":"c582ff","large_amethyst_bud":"d493ff"
}
static func glow(id: String) -> String:
	return LIGHTS.get(id,"ffbb72" if id.ends_with("candle") else "")

static func category(id: String) -> String:
	if SPECS.has(id):
		return "交互"
	if not glow(id).is_empty():
		return "光影"
	for token in ["flower","sapling","leaves","bush","tulip","vine","mushroom","banner","grass","fern","coral","lily","roots","fungus","tall","poppy","daisy","orchid","dandelion","sugar_cane","moss","cactus","carpet","skull","head","web","pot","melon","pumpkin","azalea","drip","bamboo","shrub","seagrass","petals","pale_hanging","seagrass","sunflower","decorated","lilac","rose","peony","allium","cornflower","daisy","bluet","spore","fan","chain","rail","ladder","bed","bookshelf","bars","door","workbench","crafting","chest","barrel","furnace","anvil","shulker","painting","sculk","bell"]:
		if id.contains(token) and not id.ends_with("_block"):
			return "装饰"
	return "建筑"
