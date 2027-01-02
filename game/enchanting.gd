extends RefCounted

# Signed levels cancel one another. Curses are independent of the target's equipment.
static func choices(target,hostile: bool,cfg: Dictionary) -> Dictionary:
	var pool := {}
	for key in target.stats.enchants:
		var spec: Dictionary = target.stats.enchants[key]
		var rank := int(target.enchants.get(key,0))
		if hostile:
			if rank<=-spec.max or (key=="loyalty" and rank<=0):
				continue
		elif rank>=spec.max:
			continue
		var weight: float = spec.get("weight",1)
		if hostile:
			weight = cfg.inverseWeights.get(key,weight)
		if weight>0:
			pool[key] = weight
	return pool

static func inverse(target,key: String,tick: int) -> bool:
	var spec = target.stats.enchants.get(key)
	var rank := int(target.enchants.get(key,0))
	if spec==null or rank<=-spec.max or (key=="loyalty" and rank<=0):
		return false
	target.setRank(key,rank-1,tick)
	return true

static func applyRoll(sim,source,target) -> bool:
	var cfg: Dictionary = source.stats
	var hostile: bool = source.team!=target.team
	var pool := choices(target,hostile,cfg)
	var rng: RandomNumberGenerator = sim.match_rng
	if hostile:
		var chance := rng.randf()
		var curse := ""
		if chance<cfg.vanishingChance and not target.enchants.has("vanishing"):
			curse = "vanishing"
		elif chance>=cfg.vanishingChance and chance<cfg.vanishingChance+cfg.bindingChance and not target.enchants.has("binding"):
			curse = "binding"
		if pool.is_empty() and curse=="":
			if cfg.bindingChance>0 and not target.enchants.has("binding"):
				curse = "binding"
			elif cfg.vanishingChance>0 and not target.enchants.has("vanishing"):
				curse = "vanishing"
		if curse!="":
			target.setRank(curse,-1,sim.ticks)
			return true
	if pool.is_empty():
		return false
	var key := preload("res://game/brewing.gd").pick(rng,pool)
	if not hostile:
		return target.grant_enchant(key,sim.ticks)
	inverse(target,key,sim.ticks)
	if target.enchants.has("vanishing"):
		var extra := preload("res://game/brewing.gd").pick(rng,choices(target,true,cfg))
		if extra!="":
			inverse(target,extra,sim.ticks)
	return true

static func cast(sim,source):
	var candidates := []
	for target in sim.balls:
		if target.hp<=0 or target.bee:
			continue
		var hostile: bool = target.team!=source.team
		var canCurse: bool = hostile and ((source.stats.vanishingChance>0 and not target.enchants.has("vanishing")) or (source.stats.bindingChance>0 and not target.enchants.has("binding")))
		if canCurse or not choices(target,hostile,source.stats).is_empty():
			candidates.append(target)
	if candidates.is_empty():
		return
	var target = candidates[sim.match_rng.randi_range(0,candidates.size()-1)]
	if not applyRoll(sim,source,target):
		return
	source.castTick = sim.ticks
	source.impact = target.pos
	source.hostileCast = target.team!=source.team
