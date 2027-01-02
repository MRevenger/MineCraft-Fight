extends RefCounted

const NEST = preload("res://art/hive/nest.png")
const BEE = preload("res://art/hive/bee.png")
const ANGRY = preload("res://art/hive/bee-angry.png")
const NECTAR = preload("res://art/hive/bee-nectar.png")
const AUDIO = {
	"exit":preload("res://art/hive/exit.ogg"),"enter":preload("res://art/hive/enter.ogg"),
	"pollinate":preload("res://art/hive/pollinate1.ogg"),"work":preload("res://art/hive/work1.ogg"),
	"drip":preload("res://art/hive/drip1.ogg"),"sting":preload("res://art/hive/sting.ogg"),
	"angry":preload("res://art/hive/aggressive1.ogg"),"hurt":preload("res://art/hive/hurt1.ogg"),
	"death":preload("res://art/hive/death1.ogg")
}

static func paint(view,b):
	if b.hp<=0:
		return
	var state: String = b.bee.state
	var tick: int = view.sim.ticks
	var p: Vector2 = b.pos.round()
	var tint := Color(1,0.45,0.45) if tick-b.hit_tick<14 else Color(1,1,1,0.55 if state=="spent" else 1.0)
	var transform: Transform2D = view.get_arena_transform()
	var flip := -1.0 if b.velocity.x<0 else 1.0
	view.draw_set_transform_matrix(transform*Transform2D(0,Vector2(flip,1),0,p))
	body(view,b,tint,tick)
	if state in ["return","gather"]:
		for i in 3:
			var phase := fmod(tick*0.024+i/3.0,1.0)
			view.draw_rect(Rect2(-6-10*phase,6+11*phase,2,2),Color(1,0.76,0.15,1-phase))
	view.draw_set_transform_matrix(transform)
	view.draw_rect(Rect2(p+Vector2(-10,-19),Vector2(20,4)),Color("211613"))
	view.draw_rect(Rect2(p+Vector2(-9,-18),Vector2(18.0*b.hp/b.max_hp,2)),view.sim.COLORS[b.team])

static func body(view,b,tint: Color,tick: int):
	var state: String = b.bee.state
	var tex := ANGRY if state=="attack" else NECTAR if state=="return" else BEE
	# Unfold the entity UVs into a three-quarter view with independently beating wings.
	var flap := 7+4*sin(tick*0.68+b.bee.angle)
	view.draw_texture_rect_region(tex,Rect2(-10,-7,11,14),Rect2(0,10,6,7),tint)
	view.draw_texture_rect_region(tex,Rect2(-2,-7,14,14),Rect2(10,10,7,7),tint)
	view.draw_texture_rect_region(tex,Rect2(-11,-5-flap,12,flap),Rect2(8,18,7,6),tint)
	for x in [0,8]:
		view.draw_rect(Rect2(x,-10,2,4),Color("302332"))
		view.draw_rect(Rect2(x-6,7,2,3),Color("302332"))
	if state!="spent":
		view.draw_rect(Rect2(-13,-1,3,2),Color("302332"))

static func meter(view,b):
	var p: Vector2 = view.screen_point(b.pos)+Vector2(-30,b.radius*view.camera_zoom+7)
	view.draw_bar(p,clampf(1-(b.skillReadyTick-view.sim.ticks)*view.sim.STEP/b.cooldown,0,1),Color("ffcc54"))
	for i in 3:
		var box := Rect2(p+Vector2(11+i*14,14),Vector2(13,10))
		view.draw_rect(box,Color("ffef88") if view.sim.ticks<b.hive.boost else Color("482617"))
		view.draw_rect(box.grow(-2),Color("ffa915") if i<b.hive.honey else Color("644120"))
