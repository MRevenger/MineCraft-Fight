extends RefCounted

const TABLE = preload("res://art/mc/enchanting-table.png")
const BOOK = preload("res://art/mc/enchanted-book.png")
const LINK = preload("res://art/fx/iron-chain.png")
const Fx = preload("res://game/arena-effects.gd")

static func altar(view,b,tint):
	var radius: float = b.radius
	var pos: Vector2 = b.pos.round()
	var t: float = view.sim.ticks*view.sim.STEP
	var book := pos+Vector2(0,-radius*0.64+sin(t*4)*2)
	Fx.light(view,book,radius*1.7,Color(0.61,0.24,1,0.54*tint.a))
	view.draw_texture_rect(TABLE,Rect2(pos-Vector2.ONE*radius,Vector2.ONE*radius*2),false,tint)
	view.draw_texture_rect(BOOK,Rect2(book-Vector2.ONE*radius*0.46,Vector2.ONE*radius*0.92),false,tint)
	for i in 8:
		var phase := fposmod(t*0.62+i*0.618,1)
		var pt := book+Vector2.from_angle(i*2.4+t)*radius*1.45*(1-phase)
		view.draw_rect(Rect2(pt.round(),Vector2(3,3)),Color(0.6,1,1,sin(phase*PI)*tint.a))
	var age: int = view.sim.ticks-b.castTick
	if b.castTick<0 or age>=52:
		return
	var color := Color("ff465e" if b.hostileCast else "78fff2")
	var normal: Vector2 = book.direction_to(b.impact).orthogonal()
	for i in 24:
		var f := fposmod(age/52.0+i/24.0,1)
		var pt: Vector2 = book.lerp(b.impact,f)+normal*sin(f*TAU*2+t*17)*6+Vector2.UP*36*sin(f*PI)
		view.draw_rect(Rect2(pt.round(),Vector2(4,4)),Color(color,1-age/52.0))

static func projectile(view,shot):
	var age: int = view.sim.ticks-shot.start
	var dir: Vector2 = shot.direction
	var world = view.get_arena_transform()
	for i in 8:
		var t := fposmod(age/40.0+i/8.0,1)
		if t*40>age:
			continue
		var point: Vector2 = shot.pos-dir*t*100+dir.orthogonal()*sin(age*0.19+i)*t*22
		view.draw_set_transform_matrix(world*Transform2D(t*5+i,point))
		view.draw_texture_rect(preload("res://art/fx/paper.png"),Rect2(-7,-7,14,14),false,Color(1,1,1,1-t))
	view.draw_set_transform_matrix(world*Transform2D(age*0.12,shot.pos))
	view.draw_texture_rect(preload("res://art/mc/writable-book.png"),Rect2(-16,-16,32,32),false)
	view.draw_set_transform_matrix(world)

static func chains(view,b):
	var age: int = view.sim.ticks-b.bindTick
	var r: float = b.radius
	for side in [-1,1]:
		var angle: float = side*(0.96+0.35*maxf(0,1-age/20.0))
		view.draw_set_transform_matrix(view.get_arena_transform()*Transform2D(angle,b.pos))
		for i in range(-1,2):
			view.draw_texture_rect(LINK,Rect2(-5,(i-0.5)*r,10,r),false,Color(2,2,2))
	view.draw_set_transform_matrix(view.get_arena_transform())
	if age<25:
		for i in 12:
			var pt: Vector2 = b.pos+Vector2.from_angle(i*TAU/12)*(r+age)
			view.draw_rect(Rect2(pt,Vector2.ONE*3),Color(0.84,0.91,1,1-age/25.0))