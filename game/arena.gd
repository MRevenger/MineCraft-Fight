extends Node2D

signal battle_over(team: int)
const Death = preload("res://game/death.gd")
const Sfx = preload("res://game/sfx.gd")
var last_hit_sound := -12
const FLASH = [preload("res://art/fx/container_blinking.png"),preload("res://art/fx/half_blinking.png"),preload("res://art/fx/full_blinking.png")]
const Simulation = preload("res://game/simulation.gd")
const Board = preload("res://game/board.gd")
const StoneRoom = preload("res://game/stone_room.gd")
const TEST = preload("res://art/mc/armor_stand.png")
const AXE = preload("res://art/mc/DIAMOND_AXE.png")
const SWORD = preload("res://art/mc/IRON_SWORD.png")
const Effects = preload("res://game/arena-effects.gd")
var lightTexture := Effects.softLight()
var rollingAudio := AudioStreamPlayer.new()
var lastClang := -15
const TRIDENT = preload("res://art/mc/trident.png")
const BUBBLE = preload("res://art/fx/bubble.png")
const RIPTIDE = [preload("res://art/fx/riptide1.ogg"),preload("res://art/fx/riptide2.ogg"),preload("res://art/fx/riptide3.ogg")]
const BOW = preload("res://art/mc/bow.png")
const PULL = [preload("res://art/mc/bow_pulling_0.png"),preload("res://art/mc/bow_pulling_1.png"),preload("res://art/mc/bow_pulling_2.png")]
const ARROW = preload("res://art/mc/arrow.png")
const CHARGE_BG = preload("res://art/fx/crosshair_attack_indicator_background.png")
const CHARGE = preload("res://art/fx/crosshair_attack_indicator_progress.png")
const CHARGE_FULL = preload("res://art/fx/crosshair_attack_indicator_full.png")
const FIRE = preload("res://art/fx/fire_0.png")
const SWEEP = [preload("res://art/fx/sweep_0.png"),
	preload("res://art/fx/sweep_1.png"),
	preload("res://art/fx/sweep_2.png"),
	preload("res://art/fx/sweep_3.png"),
	preload("res://art/fx/sweep_4.png"),
	preload("res://art/fx/sweep_5.png"),
	preload("res://art/fx/sweep_6.png"),
	preload("res://art/fx/sweep_7.png")]
const BrewView = preload("res://game/brew-view.gd")
const HiveView = preload("res://game/hive-view.gd")
const MiningView = preload("res://game/mining-view.gd")
const EnchantView = preload("res://game/enchant-view.gd")
const ENCHANT_NAMES = {"binding":"绑定诅咒","vanishing":"消失诅咒","purification":"提纯","lasting":"持久","oreFortune":"时运","fortune":"大运","channeling":"引雷","riptide":"激流","loyalty":"忠诚","impaling":"穿刺","sharpness":"锋利","durability":"耐久","sweeping":"横扫之刃","fire":"火焰附加","knockback":"击退","looting":"抢夺","mending":"经验修补","power":"力量","punch":"冲击","flame":"火矢","infinity":"无限","efficiency":"效率"}
var fire_audio := AudioStreamPlayer.new()
const SPARK = preload("res://art/fx/critical_hit.png")
var blockEffects := preload("res://game/block-effects.gd").new()
const StatusView = preload("res://game/status-view.gd")
const Hearts = preload("res://game/hearts.gd")
const MINT := Color("60f4cc")
const AMBER := Color("ffbc59")
const WHITE := Color("eff6ff")
const DARK := Color("101824")

var sim := Simulation.new()
var recording = preload("res://game/recording.gd").new()
var frozen := false
var slow := false
var fraction := 0
# Bound catch-up across physics callbacks sharing a single displayed frame.
const SIM_BUDGET_US := 16000
var budgetFrame := -1
var spentUs := 0
var lastStallLog := -10000
var intro_left := 0.5
var rate := 4
var end_player: AudioStreamPlayer
var end_time := 0
var rate_until := 0
var font := SystemFont.new()

var room: Texture2D
var hearts: Array
var heart_outline: Texture2D
var health_rows: Array[Rect2] = []
var backdrop := Node2D.new()
var outerTile: ImageTexture
var camera_center := Vector2(640,400)
var camera_zoom := 1.0
var fit_zoom := 1.0
const VIEW := Vector2(1280,800)
var frameSize := VIEW
var renderSize := VIEW
var frameTransform := Transform2D.IDENTITY

func setFrameSize(pixels: Vector2i):
	renderSize = Vector2(pixels)
	var ratio := minf(renderSize.x,renderSize.y)/800.0
	frameSize = renderSize/ratio
	frameTransform = Transform2D(0,Vector2.ONE*ratio,0,Vector2.ZERO)

func _ready() -> void:
	fire_audio.stream = preload("res://art/fx/fire.ogg")
	fire_audio.volume_db = -16
	add_child(fire_audio)
	rollingAudio.stream = preload("res://art/fx/minecart.ogg")
	rollingAudio.volume_db = -15
	add_child(rollingAudio)
	add_child(recording)
	hearts = Hearts.load_icons()
	heart_outline = Hearts.outline(hearts[0])
	room = StoneRoom.build(sim.FIELD)
	# Keep the hundreds of static tiles off the per-frame drawing path.
	backdrop.show_behind_parent = true
	backdrop.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	backdrop.draw.connect(draw_background)
	add_child(backdrop)
	fit_camera()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
	blockEffects.collect(sim.layout)

func _physics_process(_delta: float) -> void:
	if frozen:
		return
	if intro_left>0:
		# Hold the initial pose independently of simulation speed. When
		# recording, count from the first captured frame, not scene loading.
		if recording.video:
			if recording.clock<0.5:
				return
			intro_left = 0
		else:
			intro_left -= _delta
			if intro_left>0.000001:
				return
			intro_left = 0
		Sfx.play(self,Sfx.START,-11,1.18)
	var frame := Engine.get_process_frames()
	if frame!=budgetFrame:
		budgetFrame = frame
		spentUs = 0
	if spentUs>=SIM_BUDGET_US:
		return
	fraction += 1 if slow else rate
	while fraction>=4:
		fraction -= 4
		var start := Time.get_ticks_usec()
		advance()
		var elapsed := Time.get_ticks_usec()-start
		spentUs += elapsed
		if elapsed>50000 and Time.get_ticks_msec()-lastStallLog>=5000:
			lastStallLog = Time.get_ticks_msec()
			push_warning("Slow simulation step %d us, seed %d, tick %d, bees %d" % [elapsed,sim.match_seed,sim.ticks,sim.colony.swarm.size()])
		if spentUs>=SIM_BUDGET_US or sim.finished:
			fraction %= 4
			break

func advance():
	if sim.finished:
		return
	sim.step()
	MiningView.audio(self)
	for cue in sim.colony.cues:
		Sfx.play(self,HiveView.AUDIO[cue],-14)
	for cue in sim.brewing.events:
		Sfx.play(self,BrewView.AUDIO[cue],-10)
	blockEffects.advance(self)
	if sim.end_tick==sim.ticks:
		end_time = Time.get_ticks_msec()
		end_player = Sfx.play(self,Sfx.END,-6)
	var hurt := false
	var strike := false
	var critical := false
	var slash := false
	var enchant := false
	var poof := false
	var burning := false
	var fired := false
	var draw_sound := false
	for b in sim.balls:
		burning = burning or (b.hp>0 and b.status.level("burning")>0)
		hurt = hurt or b.hit_tick==sim.ticks
		enchant = enchant or b.enchant_tick==sim.ticks
		if b.bindTick==sim.ticks:
			Sfx.play(self,preload("res://art/fx/binding-chain.ogg"),-9)
		draw_sound = draw_sound or b.draw_tick==sim.ticks
		if b.lightning_tick==sim.ticks:
			Sfx.play(self,preload("res://art/fx/thunder1.ogg"),-9)
		if b.trident and b.last_attack==sim.ticks:
			Sfx.play(self,RIPTIDE[maxi(0,int(b.enchants.get("riptide",0))-1)],-9)
			if b.return_tick==sim.ticks:
				Sfx.play(self,preload("res://art/fx/return1.ogg"),-6)
		elif b.bow and b.last_attack==sim.ticks:
			fired = true
		elif not b.mine.is_empty() and b.last_attack==sim.ticks:
			Sfx.play(self,MiningView.SOUNDS.attack,-8)
		elif b.sword and b.last_attack==sim.ticks:
			slash = true
		elif b.table and b.last_attack==sim.ticks:
			Sfx.play(self,preload("res://art/fx/page-turn.ogg"),-5)
		elif b.axe and b.last_attack==sim.ticks:
			strike = strike or not b.critical
			critical = critical or b.critical
		poof = poof or (b.hp==0 and sim.ticks-b.death_tick==Simulation.FALL_TICKS)
	var fastest := 0.0
	for cart in sim.carts:
		if cart.impactTick==sim.ticks and sim.ticks-lastClang>=6:
			Sfx.play(self,preload("res://art/fx/anvil_land.ogg"),-12)
			lastClang = sim.ticks
		if cart.hp>0 and not cart.stunned(sim.ticks):
			fastest = maxf(fastest,cart.velocity.length()*cart.motionScale())
	if fastest>0 and sim.end_tick<0:
		rollingAudio.pitch_scale = clampf(0.85+0.23*log(1+fastest/100),0.85,1.8)
		if not rollingAudio.playing:
			rollingAudio.play()
	elif rollingAudio.playing:
		rollingAudio.stop()
	if burning and not sim.finished:
		if not fire_audio.playing:
			fire_audio.play()
	else:
		fire_audio.stop()
	if draw_sound:
		Sfx.play(self,preload("res://art/fx/loading_start.ogg"),-12)
	if fired:
		Sfx.play(self,preload("res://art/fx/bow.ogg"),-7)
	if sim.arrow_hit_tick==sim.ticks:
		Sfx.play(self,preload("res://art/fx/bowhit1.ogg"),-10)
	if slash:
		Sfx.play(self,preload("res://art/fx/sweep1.ogg"),-7)
	if enchant:
		Sfx.play(self,preload("res://art/fx/enchant1.ogg"),-6)
	if critical:
		Sfx.play(self,Sfx.SHIELD_BREAK,-7)
	if strike:
		Sfx.play(self,Sfx.AXE_HITS[sim.ticks%3],-7)
	if hurt and not strike and not critical and sim.ticks-last_hit_sound>=8:
		Sfx.play(self,Sfx.HITS[sim.ticks%3],-9)
		last_hit_sound = sim.ticks
	if poof:
		Sfx.play(self,Sfx.POOF,-15,0.85)
	queue_redraw()
	if sim.finished:
		battle_over.emit(sim.winner)

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var frame := hud_transform()
		var at: Vector2 = frame.affine_inverse()*event.position
		if not Rect2(Vector2.ZERO,frameSize).has_point(at):
			return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_MIDDLE:
				fit_camera()
			elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var anchor := (at-frameSize/2)/camera_zoom
				var factor := pow(1.15,event.factor if event.factor>0 else 1.0)
				camera_zoom = clampf(camera_zoom*(factor if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/factor),fit_zoom*0.45,fit_zoom*4)
				camera_center += anchor-(at-frameSize/2)/camera_zoom
				update_camera()
		elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE):
			camera_center -= event.relative/(frame.x.length()*camera_zoom)
			update_camera()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if sim.finished:
		return
	var key := event.keycode as int
	if key == KEY_HOME:
		fit_camera()
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()

func draw_background():
	if sim.layout.is_empty() or frameSize.is_equal_approx(VIEW):
		backdrop.draw_texture_rect(room,Rect2(Vector2.ZERO,VIEW),false)
	else:
		# Atlas regions cannot repeat independently of the rest of the atlas.
		if outerTile==null:
			outerTile = ImageTexture.create_from_image(Board.tile(Simulation.Terrain.THEMES[sim.layout.theme][3]).get_image())
		backdrop.draw_set_transform(sim.STAGE.position,0,sim.CELL/outerTile.get_size())
		backdrop.draw_texture_rect(outerTile,Rect2(-4096,-4096,8192,8192),true,Color(0.22,0.22,0.22))
		backdrop.draw_set_transform(Vector2.ZERO)
	if not sim.layout.is_empty():
		Board.paint(backdrop,sim.layout,sim.STAGE,sim.blocks.pistons)

func _draw() -> void:
	draw_set_transform_matrix(get_arena_transform())
	Effects.atmosphere(self)
	blockEffects.lights(self,sim.STAGE.position,sim.CELL.x,sim.ticks*sim.STEP)
	blockEffects.burst(self)
	if not sim.layout.is_empty():
		var area := Simulation.Terrain.bounds(sim.layout)
		var bottom := sim.STAGE.position+Vector2(area.get_center().x,area.end.y)*sim.CELL
		var mark := bottom+Vector2(-110,52)
		draw_string_outline(font,mark,"@MRevenger",HORIZONTAL_ALIGNMENT_CENTER,220,19,4,Color(0,0,0,0.45))
		draw_string(font,mark,"@MRevenger",HORIZONTAL_ALIGNMENT_CENTER,220,19,Color(1,1,1,0.62))
	BrewView.pools(self)
	MiningView.world(self)
	for b in sim.balls:
		if b.hp==0 and sim.ticks-b.death_tick>=Simulation.FALL_TICKS:
			continue
		var p := b.pos.round()
		draw_set_transform_matrix(get_arena_transform() * Transform2D(0, Vector2(0.92,0.23), 0, p+Vector2(0,b.radius-4)))
		draw_circle(Vector2.ZERO, b.radius, Color(0,0,0,0.36))
	draw_set_transform_matrix(get_arena_transform())
	for b in sim.balls:
		var p := b.pos.round()
		# Fit the opaque corners to the body radius, including the rotated tips.
		var size := Vector2.ONE * b.radius * 2
		if b.trident or b.sword:
			size /= sqrt(2.0)
		elif b.axe or not b.mine.is_empty():
			size /= 1.15244
		elif b.bow:
			size /= 1.33 if b.drawing else 1.25
		elif b.stand:
			size /= 1.11803
		if b.bee:
			HiveView.paint(self,b)
			continue
		if b.hp==0:
			var icon = HiveView.NEST if b.hive else MiningView.toolTexture(b.mine) if not b.mine.is_empty() else EnchantView.TABLE if b.table else BrewView.STAND if not b.brew.is_empty() else Effects.CART if b.cart else TRIDENT if b.trident else BOW if b.bow else (SWORD if b.sword else (AXE if b.axe else TEST))
			Death.paint(self,get_arena_transform(),icon,b,sim.ticks-b.death_tick)
		else:
			var opacity: float = Simulation.rules.effects.invisibility.opacity if b.status.level("invisibility") else 1.0
			var tint := Color(2.6,0.65,0.65,opacity) if sim.ticks-b.hit_tick<15 else Color(1.45,1.45,1.45,opacity)
			if b.hive:
				draw_texture_rect(HiveView.NEST,Rect2(p-size/2,size),false,tint)
			elif b.table:
				EnchantView.altar(self,b,tint)
			elif not b.brew.is_empty():
				BrewView.stand(self,b,tint)
			elif b.cart:
				Effects.drawCart(self,b,get_arena_transform(),tint)
			elif b.trident:
				draw_current(b)
				draw_set_transform_matrix(get_arena_transform()*Transform2D(b.facing+PI/4,p))
				draw_texture_rect(TRIDENT,Rect2(-size/2,size),false,Color(1,1,1,opacity) if sim.ticks-b.hit_tick>=15 else tint)
				draw_set_transform_matrix(get_arena_transform())
			elif b.bow:
				var texture = PULL[mini(2,int(b.draw_progress*3))] if b.drawing else BOW
				draw_set_transform_matrix(get_arena_transform()*Transform2D(b.facing+3*PI/4,p))
				draw_texture_rect(texture,Rect2(-size/2,size),false,Color(1,1,1,opacity) if sim.ticks-b.hit_tick>=15 else tint)
				draw_set_transform_matrix(get_arena_transform())
			elif b.axe or b.sword or not b.mine.is_empty():
				var age := sim.ticks-b.last_attack
				var swing := 0.0
				var swingTicks := 28 if not b.mine.is_empty() else 20
				if b.last_attack>=0 and age<swingTicks:
					swing = deg_to_rad(b.stats.swing_degrees)*minf(age/8.0,float(swingTicks-age)/(swingTicks-8))
				elif not b.mine.is_empty() and sim.ticks-b.mine.swing<26:
					swing = 0.42*sin(PI*(sim.ticks-b.mine.swing)/26.0)
				draw_set_transform_matrix(get_arena_transform()*Transform2D(b.facing+PI/4+swing,p))
				draw_texture_rect(MiningView.toolTexture(b.mine) if not b.mine.is_empty() else SWORD if b.sword else AXE,Rect2(-size/2,size),false,Color(1,1,1,opacity) if sim.ticks-b.hit_tick>=15 else tint)
				draw_set_transform_matrix(get_arena_transform())
			else:
				draw_texture_rect(TEST, Rect2(p-size/2,size), false, tint)
			StatusView.particles(self,b)
			if sim.ticks<b.boundUntil:
				EnchantView.chains(self,b)
			if b.status.level("burning")>0:
				draw_texture_rect_region(FIRE,Rect2(p-Vector2(29,37),Vector2(58,64)),Rect2(0,floori(sim.ticks/5.0)%32*16,16,16),Color(1,1,1,0.85))
	for bee in sim.colony.fallen:
		Death.paint(self,get_arena_transform(),HiveView.BEE,bee,sim.ticks-bee.death_tick)
	for b in sim.balls:
		Effects.drawStatusFx(self,b)
		draw_effects(b)
	BrewView.projectiles(self)
	for shot in sim.arrows:
		if shot.source.table:
			EnchantView.projectile(self,shot)
			continue
		var tail: Vector2 = shot.pos-shot.direction*26
		for j in 5:
			var color := Color("ffb342") if shot.level>0 else Color("e4faff")
			draw_rect(Rect2(tail-shot.direction*j*7,Vector2.ONE*(4-0.55*j)),Color(color,0.82-j*0.15))
		var dir: Vector2 = shot.direction
		draw_set_transform_matrix(get_arena_transform()*Transform2D(dir.angle()+PI/4,shot.pos-dir*17))
		draw_texture_rect(ARROW,Rect2(-16,-16,32,32),false)
	draw_set_transform_matrix(get_arena_transform())
	for b in sim.balls:
		if sim.ticks-b.lightning_tick<28:
			draw_lightning(b)
		if (b.sword or b.axe or not b.mine.is_empty()) and b.last_attack>=0 and sim.ticks-b.last_attack<36:
			if b.sword:
				var frame := floori((sim.ticks-b.last_attack)*8/36.0)
				var size := b.swing_range*1.12
				var center := b.pos+Vector2.from_angle(b.swing_angle)*b.swing_range*0.63
				draw_set_transform_matrix(get_arena_transform()*Transform2D(b.swing_angle+PI/2,center))
				draw_texture_rect(SWEEP[frame],Rect2(-size/2,-size/2,size,size),false)
				draw_set_transform_matrix(get_arena_transform())
			else:
				draw_strike(b)
	draw_set_transform_matrix(hud_transform())
	for b in sim.balls:
		if b.hp>0 and visible_unit(b):
			draw_skills(b)
	health_rows.clear()
	for i in sim.balls.size():
		if not sim.balls[i].bee and visible_unit(sim.balls[i]):
			draw_status(sim.balls[i], i)
	if Time.get_ticks_msec()<rate_until:
		draw_rect(Rect2(frameSize.x/2-55,19,110,38),DARK)
		label(frameSize.x/2-31,45,"× "+str(rate/4.0),MINT,21)

func draw_effects(b: Simulation.Ball):
	var p := b.pos
	var age := sim.ticks-b.hit_tick
	if age<25:
		var t := age/25.0
		for i in 9:
			var d := Vector2.from_angle(i*2.4+b.hit_tick)
			var q := p+d*(b.radius+28*t)+Vector2.DOWN*t*t*14
			draw_rect(Rect2(q.round(),Vector2.ONE*(6-4*t)),Color(Color("ffd1a0") if i%2 else Color("ff6142"),1-t))
	if b.hp<=0:
		return
	age = sim.ticks-b.heal_tick
	if age<84:
		var t := age/84.0
		for i in 5:
			var q := p+Vector2((i-2)*16,16-50*t+sin(i*4+t*6)*8)
			var col := Color(Color("6eff9c"),1-t)
			draw_rect(Rect2(q-Vector2(5,1.5),Vector2(10,3)),col)
			draw_rect(Rect2(q-Vector2(1.5,5),Vector2(3,10)),col)
		draw_string(font,p+Vector2(-20,-30-38*t),"+"+str(b.heal_amount),0,-1,18,Color(MINT,1-t))
	age = sim.ticks-b.enchant_tick
	if b.enchant_tick>0 and age<98:
		var t := age/98.0
		for i in 14:
			var q := p+Vector2.from_angle(i*TAU/14+t*3)*(30+20*t)
			var col := Color(Color("efc4ff"),1-t)
			draw_line(q-Vector2(0,6),q+Vector2(0,6),col,2)
			draw_line(q-Vector2(4,0),q+Vector2(4,0),col,2)
	if b.axe and sim.crit_ready(b):
		for i in 4:
			var q := p+Vector2.from_angle(i*PI/2+sim.ticks*0.026)*30
			draw_rect(Rect2(q,Vector2.ONE*4),AMBER)
	if b.trident and sim.ticks-b.stop_tick<32:
		var t := (sim.ticks-b.stop_tick)/32.0
		for i in 14:
			var q := p+Vector2.from_angle(i*2.4)*(18+36*t)
			draw_texture_rect(BUBBLE,Rect2(q,Vector2.ONE*10),false,Color(0.7,1,1,1-t))

func draw_current(b: Simulation.Ball):
	var whirl := b.bonus("riptide")>0
	if b.charging:
		var charge := b.cooldown_progress(sim.ticks)
		for i in 12:
			var angle := i*TAU/12+sim.ticks*0.055
			var p := b.pos+Vector2.from_angle(angle)*(42-16*charge)
			draw_rect(Rect2(p.round(),Vector2.ONE*4),Color(0.5,0.94,1,0.35+0.65*charge))
	if whirl and b.dashing:
		var forward := Vector2.from_angle(b.facing)
		for strand in 3:
			var last := b.pos
			for j in 30:
				var t := j/29.0
				var angle := strand*TAU/3+t*TAU+sim.ticks*0.16
				var q := b.pos+forward*(31-112*t)+forward.orthogonal()*sin(angle)*(6+28*t)
				var tint := Color("c7ffff") if cos(angle)>0 else Color("399eff")
				if j>0:
					draw_line(last,q,Color(tint,0.84*(1-t)),5)
					draw_line(last,q,Color(tint,0.22*(1-t)),11)
				last = q
	var prev := b.pos
	for i in range(b.dash_trail.size()-1,-1,-1):
		var sample: Dictionary = b.dash_trail[i]
		var age := float(sim.ticks-sample.tick)/48
		var fade := 1-age
		var p: Vector2 = sample.pos
		var side := Vector2.from_angle(sample.dir).orthogonal()
		if i<b.dash_trail.size()-1 or b.dashing:
			draw_line(p,prev,Color(0.12,0.6,1,0.48*fade),18*fade)
			draw_line(p,prev,Color(0.72,1,1,0.85*fade),5*fade)
		prev = p
		if whirl:
			for strand in 3:
				var phase: float = strand*TAU/3+sample.tick*0.18+sim.ticks*0.09
				var q := p+side*sin(phase)*(10+19*fade)
				var color := Color("c6ffff") if cos(phase)>0 else Color("3298fc")
				draw_rect(Rect2(q.round()-Vector2.ONE*4,Vector2.ONE*(3+7*fade)),Color(color,fade))
				draw_rect(Rect2((q+side*age*52*cos(phase*3)).round(),Vector2.ONE*4),Color(WHITE,fade))
		else:
			var size := Vector2.ONE*(6+6*absf(sin(sample.tick)))
			var offset := side*sin(sample.tick*1.7)*(9+age*16)+Vector2.UP*age*20
			draw_texture_rect(BUBBLE,Rect2((p+offset-size/2).round(),size),false,Color(0.7,1,1,fade))

func draw_lightning(b: Simulation.Ball):
	var age := sim.ticks-b.lightning_tick
	var fade := 1-age/28.0
	var p := b.lightning_pos
	for i in 14:
		var q := b.lightning_pos+Vector2(roundf(18*sin(i*4.7+floorf(age/6.0))),-24*(i+1))
		draw_line(p,q,Color(0.43,0.76,1,0.48*fade),14)
		draw_line(p,q,Color(WHITE,fade),5)
		if i%4==2:
			draw_line(p,p+Vector2(40*sin(i),36),Color(WHITE,fade),2)
		p = q

func draw_strike(b: Simulation.Ball):
	var t := (sim.ticks-b.last_attack)/36.0
	for i in (16 if b.critical else 10):
		var direction := Vector2.RIGHT.rotated(i*2.4+b.last_attack)
		var p := b.impact+direction*(6+i%9*1.6+t*(20+i%5*6))
		p.y += 30*t*t-19*t
		var side := (10+i%4*2)*(1-t*0.55)
		draw_texture_rect(SPARK,Rect2((p-Vector2.ONE*side/2).round(),Vector2.ONE*side),false,Color(1,0.81,0.56,1-t*t))

func fit_camera():
	var bounds := Rect2(Vector2.ZERO,VIEW)
	if not sim.layout.is_empty():
		var grid := Simulation.Terrain.bounds(sim.layout)
		bounds = Rect2(sim.STAGE.position+grid.position*sim.CELL,grid.size*sim.CELL)
		if frameSize.y>frameSize.x:
			# Fit the single tile rim, keeping extra space only below the watermark.
			var margin := sim.CELL.x+5.0
			bounds = bounds.grow_individual(margin,margin,margin,64.0)
		elif grid.size==Simulation.Terrain.SIZE:
			bounds = Rect2(Vector2.ZERO,VIEW)
		else:
			bounds = bounds.grow(60)
	camera_center = bounds.get_center()
	fit_zoom = minf(frameSize.x/bounds.size.x,frameSize.y/bounds.size.y)
	camera_zoom = fit_zoom
	update_camera()

func update_camera():
	camera_center = camera_center.clamp(Vector2.ZERO,VIEW)
	backdrop.transform = get_arena_transform()
	queue_redraw()

func screen_point(p: Vector2) -> Vector2:
	return (p-camera_center)*camera_zoom+frameSize/2

func visible_unit(b: Simulation.Ball) -> bool:
	return Rect2(Vector2.ZERO,frameSize).grow(b.radius*camera_zoom).has_point(screen_point(b.pos))

func get_arena_transform() -> Transform2D:
	return hud_transform()*Transform2D(0,Vector2.ONE*camera_zoom,0,screen_point(Vector2.ZERO))

func hud_transform() -> Transform2D:
	return frameTransform

func draw_bar(start: Vector2, fraction: float, tint: Color):
	var amount := clampf(fraction,0,1)*16
	draw_rect(Rect2(start+Vector2(0,2),Vector2(64,8)),Color(0,0,0,0.68))
	draw_texture_rect(CHARGE_BG,Rect2(start,Vector2(64,12)),false)
	if amount>0:
		draw_texture_rect_region(CHARGE,Rect2(start,Vector2(amount*4,12)),Rect2(0,0,amount,4),tint)

func draw_skills(b: Simulation.Ball):
	if b.bee:
		return
	if b.hive:
		HiveView.meter(self,b)
	if b.stand:
		var point := screen_point(b.pos)+Vector2(-33,b.radius*camera_zoom+22)
		label(point.x,point.y,"%.1f s" % maxf(0,(b.skillReadyTick-maxi(sim.ticks,b.stunUntil))*Simulation.STEP),AMBER,16)
	if b.table:
		var origin := screen_point(b.pos)+Vector2(-32,b.radius*camera_zoom+8)
		draw_bar(origin,b.cooldown_progress(sim.ticks),Color.WHITE)
		var fraction := clampf(1.0-(b.skillReadyTick-maxi(sim.ticks,b.stunUntil))*Simulation.STEP/b.skillInterval(),0,1)
		draw_bar(origin+Vector2(0,13),fraction,Color("cd92ff"))
	if not b.brew.is_empty():
		var anchor := screen_point(b.pos)+Vector2(-32,b.radius*camera_zoom+8)
		draw_bar(anchor,b.cooldown_progress(sim.ticks),Color("89dcff"))
		if b.brew.work>0:
			draw_bar(anchor+Vector2(0,13),1.0-float(b.brew.work)/b.brew.total,Color("ed99ff"))
	if not (b.axe or b.sword or b.bow or b.trident or not b.mine.is_empty()):
		if not b.enchants.is_empty():
			draw_enchants(b,screen_point(b.pos).round(),b.radius*camera_zoom)
		return
	var p := screen_point(b.pos).round()
	var radius := b.radius*camera_zoom
	var elapsed := (sim.ticks-maxi(0,b.last_attack))*Simulation.STEP
	var start := Vector2(clampf(p.x-32,2,frameSize.x-66),minf(frameSize.y-29,p.y+radius+8))
	draw_bar(start,b.cooldown_progress(sim.ticks),MINT if b.charging else Color.WHITE)
	if b.axe and sim.crit_ready(b):
		var plus := Rect2(start+Vector2(26,14),Vector2(12,12))
		var region := Rect2(7,4,3,3)
		for offset in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_texture_rect_region(CHARGE_FULL,Rect2(plus.position+offset*2,plus.size),region,Color.BLACK)
		draw_texture_rect_region(CHARGE_FULL,plus,region)
	draw_enchants(b,p,radius)

func draw_enchants(b: Simulation.Ball,p: Vector2,radius: float):
	if b.enchants.is_empty():
		return
	var height := 42+22*b.enchants.size()
	var right := p.x<180 or (p.x<frameSize.x-180 and cos(b.facing)<0)
	var equipment := not b.mine.is_empty() or not b.gear.is_empty()
	if equipment:
		right = p.x-radius>=133
	var gap := maxf(radius+14,38)
	var origin := Vector2(clampf(p.x+gap if right else p.x-gap-134,2,frameSize.x-136),clampf(p.y-22,3,frameSize.y-3-height))
	if equipment and (p.x-radius<150 or p.x+radius+150>frameSize.x):
		var y := p.y+radius+40
		var stockHeight := MiningView.STOCK_HEIGHT if not b.mine.is_empty() else 0
		if stockHeight>0 and p.y-radius<45+stockHeight+StatusView.height(b):
			y += 18+16+stockHeight+StatusView.height(b)
		origin = Vector2(clampf(p.x-67,3,frameSize.x-137),y if y+height<frameSize.y-3 else maxf(3,p.y-radius-65-height-StatusView.height(b)-stockHeight))
	elif b.cart:
		var bottom := p.y+radius+18
		origin = Vector2(clampf(p.x-67,3,frameSize.x-137),bottom if bottom+height<=frameSize.y-3 else maxf(3,p.y-radius-height-47))
	elif b.trident and not b.dash_trail.is_empty():
		var below := p.y+radius+30
		origin.y = below if below+height<frameSize.y-3 else maxf(3,p.y-radius-height-44)
	var box := Rect2(origin,Vector2(134,height))
	draw_rect(box,Color("100317ed"))
	draw_rect(box.grow(-2),Color("4b178b"),false,2)
	label(origin.x+10,origin.y+22,"矿镐" if not b.mine.is_empty() else "附魔台" if b.table else "酿造台" if not b.brew.is_empty() else "矿车" if b.cart else "三叉戟" if b.trident else "铁剑" if b.sword else ("钻石斧" if b.axe else ("弓" if b.bow else "盔甲架")),WHITE,17)
	draw_line(origin+Vector2(9,30),origin+Vector2(125,30),Color("44354e"))
	var y := origin.y+51
	for key in b.enchants:
		var negative: bool = b.enchants[key]<0
		var prefix := "逆" if negative and key not in ["vanishing","binding"] else ""
		var level := absi(b.enchants[key])
		var roman: String = ["","I","II","III","IV","V"][level] if level<=5 else str(level)
		label(origin.x+10,y,prefix+ENCHANT_NAMES[key]+" "+roman,Color("ff5555" if negative else "c3bbcc"),16)
		y += 22

static func half_hearts(hp: int, maximum: int) -> int:
	return clampi(ceili(20.0*hp/maxi(1,maximum)),0,20)

func draw_status(b: Simulation.Ball, i: int) -> void:
	var age := sim.ticks-b.hit_tick
	if b.hp==0 and age>=Simulation.FLASH_TICKS+8:
		return
	var blink := age<Simulation.FLASH_TICKS and age%16<8
	var p := screen_point(b.pos).round()
	var slots := 10
	var points := half_hearts(b.previous_hp if blink else b.hp,b.max_hp)
	var stride := 16
	var value := str(b.hp)
	var prefix := ceilf(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)+7
	var width := slots*stride+prefix
	var left := clampf(p.x-slots*stride*0.5-prefix,6,frameSize.x-6-width)
	var stockHeight := MiningView.STOCK_HEIGHT if not b.mine.is_empty() else 0
	var top := p.y-b.radius*camera_zoom-stride-7-stockHeight
	var equipped := not b.mine.is_empty() or not b.gear.is_empty()
	var extra := StatusView.height(b)+(18 if equipped else 0)
	var below := stockHeight>0 and top-extra<4
	if below:
		top = p.y+b.radius*camera_zoom+30+extra
	var row := Rect2(left,top-extra,maxf(width,242 if extra else 0),stride+extra+stockHeight)
	for attempt in 4:
		var blocked := false
		for other in health_rows:
			if row.intersects(other):
				row.position.y = other.end.y+2 if below else other.position.y-row.size.y-2
				blocked = true
				break
		if not blocked:
			break
	top = clampf(row.position.y+extra,4+extra,frameSize.y-20-stockHeight)
	row.position.y = top-extra
	health_rows.append(row)
	draw_string_outline(font,Vector2(left,top+15),value,HORIZONTAL_ALIGNMENT_LEFT,-1,17,4,Color.BLACK)
	label(left,top+15,value,WHITE,17)
	left += prefix
	if equipped:
		MiningView.bar(self,b,left,top)
		MiningView.gear(self,b,p,b.radius*camera_zoom,top+stockHeight)
	if stockHeight:
		MiningView.stock(self,b,left,top+stride)
	StatusView.bar(self,b,left,top-18 if equipped else top)
	var variant = StatusView.BLACK if b.status.level("wither") else (StatusView.GREEN if b.status.level("poison") else null)
	for j in slots:
		var level := clampi(points-j*2,0,2)
		var box := Rect2(left+j*stride+1,top+1,stride-2,stride-2)
		if age<Simulation.FLASH_TICKS:
			box.position.y += roundf(sin(j*2.3+age*0.62)*3*(1-age/48.0))
		draw_texture_rect(heart_outline,box,false,Simulation.COLORS[b.team])
		if blink:
			draw_texture_rect(FLASH[0],box.grow(-2),false)
			if level>0:
				draw_texture_rect(FLASH[level],box.grow(-2),false)
		else:
			draw_texture_rect(hearts[0] if variant else hearts[level],box.grow(-2),false)
			if variant and level>0:
				draw_texture_rect(variant[level],box.grow(-2),false)

func label(x: float, y: float, s: String, color := WHITE, size := 16) -> void:
	draw_string(font, Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

