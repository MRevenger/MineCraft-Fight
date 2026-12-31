extends RefCounted

const SLOTS := ["helmet","chestplate","leggings","boots"]
const SPEED := {"stone":4,"iron":6,"golden":7,"diamond":8,"netherite":9}
# Java attack damage, with gold interpolated between iron and diamond.
const ATTACK := {"stone":3.0,"iron":4.0,"golden":4.5,"diamond":5.0,"netherite":6.0}
const TIERS := ["stone","iron","golden","diamond","netherite"]
const ARMOR := {
	"golden":[2,5,3,1],"iron":[2,6,5,2],"diamond":[3,8,6,3],"netherite":[3,8,6,3]
}
const LIFE := {"golden":3,"iron":5,"diamond":10,"netherite":20}
const PROTECTION := ["protection","fire","blast","projectile"]
const LIMITS := {"protection":4,"fire":4,"blast":4,"projectile":4,"unbreaking":3,"thorns":3,"repair":1,"binding":1,"vanishing":1}
const Picker = preload("res://game/brewing.gd")
var drops := []
var cues := {}

static func setup(b):
	b.mine = {"tool":"stone","baseDamage":b.damage,"stock":{},"progress":0.0,"nextOre":0,"work":0,"order":"",
		"lastOre":"","oreTick":-1000,"amount":0,"swing":-1000}

static func miningTime(b) -> float:
	var level := int(b.enchants.get("oreFortune",0))
	var efficiency := int(b.bonus("efficiency"))
	var speed := float(SPEED[b.mine.tool])
	if efficiency>0:
		speed += efficiency*efficiency+1
	elif efficiency<0:
		speed /= 1+0.2*absi(efficiency)
	return b.stats.mineSeconds*4.0/speed*(1+0.25*maxi(0,-level))

# Cumulative percentages for one and two drops. The remainder yields three.
const YIELD_THRESHOLDS := [Vector2i(70,95),Vector2i(55,90),Vector2i(40,80),Vector2i(25,70)]

static func yieldCount(rng: RandomNumberGenerator,ore: String,fortune: int) -> int:
	if ore=="netherite" and fortune<=0:
		return 1
	var cuts: Vector2i = YIELD_THRESHOLDS[clampi(fortune,0,YIELD_THRESHOLDS.size()-1)]
	var roll := rng.randi_range(1,100)
	return 1 if roll<=cuts.x else 2 if roll<=cuts.y else 3

static func rollOre(rng: RandomNumberGenerator,tool: String,weights: Dictionary) -> String:
	# A pending tool is visible during forging but cannot unlock ores yet.
	var pool := {}
	var highest := mini(TIERS.find(tool)+1,TIERS.size()-1)
	for i in range(1,highest+1):
		var ore: String = TIERS[i]
		pool[ore] = weights.get(ore,0)
	return Picker.pick(rng,pool)

func step(sim):
	for b in sim.balls:
		if b.hp>0 and not b.mine.is_empty() and not b.stunned(sim.ticks):
			advance(sim,b)
	for i in range(drops.size()-1,-1,-1):
		var item: Dictionary = drops[i]
		var eligible := false
		for b in sim.balls:
			if b.hp<=0 or b.team!=item.team or b.get_instance_id()==item.owner:
				continue
			eligible = true
			if Geometry2D.get_closest_point_to_segment(item.pos,b.previousPos,b.pos).distance_to(item.pos)>b.radius+10:
				continue
			if canWear(b,item.piece):
				drops.remove_at(i)
				equip(sim,b,item.piece)
				break
		if not eligible:
			drops.remove_at(i)

func advance(sim,b):
	var m: Dictionary = b.mine
	var completingArmor: bool = m.work==1 and not upgrading(m)
	if m.work>0:
		m.work -= 1
		if m.work==0:
			finish(sim,b,m.order)
			m.order = ""
	# Mining and the smithing table work independently.
	if sim.ticks-m.swing>=roundi((1.0/3.0)/sim.STEP):
		m.swing = sim.ticks
		cues.mine = true
	m.progress += sim.STEP/maxf(sim.STEP,miningTime(b))
	if m.progress>=1.0-0.000001:
		m.progress = maxf(0,m.progress-1)
		var ore := rollOre(sim.match_rng,m.tool,b.stats.oreWeights)
		if ore!="":
			m.lastOre = ore
			m.oreTick = sim.ticks
			m.amount = yieldCount(sim.match_rng,ore,int(b.enchants.get("oreFortune",0)))
			m.stock[ore] = m.stock.get(ore,0)+m.amount
			cues.stone = true
			cues.orb = true
	if m.work==0:
		var material := nextMaterial(m)
		if material!="":
			m.stock[material] -= 3
			m.order = material
			m.work = maxi(1,roundi(b.stats.forgeSeconds/sim.STEP))
			if upgrading(m):
				b.refreshMaxHp(true)
			# A queued job can start on the same tick as an armor swap.
			if not completingArmor:
				cues.forge = true

static func nextMaterial(m: Dictionary) -> String:
	# Reserve the highest affordable upgrade before rotating armor batches.
	for tier in range(TIERS.size()-1,TIERS.find(m.tool),-1):
		if m.stock.get(TIERS[tier],0)>=3:
			return TIERS[tier]
	var ores: Array = m.stock.keys()
	for i in ores.size():
		var index: int = (m.nextOre+i)%ores.size()
		if m.stock[ores[index]]>=3:
			m.nextOre = index+1
			return ores[index]
	return ""

static func upgrading(m: Dictionary) -> bool:
	return m.work>0 and TIERS.find(m.order)>TIERS.find(m.tool)

static func visibleTool(m: Dictionary) -> String:
	return m.order if upgrading(m) else m.tool

static func pieceFor(material: String,slot: int) -> Dictionary:
	return {"material":material,"slot":slot,"life":float(LIFE[material]),"enchants":{}}

static func canWear(b,piece: Dictionary) -> bool:
	var old: Dictionary = b.gear.get(piece.slot,{})
	return old.is_empty() or (not old.enchants.has("binding") and LIFE[piece.material]>LIFE[old.material])

func finish(sim,b,ore: String):
	if TIERS.find(ore)>TIERS.find(b.mine.tool):
		b.mine.tool = ore
		b.damage = roundi(b.mine.baseDamage*ATTACK[ore]/ATTACK.stone)
		b.refreshMaxHp(true)
		return
	var slots := [[],[],[]]
	for i in SLOTS.size():
		var old: Dictionary = b.gear.get(i,{})
		if old.is_empty():
			slots[0].append(i)
		elif canWear(b,pieceFor(ore,i)):
			slots[1].append(i)
		elif old.material==ore and not options(old).is_empty():
			slots[2].append(i)
	for pool in slots:
		if pool.is_empty():
			continue
		var slot: int = pool[sim.match_rng.randi_range(0,pool.size()-1)]
		if b.gear.has(slot) and b.gear[slot].material==ore:
			var piece: Dictionary = b.gear[slot]
			var key := Picker.pick(sim.match_rng,options(piece))
			piece.enchants[key] = piece.enchants.get(key,0)+1
			cues.enchant = true
		else:
			equip(sim,b,pieceFor(ore,slot))
		return
	# A spare piece can go straight to a teammate with a free or weaker slot.
	for ally in sim.balls:
		if ally==b or ally.team!=b.team or ally.hp<=0:
			continue
		for slot in SLOTS.size():
			var spare := pieceFor(ore,slot)
			if canWear(ally,spare) and not drops.any(func(item): return item.team==b.team and item.piece.slot==slot and item.piece.material==ore):
				drop(sim,b,spare)
				return

static func options(piece: Dictionary) -> Dictionary:
	var pool := {}
	for key in LIMITS:
		if piece.enchants.get(key,0)>=LIMITS[key]:
			continue
		if key in PROTECTION and PROTECTION.any(func(other): return other!=key and piece.enchants.has(other)):
			continue
		pool[key] = 1 if key in ["vanishing","binding"] else 10
	return pool

func drop(sim,b,piece: Dictionary):
	for ally in sim.balls:
		if ally!=b and ally.team==b.team and ally.hp>0:
			drops.append({"piece":piece,"team":b.team,"pos":b.pos,"owner":b.get_instance_id()})
			return

func equip(sim,b,piece: Dictionary):
	if not canWear(b,piece):
		return
	if b.gear.has(piece.slot):
		cues.unequip = true
		drop(sim,b,b.gear[piece.slot])
	b.gear[piece.slot] = piece
	cues[piece.material] = true

func onDeath(sim,b):
	for piece in b.gear.values():
		if not piece.enchants.has("vanishing"):
			drop(sim,b,piece)
	if not b.gear.is_empty():
		cues.unequip = true
	b.gear.clear()

static func points(b) -> int:
	var defense := 0
	for piece in b.gear.values():
		defense += ARMOR[piece.material][piece.slot]
	return defense

static func repair(sim,b):
	var amount := 0
	var damaged := []
	for piece in b.gear.values():
		amount += int(piece.enchants.get("repair",0))
		if piece.life<LIFE[piece.material]:
			damaged.append(piece)
	if amount>0 and not damaged.is_empty():
		var piece: Dictionary = damaged[sim.match_rng.randi_range(0,damaged.size()-1)]
		piece.life = minf(LIFE[piece.material],piece.life+amount)

# Resolve each hit before aggregating simultaneous damage. Reflections cannot chain.
func defend(sim,b,raw: int,kind: String,attacker=null) -> int:
	if b.gear.is_empty() or raw<=0:
		return raw
	var defense := points(b)
	var toughness := 0
	var epf := 0
	var reflected := 0
	for piece in b.gear.values():
		toughness += 3 if piece.material=="netherite" else 2 if piece.material=="diamond" else 0
		var ench: Dictionary = piece.enchants
		epf += int(ench.get("protection",0))
		if kind in ["fire","blast","projectile"]:
			epf += 2*int(ench.get(kind,0))
		if attacker!=null and attacker.hp>0 and ench.has("thorns") and sim.match_rng.randf()<0.15*ench.thorns:
			reflected = mini(4,reflected+sim.match_rng.randi_range(1,4))
		var level := int(ench.get("unbreaking",0))
		if level>0 and sim.match_rng.randf()<0.4*level/(level+1):
			continue
		piece.life -= 0.5 if kind in ["fire","poison"] else 1.0
		if piece.life<=0:
			b.gear.erase(piece.slot)
			cues.broken = true
	if reflected:
		attacker.pending += defend(sim,attacker,reflected*50,"thorns")
	var effective := clampf(defense-(raw/50.0)/(2.0+toughness/4.0),defense*0.2,20.0)
	return maxi(1,roundi(raw*(1.0-effective/25.0)*(1.0-mini(20,epf)*0.04)))
