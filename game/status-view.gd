extends RefCounted
const NAMES = {"speed":"速度","slowness":"缓慢","strength":"力量","weakness":"虚弱","resistance":"抗性提升","regeneration":"生命恢复","absorption":"伤害吸收","poison":"中毒","wither":"凋零","fire_resistance":"抗火","blindness":"失明","invisibility":"隐身","burning":"着火"}
const COLORS = {"speed":"75d9ff","slowness":"91a1b2","strength":"ff7646","weakness":"978f99","resistance":"c99aff","regeneration":"ff70b6","absorption":"ffd344","poison":"98d245","wither":"685b77","fire_resistance":"ffad46","blindness":"9382c9","invisibility":"b8ddde","burning":"ff6e24"}
const ICONS = {
	"speed":preload("res://art/status/speed.png"),
	"slowness":preload("res://art/status/slowness.png"),
	"strength":preload("res://art/status/strength.png"),
	"weakness":preload("res://art/status/weakness.png"),
	"resistance":preload("res://art/status/resistance.png"),
	"regeneration":preload("res://art/status/regeneration.png"),
	"absorption":preload("res://art/status/absorption.png"),
	"poison":preload("res://art/status/poison.png"),
	"wither":preload("res://art/status/wither.png"),
	"fire_resistance":preload("res://art/status/fire-resistance.png"),
	"blindness":preload("res://art/status/blindness.png"),
	"invisibility":preload("res://art/status/invisibility.png"),
	"burning":preload("res://art/status/burning.png")
}
const SWIRL = preload("res://art/status/swirls.png")
const GOLD = [null,preload("res://art/status/absorbing-half.png"),preload("res://art/status/absorbing-full.png")]
const GREEN = [null,preload("res://art/status/poisoned-half.png"),preload("res://art/status/poisoned-full.png")]
const BLACK = [null,preload("res://art/status/withered-half.png"),preload("res://art/status/withered-full.png")]

static func roman(n: int) -> String:
	return ["","I","II","III","IV","V","VI","VII","VIII","IX","X"][n] if n<=10 else str(n)

static func details(id: String,spec: Dictionary) -> String:
	var rank := clampi(spec.level,1,256)
	var amount := float(spec.get("perLevel",0))*rank
	match id:
		"speed": return "移动速度提高 %s%%" % String.num(amount*100,1)
		"slowness": return "移动速度降低 %s%%" % String.num(minf(100,amount*100),1)
		"strength": return "近战伤害和药效提高 %s%%" % String.num(spec.get("ratioPerLevel",0.3)*rank*100,1)
		"weakness": return "近战伤害和药效降低 %s%%" % String.num(minf(80,spec.get("ratioPerLevel",0.3)*rank*100),1)
		"resistance": return "受到伤害降低 %s%%" % String.num(minf(100,amount*100),1)
		"absorption": return "获得 %d 点临时吸收生命" % amount
		"fire_resistance": return "免疫着火伤害，保留火焰计时"
		"blindness": return "索敌范围限制为 %s 格" % String.num(spec.sightBlocks,1)+("，不能暴击" if spec.disableCrit else "")
		"invisibility": return "抵挡下一次直接攻击，不可叠加"
	var interval := preload("res://game/status-effects.gd").period(spec,1 if id=="burning" else rank)
	var hint := "每 %s 秒%s %d 点生命" % [String.num(interval/120.0,2),"恢复" if id=="regeneration" else "扣除",spec.amount]
	if id=="poison":
		hint += "，最低保留 %d 点" % spec.floorHp
	return hint

static func particles(view,b):
	if b.hp<=0 or b.status.active.is_empty():
		return
	var ids: Array = b.status.active.keys()
	for i in mini(10,3+ids.size()):
		var id = ids[i%ids.size()]
		if id=="burning":
			continue
		var t := fposmod(view.sim.ticks*0.006+i*0.373,1)
		var phase := i*2.4+t*3.6
		var p: Vector2 = b.pos+Vector2(cos(phase)*(b.radius+5),b.radius*(1-2*t))
		view.draw_texture_rect(SWIRL,Rect2(p.round()-Vector2.ONE*6,Vector2.ONE*12),false,Color(Color(COLORS[id]),sin(t*PI)))

static func height(b) -> int:
	return ceili(b.status.active.size()/4.0)*21+(15 if b.status.shield>0 else 0)

static func bar(view,b,left: float,top: float):
	var y := top
	if b.status.shield>0:
		y -= 15
		var amount: int = b.status.shield
		var label := "+"+str(amount)
		var x: float = left-view.font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x-4
		if x<2:
			x = left+120
		view.draw_string_outline(view.font,Vector2(x,y+12),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,3,Color.BLACK)
		view.label(x,y+12,label,Color("ffda51"),13)
		for i in mini(10,ceili(amount/100.0)):
			view.draw_texture_rect(GOLD[2 if amount-i*100>50 else 1],Rect2(left+i*14,y,13,13),false)
	var i := 0
	for id in b.status.active:
		var entry: Dictionary = b.status.active[id]
		var leftSeconds := maxi(0,ceili((entry.end-view.sim.ticks)*view.sim.STEP))
		var p := Vector2(clampf(left,3,view.frameSize.x-210)+(i%4)*51,y-21*(1+floori(i/4.0)))
		var tint := Color(COLORS[id])
		view.draw_rect(Rect2(p,Vector2(49,19)),Color("0b0c16e6"))
		view.draw_rect(Rect2(p,Vector2(2,19)),tint)
		view.draw_texture_rect(ICONS[id],Rect2(p+Vector2(3,1),Vector2(17,17)),false)
		var timer := str(leftSeconds)+"s" if leftSeconds<100 else str(ceili(leftSeconds/60.0))+"m"
		view.label(p.x+21,p.y+14,timer,tint.lerp(Color.WHITE,0.28),12)
		if entry.level>1:
			view.draw_string_outline(view.font,p+Vector2(10,18),roman(entry.level),HORIZONTAL_ALIGNMENT_LEFT,-1,10,3,Color.BLACK)
			view.label(p.x+10,p.y+18,roman(entry.level),Color.WHITE,10)
		i+=1
