extends RefCounted
const Sim = preload("res://game/simulation.gd")
const SMOKE = [preload("res://art/fx/generic_7.png"),
	preload("res://art/fx/generic_6.png"),
	preload("res://art/fx/generic_5.png"),
	preload("res://art/fx/generic_4.png"),
	preload("res://art/fx/generic_3.png"),
	preload("res://art/fx/generic_2.png"),
	preload("res://art/fx/generic_1.png"),
	preload("res://art/fx/generic_0.png")]

static func paint(target: Node2D, transform: Transform2D, texture: Texture2D, b: Sim.Ball, age: int):
	if age>=Sim.DEATH_TICKS:
		return
	var side := 1.0 if b.velocity.x>=0 else -1.0
	var pivot := b.pos+Vector2(0,b.radius*0.78)
	if age<Sim.FALL_TICKS:
		var fall := clampf((age-8)/44.0,0,1)
		var angle := side*PI*0.5*fall*fall
		var scale_xy := Vector2(1.0,1.0-0.32*fall)
		target.draw_set_transform_matrix(transform*Transform2D(angle,scale_xy,0,pivot))
		var tint := Color(3.4,0.27,0.27)
		if b.bee:
			var local := Transform2D(0,Vector2(side,1),0,b.pos-pivot)
			target.draw_set_transform_matrix(transform*Transform2D(angle,scale_xy,0,pivot)*local)
			preload("res://game/hive-view.gd").body(target,b,tint,b.death_tick)
		elif b.cart:
			var body := Transform2D(b.facing,Vector2.ONE*(b.radius/22.0),0,b.pos-pivot)
			target.draw_set_transform_matrix(transform*Transform2D(angle,scale_xy,0,pivot)*body)
			preload("res://game/arena-effects.gd").cartBody(target,tint)
		else:
			target.draw_texture_rect(texture,Rect2(-b.radius,-1.78*b.radius,b.radius*2,b.radius*2),false,tint)
		target.draw_set_transform_matrix(transform)
		return
	var center := pivot+Vector2(side*b.radius*0.55,0)
	var scale := 0.48 if b.bee else 1.0
	for i in (10 if b.bee else 22):
		var t := (age-Sim.FALL_TICKS-i%9)/float(46+i%18)
		if t<0 or t>=1:
			continue
		var direction := Vector2.RIGHT.rotated(i*2.4)
		var p := center+scale*(direction*(6+(i%6)*3+t*(22+i%17))-Vector2(0,42*t))
		var size := Vector2.ONE*scale*(12+i%5*3)
		var shade := 0.72+0.07*(i%5)
		target.draw_texture_rect(SMOKE[int(t*8)],Rect2((p-size/2).round(),size),false,Color(shade,shade,shade,1-t*t))

