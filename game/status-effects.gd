extends RefCounted

# Combat runs at 120 Hz. Configured tick intervals use Java's 20 Hz clock.
const CONFIG_TICK := 6
const MAX_LEVEL := 256
var active := {}
var shield := 0
var moveScale := 1.0
var cfg: Dictionary

func level(id: String) -> int:
	return int(active[id].level) if active.has(id) else 0

func magnitude(id: String) -> float:
	return active[id].level*active[id].potency if active.has(id) else 0.0

func refresh():
	moveScale = (1.0+magnitude("speed")*cfg.speed.perLevel)*maxf(0.1,1.0-magnitude("slowness")*cfg.slowness.perLevel)
	shield = mini(shield,roundi(level("absorption")*cfg.absorption.perLevel))

static func period(spec: Dictionary,rank: int) -> int:
	var base := maxi(1,int(spec.intervalTicks)>>((rank-1)%32))
	var immune := int(spec.get("immunityTicks",0))
	return CONFIG_TICK*base*maxi(1,ceili(float(immune)/base))

# Keep one HUD icon while each burn source owns its expiry and tick phase.
func addBurn(source: String,frames: int,tick: int,skipLast: bool):
	var interval := period(cfg.burning,1)
	var burn: Dictionary = active.get("burning",{"level":1,"end":0,"sources":{}})
	var timer: Dictionary = burn.sources.get(source,{"next":tick+interval,"end":0,"skipLast":false})
	var until := tick+frames
	if until>=timer.end:
		timer.skipLast = skipLast if until>timer.end else (skipLast and timer.skipLast)
		timer.end = until
	burn.sources[source] = timer
	burn.end = maxi(burn.end,until)
	active.burning = burn

func advanceBurn(sim,b,burn: Dictionary):
	var hits := 0
	var tick: int = sim.ticks
	for source in burn.sources.keys():
		var timer: Dictionary = burn.sources[source]
		if tick>timer.end:
			burn.sources.erase(source)
		elif tick>=timer.next:
			timer.next += period(cfg.burning,1)
			if not timer.skipLast or tick<timer.end:
				hits += 1
	if burn.sources.is_empty():
		remove("burning")
	elif hits>0 and not active.has("fire_resistance"):
		for hit in mini(2,hits):
			b.pending += sim.mining.defend(sim,b,int(cfg.burning.amount)*(2 if sim.environment=="下界" else 1),"fire")

func apply(id: String,rank: int,frames: int,tick: int,skipLast:=false,potency:=1.0,burnSource:="normal"):
	if not cfg.has(id) or rank<1 or frames<=0:
		return
	if id=="burning":
		addBurn(burnSource,frames,tick,skipLast)
		return
	if id in ["blindness","invisibility","fire_resistance"]:
		rank = 1
	rank = mini(MAX_LEVEL,rank)
	var spec: Dictionary = cfg[id]
	var end := tick+frames
	var old: Dictionary = active.get(id,{})
	# A shorter amplified dose must not inherit a weaker dose's longer timer.
	var interval := period(spec,rank) if spec.has("intervalTicks") else 0
	var strength := potency/interval if interval>0 else potency*rank
	var doses: Dictionary = old.get("doses",{})
	var previous: Dictionary = doses.get(strength,{})
	if not previous.is_empty():
		if previous.end>end:
			return
	doses[strength] = {"level":rank,"potency":potency,"end":end,"interval":interval}
	if not old.is_empty() and old.strength>=strength:
		if old.strength==strength:
			old.end = end
		return
	var nextTick := tick+interval
	if not old.is_empty() and old.interval==interval:
		nextTick = old.next
	active[id] = {"level":rank,"potency":potency,"strength":strength,"end":end,"doses":doses,
		"interval":interval,"next":nextTick,"start":tick}
	if id=="absorption":
		shield = roundi(spec.perLevel*rank)
	refresh()

func remove(id: String):
	active.erase(id)
	refresh()

func advance(sim,b):
	var tick: int = sim.ticks
	for id in active.keys():
		var dose: Dictionary = active[id]
		if id=="burning":
			advanceBurn(sim,b,dose)
			continue
		if tick>dose.end:
			var best := 0.0
			for strength in dose.doses.keys():
				if dose.doses[strength].end<tick:
					dose.doses.erase(strength)
				else:
					best = maxf(best,strength)
			if best==0:
				remove(id)
				continue
			dose.merge(dose.doses[best],true)
			dose.strength = best
			dose.start = tick-1
			dose.next = dose.start+dose.interval
			refresh()
		if dose.interval==0:
			continue
		var scaled := float(cfg[id].amount)*float(dose.potency)
		if tick<dose.next:
			# Very short splash and cloud doses can expire before their first tick.
			if tick!=dose.end or tick-dose.start>=dose.interval or id not in ["regeneration","poison"]:
				continue
			scaled *= float(tick-dose.start)/dose.interval
		dose.next += dose.interval
		var amount := roundi(scaled)
		match id:
			"regeneration":
				sim.heal(b,amount)
			"poison":
				b.poisonDamage += sim.mining.defend(sim,b,roundi(amount*sim.poison_multiplier),"poison")
			"wither":
				b.pending += sim.mining.defend(sim,b,amount,"wither")

func outputScale() -> float:
	var bonus := float(cfg.strength.get("ratioPerLevel",0.3))*magnitude("strength")
	var penalty := float(cfg.weakness.get("ratioPerLevel",0.3))*magnitude("weakness")
	return maxf(0.2,1.0+bonus-penalty)

func melee(base: float) -> float:
	return maxf(minf(base,1.0),base*outputScale())

func protection() -> float:
	return maxf(0,1.0-level("resistance")*cfg.resistance.perLevel) if active.has("resistance") else 1.0

func blockAttack(damage: int) -> bool:
	if damage<=0 or not active.has("invisibility"):
		return false
	remove("invisibility")
	return true

func visibleRange(base: float,blockSize: float) -> float:
	if active.has("blindness"):
		base = minf(base,blockSize*cfg.blindness.sightBlocks)
	return base
