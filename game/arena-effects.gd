extends RefCounted

const LANTERN = preload("res://art/mc/lantern.png")
const SOUL = preload("res://art/mc/soul_lantern.png")
const CART = preload("res://art/mc/minecart.png")
const RAIL = preload("res://art/mc/rail.png")
const COLORS := {
	"洞穴":"ffb457","下界":"ff572e","末地":"cd89ff","紫水晶洞":"e395ff",
	"草地":"ffeeb0","沙漠":"ffd383","森林":"baff80","丛林":"d3ff64",
	"沼泽":"88f3b2","海底神殿":"6dfff7","极地":"b2edff"
}
const LUMINOUS := {
	"glowstone":"ffcc64","sea_lantern":"87fffc","shroomlight":"ff9f47",
	"amethyst_cluster":"ef9cff","lantern":"ffbc57","soul_lantern":"5efbff",
	"torch":"ffa745","magma_block":"ff6328","jack_o_lantern":"ffb135"
}

static func softLight() -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1.0,0.5)
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0,0.24,0.6,1])
	texture.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.64),Color(1,1,1,0.19),Color(1,1,1,0)])
	return texture

static func light(view,point: Vector2,radius: float,color: Color):
	view.draw_texture_rect(view.lightTexture,Rect2(point-Vector2.ONE*radius,Vector2.ONE*radius*2),false,color)

static func atmosphere(view):
	var sim = view.sim
	if sim.layout.is_empty():
		return
	var theme: String = sim.layout.theme
	var tint := Color(COLORS.get(theme,"ffce77"))
	var area: Rect2 = sim.Terrain.bounds(sim.layout)
	var box := Rect2(sim.STAGE.position+area.position*sim.CELL,area.size*sim.CELL)
	var time: float = sim.ticks*sim.STEP
	var circular: bool = sim.layout.circle
	for i in 6:
		var angle := TAU*i/6.0
		var pos := box.get_center()+Vector2.from_angle(angle)*(box.size.x*0.5+15)
		if not circular:
			pos = box.position+Vector2((0.16+0.34*(i%3))*box.size.x,-15 if i<3 else box.size.y+15)
		var pulse := 0.92+0.05*sin(time*7+i)+0.03*sin(time*13+i*5)
		light(view,pos,166*pulse,Color(tint,0.29))
		light(view,pos,51*pulse,Color(tint,0.48))
		var lamp := SOUL if theme in ["海底神殿","极地","紫水晶洞","末地","沼泽"] else LANTERN
		var lampColor := Color(1.85,0.9,1.4) if theme in ["紫水晶洞","末地"] else Color.WHITE
		view.draw_texture_rect(lamp,Rect2(pos-Vector2(24,28),Vector2(48,48)),false,lampColor)
		for j in 4:
			var t := fposmod(time*0.64+j*0.24+i*0.31,1)
			var q := pos+Vector2(14*sin(i+j*2+t*4)*t,-10-39*t)
			view.draw_rect(Rect2(q.round(),Vector2.ONE*3),Color(tint,1-t))
	for i in 58:
		var t := fposmod(time*(0.08+0.019*(i%5))+0.618*i,1)
		var w := fposmod(0.413*i+sin(time*0.7+i)*0.032,1)
		var pos := box.position+box.size*Vector2(w,t if theme=="极地" else 1-t)
		if circular and pos.distance_to(box.get_center())>box.size.x*0.49:
			continue
		var alpha := sin(t*PI)*(0.38+0.28*sin(i+time*2))
		if i%5==0:
			light(view,pos,16,Color(tint,alpha*0.48))
		view.draw_rect(Rect2(pos.round(),Vector2.ONE*(2+i%3)),Color(tint,alpha))

static func drawCart(view,b,transform: Transform2D,tint: Color):
	var speed: float = b.velocity.length()
	var p: Vector2 = b.pos.round()
	view.draw_set_transform_matrix(transform*Transform2D(b.facing+PI/2,p))
	view.draw_texture_rect(RAIL,Rect2(-15,-39,30,78),false)
	view.draw_set_transform_matrix(transform*Transform2D(b.facing,p))
	if not b.stunned(view.sim.ticks) and speed>0:
		var strength := clampf(speed/450.0,0.15,1.0)
		for i in 8:
			var t := fposmod(view.sim.ticks*0.025+i*0.381,1)
			var q := Vector2(-18-(22+34*strength)*t,(1 if i%2 else -1)*(9+t*(i+4)))
			view.draw_rect(Rect2(q.round(),Vector2(3+strength*5,3)),Color(1,0.57+0.39*t,0.15,(1-t)*0.92))
	view.draw_rect(Rect2(24,-5,6,10),Color("ffce65"))
	light(view,Vector2(28,0),29,Color("ffbd506c"))
	view.draw_set_transform_matrix(transform*Transform2D(b.facing+PI/4,p))
	view.draw_texture_rect(CART,Rect2(-26,-26,52,52),false,tint)
	view.draw_set_transform_matrix(transform)

static func drawStatusFx(view,b):
	var tick: int = view.sim.ticks
	var p: Vector2 = b.pos
	if b.stunned(tick) and b.hp>0:
		for i in 3:
			var angle := tick*0.059+i*TAU/3
			var q := p+Vector2(cos(angle)*(b.radius+8),-b.radius*0.7+sin(angle)*8)
			light(view,q,15,Color("ffb814b3"))
			view.draw_rect(Rect2(q-Vector2(6,2),Vector2(12,4)),Color("ffda46"))
			view.draw_rect(Rect2(q-Vector2(2,6),Vector2(4,12)),Color("fff09c"))
	if b.cart and tick-b.impactTick<38:
		var age: float = (tick-b.impactTick)/38.0
		light(view,b.impactPoint,85,Color(1,0.57,0.12,0.66*(1-age)))
		for i in 20:
			var dir := Vector2.from_angle(i*2.4)
			var q: Vector2 = b.impactPoint+dir*(10+age*(34+i*2))+Vector2.DOWN*28*age*age
			view.draw_line(q,q+dir*8,Color(1,0.56+0.1*(i%5),0.19,1-age),3)
	if b.burn_end>=tick:
		light(view,p,62,Color("ff5e172e"))
	if b.lightning_tick+22>tick:
		light(view,b.lightning_pos,112,Color(0.55,0.85,1,0.52*(1-(tick-b.lightning_tick)/22.0)))
