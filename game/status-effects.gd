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

func refresh():
	moveScale = (1.0+level("speed")*cfg.speed.perLevel)*maxf(0,1.0-level("slowness")*cfg.slowness.perLevel)
	shield = mini(shield,roundi(level("absorption")*cfg.absorption.perLevel))

static func period(spec: Dictionary,rank: int) -> int:
	var base := maxi(1,int(spec.intervalTicks)>>((rank-1)%32))
	var immune := int(spec.get("immunityTicks",0))
	return CONFIG_TICK*base*maxi(1,ceili(float(immune)/base))

func apply(id: String,rank: int,frames: int,tick: int,skipLast:=false):
	if not cfg.has(id) or rank<1 or frames<=0:
		return
	if id in ["blindness","invisibility","fire_resistance","burning"]:
		rank = 1
	rank = mini(MAX_LEVEL,rank)
	var spec: Dictionary = cfg[id]
	var end := tick+frames
	var old: Dictionary = active.get(id,{})
	# Keep any longer, weaker dose in reserve. Reapplying a dose cannot
	# restart its damage clock or refill spent absorption hearts.
	var doses: Dictionary = old.get("doses",{})
	doses[rank] = maxi(end,doses.get(rank,0))
	if not old.is_empty() and old.level>=rank:
		if old.level==rank and end>=old.end:
			old.skipLast = skipLast if end>old.end else (old.skipLast and skipLast)
			old.end = end
		return
	var interval := period(spec,rank) if spec.has("intervalTicks") else 0
	active[id] = {"level":rank,"end":end,"doses":doses,"interval":interval,"next":tick+interval,"skipLast":skipLast}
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
		if tick>dose.end:
			var nextLevel := 0
			for rank in dose.doses:
				if dose.doses[rank]>=tick:
					nextLevel = maxi(rank,nextLevel)
			if nextLevel==0:
				remove(id)
				continue
			dose.level = nextLevel
			dose.end = dose.doses[nextLevel]
			if dose.interval>0:
				dose.interval = period(cfg[id],nextLevel)
				dose.next = tick+dose.interval-1
			refresh()
		if dose.interval==0 or tick<dose.next:
			continue
		dose.next += dose.interval
		var amount := int(cfg[id].amount)
		match id:
			"regeneration":
				sim.heal(b,amount)
			"poison":
				b.poisonDamage += roundi(amount*sim.poison_multiplier)
			"wither":
				b.pending += amount
			"burning":
				if not active.has("fire_resistance") and not (dose.skipLast and tick==dose.end):
					b.pending += amount*(2 if sim.environment=="下界" else 1)

func melee(base: float) -> float:
	if active.is_empty():
		return base
	var bonus := float(cfg.strength.get("ratioPerLevel",0.3))*level("strength")
	var penalty := float(cfg.weakness.get("ratioPerLevel",0.3))*level("weakness")
	return maxf(minf(base,1.0),base*maxf(0.2,1.0+bonus-penalty))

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
