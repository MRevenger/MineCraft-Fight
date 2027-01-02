extends RefCounted

const FIELD := Rect2(64, 80, 1152, 664)
const STEP := 1.0 / 120.0
const TRACE_LENGTH := 42
const FALL_TICKS := 76
const DEATH_TICKS := 148
const FLASH_TICKS := 48
const Tuning = preload("res://game/tuning.gd")
static var rules: Dictionary = Tuning.readRules()

static func unitStats(unit: Dictionary) -> Dictionary:
	var stats: Dictionary = rules[unit.get("kind","test")].duplicate()
	stats.merge(unit.get("stats",{}),true)
	return stats
const Terrain = preload("res://game/terrain.gd")
const CELL := Vector2.ONE*(664.0/21)
const STAGE := Rect2(Vector2(640,412)-Terrain.SIZE*CELL*0.5,Terrain.SIZE*CELL)
var limits := FIELD
const COLORS := [Color("ff5555"),Color("559cff"),Color("55ef78"),Color("ffdc42"),Color("d57aff")]

class Ball:
	func cartHalfSize() -> Vector2:
		return Vector2(radius,radius*9.0/11.0)

	var bee := {}
	var hive := {}
	var fieldId := ""
	var fieldScale := 1.0
	var cruiseSpeed := 0.0
	var recoverAt := -1
	var escapeDir := Vector2.ZERO

	func checkMomentum(tick: int,normal: Vector2):
		# Leave the elastic impulse untouched. Only recover a persistent stall.
		if cruiseSpeed>0 and velocity.length()<cruiseSpeed*0.05:
			if recoverAt<0:
				recoverAt = tick+roundi(0.5/STEP)
			escapeDir = normal

	func recoverMomentum(tick: int):
		if recoverAt<0:
			return
		if velocity.length()>=cruiseSpeed*0.05:
			recoverAt = -1
		elif tick>=recoverAt:
			velocity = escapeDir*cruiseSpeed*0.5
			recoverAt = -1
	var slimeTick := -1
	var brew := {}
	var cart := false
	var speedGain := 0.0
	var cartContacts := {}
	var impactTick := -1000
	var impactPoint := Vector2.ZERO
	var previousPos := Vector2.ZERO
	var stunUntil := 0
	var boundUntil := 0
	var bindTick := -1
	var table := false
	var hostileCast := false
	var castTick := -1

	func rooted(tick: int) -> bool:
		return stunned(tick) or tick<boundUntil

	var skillReadyTick := 0
	var skillStart := 0

	func stunned(tick: int) -> bool:
		return tick<stunUntil

	func stun(tick: int,duration: int):
		var extra := tick+duration-maxi(tick,stunUntil)
		if extra<=0:
			return
		stunUntil = tick+duration
		if stand or table:
			skillReadyTick += extra
			skillStart += extra
		if trident:
			ready_from += extra
			charge_tick += extra
			repeat_tick += extra

	var executed := false
	var stand := false
	var trident := false
	var charging := false
	var charge_tick := 0
	var dashing := false
	var repeat_tick := -1
	var heal_tick := -1000
	var heal_amount := 0
	var stop_tick := -1000
	var dash_trail := []
	var dash_steps := 0
	var dash_hits := {}
	var dash_speed := 0.0
	var roam := Vector2.ZERO
	var repeats := 0
	var return_tick := -1
	var lightning_tick := -1000
	var lightning_pos := Vector2.ZERO
	var ready_from := 0

	func charge_time() -> float:
		return stats.charge_seconds/(1+bonus("riptide"))

	func dash_damage() -> int:
		var ratio := inverse_lerp(stats.min_speed,stats.max_speed,dash_speed*fieldScale)
		return roundi(lerpf(stats.min_damage,stats.max_damage,maxf(0,ratio)))

	var bow := false
	var bow_hits := 0
	var drawing := false
	var draw_tick := -1
	var draw_progress := 0.0
	var recoil := Vector2.ZERO
	var shove := Vector2.ZERO
	var shove_until := -1
	var wall_damage := 0
	var axe := false
	var mine := {}
	var gear := {}
	var baseHp := 10
	var sword := false
	var stats: Dictionary
	var facing := -PI/4
	var swing_angle := 0.0
	var swing_range := 0.0
	var enchants := {}
	var attacks := 0
	var enchant_tick := -1
	var status := preload("res://game/status-effects.gd").new()
	var poisonDamage := 0

	func motionScale() -> float:
		var scale := status.moveScale*fieldScale
		if cart:
			scale = minf(scale,stats.speedLimit/maxf(0.001,velocity.length()))
		return scale

	func bonus(key: String) -> float:
		return enchants.get(key,0)*stats.enchants[key].bonus if enchants.has(key) else 0.0

	func grant_enchant(key: String, tick: int, levels:=1) -> bool:
		if not stats.get("enchants",{}).has(key) or levels<1:
			return false
		var old := int(enchants.get(key,0))
		var level := mini(old+levels,int(stats.enchants[key].max))
		if level<=old:
			return false
		setRank(key,level,tick)
		return true

	func setRank(key: String,rank: int,tick: int):
		if rank==0:
			enchants.erase(key)
		else:
			enchants[key] = rank
		if key=="durability":
			refreshMaxHp()
		enchant_tick = tick

	func refreshMaxHp(upgraded:=false):
		var tier := 0 if mine.is_empty() else Mining.TIERS.find(Mining.visibleTool(mine))
		var nextMax := maxi(1,roundi(baseHp*(1.0+0.2*tier)*(1.0+bonus("durability"))))
		if nextMax==max_hp:
			return
		# Upgrades grant the new hearts. Enchantment changes keep the health ratio.
		if hp>0:
			var current := hp+(nextMax-max_hp) if upgraded else roundi(float(hp)*nextMax/max_hp)
			hp = clampi(current,1,nextMax)
		max_hp = nextMax
		# A recent hit must not flash the pre-upgrade heart count.
		previous_hp = hp

	func skillInterval() -> float:
		return maxf(STEP,cooldown*(1.0-bonus("efficiency"))) if table else cooldown

	func interval() -> float:
		if not mine.is_empty():
			return cooldown
		if table:
			return maxf(STEP,stats.bookSeconds/maxf(0.1,1+bonus("infinity")))
		if not brew.is_empty():
			return cooldown
		if bow:
			return maxf(stats.min_interval,cooldown*bow_factor())
		return maxf(STEP,cooldown*(1.0-bonus("efficiency")))

	func bow_factor() -> float:
		return pow(1.0-stats.hit_reduction,bow_hits)/(1.0+bonus("infinity"))

	func draw_time() -> float:
		return clampf(stats.draw_seconds*bow_factor(),STEP,interval())

	func cooldown_progress(tick: int) -> float:
		if table:
			return clampf((tick-maxi(0,last_attack))*STEP/interval(),0,1)
		if not brew.is_empty():
			return 1.0-float(brew.cd)/brew.period
		if trident:
			if dashing:
				return 1.0
			if charging:
				return clampf((tick-charge_tick)*STEP/charge_time(),0,1)
			return clampf((tick-ready_from)*STEP/interval(),0,1)
		if last_attack<0:
			return draw_progress if bow else 1.0
		return clampf((tick-last_attack)*STEP/interval(),0,1)

	func reach() -> float:
		return stats.range+bonus("sweeping") if sword or axe or not mine.is_empty() else radius

	func attacks_needed() -> int:
		return maxi(1,int(stats.attacks_per_enchant-bonus("looting")))

	var enchant_rng: RandomNumberGenerator

	func enchant(tick: int):
		var choices := []
		var weights := PackedFloat32Array()
		for id in stats.enchants:
			var spec = stats.enchants[id]
			if enchants.get(id,0)<spec.max and spec.get("weight",1)>0:
				choices.append(id)
				weights.append(spec.get("weight",1))
		if not choices.is_empty():
			var key = choices[enchant_rng.rand_weighted(weights)]
			grant_enchant(key,tick)
	var last_attack := -1
	var critical := false
	var impact := Vector2.ZERO
	var label := "Test"
	var radius := 36.0
	var max_hp := 10
	var hp := 10
	var damage := 0
	var pending := 0
	var previous_hp := 0
	var hit_tick := -1000
	var death_tick := -1
	var cooldown := 0.0
	var team := 0
	var pos: Vector2
	var velocity: Vector2
	var trace := PackedVector2Array()

	func _init(at: Vector2, speed: Vector2) -> void:
		pos = at
		velocity = speed

var balls: Array[Ball] = []
var contacts: Array[Dictionary] = []
var ticks := 0
var wall_hits := 0
var ball_hits := 0
var layout := {}
var originalFields := {}
var colony := preload("res://game/hive.gd").new()
var originalWalls := {}
var originalObstacles := {}
var blocks := preload("res://game/block-world.gd").new()
var environment := "洞穴"
var poison_multiplier := 1.0
var spawns := []
var match_seed := 0
var match_rng := RandomNumberGenerator.new()
var roster := []
var spawn_pools := {}
var obstacles := {}
var end_tick := -1
var winner := -1
var finished := false
var impacts := {}
var drains := []
var arrows: Array[Dictionary] = []
var arrow_hit_tick := -1
const Mining = preload("res://game/mining.gd")
var mining := Mining.new()
var brewing := preload("res://game/brewing.gd").new()
var carts: Array[Ball] = []

func configure(map: Dictionary, lineup: Array) -> bool:
	layout = map.duplicate(true)
	originalFields = map.get("fields",{}).duplicate()
	originalWalls = map.walls.duplicate()
	environment = Terrain.environment(map)
	poison_multiplier = 2.0 if environment=="沼泽" else 1.0
	var area := Terrain.bounds(map)
	limits = Rect2(STAGE.position+area.position*CELL,area.size*CELL)
	if map.circle:
		limits = STAGE
	obstacles.clear()
	for grid in Terrain.rim(map):
		obstacles[grid] = Rect2(STAGE.position+Vector2(grid)*CELL,CELL)
	spawns.clear()
	for key in map.walls:
		var grid := Vector2i(int(key)%36,floori(int(key)/36.0))
		if Terrain.contains(map,Vector2(grid)+Vector2(0.5,0.5)):
			obstacles[grid] = Rect2(STAGE.position+Vector2(grid)*CELL,CELL)
	originalObstacles = obstacles.duplicate()
	spawn_pools.clear()
	roster = lineup.duplicate(true)
	return reset()

func place_roster() -> bool:
	var lineup := roster
	if lineup.is_empty():
		return false
	# Reserve space for large bodies first, keeping the original roster order.
	var order := range(lineup.size())
	var radii := []
	for unit in lineup:
		radii.append(float(unitStats(unit).radius))
	order.sort_custom(func(a,b): return radii[a]>radii[b])
	var area := Terrain.bounds(layout)
	var pools := spawn_pools
	for index in order:
		var radius: float = radii[index]
		if not pools.has(radius):
			var pool := []
			var area_center := STAGE.position+area.get_center()*CELL
			for y in range(-21,22):
				for x in range(-36,37):
					var p := area_center+Vector2(x,y)*CELL*0.5
					if Terrain.contains(layout,(p-STAGE.position)/CELL,(radius+0.1)/CELL.x) and nearby(p,radius+0.1).is_empty():
						pool.append(p)
			pools[radius] = pool
		if pools[radius].is_empty():
			return false
	# Retry unlucky placements on crowded maps without rebuilding the grid.
	for attempt in 8:
		var next := try_placement(order,radii)
		if not next.is_empty():
			spawns = next
			return true
	return false

func try_placement(order: Array,radii: Array) -> Array:
	var next := []
	next.resize(roster.size())
	for index in order:
		var radius: float = radii[index]
		var spots: Array = spawn_pools[radius]
		var candidate := Vector2.ZERO
		var best := -INF
		var first := match_rng.randi_range(0,spots.size()-1)
		for j in spots.size():
			var p: Vector2 = spots[(first+j)%spots.size()]
			var gap := INF
			for k in order:
				if k==index:
					break
				gap = minf(gap,p.distance_to(next[k][0])-radius-radii[k])
			if gap>best:
				candidate = p
				best = gap
			if gap>=85:
				break
		if best<0:
			return []
		var unit = roster[index]
		var speed := maxf(0,unit.speed-(100 if environment=="沼泽" else 0))
		next[index] = [candidate,Vector2.RIGHT.rotated(match_rng.randf_range(0,TAU))*speed,unit]
	return next

func nearby(p: Vector2,r: float,withCells:=false) -> Array:
	var hits := []
	var local := p-STAGE.position
	var lo := Vector2i(((local-Vector2.ONE*r)/CELL).floor())
	var hi := Vector2i(((local+Vector2.ONE*r)/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var key := Vector2i(x,y)
			if obstacles.has(key):
				var box: Rect2 = obstacles[key]
				var point := p.clamp(box.position,box.end)
				if point.distance_squared_to(p)<r*r:
					hits.append([point,key] if withCells else point)
	return hits

func resolveCartTiles(b: Ball):
	var half := b.cartHalfSize()
	var r := half.length()
	var offset := b.pos-STAGE.position
	var lo := Vector2i(((offset-Vector2.ONE*r)/CELL).floor())
	var hi := Vector2i(((offset+Vector2.ONE*r)/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var key := Vector2i(x,y)
			if not obstacles.has(key):
				continue
			var tile: Rect2 = obstacles[key]
			var diff := b.pos-tile.get_center()
			var depth := INF
			var normal := Vector2.ZERO
			var forward := Vector2.from_angle(b.facing)
			for axis: Vector2 in [Vector2.RIGHT,Vector2.DOWN,forward,forward.orthogonal()]:
				var span := half.dot(axis.rotated(-b.facing).abs())+tile.size.dot(axis.abs())*0.5
				var overlap := span-absf(diff.dot(axis))
				if overlap<depth:
					depth = overlap
					normal = axis*signf(diff.dot(axis))
			if depth<=0 or normal.is_zero_approx():
				continue
			b.pos += normal*depth
			if b.velocity.dot(normal)<0:
				wall_impact(b,-normal)
				b.velocity = b.velocity.bounce(normal)
				jitterCart(b,normal)
				blocks.hit(self,b,key,normal)
				wall_hits += 1
				contacts.append({"point":b.pos.clamp(tile.position,tile.end),"normal":normal,"tick":ticks})

func resolve_tiles(b: Ball):
	for contact in nearby(b.pos,b.radius,true):
		# Earlier corrections can move the body along a neighbouring tile.
		var tile: Rect2 = obstacles[contact[1]]
		var point: Vector2 = b.pos.clamp(tile.position,tile.end)
		var n := b.pos.direction_to(point)
		if n.is_zero_approx() or b.pos.distance_to(point)>=b.radius:
			continue
		b.pos = point-n*b.radius
		if b.velocity.dot(n)>0:
			wall_impact(b,n)
			b.velocity = b.velocity.bounce(n)
			blocks.hit(self,b,contact[1],-n)
			wall_hits += 1
			contacts.append({"point":point,"normal":-n,"tick":ticks})

func _init() -> void:
	reset()

func reset() -> bool:
	if not layout.is_empty():
		layout.fields = originalFields.duplicate()
		layout.walls = originalWalls.duplicate()
		obstacles = originalObstacles.duplicate()
		blocks.setup(self)
		# Godot initializes the global generator once per process. Draw a
		# fresh seed even when multiple games start in the same frame.
		match_seed = (randi()<<31) | (randi() & 0x7fffffff)
		match_rng.seed = match_seed
		if not place_roster():
			if spawns.is_empty():
				return false
			# Keep the last legal positions if a packed arena cannot be
			# repacked on restart. Still randomize all movement directions.
			for entry in spawns:
				entry[1] = Vector2.from_angle(match_rng.randf_range(0,TAU))*entry[1].length()
	colony = preload("res://game/hive.gd").new()
	carts.clear()
	mining = Mining.new()
	brewing.reset()
	arrows.clear()
	arrow_hit_tick = -1
	drains.clear()
	end_tick = -1
	winner = -1
	finished = false
	impacts.clear()
	ticks = 0
	ball_hits = 0
	wall_hits = 0
	contacts.clear()
	if not spawns.is_empty():
		balls.clear()
		for entry in spawns:
			var unit = entry[2]
			var b := Ball.new(entry[0],entry[1])
			b.cruiseSpeed = b.velocity.length()
			b.status.cfg = rules.effects
			b.enchant_rng = match_rng
			b.stats = unitStats(unit)
			if unit.get("kind","")=="bee_nest":
				b.hive = {"count":0,"honey":0,"boost":0}
			b.table = unit.get("kind","")=="enchanting_table"
			b.stand = unit.get("kind","test")=="test"
			b.trident = unit.get("kind","test")=="trident"
			b.bow = unit.get("kind","test")=="bow"
			b.damage = int(unit.damage)
			b.baseHp = int(unit.hp)
			b.max_hp = b.baseHp
			b.hp = b.max_hp
			if unit.get("kind","")=="pickaxe":
				Mining.setup(b)
			for key in unit.get("enchants",{}):
				b.grant_enchant(key,0,int(unit.enchants[key]))
			b.radius = b.stats.radius
			b.sword = unit.get("kind","test")=="iron_sword"
			b.label = unit.name
			b.axe = unit.get("kind","test")=="diamond_axe"
			b.team = unit.team
			b.cooldown = unit.cd
			if unit.get("kind","")=="brewing_stand":
				brewing.setup(b,unit.get("brewSeconds",3.0),STEP)
			b.skillReadyTick = maxi(1,roundi(b.skillInterval()/STEP))
			b.cart = unit.get("kind","test")=="minecart"
			if b.cart:
				b.speedGain = unit.get("speedGain",b.stats.speedGain)
				b.velocity = b.velocity.limit_length(b.stats.speedLimit)
				b.facing = b.velocity.angle()
				carts.append(b)
			for id in unit.get("initialEffects",[]):
				grantEffect(b,id)
			balls.append(b)
		return true
	balls.assign([
		Ball.new(Vector2(247, 209), Vector2(276, 148)),
		Ball.new(Vector2(1033, 223), Vector2(-252, 142)),
		Ball.new(Vector2(340, 592), Vector2(168, -234)),
		Ball.new(Vector2(922, 551), Vector2(-218, -198)),
	])
	return true

func step() -> void:
	if finished:
		return
	ticks += 1
	colony.cues.clear()
	mining.cues.clear()
	brewing.events.clear()
	blocks.beginTick(ticks)
	if end_tick>=0:
		finished = ticks-end_tick>=DEATH_TICKS
		return
	for b in balls:
		if b.hp>0 and not b.status.active.is_empty():
			b.status.advance(self,b)
	for stand in balls:
		if stand.stand and stand.hp>0 and ticks>=stand.skillReadyTick and not stand.stunned(ticks):
			for other in balls:
				if other!=stand and other.hp>0:
					other.pending = other.hp
					other.executed = true
			settle_damage()
			return
	if ticks%600==0:
		for b in balls:
			if b.hp<=0:
				continue
			if environment=="森林":
				heal(b,200)
			elif environment=="紫水晶洞" and not b.bee:
				b.enchant(ticks)
	impacts.clear()
	while not contacts.is_empty() and ticks - contacts.front().tick > 48:
		contacts.pop_front()
	for b in balls:
		if b.hp<=0 or b.bee:
			continue
		b.previousPos = b.pos
		if ticks % 2 == 0:
			b.trace.append(b.pos)
			if b.trace.size() > TRACE_LENGTH:
				b.trace.remove_at(0)
		if b.table and not b.stunned(ticks):
			b.skillReadyTick = b.skillStart+roundi(b.skillInterval()/STEP)
			if ticks>=b.skillReadyTick:
				preload("res://game/enchanting.gd").cast(self,b)
				b.skillStart = ticks
				b.skillReadyTick = ticks+roundi(b.skillInterval()/STEP)
		if b.rooted(ticks) or b.cart:
			if b.rooted(ticks):
				if b.trident and not b.stunned(ticks):
					update_trident(b)
				blocks.sample(self,b,b.pos)
			continue
		if b.trident:
			update_trident(b)
			if b.charging or b.dashing:
				if b.charging:
					blocks.sample(self,b,b.pos)
				continue
		b.recoverMomentum(ticks)
		var distance := b.velocity.length()*STEP*blocks.maxBoost*b.status.moveScale
		var slices := maxi(1,ceili(distance/minf(10,b.radius)))
		for part in slices:
			blocks.sample(self,b,b.pos)
			b.pos += b.velocity*(STEP/slices)*b.motionScale()
			if slices>1:
				resolve_wall(b)
				resolve_tiles(b)
		if not b.recoil.is_zero_approx():
			var shift := b.recoil.limit_length(1.5)
			b.pos += shift
			b.recoil -= shift
		resolve_wall(b)
	# Flying summons are valid attack targets, never rigid obstacles.
	var bodies: Array[Ball] = []
	for b in balls:
		if b.hp>0 and not b.bee and not b.dashing and not b.cart:
			bodies.append(b)
	# Repeat constraints for simultaneous contacts close to walls.
	for pass_index in 3:
		for i in bodies.size():
			for j in range(i+1,bodies.size()):
				resolve_pair(bodies[i],bodies[j])
		for b in bodies:
			if b.charging or b.rooted(ticks):
				continue
			if not obstacles.is_empty():
				resolve_tiles(b)
			resolve_wall(b)
			if pass_index==2 and not obstacles.is_empty():
				for correction in 6:
					if nearby(b.pos,b.radius-0.01).is_empty():
						break
					resolve_tiles(b)
					resolve_wall(b)
	for b in balls:
		if b.hp>0 and b.dashing and not b.rooted(ticks):
			move_dash(b)
	colony.step(self)
	if not carts.is_empty():
		moveCarts()
	move_arrows()
	mining.step(self)
	brewing.step(self)
	var attacked := false
	for b in balls:
		if b.hp<=0:
			continue
		attacked = attacked or b.pending>0 or b.poisonDamage>0
	for b in balls:
		if (b.axe or b.sword or b.bow or b.table or not b.mine.is_empty()) and b.hp>0 and not b.stunned(ticks) and aim_and_attack(b):
			attacked = true
	if attacked or not impacts.is_empty():
		settle_damage()
		for b in balls:
			if b.charging and b.hit_tick==ticks and b.hp>0 and not b.stunned(ticks):
				launch(b,false)
			if b.sword and b.last_attack==ticks and b.hp>0:
				b.attacks += 1
				if b.attacks>=b.attacks_needed():
					b.attacks = 0
					b.enchant(ticks)

# Sweep a disk against the cart in local coordinates. The expanded box
# consists of two strips and four rounded corners.
static func cartTouches(cart: Ball,start: Vector2,finish: Vector2,r: float) -> bool:
	var half := cart.cartHalfSize()
	var a := start.rotated(-cart.facing)
	var z := finish.rotated(-cart.facing)
	if (a.abs()-half).max(Vector2.ZERO).length_squared()<=r*r:
		return true
	if a==z:
		return false
	for pad in [Vector2(r,0),Vector2(0,r)]:
		if box_entry(a,z-a,Rect2(-half-pad,(half+pad)*2))<=1:
			return true
	for signXY in [Vector2.ONE,Vector2(-1,1),Vector2(1,-1),-Vector2.ONE]:
		var corner: Vector2 = half*signXY
		if Geometry2D.get_closest_point_to_segment(corner,a,z).distance_squared_to(corner)<=r*r:
			return true
	return false

# Both carts move during a step. Their projections must overlap on
# all four box axes at the same time.
static func cartsTouch(a: Ball,b: Ball,start: Vector2,finish: Vector2) -> bool:
	var x := Vector2.from_angle(a.facing)
	var y := Vector2.from_angle(b.facing)
	var lo := 0.0
	var hi := 1.0
	for axis: Vector2 in [x,x.orthogonal(),y,y.orthogonal()]:
		var reach := a.cartHalfSize().dot(axis.rotated(-a.facing).abs())+b.cartHalfSize().dot(axis.rotated(-b.facing).abs())
		var p := start.dot(axis)
		var v := (finish-start).dot(axis)
		if absf(v)<0.000001:
			if absf(p)>reach:
				return false
			continue
		var u := (-reach-p)/v
		var w := (reach-p)/v
		lo = maxf(lo,minf(u,w))
		hi = minf(hi,maxf(u,w))
		if lo>hi:
			return false
	return true

static func cartContact(cart: Ball,enemy: Ball,start: Vector2,finish: Vector2) -> bool:
	if enemy.cart:
		return cartsTouch(cart,enemy,start,finish)
	return cartTouches(cart,start,finish,enemy.radius)

static func cartImpulse(enemy: Ball,force: Vector2):
	# Transfer momentum without arming an enchanted wall impact.
	if enemy.charging:
		enemy.roam += force
	else:
		enemy.velocity += force
		if enemy.cart:
			enemy.velocity = enemy.velocity.limit_length(enemy.stats.speedLimit)

func jitterCart(cart: Ball,inward: Vector2):
	var limit := deg_to_rad(clampf(cart.stats.wallJitterDegrees,0,89))
	if limit>0:
		var angle := cart.velocity.angle_to(inward)
		var turn := match_rng.randf_range(-limit,limit)
		# Keep grazing reflections on the playable side of the wall.
		cart.velocity = cart.velocity.rotated(clampf(turn,angle-PI/2+0.001,angle+PI/2-0.001))
	cart.facing = cart.velocity.angle()

func deflectCart(cart: Ball,offset: Vector2,enemy: Ball):
	var stats := cart.stats
	var speed := cart.velocity.length()
	var lateral := cart.velocity.normalized().rotated(PI/2)
	var width := cart.cartHalfSize().y+enemy.radius
	if enemy.cart:
		width = cart.cartHalfSize().y+enemy.cartHalfSize().dot(lateral.rotated(-enemy.facing).abs())
	var side := clampf(offset.dot(lateral)/width,-1,1)
	var center := minf(stats.centerDegrees,stats.edgeDegrees)
	var angle := lerpf(center,stats.edgeDegrees,pow(absf(side),1.5))
	if absf(side)<0.1:
		angle = match_rng.randf_range(0,center)
	var direction := signf(side) if absf(side)>0.0001 else (-1.0 if match_rng.randf()<0.5 else 1.0)
	var inertia := lerpf(1.0,stats.minTurnFactor,clampf(speed/maxf(1,stats.inertiaSpeed),0,1))
	cart.velocity = cart.velocity.rotated(deg_to_rad(angle*direction*inertia))
	cart.facing = cart.velocity.angle()

# Sweep both bodies in
# relative coordinates to catch crossings between two physics frames.
func moveCarts():
	var steps := 1
	for cart in carts:
		if cart.hp>0 and not cart.rooted(ticks):
			steps = maxi(steps,ceili(minf(cart.stats.speedLimit,cart.velocity.length()*cart.status.moveScale*blocks.maxBoost)*STEP/8.0))
	for i in steps:
		for cart in carts:
			cart.previousPos = cart.pos
			if cart.hp<=0 or cart.rooted(ticks):
				continue
			var shift := cart.recoil.limit_length(1.5/steps)
			cart.recoil -= shift
			blocks.sample(self,cart,cart.pos)
			cart.pos += cart.velocity*(STEP/steps)*cart.motionScale()+shift
			if not cart.velocity.is_zero_approx():
				cart.facing = cart.velocity.angle()
			resolve_wall(cart)
			resolveCartTiles(cart)
		var impulses := {}
		for cart in carts:
			if cart.hp<=0 or cart.rooted(ticks):
				continue
			for enemy in balls:
				if enemy.team==cart.team or enemy.hp<=0 or enemy.dashing:
					continue
				var fromPos := enemy.previousPos
				var toPos := enemy.pos
				if not enemy.cart and steps>1:
					fromPos = enemy.previousPos.lerp(enemy.pos,float(i)/steps)
					toPos = enemy.previousPos.lerp(enemy.pos,float(i+1)/steps)
				var start := cart.previousPos-fromPos
				var finish := cart.pos-toPos
				var id := enemy.get_instance_id()
				var reach := cart.cartHalfSize().length()+(enemy.cartHalfSize().length() if enemy.cart else enemy.radius)
				if finish.length_squared()>(reach+start.distance_to(finish))**2:
					cart.cartContacts.erase(id)
					continue
				if not cart.cartContacts.has(id) and cartContact(cart,enemy,start,finish):
					var speed := minf(cart.velocity.length()*cart.motionScale(),cart.stats.speedLimit)
					if speed>0:
						direct_hit(cart,enemy,roundi(snappedf(speed*cart.stats.damageRatio,0.0001)))
						impulses[enemy] = impulses.get(enemy,Vector2.ZERO)+cart.velocity*cart.motionScale()*cart.stats.impactVelocityRatio
						deflectCart(cart,finish,enemy)
						cart.velocity = cart.velocity.normalized()*minf(cart.stats.speedLimit,cart.velocity.length()*(1.0+cart.speedGain))
						cart.impactPoint = cart.pos
						cart.impactTick = ticks
						cart.cartContacts[id] = true
						if cart.enchants.has("fortune"):
							var victim := enemy if cart.bonus("fortune")>0 else cart
							victim.stun(ticks,roundi(absf(cart.bonus("fortune"))/STEP))
				if cart.cartContacts.has(id) and not cartContact(cart,enemy,finish,finish):
					cart.cartContacts.erase(id)
		for target in impulses:
			cartImpulse(target,impulses[target])

func crit_ready(b: Ball) -> bool:
	return b.axe and not (b.status.level("blindness")>0 and rules.effects.blindness.disableCrit) and ticks-maxi(0,b.last_attack)>=roundi(b.stats.charge_seconds/STEP)

func nearest_enemy(b: Ball) -> Ball:
	var target: Ball
	var nearest := INF
	for candidate in balls:
		if candidate.hp<=0 or candidate.team==b.team or (candidate.dashing and not b.trident):
			continue
		var distance := b.pos.distance_squared_to(candidate.pos)
		var sight := b.status.visibleRange(b.stats.get("tracking",STAGE.size.length()),CELL.x)
		if distance<nearest and distance<=sight*sight:
			nearest = distance
			target = candidate
	return target

func aim_and_attack(b: Ball) -> bool:
	var target := nearest_enemy(b)
	var nearest := b.pos.distance_squared_to(target.pos) if target else INF
	if target==null or (not b.table and not b.bow and nearest>float(b.stats.tracking)**2):
		b.facing = -PI/4
		b.drawing = false
		b.draw_progress = 0
		return false
	# Facing is visual only. The weapon never steers or changes the contact radius.
	b.facing = (target.pos-b.pos).angle()
	if b.table:
		if ticks-maxi(0,b.last_attack)>=maxi(1,roundi(b.interval()/STEP)):
			b.last_attack = ticks
			arrows.append({"source":b,"pos":b.pos,"direction":Vector2.from_angle(b.facing),
				"damage":roundi(b.damage*maxf(0,1+b.bonus("sharpness")+b.bonus("power"))),
				"level":b.enchants.get("flame",0),"fire":b.enchants.get("fire",0),
				"punch":b.bonus("punch"),"knockback":b.bonus("knockback"),
				"channeling":int(b.bonus("channeling")),"start":ticks})
		return false
	if b.bow:
		draw_bow(b)
		return false
	if nearest>b.reach()**2:
		return false
	if b.last_attack>=0 and ticks-b.last_attack<roundi(b.interval()/STEP):
		return false
	b.critical = crit_ready(b)
	b.last_attack = ticks
	b.impact = target.pos
	if not b.mine.is_empty():
		direct_hit(b,target,roundi(b.status.melee(b.damage)))
	elif b.axe:
		direct_hit(b,target,roundi(b.status.melee(b.damage)*maxf(0,1+b.bonus("sharpness"))*(b.stats.critical_multiplier if b.critical else 1.0)))
	else:
		sweep(b)
	return true

func sweep(b: Ball):
	b.swing_angle = b.facing
	b.swing_range = b.reach()
	var forward := Vector2.from_angle(b.facing)
	var limit := cos(deg_to_rad(b.stats.arc_degrees*0.5))
	for enemy in balls:
		if enemy.hp<=0 or enemy.dashing or enemy.team==b.team:
			continue
		var offset := enemy.pos-b.pos
		var direction := offset.normalized()
		if offset.length()>b.swing_range or direction.dot(forward)<limit-0.000001:
			continue
		var direct := roundi(b.status.melee(b.damage)*maxf(0,1+b.bonus("sharpness")))
		if direct<=0:
			continue
		if not direct_hit(b,enemy,direct):
			continue
		var force := b.bonus("knockback")
		push(enemy if force>=0 else b,direction*force)
		var rank := int(b.enchants.get("fire",0))
		ignite(enemy if rank>=0 else b,"fire",absi(rank))

func direct_hit(source: Ball,enemy: Ball,damage: int) -> bool:
	if enemy.status.blockAttack(damage):
		return false
	var kind := "projectile" if source.bow or source.table else "melee"
	damage = mining.defend(self,enemy,damage,kind,source)
	enemy.pending += damage
	if damage>0 and enemy.status.protection()>0:
		colony.alarm(enemy,source)
	if damage>0 and source.hp>0 and not source.gear.is_empty():
		Mining.repair(self,source)
	if damage>0 and source.hp>0 and source.bonus("mending")!=0:
		drains.append([source.bee.home if source.bee else source,enemy,damage])
	return true

func grantEffect(b: Ball,id: String,rank:=0,seconds:=0.0,skipLast:=false,potency:=1.0,burnSource:="normal"):
	if b.hp<=0 or not rules.effects.has(id):
		return
	var spec: Dictionary = rules.effects[id]
	var duration: float = seconds if seconds>0 else spec.seconds
	if id=="burning" and environment=="沙漠":
		duration *= 2
	b.status.apply(id,rank if rank>0 else int(spec.level),roundi(duration/STEP),ticks,skipLast,potency,burnSource)

func ignite(enemy: Ball,source: String,rank:=1,book:=false):
	if rank<=0:
		return
	var cfg: Dictionary = rules.effects.burning
	var duration: float = cfg.seconds
	match source:
		"fire":
			duration = cfg.fireAspectSeconds*rank
		"flame":
			duration = cfg.flameSeconds
		"magma":
			duration = cfg.magmaSeconds
		"lightning":
			duration = cfg.lightningSeconds
	var enchanted := source in ["fire","flame"]
	grantEffect(enemy,"burning",1,duration,enchanted and not book,1.0,source if enchanted else "normal")

func push(enemy: Ball,force: Vector2):
	if enemy.charging or enemy.stunned(ticks) or force.is_zero_approx():
		return
	enemy.velocity += force
	if enemy.cart:
		enemy.velocity = enemy.velocity.limit_length(enemy.stats.speedLimit)
	enemy.shove = force
	enemy.shove_until = ticks+roundi(rules.wall_impact.window_seconds/STEP)

func wall_impact(b: Ball,outward: Vector2):
	b.recoil = Vector2.ZERO
	if ticks>b.shove_until or b.shove.dot(outward)<=0.001:
		return
	var cfg = rules.wall_impact
	var speed := maxf(0,b.velocity.dot(outward))
	b.wall_damage = mini(cfg.cap,roundi(speed*cfg.damage_per_speed))
	b.pending += mining.defend(self,b,b.wall_damage,"wall")
	b.shove_until = -1

func incoming(b: Ball) -> int:
	if b.executed and b.pending>0:
		return b.hp+b.status.shield
	var scale := b.status.protection()
	return maxi(1,roundi(b.pending*scale)) if b.pending>0 and scale>0 else 0

func heal(b: Ball,amount: float):
	var gained := mini(b.max_hp-b.hp,roundi(amount*(2 if environment=="丛林" else 1)))
	if gained>0:
		b.hp += gained
		b.heal_tick = ticks
		b.heal_amount = gained

func settle_damage():
	# Commit all contacts together, including lethal trades.
	# Divide effective damage proportionally across simultaneous sources.
	var healing := {}
	for hit in drains:
		var source: Ball = hit[0]
		var target: Ball = hit[1]
		var fraction := float(hit[2])/target.pending
		var actual := mini(target.hp+target.status.shield,incoming(target))*fraction
		healing[source] = healing.get(source,0.0)+actual*source.bonus("mending")
	drains.clear()
	var survivors := {}
	for b in balls:
		var before := b.hp
		var poison := 0
		if b.poisonDamage>0:
			var available := maxi(0,b.hp+b.status.shield-int(rules.effects.poison.floorHp))
			poison = mini(available,roundi(b.poisonDamage*b.status.protection()))
		var drain := roundi(healing.get(b,0.0))
		var total := incoming(b)+poison+maxi(0,-drain)
		var absorbed := mini(total,b.status.shield)
		b.status.shield -= absorbed
		b.hp = before-total+absorbed
		b.pending = 0
		b.poisonDamage = 0
		if not b.executed:
			heal(b,maxi(0,drain))
		b.hp = maxi(b.hp,0)
		if total>0:
			b.previous_hp = before
			b.hit_tick = ticks
			if b.hp>0 and b.enchants.has("binding"):
				b.bindTick = ticks
				b.boundUntil = ticks+1+roundi(rules.enchanting_table.bindingSeconds/STEP)
			if b.hp==0:
				mining.onDeath(self,b)
				b.death_tick = ticks
				b.trace.clear()
		if b.bee and total>0:
			colony.sound(self,"hurt" if b.hp>0 else "death")
		if b.hp>0 and not b.bee:
			survivors[b.team] = true
	colony.respond(self)
	if survivors.size()<=1:
		arrows.clear()
		winner = -1 if survivors.is_empty() else survivors.keys()[0]
		end_tick = ticks

func resolve_wall(b: Ball) -> void:
	for axis in 2:
		var extent := b.radius
		if b.cart:
			var axisDir := Vector2.RIGHT if axis==0 else Vector2.DOWN
			extent = b.cartHalfSize().dot(axisDir.rotated(-b.facing).abs())
		var low := limits.position[axis] + extent
		var high := limits.end[axis] - extent
		var inward := 0.0
		if b.pos[axis] <= low:
			inward = 1.0
		elif b.pos[axis] >= high:
			inward = -1.0
		else:
			continue
		b.pos[axis] = clampf(b.pos[axis], low, high)
		if b.velocity[axis] * inward < 0.0:
			var n := Vector2.ZERO
			n[axis] = inward
			wall_impact(b,-n)
			b.velocity[axis] *= -1.0
			if b.cart:
				jitterCart(b,n)
			wall_hits += 1
			contacts.append({"point": b.pos - n * extent, "normal": n, "tick": ticks})

func resolve_pair(a: Ball, b: Ball) -> void:
	var offset := b.pos - a.pos
	var reach := a.radius + b.radius
	if offset.length_squared() > reach * reach:
		return
	var dist := offset.length()
	var normal := offset / dist if dist > 0.00001 else Vector2.RIGHT
	var fixedA := a.charging or a.rooted(ticks)
	var fixedB := b.charging or b.rooted(ticks)
	if fixedA and fixedB:
		return
	var share_a := 0.0 if fixedA else (1.0 if fixedB else 0.5)
	var share_b := 0.0 if fixedB else (1.0 if fixedA else 0.5)
	a.pos -= normal*(reach-dist)*share_a
	b.pos += normal*(reach-dist)*share_b
	# Equal masses, no friction. Only exchange approaching normal components.
	var closing := (Vector2.ZERO if fixedA else a.velocity).dot(normal)-(Vector2.ZERO if fixedB else b.velocity).dot(normal)
	if closing <= 0.0:
		return
	a.velocity -= 2*share_a*closing * normal
	b.velocity += 2*share_b*closing * normal
	if not fixedA:
		a.checkMomentum(ticks,-normal)
	if not fixedB:
		b.checkMomentum(ticks,normal)
	a.shove_until = -1
	b.shove_until = -1
	ball_hits += 1
	if a.team!=b.team:
		# A contact may be solved in all three constraint passes.
		var pair := Vector2i(balls.find(a),balls.find(b))
		if not impacts.has(pair):
			impacts[pair] = true
			if b.stand and not b.stunned(ticks):
				direct_hit(b,a,b.damage)
			if a.stand and not a.stunned(ticks):
				direct_hit(a,b,a.damage)
	contacts.append({"point": a.pos + normal * a.radius, "normal": normal, "tick": ticks})



func update_trident(b: Ball):
	while not b.dash_trail.is_empty() and ticks-b.dash_trail.front().tick>=48:
		b.dash_trail.pop_front()
	if b.dashing:
		return
	if b.repeats>0:
		if ticks>=b.repeat_tick:
			launch(b,true)
		return
	var target := nearest_enemy(b)
	if target==null:
		if b.charging:
			b.charging = false
			b.velocity = b.roam
		return
	b.facing = (target.pos-b.pos).angle()
	if not b.charging and ticks-b.ready_from>=roundi(b.interval()/STEP):
		b.charging = true
		b.charge_tick = ticks
		b.roam = b.velocity
		b.velocity = Vector2.ZERO
		b.shove_until = -1
	if b.charging and ticks-b.charge_tick>=ceili(b.charge_time()/STEP):
		launch(b,false)

func launch(b: Ball,repeat: bool):
	var target := nearest_enemy(b)
	if target==null:
		b.charging = false
		b.dashing = false
		b.repeats = 0
		b.velocity = b.roam
		b.ready_from = ticks
		return
	if repeat:
		b.repeats -= 1
		b.return_tick = ticks
	else:
		b.dash_speed = lerpf(b.stats.min_speed,b.stats.max_speed,b.cooldown_progress(ticks))*(1+b.bonus("impaling"))
		b.repeats = int(b.bonus("loyalty"))
	b.charging = false
	b.dashing = true
	b.dash_steps = maxi(1,roundi(b.stats.dash_seconds/STEP))
	b.dash_hits.clear()
	b.last_attack = ticks
	b.recoil = Vector2.ZERO
	b.facing = (target.pos-b.pos).angle()
	var dir := Vector2.from_angle(b.facing)
	b.velocity = dir*b.dash_speed

func blocked(p: Vector2,r: float) -> bool:
	return not limits.grow(-r).has_point(p) or not nearby(p,r).is_empty()

func move_dash(b: Ball):
	var start := b.pos
	var delta := b.velocity*STEP
	if not blocks.fields.is_empty():
		var slices := maxi(1,ceili(delta.length()*blocks.maxBoost/8.0))
		delta = Vector2.ZERO
		for i in slices:
			delta += b.velocity*(STEP/slices)*blocks.sample(self,b,start+delta)
			if blocked(start+delta,b.radius):
				break
	if ticks%2==0 or ticks==b.last_attack:
		b.dash_trail.append({"pos":start,"tick":ticks,"dir":b.facing})
	# At max speed a step is 12.5 px. Subdivide for higher custom speeds.
	var limit := 1.0
	var wall := false
	var steps := maxi(1,ceili(delta.length()/(b.radius*0.5)))
	for i in range(1,steps+1):
		var end := float(i)/steps
		if not blocked(start+delta*end,b.radius):
			continue
		wall = true
		limit = float(i-1)/steps
		for iteration in 12:
			var mid := (limit+end)*0.5
			if blocked(start+delta*mid,b.radius):
				end = mid
			else:
				limit = mid
		break
	b.pos = start+delta*limit
	b.dash_steps -= 1
	for target in balls:
		var id := target.get_instance_id()
		if target.hp<=0 or target.team==b.team or b.dash_hits.has(id):
			continue
		var point := start if start==b.pos else Geometry2D.get_closest_point_to_segment(target.pos,start,b.pos)
		if target.cart:
			if not cartTouches(target,start-target.pos,b.pos-target.pos,b.radius):
				continue
		elif point.distance_to(target.pos)>b.radius+target.radius:
			continue
		b.dash_hits[id] = true
		if not direct_hit(b,target,b.dash_damage()):
			continue
		if b.bonus("channeling")!=0:
			var struck := target if b.bonus("channeling")>0 else b
			strikeLightning(struck,absi(int(b.bonus("channeling"))))
	if wall:
		wall_hits += 1
	elif b.dash_steps>0:
		return
	b.dashing = false
	b.stop_tick = ticks
	var touched := nearby(b.pos,b.radius+0.05,true) if wall else []
	var pointOfImpact := b.pos
	leave_dash(b,wall)
	for contact in touched:
		blocks.hit(self,b,contact[1],contact[0].direction_to(pointOfImpact))
	b.ready_from = ticks
	b.repeat_tick = ticks+18

func clear_exit(b: Ball,p: Vector2) -> bool:
	for other in balls:
		if other==b or other.hp<=0 or other.dashing or other.cart or other.bee:
			continue
		if p.distance_squared_to(other.pos)<(b.radius+other.radius+1.0)**2:
			return false
	return true

func leave_dash(b: Ball,wall: bool):
	# A dash ignores bodies. Restore solid contact only where the full
	# circle fits, so the pair solver cannot repeatedly push it into a wall.
	var back := -b.velocity.normalized()
	var speed := b.roam.length()
	b.velocity = back*speed if wall else b.roam
	if clear_exit(b,b.pos):
		return
	# Search from the impact point, preferring the incoming path. Stop
	# each ray at the first solid tile, including the stepped circular rim.
	var rays: Array[Vector2] = [back]
	for i in range(1,17):
		rays.append(back.rotated(PI*i/16))
		if i<16:
			rays.append(back.rotated(-PI*i/16))
	for distance in range(2,ceili(limits.size.length()),2):
		for i in range(rays.size()-1,-1,-1):
			if blocked(b.pos+rays[i]*distance,b.radius):
				rays.remove_at(i)
		if rays.is_empty():
			return
		for dir in rays:
			var p := b.pos+dir*distance
			if clear_exit(b,p):
				b.pos = p
				b.velocity = dir*speed
				return

func draw_bow(b: Ball):
	var draw_ticks := maxi(1,roundi(b.draw_time()/STEP))
	var ready := draw_ticks if b.last_attack<0 else b.last_attack+roundi(b.interval()/STEP)
	var start := ready-draw_ticks
	if ticks<start:
		return
	if not b.drawing:
		b.drawing = true
		b.draw_tick = ticks
	b.draw_progress = clampf(float(ticks-start)/draw_ticks,0,1)
	if ticks<ready:
		return
	b.last_attack = ticks
	b.drawing = false
	b.draw_progress = 0
	arrows.append({"source":b,"pos":b.pos,"direction":Vector2.from_angle(b.facing),
		"damage":roundi(b.damage*maxf(0,1+b.bonus("power"))),"punch":b.bonus("punch"),
		"level":b.enchants.get("flame",0)})

# Return the fraction of a segment at first entry, or 2 for a miss.
static func box_entry(p: Vector2,delta: Vector2,box: Rect2) -> float:
	var low := 0.0
	var high := 1.0
	for axis in 2:
		if absf(delta[axis])<0.000001:
			if p[axis]<box.position[axis] or p[axis]>box.end[axis]:
				return 2.0
			continue
		var a := (box.position[axis]-p[axis])/delta[axis]
		var b := (box.end[axis]-p[axis])/delta[axis]
		low = maxf(low,minf(a,b))
		high = minf(high,maxf(a,b))
		if low>high:
			return 2.0
	return low

func bookHit(source: Ball,target: Ball,shot: Dictionary):
	for signValue in [1,-1]:
		var victim := target if signValue==1 else source
		var fire := maxi(0,shot.fire*signValue)
		var flame := maxi(0,shot.level*signValue)
		ignite(victim,"fire",fire,true)
		ignite(victim,"flame",flame,true)
		var force := maxf(0,shot.punch*signValue)+maxf(0,shot.knockback*signValue)
		if force>0:
			push(victim,shot.direction*signValue*force)
	if shot.channeling!=0:
		strikeLightning(target if shot.channeling>0 else source,absi(shot.channeling))

func strikeLightning(victim: Ball,damage: int):
	victim.lightning_tick = ticks
	victim.lightning_pos = victim.pos
	victim.pending += mining.defend(self,victim,damage,"lightning")
	ignite(victim,"lightning")

func move_arrows():
	for i in range(arrows.size()-1,-1,-1):
		var shot := arrows[i]
		var source: Ball = shot.source
		var p: Vector2 = shot.pos
		var direction: Vector2 = shot.direction
		var delta: Vector2 = direction*source.stats.arrow_speed*STEP
		var nearest := 2.0
		for axis in 2:
			if delta[axis]>0:
				nearest = minf(nearest,(limits.end[axis]-p[axis])/delta[axis])
			elif delta[axis]<0:
				nearest = minf(nearest,(limits.position[axis]-p[axis])/delta[axis])
		var lo := Vector2i(((p.min(p+delta)-STAGE.position)/CELL).floor())
		var hi := Vector2i(((p.max(p+delta)-STAGE.position)/CELL).floor())
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				var cell := Vector2i(x,y)
				if obstacles.has(cell):
					nearest = minf(nearest,box_entry(p,delta,obstacles[cell]))
		var target: Ball
		for other in balls:
			if other.team==source.team or other.hp<=0 or other.dashing:
				continue
			var t: float
			if other.cart:
				var half := other.cartHalfSize()
				t = box_entry((p-other.pos).rotated(-other.facing),delta.rotated(-other.facing),Rect2(-half,half*2))
			else:
				t = Geometry2D.segment_intersects_circle(p,p+delta,other.pos,other.radius)
			if t>=0 and t<nearest:
				target = other
				nearest = t
		if nearest>1:
			shot.pos = p+delta
			continue
		arrows.remove_at(i)
		if target==null:
			continue
		if source.table:
			if direct_hit(source,target,shot.damage):
				bookHit(source,target,shot)
			continue
		arrow_hit_tick = ticks
		source.bow_hits += 1
		if not direct_hit(source,target,shot.damage):
			continue
		ignite(target if shot.level>=0 else source,"flame",absi(shot.level))
		if shot.punch!=0:
			push(target if shot.punch>0 else source,direction*shot.punch)
		elif not target.stunned(ticks):
			target.recoil += direction*source.stats.push_distance
