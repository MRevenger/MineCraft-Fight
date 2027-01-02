extends RefCounted

var shots := []
var clouds := []
var bursts := []
var events := []

func reset():
	shots.clear()
	clouds.clear()
	bursts.clear()
	events.clear()

func setup(b,seconds: float,stepSize: float):
	var period := maxi(1,roundi(b.cooldown/stepSize))
	b.brew = {"period":period,"cd":period,"seconds":seconds,"work":0,"total":1,
		"queue":[],"drink":{},"left":0,"gap":0,"airborne":false}

static func pick(rng: RandomNumberGenerator,items: Dictionary) -> String:
	var weights := PackedFloat32Array()
	for value in items.values():
		weights.append(maxf(0,value.get("weight",0) if value is Dictionary else value))
	if weights.is_empty() or weights.count(0.0)==weights.size():
		return ""
	var index := rng.rand_weighted(weights)
	return items.keys()[index] if index>=0 else ""

static func roll(b,rng: RandomNumberGenerator) -> Dictionary:
	var cfg: Dictionary = b.stats
	var id := pick(rng,cfg.pool)
	if id.is_empty():
		return {}
	var spec: Dictionary = cfg.pool[id]
	var key := pick(rng,spec.levels)
	if key.is_empty():
		return {}
	var cap := maxi(1,int(key)+int(b.bonus("purification")))
	if int(key)>cap:
		key = "1"
	for candidate in spec.levels:
		if int(key)<int(candidate) and int(candidate)<=cap:
			key = candidate
	var level: Dictionary = spec.levels[key]
	var seconds: float = level.seconds
	if level.has("extended") and rng.randf()<cfg.extendedChance:
		seconds = level.extended
	var form := pick(rng,cfg.negativeTypes if spec.negative else cfg.positiveTypes)
	if form not in ["drink","splash","lingering"] or (spec.negative and form=="drink"):
		form = "splash"
	return {"id":id,"rank":int(key),"form":form,"negative":spec.negative,
		"seconds":seconds*cfg.get("durationScale",1.0)*(1+b.bonus("lasting")),"amount":spec.get("amount",0)*pow(2,int(key)-1)}

# Snapshot at use, so an earlier drink can empower later bottles in this batch.
static func takeBottle(b) -> Dictionary:
	var dose: Dictionary = b.brew.queue.pop_front()
	dose.potency = 1.0 if dose.id in ["invisibility","fire_resistance"] else b.status.outputScale()
	return dose

static func applyDose(sim,b,dose: Dictionary,factor:=1.0,cloud:=false,source=null):
	if dose.amount>0:
		var amount := roundi(dose.amount*dose.get("potency",1.0)*(0.5 if cloud else factor))
		if dose.negative:
			if not b.status.blockAttack(amount):
				b.pending += sim.mining.defend(sim,b,amount,"magic")
				if source and amount>0 and b.status.protection()>0:
					sim.colony.alarm(b,source)
		else:
			sim.heal(b,amount)
	elif factor>0 and dose.seconds>0:
		sim.grantEffect(b,dose.id,dose.rank,dose.seconds*factor,false,dose.get("potency",1.0))

static func aim(sim,b,dose: Dictionary):
	if dose.negative:
		return sim.nearest_enemy(b)
	var sight: float = b.status.visibleRange(b.stats.tracking,sim.CELL.x)
	var allies := []
	for ally in sim.balls:
		if ally.hp>0 and ally.team==b.team and b.pos.distance_to(ally.pos)<=sight:
			allies.append(ally)
	return allies[sim.match_rng.randi_range(0,allies.size()-1)]

func finishUse(b,stepSize: float):
	b.brew.airborne = false
	b.brew.drink = {}
	if b.brew.queue.is_empty():
		b.brew.cd = b.brew.period
		b.brew.gap = 0
	else:
		b.brew.gap = maxi(0,roundi(b.stats.gapSeconds/stepSize))

func updateStand(sim,b):
	var state: Dictionary = b.brew
	var cfg: Dictionary = b.stats
	# Only the last completed drink or impact can restart the cooldown.
	if state.cd>0:
		state.cd -= 1
		if state.cd>0:
			return
	if state.work>0:
		state.work -= 1
		if state.work>0:
			return
		for i in 3:
			var potion := roll(b,sim.match_rng)
			if not potion.is_empty():
				state.queue.append(potion)
		if state.queue.is_empty():
			state.cd = state.period
			return
	elif state.queue.is_empty() and state.drink.is_empty() and not state.airborne:
		state.total = maxi(1,roundi(state.seconds*(1-b.bonus("efficiency"))/sim.STEP))
		state.work = state.total
		events.append("brew")
		return
	if not state.drink.is_empty():
		state.left -= 1
		if state.left<=0:
			applyDose(sim,b,state.drink)
			finishUse(b,sim.STEP)
		return
	if state.airborne:
		return
	if state.gap>0:
		state.gap -= 1
		if state.gap>0:
			return
	if state.queue.is_empty():
		return
	var dose: Dictionary = state.queue.front()
	if dose.form=="drink":
		state.drink = takeBottle(b)
		state.left = maxi(1,roundi(cfg.drinkSeconds/sim.STEP))
		events.append("drink")
		return
	var target = aim(sim,b,dose)
	if target==null:
		return
	var point: Vector2 = target.pos
	state.airborne = true
	var flight := maxi(24,roundi(b.pos.distance_to(point)/maxf(1,cfg.throwSpeed)/sim.STEP))
	shots.append({"owner":b,"dose":takeBottle(b),"origin":b.pos,"pos":point,
		"selfCast":dose.form=="lingering" and target==b,
		"start":sim.ticks,"end":sim.ticks+flight})
	events.append("throw")

func shatter(sim,shot):
	var cfg: Dictionary = shot.owner.stats
	var dose: Dictionary = shot.dose
	var radius: float = cfg.splashBlocks*sim.CELL.x
	events.append("break")
	bursts.append({"pos":shot.pos,"id":dose.id,"tick":sim.ticks})
	finishUse(shot.owner,sim.STEP)
	if dose.form=="lingering":
		var size: float = cfg.cloudBlocks*sim.CELL.x
		clouds.append({"owner":shot.owner,"pos":shot.pos,"dose":dose,"radius":size,"next":{},
			"start":sim.ticks,"cost":cfg.cloudCostBlocks*sim.CELL.x,
			"lifetime":maxi(1,roundi(cfg.cloudSeconds/sim.STEP)),"remaining":size,"size":size,"scale":cfg.cloudDurationScale,
			"repeat":maxi(1,roundi(cfg.cloudRepeat/sim.STEP))})
		return
	for b in sim.balls:
		if b.hp<=0:
			continue
		var distance: float = b.pos.distance_to(shot.pos)
		if distance<radius:
			applyDose(sim,b,dose,1.0 if distance<=b.radius else 1-distance/radius,false,shot.owner)

func step(sim):
	while not bursts.is_empty() and sim.ticks-bursts.front().tick>=54:
		bursts.pop_front()
	for b in sim.balls:
		if not b.brew.is_empty() and b.hp>0 and not b.stunned(sim.ticks):
			updateStand(sim,b)
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary = shots[i]
		if shot.selfCast and shot.owner.hp>0:
			shot.pos = shot.owner.pos
		if sim.ticks>=shot.end:
			shatter(sim,shots.pop_at(i))
	for i in range(clouds.size()-1,-1,-1):
		var cloud: Dictionary = clouds[i]
		var age: int = sim.ticks-cloud.start
		cloud.radius = cloud.remaining-cloud.size*age/cloud.lifetime
		if age>=cloud.lifetime or cloud.radius<=0:
			clouds.remove_at(i)
			continue
		var count := 0
		for b in sim.balls:
			if b.hp<=0 or sim.ticks<cloud.next.get(b,0):
				continue
			if b.pos.distance_to(cloud.pos)<=cloud.radius:
				applyDose(sim,b,cloud.dose,cloud.scale,true,cloud.get("owner"))
				cloud.next[b] = sim.ticks+cloud.repeat
				count += 1
		cloud.remaining -= count*cloud.cost
		cloud.radius -= count*cloud.cost
		if cloud.radius<=0:
			clouds.remove_at(i)
