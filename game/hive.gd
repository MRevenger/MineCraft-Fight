extends RefCounted

var swarm := []
var freeTiles: Array[Vector2i] = []
var wallCount := -1
var fallen := []
var alarms := {}
var cues := {}
var lastCue := {}

func sound(sim,key: String):
	if sim.ticks-lastCue.get(key,-1000)>=24:
		lastCue[key] = sim.ticks
		cues[key] = true

func spawn(sim,nest):
	var b = sim.Ball.new(nest.pos,Vector2.ZERO)
	b.team = nest.team
	b.label = "蜜蜂"
	b.baseHp = int(nest.stats.beeHp)
	b.max_hp = b.baseHp
	b.hp = b.baseHp
	b.radius = 11
	b.damage = nest.damage
	b.stats = {"enchants":nest.stats.enchants,"radius":11}
	inheritRanks(b,nest)
	b.enchant_rng = sim.match_rng
	b.status.cfg = sim.rules.effects
	b.bee = {"home":nest,"state":"gather","start":sim.ticks,"angle":sim.match_rng.randf_range(0,TAU),
		"orbit":sim.match_rng.randf_range(55,142),"target":null}
	nest.hive.count += 1
	swarm.append(b)
	sim.balls.append(b)
	sound(sim,"exit")
	return b

static func inheritRanks(b,nest):
	if b.enchants!=nest.enchants:
		b.enchants = nest.enchants.duplicate()
		b.refreshMaxHp()

func alarm(victim,source):
	if victim.team==source.team or not (victim.hive or victim.bee):
		return
	var nest = victim if victim.hive else victim.bee.home
	alarms[nest] = source

func retire(sim,b):
	b.hp = 0
	b.death_tick = sim.ticks
	fallen.append(b)
	b.bee.home.hive.count -= 1
	swarm.erase(b)
	sim.balls.erase(b)
	sound(sim,"death")

func respond(sim):
	for b in swarm.duplicate():
		if b.hp<=0 or b.bee.home.hp<=0:
			retire(sim,b)
	if alarms.is_empty():
		return
	for b in swarm:
		var f: Dictionary = b.bee
		var target = alarms.get(f.home)
		if not target or target.hp<=0 or b.hp<=0 or f.state=="spent":
			continue
		if f.state=="work":
			b.pos = f.home.pos
			sim.balls.append(b)
			sound(sim,"exit")
		f.state = "attack"
		f.target = weakref(target)
		sound(sim,"angry")
	alarms.clear()

func spread(sim,nest) -> bool:
	if sim.layout.is_empty():
		return false
	# Only destructible walls can expose more floor during a match.
	if wallCount!=sim.obstacles.size():
		wallCount = sim.obstacles.size()
		freeTiles.clear()
		for y in int(sim.Terrain.SIZE.y):
			for x in int(sim.Terrain.SIZE.x):
				var cell := Vector2i(x,y)
				if sim.obstacles.has(cell) or sim.blocks.fields.get(cell)=="honey_block":
					continue
				if sim.Terrain.contains(sim.layout,Vector2(cell)+Vector2.ONE*0.5):
					freeTiles.append(cell)
	if freeTiles.is_empty():
		return false
	var best := INF
	var grid: Vector2 = (nest.pos-sim.STAGE.position)/sim.CELL
	var index := 0
	for i in freeTiles.size():
		var distance := grid.distance_squared_to(Vector2(freeTiles[i])+Vector2.ONE*0.5)
		if distance<=best:
			best = distance
			index = i
	var tile := freeTiles[index]
	freeTiles.remove_at(index)
	sim.blocks.fields[tile] = "honey_block"
	if not sim.layout.has("fields"):
		sim.layout.fields = {}
	sim.layout.fields[str(tile.y*36+tile.x)] = "honey_block"
	sim.blocks.dirty = true
	sim.blocks.emitFx(sim,"honey_block",tile)
	return true

func produce(sim,nest):
	var h: Dictionary = nest.hive
	h.honey += 1
	sound(sim,"drip")
	if h.honey<3:
		return
	h.honey = 0
	var low: bool = nest.hp<=nest.max_hp*0.8
	var few: bool = h.count<4
	var weights := PackedFloat32Array([70 if low else (10 if nest.hp<nest.max_hp else 0),
		65.0 if few and not low else 40.0/maxi(4,h.count), 35 if not low and not few else 10, 35 if not low and not few else 10])
	match sim.match_rng.rand_weighted(weights):
		0: sim.heal(nest,nest.max_hp*nest.stats.healFraction)
		1: spawn(sim,nest)
		2: h.boost = sim.ticks+roundi(nest.stats.boostSeconds/sim.STEP)
		3:
			if not spread(sim,nest):
				h.boost = sim.ticks+roundi(nest.stats.boostSeconds/sim.STEP)

func sting(sim,b,target):
	var damage := roundi(b.damage*maxf(0,1+b.bonus("sharpness")))
	if sim.direct_hit(b,target,damage):
		var frames := roundi(b.bee.home.stats.poisonSeconds/sim.STEP)
		var dose: Dictionary = target.status.active.get("poison",{})
		var strength := 1.0/preload("res://game/status-effects.gd").period(sim.rules.effects.poison,1)
		var expiry: int = dose.get("doses",{}).get(strength,{}).get("end",sim.ticks)
		target.status.apply("poison",1,frames+maxi(0,expiry-sim.ticks),sim.ticks)
	b.bee.state = "spent"
	b.bee.start = sim.ticks
	b.velocity = (b.pos-target.pos).normalized()*70
	sound(sim,"sting")

func step(sim):
	while not fallen.is_empty() and sim.ticks-fallen.front().death_tick>=sim.DEATH_TICKS:
		fallen.pop_front()
	for nest in sim.balls.duplicate():
		if nest.hive and nest.hp>0 and not nest.stunned(sim.ticks) and sim.ticks>=nest.skillReadyTick:
			spawn(sim,nest)
			nest.skillReadyTick = sim.ticks+maxi(1,roundi(nest.cooldown/sim.STEP))
	for b in swarm.duplicate():
		var f: Dictionary = b.bee
		var nest = f.home
		var age: int = sim.ticks-f.start
		if b.hp<=0 or nest.hp<=0 or (f.state=="spent" and age>=roundi(3.0/sim.STEP)):
			retire(sim,b)
			continue
		inheritRanks(b,nest)
		var timeScale := maxf(0.1,1-b.bonus("efficiency"))
		if f.state=="work":
			b.pos = nest.pos
			if age>=maxi(1,roundi(nest.stats.workSeconds*timeScale/sim.STEP)):
				produce(sim,nest)
				f.state = "gather"
				f.start = sim.ticks
				age = 0
				sim.balls.append(b)
				sound(sim,"exit")
			else:
				if age==60:
					sound(sim,"work")
				continue
		b.previousPos = b.pos
		if b.rooted(sim.ticks):
			continue
		var cfg: Dictionary = nest.stats
		var goal: Vector2 = nest.pos
		var speed: float = cfg.flightSpeed
		if f.state=="attack":
			var target = f.target.get_ref()
			if not target or target.hp<=0 or (target.bee and target.bee.state=="work"):
				f.state = "gather"
				f.start = sim.ticks
				age = 0
			else:
				goal = target.pos
				speed = cfg.attackSpeed
				if b.pos.distance_to(goal)<=target.radius+b.radius and not target.dashing:
					sting(sim,b,target)
					continue
		if f.state=="gather":
			var duration: float = cfg.gatherSeconds-(2 if sim.ticks<nest.hive.boost else 0)
			if age>=maxi(1,roundi(duration*timeScale/sim.STEP)):
				f.state = "return"
			else:
				if age==60:
					sound(sim,"pollinate")
				var angle: float = f.angle+age*sim.STEP*1.45
				goal += Vector2.from_angle(angle)*(f.orbit+18*sin(angle*3))
				goal = goal.clamp(sim.limits.position+Vector2.ONE*12,sim.limits.end-Vector2.ONE*12)
				if sim.layout.get("circle",false):
					goal = sim.STAGE.get_center()+(goal-sim.STAGE.get_center()).limit_length(sim.layout.radius*sim.CELL.x-12)
		if f.state=="return" and b.pending==0 and b.poisonDamage==0 and b.pos.distance_to(nest.pos)<=nest.radius:
			f.state = "work"
			f.start = sim.ticks
			sim.balls.erase(b)
			sound(sim,"enter")
			continue
		if f.state=="spent":
			goal = b.pos+b.velocity
			speed = 55
		sim.blocks.sample(sim,b,b.pos)
		b.pos = b.pos.move_toward(goal,speed*sim.STEP*b.motionScale())
		if f.state=="spent":
			sim.resolve_wall(b)
		else:
			b.velocity = (b.pos-b.previousPos)/sim.STEP

