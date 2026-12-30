extends RefCounted

const STAND = preload("res://art/brewing/brewing-stand.png")
const LIQUID = preload("res://art/brewing/potion-overlay.png")
const GLASS = {
	"drink":preload("res://art/brewing/potion.png"),
	"splash":preload("res://art/brewing/splash-potion.png"),
	"lingering":preload("res://art/brewing/lingering-potion.png")
}
const AUDIO = {
	"drink":preload("res://art/brewing/drink.ogg"),
	"brew":preload("res://art/brewing/brew1.ogg"),
	"throw":preload("res://art/brewing/throw1.ogg"),
	"break":preload("res://art/fx/block-glass.ogg")
}
const Fx = preload("res://game/arena-effects.gd")
const Status = preload("res://game/status-view.gd")

static func color(id: String) -> Color:
	return Color(Status.COLORS.get(id,"ff4365" if id=="healing" else "b53898"))

static func bottle(view,dose,point,angle,size):
	var rect := Rect2(-Vector2.ONE*size/2,Vector2.ONE*size)
	view.draw_set_transform_matrix(view.get_arena_transform()*Transform2D(angle,point))
	view.draw_texture_rect(LIQUID,rect,false,color(dose.id))
	view.draw_texture_rect(GLASS[dose.form],rect,false)
	view.draw_set_transform_matrix(view.get_arena_transform())

static func stand(view,b,tint):
	var state: Dictionary = b.brew
	var t: float = view.sim.ticks*view.sim.STEP
	var r: float = b.radius
	if state.work>0:
		Fx.light(view,b.pos,r*2.3,Color(0.67,0.33,1,0.36))
		for i in 16:
			var phase := fposmod(t*1.2+i*0.618,1)
			var offset := Vector2(sin(t*5+i*2.4)*1.16,0.8-2*phase)*r
			var tintFx := Color.from_hsv(fposmod(i*0.31+t*0.4,1),0.64,1,sin(phase*PI))
			view.draw_texture_rect(Status.SWIRL,Rect2(b.pos+offset-Vector2.ONE*5,Vector2.ONE*10),false,tintFx)
	view.draw_texture_rect(STAND,Rect2(b.pos-Vector2.ONE*r,Vector2.ONE*r*2),false,tint)
	if not state.drink.is_empty():
		bottle(view,state.drink,b.pos+Vector2(r,-7+sin(t*18)*2),1.9+sin(t*14)*0.2,25)
	var count := mini(3,state.queue.size())
	for i in count:
		bottle(view,state.queue[i],b.pos+Vector2((i-(count-1)*0.5)*14,r-3),0,15)

static func pools(view):
	for cloud in view.sim.brewing.clouds:
		var c := color(cloud.dose.id)
		var radius: float = cloud.radius
		var t: float = (view.sim.ticks-cloud.start)*view.sim.STEP
		var alpha := clampf(1+t,0.08,1)
		view.draw_circle(cloud.pos,radius,Color(c,0.16*alpha))
		view.draw_arc(cloud.pos,radius,0,TAU,72,Color(c,0.68*alpha),1.6,true)
		for i in ceili(radius*0.65):
			var phase := fposmod(t*0.6+i*0.618,1)
			var offset := Vector2.from_angle(i*2.4+t*0.34)*radius*sqrt(fposmod(i*0.317+phase*0.15,1))
			var p: Vector2 = cloud.pos+offset-Vector2(6,phase*12)
			view.draw_texture_rect(Status.SWIRL,Rect2(p,Vector2.ONE*12),false,Color(c,alpha*sin(phase*PI)))

static func projectiles(view):
	for shot in view.sim.brewing.shots:
		var fraction := clampf(float(view.sim.ticks-shot.start)/(shot.end-shot.start),0,1)
		var point: Vector2 = shot.origin.lerp(shot.pos,fraction)+Vector2.UP*62*sin(PI*fraction)
		Fx.light(view,point,24,Color(color(shot.dose.id),0.55))
		bottle(view,shot.dose,point,fraction*TAU,26)
	for burst in view.sim.brewing.bursts:
		var t := clampf((view.sim.ticks-burst.tick)/54.0,0,1)
		var c := color(burst.id)
		Fx.light(view,burst.pos,95,Color(c,0.54*(1-t)))
		for i in 36:
			var p: Vector2 = burst.pos+Vector2.from_angle(i*2.4)*(30+i%7*10)*sqrt(t)
			view.draw_texture_rect(Status.SWIRL,Rect2(p-Vector2.ONE*6,Vector2.ONE*12),false,Color(c.lightened(0.12*(i%4)),1-t))
