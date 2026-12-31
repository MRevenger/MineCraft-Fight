extends RefCounted

const SIZE := Vector2(36,21)
const THEMES := {
	"洞穴":["stone","andesite","cobblestone","deepslate"],
	"草地":["grass_block","moss_block","grass_block","oak_leaves"],
	"沙漠":["sand","sandstone","sand","red_sand"],
	"下界":["netherrack","crimson_nylium","nether_bricks","blackstone"],
	"末地":["end_stone","end_stone_bricks","end_stone","purpur_block"],
	"森林":["moss_block","podzol","grass_block","spruce_leaves"],
	"极地":["snow","packed_ice","snow","blue_ice"],
	"海底神殿":["prismarine","prismarine_bricks","dark_prismarine","sea_lantern"],
	"丛林":["moss_block","jungle_leaves","grass_block","jungle_log"],
	"沼泽":["mud","packed_mud","moss_block","mangrove_roots"],
	"紫水晶洞":["amethyst_block","budding_amethyst","calcite","deepslate_tiles"],
}
const RIMS := {"洞穴":"stone_bricks","草地":"oak_planks","沙漠":"chiseled_sandstone","森林":"mossy_stone_bricks","下界":"polished_blackstone_bricks","末地":"end_stone_bricks","极地":"packed_ice","海底神殿":"prismarine_bricks","丛林":"jungle_planks","沼泽":"mud_bricks","紫水晶洞":"calcite"}
const EFFECTS := {
	"洞穴":"无特殊效果","平原":"无特殊效果","沙漠":"灼烧时间 ×2","丛林":"生命回复 ×2",
	"沼泽":"中毒效果 ×2 · 基础移速 −100","森林":"每 5 秒恢复 200 生命",
	"下界":"灼烧伤害 ×2","紫水晶洞":"每 5 秒随机附魔一次"
}

static func default_env(theme: String) -> String:
	return theme if EFFECTS.has(theme) else "平原"

static func environment(map: Dictionary) -> String:
	return map.get("environment",default_env(map.get("theme","洞穴")))

const TITLES := ["石砖竞技场","青草环场","黄沙古城","熔岩深井","末地遗迹","林间空地","冰原角斗场","潮汐神殿","藤蔓遗庭","红树沉湾","晶簇回廊"]

static func template(i: int) -> Dictionary:
	var map := {"name":TITLES[i],"theme":THEMES.keys()[i],"circle":i<8 and i%2==1,
		"width":[36,32,30,28,32,28,26,32,16,16,16][i],"height":[21,18,18,18,19,18,16,20,16,16,16][i],
		"radius":[10,10,9,9,10,8,8,10,8,8,8][i],"texts":[],"walls":{},"floor":{}}
	map.environment = default_env(map.theme)
	# Each template starts with a distinct, editable layout. Theme changes
	# never re-run these placements or change collision properties.
	match i:
		2:
			for x in [9,24]:
				for y in [5,13]:
					fill(map,Rect2i(x,y,3,2),"chiseled_sandstone")
			fill(map,Rect2i(14,9,8,3),"cut_sandstone","floor")
		3:
			for y in [6,14]:
				fill(map,Rect2i(16,y,4,1),"blackstone")
			for x in [13,22]:
				fill(map,Rect2i(x,9,1,3),"nether_bricks")
		4:
			for x in [8,17,26]:
				fill(map,Rect2i(x,8 if x==17 else 6,2,5),"obsidian")
				fill(map,Rect2i(x,13,2,2),"purpur_block","floor")
		5:
			for p in [Vector2i(13,8),Vector2i(19,5),Vector2i(21,11),Vector2i(15,14)]:
				fill(map,Rect2i(p,Vector2i(2,2)),"oak_log")
		6:
			for x in [10,24]:
				for y in [4,12]:
					fill(map,Rect2i(x,y,2,4),"blue_ice")
			fill(map,Rect2i(14,9,8,2),"packed_ice","floor")
		7:
			for p in [Vector2i(12,5),Vector2i(21,5),Vector2i(12,13),Vector2i(21,13)]:
				fill(map,Rect2i(p,Vector2i(3,3)),"dark_prismarine")
				fill(map,Rect2i(p+Vector2i.ONE,Vector2i.ONE),"sea_lantern")
		8:
			for x in [12,22]:
				for y in [4,14]:
					fill(map,Rect2i(x,y,2,2),"jungle_log")
					fill(map,Rect2i(x+1,y,1,1),"melon")
					fill(map,Rect2i(x-1,y-1,4,4),"jungle_leaves","floor")
			fill(map,Rect2i(16,8,4,4),"mossy_cobblestone","floor")
		9:
			for p in [Vector2i(12,6),Vector2i(21,12),Vector2i(16,4),Vector2i(17,14)]:
				fill(map,Rect2i(p-Vector2i.ONE,Vector2i(5,4)),"packed_mud","floor")
				fill(map,Rect2i(p,Vector2i(3,1)),"mangrove_roots")
				fill(map,Rect2i(p+Vector2i.RIGHT,Vector2i.ONE),"mangrove_log")
			for x in [13,22]:
				fill(map,Rect2i(x,9,1,2),"moss_block","floor")
		10:
			for y in range(2,18):
				for x in range(10,26):
					var d := absf(x-17.5)+absf(y-9.5)
					if d==6 or d==2:
						fill(map,Rect2i(x,y,1,1),"calcite","floor")
					if d>=13:
						fill(map,Rect2i(x,y,1,1),"deepslate_tiles")
			for p in [Vector2i(13,5),Vector2i(21,5),Vector2i(13,13),Vector2i(21,13)]:
				fill(map,Rect2i(p,Vector2i(2,2)),"budding_amethyst")
				fill(map,Rect2i(p,Vector2i.ONE),"amethyst_cluster")
	return map

# Each row describes the top half. Rotate it 180 degrees for equal approaches.
static func portraitMaps() -> Array:
	return [
		portraitMap("紫水晶洞 · 星棱回廊（竖屏）","紫水晶洞",[
			"dd.c.dd",
			"d.cbc.d",
			"*.b.b.*",
			"...c...",
			"b.....b",
			"..ccc..",
			".c.b.c.",
		],{"d":"deepslate_tiles","c":"calcite","b":"budding_amethyst"},{"*":"amethyst_cluster"}),
		portraitMap("洞穴 · 暖灯矿井（竖屏）","洞穴",[
			"oo....dd",
			"o....dgd",
			"a.....gd",
			"LppppppL",
			"da.....a",
			"dd....aa",
			"dx....ao",
			"xd....oo",
		],{"o":"coal_ore","d":"cobbled_deepslate","a":"andesite","g":"gold_ore",
			"p":"spruce_planks","x":"deepslate_diamond_ore"},{"L":"lantern"})
	]

static func portraitMap(title: String,theme: String,rows: Array,tiles: Dictionary,props: Dictionary) -> Dictionary:
	var map := {"name":title,"theme":theme,"environment":default_env(theme),"circle":false,
		"width":rows[0].length(),"height":rows.size()*2,"radius":7,"texts":[],"walls":{},"floor":{}}
	var origin := Vector2i(bounds(map).position)
	var last := Vector2i(map.width-1,map.height-1)
	for y in rows.size():
		for x in map.width:
			var symbol: String = rows[y][x]
			var offset := Vector2i(x,y)
			for cell in [origin+offset,origin+last-offset]:
				var rect := Rect2i(cell,Vector2i.ONE)
				if tiles.has(symbol):
					fill(map,rect,tiles[symbol],"floor")
				if props.has(symbol):
					fill(map,rect,props[symbol])
	return map

static func fill(map: Dictionary,rect: Rect2i,id: String,plane:="walls"):
	for x in range(rect.position.x,rect.end.x):
		for y in range(rect.position.y,rect.end.y):
			map[plane][str(y*36+x)] = id

static func bounds(map: Dictionary) -> Rect2:
	if map.circle:
		return Rect2(SIZE*0.5-Vector2.ONE*map.radius,Vector2.ONE*map.radius*2)
	var dimensions := Vector2(map.width,map.height)
	return Rect2(((SIZE-dimensions)*0.5).floor(),dimensions)

static func contains(map: Dictionary,point: Vector2,margin:=0.0) -> bool:
	if map.circle:
		return point.distance_to(SIZE*0.5)<=map.radius-margin
	return bounds(map).grow(-margin).has_point(point)

# A one-block shell outside the editable cells. Include diagonal neighbors
# so that adjacent steps never leave a corner gap.
static func rim(map: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in 21:
		for x in 36:
			var p := Vector2(x+0.5,y+0.5)
			if contains(map,p):
				continue
			var nearest := p + (SIZE*0.5-p).clamp(-Vector2.ONE,Vector2.ONE)
			if contains(map,nearest):
				result.append(Vector2i(x,y))
	return result

static func description(map: Dictionary) -> String:
	var shape = "圆形   R %d" % map.radius if map.circle else "矩形   %d × %d" % [map.width,map.height]
	var env := environment(map)
	return "%s     %s     %s" % [env if env==map.theme else map.theme+" / "+env,shape,EFFECTS[env]]


