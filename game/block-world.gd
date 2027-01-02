extends RefCounted

const Rules = preload("res://game/block-rules.gd")
var fields := {}
var solids := {}
var specs := {}
var events := []
var hits := {}
var ready := {}
var dirty := false
var pistons := {}
var maxBoost := 1.0

func setup(sim):
	fields.clear()
	solids.clear()
	events.clear()
	hits.clear()
	pistons.clear()
	ready.clear()
	dirty = true
	maxBoost = 1
	for id in Rules.SPECS:
		specs[id] = Rules.values(sim.layout,id)
	for layer in ["fields","walls"]:
		var tiles: Dictionary = sim.layout.get(layer,{})
		for key in tiles:
			var cell := Vector2i(int(key)%36,int(key)/36)
			if not sim.Terrain.contains(sim.layout,Vector2(cell)+Vector2.ONE*0.5):
				continue
			var id: String = tiles[key]
			if layer=="fields" and id in Rules.FIELDS:
				fields[cell] = id
				if id=="ice":
					maxBoost = 1+specs.ice.boost/100.0
			elif layer=="walls" and id in Rules.SOLIDS:
				solids[cell] = id

func beginTick(tick: int):
	for cell in pistons.keys():
		if tick-pistons[cell].tick>=36:
			pistons.erase(cell)
			dirty = true
	while not events.is_empty() and tick-events.front().tick>72:
		events.pop_front()

func emitFx(sim,id: String,cell: Vector2i,normal:=Vector2.UP,radius:=0.0):
	var center: Vector2 = sim.STAGE.position+(Vector2(cell)+Vector2.ONE*0.5)*sim.CELL
	events.append({"cell":cell,"id":id,"pos":center,"tick":sim.ticks,"dir":normal,"radius":radius})
	if events.size()>180:
		events.pop_front()

func sample(sim,b,pos: Vector2) -> float:
	if fields.is_empty():
		return 1.0
	var cell := Vector2i(((pos-sim.STAGE.position)/sim.CELL).floor())
	var id: String = "" if sim.obstacles.has(cell) else fields.get(cell,"")
	if id=="honey_block" and (b.hive or b.bee):
		id = ""
	if b.fieldId!=id:
		b.fieldId = id
		if not id.is_empty():
			emitFx(sim,id,cell)
	b.fieldScale = 1.0
	if id=="magma_block":
		sim.ignite(b,"magma")
	elif id=="ice":
		b.fieldScale = maxBoost
		if b.cart:
			b.fieldScale = minf(maxBoost,b.stats.speedLimit/maxf(0.001,b.velocity.length()))
	elif not id.is_empty():
		b.fieldScale = 1.0-specs[id].slow/100.0
	return b.fieldScale

func destroy(sim,cell: Vector2i):
	solids.erase(cell)
	sim.obstacles.erase(cell)
	sim.layout.walls.erase(str(cell.y*36+cell.x))
	dirty = true

func impulse(b,force: Vector2):
	if b.charging or b.dashing:
		b.roam += force
	else:
		b.velocity += force
		limit(b)

func limit(b):
	b.velocity = b.velocity.limit_length(b.stats.speedLimit if b.cart else 9999.0)
	if b.cart and not b.velocity.is_zero_approx():
		b.facing = b.velocity.angle()

func hit(sim,b,cell: Vector2i,normal: Vector2):
	if not solids.has(cell):
		return
	var id: String = solids[cell]
	var cfg: Dictionary = specs[id]
	var tick: int = sim.ticks
	var key := str(cell.y*36+cell.x)
	if id=="magma_block":
		sim.ignite(b,"magma")
	if tick<ready.get(cell,-1):
		return
	match id:
		"slime_block":
			if tick==b.slimeTick:
				return
			b.slimeTick = tick
			b.velocity *= 1.0+cfg.bounce/100.0
			limit(b)
		"magma_block":
			ready[cell] = tick+12
		"piston":
			normal = Rules.direction(sim.layout.get("wallsTurns",{}).get(key,0))
			ready[cell] = tick+maxi(1,roundi(cfg.cooldown*0.001/sim.STEP))
			pistons[cell] = {"dir":normal,"tick":tick}
			dirty = true
			impulse(b,normal*cfg.push)
		"glass":
			hits[cell] = hits.get(cell,0)+1
			if hits[cell]<cfg.hits:
				emitFx(sim,"crack",cell,normal)
				return
			destroy(sim,cell)
		"tnt":
			var center: Vector2 = sim.obstacles[cell].get_center()
			destroy(sim,cell)
			for target in sim.balls:
				if target.hp<=0 or (target!=b and target.pos.distance_to(center)>cfg.radius+target.radius):
					continue
				target.pending += sim.mining.defend(sim,target,int(cfg.damage),"blast")
				var dir := center.direction_to(target.pos)
				impulse(target,(normal if target==b or dir.is_zero_approx() else dir)*cfg.push)
	emitFx(sim,id,cell,normal,cfg.get("radius",0.0))
