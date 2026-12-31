extends RefCounted

const Mining = preload("res://game/mining.gd")
const Sfx = preload("res://game/sfx.gd")
const PICKS = {
	"stone":preload("res://art/mining/stone-pickaxe.png"),
	"iron":preload("res://art/mining/iron-pickaxe.png"),
	"golden":preload("res://art/mining/golden-pickaxe.png"),
	"diamond":preload("res://art/mining/diamond-pickaxe.png"),
	"netherite":preload("res://art/mining/netherite-pickaxe.png")
}
const STOCK_HEIGHT := 30
const METALS = {
	"iron":preload("res://art/mining/iron-ingot.png"),
	"golden":preload("res://art/mining/gold-ingot.png"),
	"diamond":preload("res://art/mining/diamond.png"),
	"netherite":preload("res://art/mining/netherite-ingot.png")
}
const GEAR = {
	"iron":[preload("res://art/mining/iron-helmet.png"),preload("res://art/mining/iron-chestplate.png"),preload("res://art/mining/iron-leggings.png"),preload("res://art/mining/iron-boots.png")],
	"golden":[preload("res://art/mining/golden-helmet.png"),preload("res://art/mining/golden-chestplate.png"),preload("res://art/mining/golden-leggings.png"),preload("res://art/mining/golden-boots.png")],
	"diamond":[preload("res://art/mining/diamond-helmet.png"),preload("res://art/mining/diamond-chestplate.png"),preload("res://art/mining/diamond-leggings.png"),preload("res://art/mining/diamond-boots.png")],
	"netherite":[preload("res://art/mining/netherite-helmet.png"),preload("res://art/mining/netherite-chestplate.png"),preload("res://art/mining/netherite-leggings.png"),preload("res://art/mining/netherite-boots.png")]
}
const EMPTY = [preload("res://art/mining/slot-helmet.png"),preload("res://art/mining/slot-chestplate.png"),preload("res://art/mining/slot-leggings.png"),preload("res://art/mining/slot-boots.png")]
const SLOT = preload("res://art/mining/slot.png")
const BAR = [preload("res://art/mining/armor-empty.png"),preload("res://art/mining/armor-half.png"),preload("res://art/mining/armor-full.png")]
const SOUNDS = {
	"mine":preload("res://art/mining/mine.ogg"),
	"stone":preload("res://art/mining/stone.ogg"),
	"forge":preload("res://art/mining/forge.ogg"),
	"orb":preload("res://art/mining/orb.ogg"),
	"unequip":preload("res://art/mining/unequip.ogg"),
	"broken":preload("res://art/mining/broken.ogg"),
	"attack":preload("res://art/mining/attack.ogg"),
	"iron":preload("res://art/mining/equip-iron.ogg"),
	"golden":preload("res://art/mining/equip-gold.ogg"),
	"diamond":preload("res://art/mining/equip-diamond.ogg"),
	"netherite":preload("res://art/mining/equip-netherite.ogg")
}
const NAMES := {"protection":"保护","fire":"火焰保护","blast":"爆炸保护","projectile":"弹射物保护",
	"unbreaking":"耐久","repair":"经验修补","thorns":"荆棘","binding":"绑定诅咒","vanishing":"消失诅咒"}

static func audio(view):
	for key in view.sim.mining.cues:
		if key=="enchant":
			Sfx.play(view,preload("res://art/fx/enchant1.ogg"),-7)
		else:
			Sfx.play(view,SOUNDS[key],-19 if key=="mine" else -9,0.85 if key=="unequip" else 1.0)

static func icon(view,piece: Dictionary,box: Rect2):
	var texture: Texture2D = GEAR[piece.material][piece.slot]
	view.draw_texture_rect(texture,box,false,Color.WHITE if piece.enchants.is_empty() else Color(1.35,0.78,1.6))
	if piece.enchants.is_empty():
		return
	# Reuse the item's alpha for a moving diagonal band of violet light.
	var phase := int(view.sim.ticks/4.0)%32
	for y in 16:
		var x := (phase+y)%32-8
		var start := maxi(0,x)
		var width := mini(x+6,16)-start
		if width>0:
			var src := Rect2(start,y,width,1)
			view.draw_texture_rect_region(texture,Rect2(box.position+src.position*box.size/16,src.size*box.size/16),src,Color(3.6,1.2,3.2,0.9))

static func toolTexture(m: Dictionary) -> Texture2D:
	return PICKS[Mining.visibleTool(m)]

static func world(view):
	var tick: int = view.sim.ticks
	for item in view.sim.mining.drops:
		var p: Vector2 = item.pos
		view.draw_circle(p+Vector2(0,7),9,Color(0,0,0,0.4))
		icon(view,item.piece,Rect2(p+Vector2(-11,-15+sin(tick*0.04)*3),Vector2(22,22)))
	for b in view.sim.balls:
		if b.mine.is_empty() or b.hp<=0:
			continue
		if Mining.upgrading(b.mine):
			for i in 5:
				var phase := ((tick+i*8)%40)/40.0
				var offset: Vector2 = Vector2.from_angle(i*2.4+phase)*b.radius*(0.8+phase*0.55)
				view.draw_rect(Rect2(b.pos+offset,Vector2.ONE*3),Color(1,0.78,0.31,1-phase))
		var age: int = tick-b.mine.oreTick
		if age<94:
			var at: Vector2 = b.pos+Vector2(b.radius+2,-b.radius-age*0.34)
			view.draw_texture_rect(METALS[b.mine.lastOre],Rect2(at,Vector2(19,19)),false,Color(1,1,1,minf(1,(94-age)/24.0)))
			var amount := "+"+str(b.mine.amount)
			var pos := at+Vector2(18,16)
			var alpha := minf(1,(94-age)/24.0)
			view.draw_string_outline(view.font,pos,amount,HORIZONTAL_ALIGNMENT_LEFT,-1,15,4,Color(0,0,0,alpha))
			view.label(pos.x,pos.y,amount,Color(1,1,1,alpha),15)
		var swing: int = tick-b.mine.swing
		if swing<36:
			for n in 5:
				var t := swing/36.0
				var point: Vector2 = b.pos+Vector2((n-2)*11*t,b.radius*0.55-10*sin(PI*t)+12*t*t)
				view.draw_rect(Rect2(point,Vector2.ONE*3),Color(0.8,0.78,0.74,1-t))

static func bar(view,b,left: float,top: float):
	var points := Mining.points(b)
	for i in 10:
		view.draw_texture_rect(BAR[clampi(points-2*i,0,2)],Rect2(left+i*16,top-17,16,16),false)

static func stock(view,b,left: float,top: float):
	var x := roundf(left)+5
	for ore in METALS:
		var count := str(b.mine.stock.get(ore,0))
		var box := Rect2(x,roundf(top)+2,24,24)
		view.draw_texture_rect(METALS[ore],box,false)
		var size := 15 if count.length()<4 else 12
		var width: float = view.font.get_string_size(count,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		var at := Vector2(box.end.x+6-ceilf(width),box.end.y+2)
		view.draw_string_outline(view.font,at,count,HORIZONTAL_ALIGNMENT_LEFT,-1,size,4,Color.BLACK)
		view.draw_string(view.font,at,count,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color.WHITE)
		x += 40

static func gear(view,b,p: Vector2,radius: float,top: float):
	var left := p.x-radius-35
	var y := top+20
	var height := 0
	var rows := []
	for i in 4:
		var labels := []
		if b.gear.has(i):
			for key in b.gear[i].enchants:
				var level: int = b.gear[i].enchants[key]
				var suffix: String = [""," I"," II"," III"," IV"][level] if Mining.LIMITS[key]>1 else ""
				labels.append([NAMES[key]+suffix,key in ["binding","vanishing"]])
		rows.append(labels)
		height += maxi(24,labels.size()*16+4)
	y = clampf(y,3,view.frameSize.y-height-3)
	var flip := left<98
	if flip:
		left = minf(view.frameSize.x-128,p.x+radius+9)
	for i in 4:
		var labels: Array = rows[i]
		var h := maxi(24,labels.size()*16+4)
		var box := Rect2(roundf(left),roundf(y+(h-24)*0.5),24,24)
		view.draw_texture_rect(SLOT,box,false)
		if not b.gear.has(i):
			view.draw_texture_rect(EMPTY[i],box.grow(-2),false)
		else:
			var piece: Dictionary = b.gear[i]
			icon(view,piece,box.grow(-2))
			var ratio: float = piece.life/Mining.LIFE[piece.material]
			var line := Rect2(box.position+Vector2(3,19),Vector2(18,3))
			view.draw_rect(line,Color.BLACK)
			line.size = Vector2(18*ratio,2)
			view.draw_rect(line,Color.from_hsv(ratio*0.33,0.95,1))
			if not labels.is_empty():
				var x := left+25 if flip else left-96
				view.draw_rect(Rect2(x,y,95,h-1),Color("150928e0"))
				for j in labels.size():
					view.label(x+4,y+16+j*16,labels[j][0],Color("ff7474") if labels[j][1] else Color("e4caff"),14)
		y += h
