extends RefCounted
const Rules = preload("res://game/block-rules.gd")
const Terrain = preload("res://game/terrain.gd")
const Sfx = preload("res://game/sfx.gd")
const Effects = preload("res://game/arena-effects.gd")
const SOUNDS = {
	"slime_block":preload("res://art/fx/block-slime.ogg"),
	"honey_block":preload("res://art/fx/block-honey.ogg"),
	"magma_block":preload("res://art/fx/block-magma.ogg"),
	"tnt":preload("res://art/fx/block-blast.ogg"),
	"glass":preload("res://art/fx/block-glass.ogg"),
	"ice":preload("res://art/fx/block-ice.ogg"),
	"soul_sand":preload("res://art/fx/block-soul.ogg"),
	"piston":preload("res://art/fx/block-piston.ogg"),
	"retract":preload("res://art/fx/block-retract.ogg")
}
const SIDE = preload("res://art/mc/piston-side.png")
const INNER = preload("res://art/mc/piston-inner.png")
static var glowTexture = Effects.softLight()
var sources := []
var lastSound := {}

func collect(map):
	sources.clear()
	if map.is_empty():
		return
	for layer in ["floor","fields","walls"]:
		for key in map.get(layer,{}):
			if layer!="walls" and map.walls.has(key):
				continue
			if layer=="floor" and map.get("fields",{}).has(key):
				continue
			var id: String = map[layer][key]
			var field: bool = layer=="fields"
			var shade := Rules.glow(id)
			if shade.is_empty():
				continue
			var pos := Vector2(int(key)%36,int(key)/36)+Vector2.ONE*0.5
			if not Terrain.contains(map,pos):
				continue
			var tint := Color(shade)
			var style := "crystal" if id.contains("amethyst") else ("flame" if id.contains("torch") or id.ends_with("candle") or id=="magma_block" else "dust")
			var dir := Rules.direction(map.get(layer+"Turns",{}).get(key,0))
			if id.contains("torch"):
				pos -= dir*0.13
			sources.append({"p":pos,"tint":tint,"field":field,"style":style,"phase":int(key)*2.39})

func lights(view,origin: Vector2,cell: float,time: float):
	var density := clampf(60.0/maxi(1,sources.size()),0.16,1.0)
	for source in sources:
		var center: Vector2 = origin+source.p*cell
		var phase: float = source.phase
		var tint: Color = source.tint
		var flicker := 0.91+sin(time*5.0+phase)*0.06+sin(time*11.7+phase)*0.03
		var radius := cell*flicker*(1.28 if source.field else 3.4)
		view.draw_texture_rect(glowTexture,Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2),false,Color(tint,0.33*density))
		var inner := 0.62*cell
		view.draw_texture_rect(glowTexture,Rect2(center-Vector2.ONE*inner,Vector2.ONE*inner*2),false,Color(tint,0.36*flicker))
		var u := cell/16
		var flame: bool = source.style=="flame"
		if flame:
			view.draw_rect(Rect2(center-Vector2(1.5,4.5*flicker)*u,Vector2(3,5*flicker)*u),tint)
			view.draw_rect(Rect2(center-Vector2(0.65,2)*u,Vector2(1.3,2.4)*u),Color("fffad6"))
		for i in ceili(density*(3 if source.field else 5)):
			var t := fposmod(time*(0.56+i*0.09)+phase+i*0.38,1.0)
			var p := center+Vector2(sin(phase+i*7+time*1.8+t*2)*(3 if flame else 9),-t*(13 if source.field else 22)+3)*u
			var color := Color(tint.lerp(Color.WHITE,0.35),sin(t*PI))
			if source.style=="crystal":
				p.y += 6*u*sin(phase+i+time*2)
				view.draw_rect(Rect2(p-Vector2(2,0.5)*u,Vector2(4,1)*u),color)
				view.draw_rect(Rect2(p-Vector2(0.5,2)*u,Vector2(1,4)*u),color)
			else:
				view.draw_rect(Rect2(p,Vector2.ONE*u*(1.0+0.7*sin(PI*t))),color)

func advance(view):
	var sim = view.sim
	if sim.blocks.dirty:
		view.backdrop.queue_redraw()
		collect(sim.layout)
		sim.blocks.dirty = false
	for e in sim.blocks.events:
		var age: int = sim.ticks-e.tick
		if age!=0 and not (e.id=="piston" and age==24):
			continue
		if age==24 and sim.blocks.pistons.has(e.cell) and sim.blocks.pistons[e.cell].tick!=e.tick:
			continue
		var key: String = "retract" if age==24 else e.id
		if sim.ticks-lastSound.get(key,-100)<6:
			continue
		lastSound[key] = sim.ticks
		Sfx.play(view,SOUNDS.get(key,Sfx.PLACE),-6 if key=="tnt" else -12)

func drawPistons(view):
	var sim = view.sim
	var camera: Transform2D = view.get_arena_transform()
	for cell in sim.blocks.pistons:
		var part = sim.blocks.pistons[cell]
		var age: int = sim.ticks-part.tick
		var offset := clampf(minf(age/6.0,(36-age)/12.0),0,1)*16
		var center: Vector2 = sim.STAGE.position+(Vector2(cell)+Vector2.ONE*0.5)*sim.CELL
		var local := camera*Transform2D(part.dir.angle()+PI/2,Vector2.ONE*(sim.CELL.x/16.0),0,center)
		view.draw_set_transform_matrix(local)
		# Extended piston UVs: the lower 12 rows stay fixed; only the 4-row cap moves.
		view.draw_texture_rect_region(SIDE,Rect2(-8,-4,16,12),Rect2(0,4,16,12))
		view.draw_texture_rect(INNER,Rect2(-8,-5,16,2),false,Color(0.76,0.76,0.76))
		view.draw_rect(Rect2(-1,-4-offset,4,offset+1),Color(0,0,0,0.4))
		view.draw_set_transform_matrix(local*Transform2D(PI/2,Vector2(0,-4-offset)))
		view.draw_texture_rect_region(SIDE,Rect2(0,-2,offset,4),Rect2(0,0,offset,4))
		view.draw_set_transform_matrix(local)
		view.draw_rect(Rect2(-8,-7-offset,16,4),Color(0,0,0,0.45))
		view.draw_texture_rect_region(SIDE,Rect2(-8,-8-offset,16,4),Rect2(0,0,16,4))
	view.draw_set_transform_matrix(camera)

func burst(view):
	var sim = view.sim
	if not sim.blocks.pistons.is_empty():
		drawPistons(view)
	for e in sim.blocks.events:
		var age: int = sim.ticks-e.tick
		var blast: bool = e.id=="tnt"
		var t := age/(70.0 if blast else 40.0)
		if t>=1:
			continue
		var p: Vector2 = e.pos
		var tint := Color(Rules.COLORS.get(e.id,"cfedff"))
		if e.id=="piston":
			p += e.dir*sim.CELL.x
		var radius: float = e.radius if blast else 38
		Effects.light(view,p,radius*1.5,Color(tint,0.66*(1-t)))
		if blast:
			view.draw_arc(p,radius*(1-pow(1-t,4)),0,TAU,40,Color(1,0.78,0.4,(1-t)*0.9),6*(1-t))
		for i in (33 if blast else 11):
			var d := Vector2.from_angle(i*2.4+e.tick)
			var q := p+d*radius*(0.35+0.065*(i%10))*(1-pow(1-t,3))
			q.y += t*t*(36 if e.id=="glass" else -23)
			var color := tint.lerp(Color.WHITE,(i%4)*0.23)
			if blast:
				color = Color("ffb839") if t<0.24 else Color("55515b").lerp(Color("f3eadd"),(i%7)/6.0)
			var size := (14 if blast else 4)*(1-t*0.78)
			view.draw_rect(Rect2(q.round(),Vector2(size*1.6 if e.id=="glass" else size,size)),Color(color,1-t))
