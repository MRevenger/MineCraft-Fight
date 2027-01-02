extends "res://game/ui.gd"

const Tuning = preload("res://game/tuning.gd")
var configPath := ""
const StatusView = preload("res://game/status-view.gd")
const Library = preload("res://game/library.gd")
const Terrain = preload("res://game/terrain.gd")
const Simulation = preload("res://game/simulation.gd")
const Editor = preload("res://game/editor.gd")
const Arena = preload("res://game/arena.tscn")
const AXE_ICON = preload("res://art/mc/DIAMOND_AXE.png")
const COLORS := ["红","蓝","绿","黄","紫"]
var db := Library.new()
var screen := ""
var chosen := 0
var portraitList := false
var team := 0
var from_teams := false
var entries := []
var controls := []
var counts := []
var arena
var editor
var message: Label
var back: Callable
var search := ""
var preferences_path = "user://options.cfg"
const FORMATS := ["mp4","mkv","mov"]
const RATES := [24,30,60]
var options := ConfigFile.new()
var binding := -1
var bindings := []
var key_buttons := []
var options_note
var movie_folder := ""
var movie_format := "mp4"
var movie_fps := 30
const RESOLUTIONS := {
	Vector2i(1280,800):"16:10", Vector2i(1920,1200):"16:10",
	Vector2i(1280,720):"16:9", Vector2i(1920,1080):"16:9", Vector2i(2560,1440):"16:9",
	Vector2i(1024,768):"4:3", Vector2i(1440,1080):"4:3",
	Vector2i(1080,1080):"1:1", Vector2i(1080,1350):"4:5", Vector2i(1080,1440):"3:4",
	Vector2i(720,1280):"9:16", Vector2i(1080,1920):"9:16", Vector2i(1440,2560):"9:16"
}
var movieSize := Vector2i(1280,800)
var volume := 100

func videos_path():
	var root = ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	return root.path_join("videos")

func set_volume(value):
	AudioServer.set_bus_mute(0,value==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.001,value/100.0)))

func read_options():
	options.load(preferences_path)
	bindings = options.get_value("game","keys",[KEY_SPACE,KEY_RIGHT,KEY_LEFT])
	volume = options.get_value("game","volume",100)
	movie_folder = options.get_value("video","folder",videos_path())
	movie_format = options.get_value("video","format","mp4")
	movie_fps = options.get_value("video","fps",30)
	var savedSize = options.get_value("video","resolution",Vector2i(1280,800))
	movieSize = savedSize if RESOLUTIONS.has(savedSize) else Vector2i(1280,800)
	set_volume(volume)

func settings():
	screen = "settings"
	background("游戏设置")
	panel(Rect2(166,93,948,572),Color("090d12e8"))
	back = func():
		binding = -1
		read_options()
		home()
	key_buttons.clear()
	for i in 3:
		var y = 126+i*70
		text(Rect2(214,y,150,48),["暂停 / 继续","加快速度","减慢速度"][i],20,SOFT,0)
		key_buttons.append(button(Rect2(368,y,220,48),OS.get_keycode_string(bindings[i]),func():
			binding = i
			options_note.text = "按下新快捷键，Esc 取消"
		,null,19))
	text(Rect2(652,126,180,48),"录像帧率",20,SOFT,0)
	var fps = put(OptionButton.new(),Rect2(830,126,226,48))
	for n in RATES:
		fps.add_item(str(n)+" FPS")
	fps.select(RATES.find(movie_fps))
	text(Rect2(652,196,180,48),"保存格式",20,SOFT,0)
	var format_box = put(OptionButton.new(),Rect2(830,196,226,48))
	for ext in FORMATS:
		format_box.add_item(ext.to_upper())
	format_box.select(FORMATS.find(movie_format))
	text(Rect2(652,266,145,48),"主音量",20,SOFT,0)
	var amount = text(Rect2(973,266,94,48),str(volume)+"%",19,GOLD)
	var slider = put(HSlider.new(),Rect2(767,266,205,48))
	slider.value = volume
	slider.value_changed.connect(func(v):
		set_volume(v)
		amount.text = str(int(v))+"%"
	)
	text(Rect2(214,337,166,48),"录像分辨率",20,SOFT,0)
	var resolution = put(OptionButton.new(),Rect2(368,337,354,48))
	resolution.name = "VideoResolution"
	for dims in RESOLUTIONS:
		var shape = "竖屏" if dims.x<dims.y else ("横屏" if dims.x>dims.y else "方形")
		resolution.add_item("%s  %s    %d × %d" % [shape,RESOLUTIONS[dims],dims.x,dims.y])
	resolution.select(RESOLUTIONS.keys().find(movieSize))
	text(Rect2(214,402,810,46),"录像保存文件夹",21,SOFT,0)
	var path = field(Rect2(214,452,675,51),"")
	path.max_length = 0
	path.text = movie_folder
	button(Rect2(905,452,151,51),"浏览…",func():
		var picker := FileDialog.new()
		picker.access = FileDialog.ACCESS_FILESYSTEM
		picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		page.add_child(picker)
		if DirAccess.dir_exists_absolute(path.text):
			picker.current_dir = path.text
		picker.dir_selected.connect(func(p):
			path.text = p
			picker.queue_free()
		)
		picker.canceled.connect(picker.queue_free)
		picker.popup_centered(Vector2i(900,590))
	)
	button(Rect2(214,523,211,48),"恢复默认目录",func(): path.text = videos_path(),null,18)
	options_note = text(Rect2(190,565,900,54),"",19,GOLD)
	button(Rect2(300,691,332,56),"保存设置",func():
		var folder = path.text.strip_edges().replace("\\","/")
		if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
			options_note.text = "无法创建目录，请选择可写的绝对路径"
			return
		options.set_value("game","keys",bindings)
		options.set_value("game","volume",int(slider.value))
		options.set_value("video","folder",folder)
		options.set_value("video","fps",RATES[fps.selected])
		options.set_value("video","resolution",RESOLUTIONS.keys()[resolution.selected])
		options.set_value("video","format",FORMATS[format_box.selected])
		if options.save(preferences_path)==OK:
			back.call()
		else:
			options_note.text = "设置无法保存"
	)
	button(Rect2(648,691,332,56),"取消",back)


func _ready():
	setup_theme()
	read_options()
	db.load_data()
	if db.path==Library.DEFAULT_SAVE:
		configPath = Tuning.configPath()
	Tuning.loadPresets(configPath,db)
	home()

func _input(event):
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if binding>=0:
		get_viewport().set_input_as_handled()
		var key = event.keycode
		if key==KEY_ESCAPE:
			binding = -1
			options_note.text = ""
		elif key in [KEY_HOME,KEY_R,KEY_C,KEY_SHIFT,KEY_CTRL,KEY_ALT,KEY_META,KEY_NONE] or (key>=KEY_F1 and key<=KEY_F10) or (bindings.has(key) and bindings[binding]!=key):
			options_note.text = "该按键已占用或保留，请换一个"
		else:
			bindings[binding] = key
			key_buttons[binding].text = OS.get_keycode_string(key)
			binding = -1
			options_note.text = "快捷键已修改"
		return
	if screen in ["battle","paused"] and bindings.has(event.keycode):
		get_viewport().set_input_as_handled()
		var action = bindings.find(event.keycode)
		if action==0:
			back.call()
		elif screen=="battle":
			arena.slow = false
			arena.rate = clampi(arena.rate*2 if action==1 else arena.rate>>1,1,16)
			arena.rate_until = Time.get_ticks_msec()+1300
			arena.queue_redraw()
		return
	if event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if page.has_node("Confirm"):
			page.get_node("Confirm").queue_free()
		elif page.has_node("Picker"):
			page.get_node("Picker").queue_free()
		elif screen=="editor":
			editor.cancel()
		elif back.is_valid():
			back.call()

func home():
	screen = "home"
	back = Callable()
	clear()
	var bg = picture(Rect2(0,0,1280,800),preload("res://art/ui/panorama_0.png"))
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	panel(Rect2(0,0,1280,800),Color(0,0,0,0.21))
	picture(Rect2(218,91,844,211),preload("res://art/ui/minecraft.png"))
	# Pixel subtitle
	var letters = ["1111110000111101000010000","1111100100001000010011111","0111110000101111000101110","1000110001111111000110001","1111100100001000010000100"]
	for offset in [6,0]:
		for i in letters.size():
			for j in 25:
				if letters[i][j]=="1":
					var p := Vector2(525+i*48+j%5*8,223+floori(j/5.0)*8+offset)
					if offset:
						panel(Rect2(p-Vector2(4,10),Vector2(16,22)),Color.BLACK)
					else:
						panel(Rect2(p,Vector2(8,8)),Color("fff3dd").darkened(j/125.0))
	var splash = text(Rect2(808,210,320,60),"小球大战！",34,Color.YELLOW)
	splash.pivot_offset = splash.size*0.5
	splash.rotation = -0.29
	var pulse = splash.create_tween().set_loops()
	pulse.tween_property(splash,"scale",Vector2.ONE*1.06,0.52)
	pulse.tween_property(splash,"scale",Vector2.ONE,0.52)
	button(Rect2(350,362,580,62),"进入对战",maps,page,26)
	button(Rect2(350,439,580,62),"小球预设",func(): presets(-1,false),page,26)
	button(Rect2(350,516,580,62),"设置",settings,page,26)
	button(Rect2(350,598,284,56),"地图编辑器",func(): edit(-1))
	button(Rect2(646,598,284,56),"退出游戏",get_tree().quit)
	text(Rect2(18,748,500,44),"MineCraft Fight   v"+str(ProjectSettings.get_setting("application/config/version")),19,Color.WHITE,0)
	if not db.writable:
		text(Rect2(120,660,1040,50),"存档无法读取，当前为只读模式",21,GOLD)

func persist():
	if not db.save():
		var note = text(Rect2(220,744,840,50),"存档写入失败，本次改动仅在当前会话生效",20,Color("ff8077"))
		note.z_index = 10

func maps():
	screen = "maps"
	back = home
	background("选择地图")
	var query = field(Rect2(312,78,656,47),search,"搜索地图、背景或环境")
	panel(Rect2(0,146,1280,472),Color(0,0,0,0.73))
	var scroll = put(ScrollContainer.new(),Rect2(196,150,888,465))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list = VBoxContainer.new()
	scroll.add_child(list)
	entries.clear()
	controls.clear()
	# Keep saved indices stable for edit/delete while prioritizing tall maps.
	var order := range(db.maps.size())
	var portrait := movieSize.y>movieSize.x
	if portrait:
		var tall := order.filter(func(i): return db.maps[i].height>db.maps[i].width and not db.maps[i].circle)
		order = tall + order.filter(func(i): return not tall.has(i))
	if portrait!=portraitList and not order.is_empty():
		chosen = order[0]
	portraitList = portrait
	entries.resize(order.size())
	for i in order:
		var m = db.maps[i]
		var row = Button.new()
		row.custom_minimum_size = Vector2(860,108)
		list.add_child(row)
		var preview = put(Board.new(),Rect2(8,4,166,100),row)
		preview.mouse_filter = MOUSE_FILTER_IGNORE
		preview.data = m
		text(Rect2(192,10,635,44),m.name,24,Color.WHITE,0,row)
		text(Rect2(192,55,638,40),Terrain.description(m)+"      障碍 %d" % m.walls.size(),18,SOFT,0,row)
		entries[i] = row
		row.pressed.connect(Sfx.click)
		row.pressed.connect(select_map.bind(i))
		row.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.double_click and e.button_index==MOUSE_BUTTON_LEFT:
				select_map(i)
				setup()
		)
	var empty = text(Rect2(250,330,780,70),"没有匹配的地图",23,SOFT)
	controls.append(button(Rect2(197,644,436,54),"进入所选地图",setup))
	button(Rect2(647,644,436,54),"创建地图",func(): edit(-1))
	controls.append(button(Rect2(197,712,284,52),"编辑地图",func(): edit(chosen)))
	controls.append(button(Rect2(498,712,284,52),"删除地图",delete_map))
	button(Rect2(799,712,284,52),"取消",home)
	var filter = func(value):
		search = value
		var first := -1
		for i in order:
			var m = db.maps[i]
			entries[i].visible = value.strip_edges().is_empty() or (m.name+" "+m.theme+" "+Terrain.environment(m)).to_lower().contains(value.strip_edges().to_lower())
			if entries[i].visible and first<0:
				first = i
		empty.visible = first<0
		if chosen<0 or chosen>=entries.size() or not entries[chosen].visible:
			chosen = first
		select_map(chosen)
	query.text_changed.connect(filter)
	filter.call(search)
	if chosen>=0:
		scroll.set_deferred("scroll_vertical",maxi(0,order.find(chosen)*112-224))

func select_map(index):
	chosen = index
	for i in entries.size():
		var row = entries[i]
		row.add_theme_stylebox_override("normal",box_style(Color("000000e0") if i==chosen else Color.TRANSPARENT,Color.WHITE,2 if i==chosen else 0))
		row.add_theme_stylebox_override("hover",box_style(Color("23232399"),SOFT,2))
		row.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		row.add_theme_stylebox_override("pressed",box_style(INK,GOLD,2))
	for btn in controls:
		btn.disabled = chosen<0

func delete_map():
	confirm("删除地图「%s」？" % db.maps[chosen].name,func():
		db.maps.remove_at(chosen)
		maps()
		persist()
	)

func edit(index):
	var origin = screen
	screen = "editor"
	clear()
	editor = put(Editor.new(),Rect2(0,0,1280,800))
	editor.open(Terrain.template(0) if index<0 else db.maps[index],index<0)
	editor.leave.connect(home if origin=="home" else maps)
	editor.saved.connect(func(data):
		if index<0:
			chosen = db.maps.size()
			db.maps.append(data)
		else:
			db.maps[index] = data
			chosen = index
		search = ""
		maps()
		persist()
	)

func damage_label(p) -> String:
	if p.get("kind","test")=="minecart":
		return "移速 × "+str(snappedf(Simulation.unitStats(p).damageRatio,0.001))
	if p.get("kind","test")=="trident":
		return "%d–%d" % [Simulation.unitStats(p).min_damage,Simulation.unitStats(p).max_damage]
	return str(int(p.damage))

func icon_for(p):
	if p.get("kind","")=="bee_nest":
		return preload("res://art/hive/nest.png")
	if p.get("kind","")=="pickaxe":
		return preload("res://art/mining/stone-pickaxe.png")
	if p.get("kind","")=="enchanting_table":
		return preload("res://art/mc/enchanting-table.png")
	if p.get("kind","test")=="minecart":
		return preload("res://art/mc/minecart.png")
	if p.get("kind","")=="brewing_stand":
		return preload("res://art/brewing/brewing-stand.png")
	if p.get("kind","test")=="trident":
		return preload("res://art/mc/trident.png")
	if p.get("kind","test")=="bow":
		return preload("res://art/mc/bow.png")
	if p.get("kind","test")=="iron_sword":
		return preload("res://art/mc/IRON_SWORD.png")
	return AXE_ICON if p.get("kind","test")=="diamond_axe" else preload("res://art/mc/armor_stand.png")

func presets(index=-1,via_setup=false,template=0):
	screen = "presets"
	from_teams = via_setup
	back = setup if from_teams else home
	background("小球预设")
	panel(Rect2(0,100,1280,570),Color(0,0,0,0.64))
	var list = put(ItemList.new(),Rect2(130,128,396,444))
	list.fixed_icon_size = Vector2i(44,44)
	list.add_theme_constant_override("v_separation",10)
	for p in db.presets:
		list.add_item(p.name,icon_for(p))
	if index<0 and not db.presets.is_empty():
		index = 0
	var is_new = index>=db.presets.size() or index<0
	var model = [Library.TEST,Library.AXE,Library.SWORD,Library.BOW,Library.TRIDENT,Library.CART,Library.BREWER,Library.TABLE,Library.PICK,Library.HIVE][int(template)].duplicate() if is_new else db.presets[index]
	if is_new and int(template)==0:
		model.cd = Simulation.rules.test.timeout_seconds
	var hive = model.get("kind","")=="bee_nest"
	var pick = model.get("kind","")=="pickaxe"
	var table = model.get("kind","")=="enchanting_table"
	var brewer = model.get("kind","")=="brewing_stand"
	var cart = model.get("kind","test")=="minecart"
	var trident = model.get("kind","test")=="trident"
	var bow = model.get("kind","test")=="bow"
	var initial = model.get("enchants",{}).duplicate()
	var allowed = Simulation.rules[model.get("kind","test")].enchants
	for key in initial.keys():
		if not allowed.has(key):
			initial.erase(key)
		else:
			initial[key] = mini(initial[key],allowed[key].max)
	var axe = model.get("kind","test")=="diamond_axe"
	var sword = model.get("kind","test")=="iron_sword"
	if not is_new:
		list.select(index)
		list.ensure_current_is_visible.call_deferred()
	list.item_selected.connect(func(i): presets(i,from_teams))
	button(Rect2(130,590,190,50),"新建预设",func(): presets(db.presets.size(),from_teams))
	var del = button(Rect2(336,590,190,50),"删除预设",func():
		confirm("删除预设「%s」？" % model.name,func():
			var remaining = db.presets.duplicate()
			remaining.remove_at(index)
			if not Tuning.savePresets(configPath,remaining,Simulation.rules):
				text(Rect2(604,643,530,26),"配置文件写入失败",16,GOLD)
				return
			for group in db.teams:
				group.erase(model.id)
			db.presets.remove_at(index)
			presets(-1,from_teams)
			persist()
		)
	)
	del.disabled = is_new
	picture(Rect2(610,137,78,78),icon_for(model))
	if is_new:
		var kind = put(OptionButton.new(),Rect2(714,143,244,50))
		kind.add_item("盔甲架")
		kind.add_item("钻石斧")
		kind.add_item("铁剑")
		kind.add_item("弓")
		kind.add_item("三叉戟")
		kind.add_item("矿车")
		kind.add_item("酿造台")
		kind.add_item("附魔台")
		kind.add_item("矿镐")
		kind.add_item("蜂巢")
		kind.select(int(template))
		kind.item_selected.connect(func(i): presets(db.presets.size(),from_teams,i))
	else:
		text(Rect2(714,140,244,52),"蜂巢" if hive else "矿镐" if pick else "附魔台" if table else "酿造台" if brewer else "矿车" if cart else "三叉戟" if trident else "弓" if bow else ("铁剑" if sword else ("钻石斧" if axe else "盔甲架")),26,Color.WHITE,0)
	var roleId = model.get("kind","test")
	var stats = Simulation.unitStats(model)
	if hive:
		text(Rect2(714,195,490,40),"受击时蜂群反击    每 3 份蜂蜜触发一次行动",18,GOLD,0)
	elif pick:
		text(Rect2(714,195,490,40),"单体攻击    石镐挖掘 %.2f 秒    锻造 %.2f 秒" % [stats.mineSeconds,stats.forgeSeconds],18,GOLD,0)
	elif table:
		text(Rect2(714,195,490,40),"投书间隔 %.2f 秒    友方强化    敌方逆附魔或诅咒" % stats.bookSeconds,18,GOLD,0)
	elif brewer:
		text(Rect2(714,195,490,40),"每轮 3 瓶    用药间隔 %.2f 秒    索敌 %d" % [stats.gapSeconds,stats.tracking],18,GOLD,0)
	elif cart:
		text(Rect2(714,195,490,40),"穿透撞击    伤害 = %s    速度上限 %d" % [damage_label(model),stats.speedLimit],18,GOLD,0)
	elif trident:
		text(Rect2(714,195,490,40),"蓄力 %.2f 秒    冲刺速度 %d–%d    受伤提前冲刺" % [stats.charge_seconds,stats.min_speed,stats.max_speed],18,GOLD,0)
	elif bow:
		var cfg = stats
		text(Rect2(714,195,480,40),"拉弓 %.2f 秒    命中后间隔和蓄力缩短 %.1f%%" % [cfg.draw_seconds,cfg.hit_reduction*100],18,GOLD,0)
	elif axe or sword:
		var effect = "每 %d 次攻击附魔" % stats.attacks_per_enchant if sword else "%.2f 秒蓄力 ×%.2f" % [stats.charge_seconds,stats.critical_multiplier]
		text(Rect2(714,195,490,40),"射程 %d    索敌 %d    " % [stats.range,stats.tracking]+effect,18,GOLD,0)
	var fields = []
	var firstBasic = page.get_child_count()
	for i in 5:
		var y = 246+i*68
		text(Rect2(610,y,205,48),["预设名称","生命值","蜇刺伤害" if hive else "书本伤害" if table else "酿造时间（秒）" if brewer else "移速增加（%）" if cart else "伤害","出蜂间隔（秒）" if hive else "酿造间隔（秒）" if brewer else "撞击条件" if cart else "蓄力间隔（秒）" if trident else "攻击间隔（秒）" if pick or axe or sword or bow or trident else "技能 CD（秒）","初始速度（码/秒）" if cart else "速度（像素/秒）"][i],21,SOFT,0)
		var spec = [["name"],["hp",1,9999,1],["damage",0,9999,1],["cd",0.01,999,0.01],["speed",0,9999 if cart else 800,1]][i]
		var r = Rect2(826,y,306,49)
		if brewer and i==2:
			fields.append(spin(r,model.get("brewSeconds",3.0),0.01,999,0.01))
			continue
		if cart and i==2:
			fields.append(spin(r,model.get("speedGain",Simulation.rules.minecart.speedGain)*100,0,9999,0.1))
			continue
		if cart and i==3:
			text(r,"穿过敌人时触发",20,GOLD,0)
			fields.append(null)
			continue
		if trident and i==2:
			text(r,damage_label(model)+"  随冲刺速度变化",20,GOLD,0)
			fields.append(null)
			continue
		fields.append(field(r,model.name) if i==0 else spin(r,model[spec[0]],spec[1],spec[2],spec[3]))
	button(Rect2(610,591,206,48),"初始附魔",func(): enchant_picker(roleId,initial)).disabled = allowed.is_empty()
	var selectedEffects = model.get("initialEffects",[]).duplicate()
	var openEffects = button(Rect2(826,591,304,48),"初始状态  ·  %d" % selectedEffects.size(),func(): pass)
	openEffects.pressed.connect(func(): statusPicker(selectedEffects,openEffects))
	var basic = page.get_children().slice(firstBasic)
	var extra = {}
	var advanced = put(Control.new(),Rect2(584,240,620,345))
	advanced.visible = false
	var specs = Tuning.fields(roleId)
	for i in specs.size():
		var spec = specs[i]
		var pos = Vector2(12+(i%2)*306,8+floori(i/2.0)*66)
		var factor = spec[5] if spec.size()>5 else 1
		text(Rect2(pos,Vector2(166,46)),spec[1],16,SOFT,0,advanced)
		var input = spin(Rect2(pos+Vector2(164,0),Vector2(126,46)),stats[spec[0]]*factor,spec[2],spec[3],spec[4])
		input.reparent(advanced,false)
		extra[spec[0]] = [input,factor]
	var switcher = button(Rect2(977,143,170,48),"核心参数",func(): pass,null,19)
	switcher.pressed.connect(func():
		advanced.visible = not advanced.visible
		switcher.text = "基础属性" if advanced.visible else "核心参数"
		for node in basic:
			node.visible = not advanced.visible
	)
	var note = text(Rect2(604,643,530,26),"",16,GOLD)
	button(Rect2(314,702,318,56),"保存预设",func():
		var title = fields[0].text.strip_edges()
		if title.is_empty():
			note.text = "请输入预设名称"
			return
		for i in db.presets.size():
			if i!=index and db.presets[i].name==title:
				note.text = "预设名称已存在"
				return
		for i in range(1,5):
			if fields[i]!=null:
				fields[i].apply()
		var overrides = {}
		for key in extra:
			var control = extra[key][0]
			control.apply()
			var value = control.value/extra[key][1]
			if not is_equal_approx(value,Simulation.rules[roleId][key]):
				overrides[key] = value
		var merged = Simulation.rules[roleId].duplicate()
		merged.merge(overrides,true)
		var error = Tuning.validate(roleId,merged,fields[4].value,fields[3].value if fields[3]!=null else 0.0)
		if not error.is_empty():
			note.text = error
			return
		var candidate = model.duplicate()
		if is_new:
			candidate.id = str(Time.get_ticks_usec())+"-"+str(randi())
		candidate.kind = roleId
		candidate.stats = overrides
		candidate.name = title
		candidate.hp = int(fields[1].value)
		if brewer:
			candidate.brewSeconds = fields[2].value
		elif cart:
			candidate.speedGain = fields[2].value/100.0
		elif not trident:
			candidate.damage = int(fields[2].value)
		if not cart:
			candidate.cd = fields[3].value
		candidate.speed = fields[4].value
		candidate.enchants = initial
		candidate.initialEffects = selectedEffects
		var pending = db.presets.duplicate()
		if is_new:
			pending.append(candidate)
		else:
			pending[index] = candidate
		if not Tuning.savePresets(configPath,pending,Simulation.rules):
			note.text = "配置文件写入失败"
			return
		db.presets = pending
		if from_teams and is_new:
			db.teams[team][candidate.id] = 1
		presets(db.presets.find(candidate),from_teams)
		text(Rect2(604,643,530,26),"预设已保存",16,GOLD)
		persist()
	)
	button(Rect2(648,702,318,56),"返回队伍" if from_teams else "返回首页",back)

func statusPicker(selected,opener):
	var overlay = put(ColorRect.new(),Rect2(0,0,1280,800))
	overlay.name = "Picker"
	overlay.color = Color(0,0,0,0.75)
	panel(Rect2(199,81,882,638),Color("49335e"),overlay)
	panel(Rect2(202,84,876,632),Color("141124"),overlay)
	text(Rect2(236,94,810,60),"初始状态",27,GOLD,1,overlay)
	var choices = {}
	for i in StatusView.NAMES.size():
		var id = StatusView.NAMES.keys()[i]
		var cfg = Simulation.rules.effects[id]
		var pos = Vector2(232+(i%3)*276,164+floori(i/3.0)*85)
		var tile = put(Button.new(),Rect2(pos,Vector2(264,75)),overlay)
		tile.toggle_mode = true
		tile.button_pressed = id in selected
		tile.pressed.connect(Sfx.click)
		var icon = picture(Rect2(14,16,42,42),StatusView.ICONS[id],tile)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var rank = "" if id in ["blindness","invisibility","fire_resistance","burning"] else " "+StatusView.roman(clampi(int(cfg.level),1,256))
		tile.tooltip_text = StatusView.details(id,cfg)
		text(Rect2(68,6,178,35),StatusView.NAMES[id]+rank,19,Color.WHITE,0,tile)
		text(Rect2(69,38,112,27),String.num(cfg.seconds,2)+" 秒",16,Color("e3e1f8"),0,tile)
		var marker = text(Rect2(182,38,70,27),"已启用",15,GOLD,0,tile)
		marker.visible = tile.button_pressed
		tile.toggled.connect(func(on): marker.visible=on)
		choices[id] = tile
	button(Rect2(232,621,243,56),"全部清除",func():
		for tile in choices.values():
			tile.button_pressed=false
	,overlay)
	button(Rect2(523,621,246,56),"取消",overlay.queue_free,overlay)
	button(Rect2(790,621,258,56),"应用",func():
		selected.clear()
		for id in choices:
			if choices[id].button_pressed:
				selected.append(id)
		opener.text = "初始状态  ·  %d" % selected.size()
		overlay.queue_free()
	,overlay)

func enchant_picker(kind,initial):
	var overlay = put(ColorRect.new(),Rect2(0,0,1280,800))
	overlay.name = "Picker"
	overlay.color = Color(0,0,0,0.76)
	var values = {}
	var specs = Simulation.rules[kind].enchants
	var wide = specs.size()>7
	var col = 0
	panel(Rect2(145,91,990,622) if wide else Rect2(350,91,580,622),Color("21172b"),overlay)
	text(Rect2(370,109,540,52),"初始附魔",26,GOLD,1,overlay)
	var y = 175
	for key in specs:
		if wide and y>540:
			col = 1
			y = 175
		var dx = (-230+475*col) if wide else 0
		text(Rect2(408+dx,y,190,48),preload("res://game/arena.gd").ENCHANT_NAMES[key],21,Color.WHITE,0,overlay)
		var amount = text(Rect2(682+dx,y,96,48),str(int(initial.get(key,0))),22,Color.WHITE,1,overlay)
		values[key] = amount
		for d in [-1,1]:
			button(Rect2((610 if d<0 else 790)+dx,y,64,46),"−" if d<0 else "+",func():
				amount.text = str(clampi(int(amount.text)+d,0,int(specs[key].max)))
			,overlay)
		y += 61
	button(Rect2(390,631,240,52),"应用",func():
		initial.clear()
		for key in values:
			if int(values[key].text)>0:
				initial[key] = int(values[key].text)
		overlay.queue_free()
	,overlay)
	button(Rect2(650,631,240,52),"取消",overlay.queue_free,overlay)

func setup():
	screen = "teams"
	back = maps
	background("队伍配置")
	var map = db.maps[chosen]
	panel(Rect2(0,92,1280,578),Color(0,0,0,0.66))
	text(Rect2(64,111,470,52),map.name,26)
	var preview = put(Board.new(),Rect2(48,182,496,296))
	preview.data = map
	text(Rect2(48,489,496,44),Terrain.description(map),16,SOFT)
	button(Rect2(106,568,384,55),"小球预设",func(): presets(-1,true))
	team = clampi(team,0,db.teams.size()-1)
	for i in db.teams.size():
		var btn = button(Rect2(575+i*112,122,102,52),COLORS[i]+"队",func():
			team = i
			setup()
		)
		highlight(btn,i==team)
		panel(Rect2(579+i*112,171,94,5),Simulation.COLORS[i])
	var add = button(Rect2(1140,122,66,52),"+",func():
		db.teams.append({})
		team = db.teams.size()-1
		setup()
		persist()
	)
	add.tooltip_text = "添加队伍"
	add.disabled = db.teams.size()>=5
	text(Rect2(584,197,376,40),"预设",20,SOFT,0)
	text(Rect2(994,197,184,40),"数量",20,SOFT)
	var scroll = put(ScrollContainer.new(),Rect2(575,242,646,282))
	var list = VBoxContainer.new()
	scroll.add_child(list)
	counts.clear()
	for p in db.presets:
		if db.teams[team].get(p.id,0)<=0:
			continue
		var row = Control.new()
		row.custom_minimum_size = Vector2(620,68)
		list.add_child(row)
		panel(Rect2(0,0,620,68),Color("222222aa"),row)
		picture(Rect2(13,8,52,52),icon_for(p),row)
		text(Rect2(80,0,318,38),p.name,21,Color.WHITE,0,row)
		text(Rect2(80,34,318,29),"HP %d    附魔间隔 %.2fs" % [p.hp,p.cd] if p.get("kind","")=="enchanting_table" else "HP %d    酿造 %.2fs    CD %.2fs" % [p.hp,p.get("brewSeconds",3),p.cd] if p.get("kind","")=="brewing_stand" else "HP %d    加速 %s%%    初速 %d" % [p.hp,str(snappedf(p.get("speedGain",Simulation.rules.minecart.speedGain)*100,0.1)),p.speed] if p.get("kind","")=="minecart" else "HP %d    伤害 %s    CD %.1fs" % [p.hp,damage_label(p),p.cd],16,SOFT,0,row)
		var qty = text(Rect2(475,8,70,52),str(int(db.teams[team].get(p.id,0))),23,Color.WHITE,1,row)
		counts.append(qty)
		for delta in [-1,1]:
			button(Rect2(422 if delta==-1 else 550,9,50,50),"−" if delta==-1 else "+",func():
				var value = clampi(int(qty.text)+delta,0,40)
				qty.text = str(value)
				db.teams[team][p.id] = value
				if value==0:
					db.teams[team].erase(p.id)
					setup()
				else:
					update_counts()
				persist()
			,row,26)
	if db.presets.is_empty():
		button(Rect2(665,335,438,57),"暂无预设，前往小球预设",func(): presets(-1,true))
	else:
		button(Rect2(570,557,190,50),"添加角色",picker)
	var del = button(Rect2(1010,557,194,50),"移除当前队伍",func():
		db.teams.remove_at(team)
		setup()
		persist()
	)
	del.disabled = db.teams.size()==1
	message = text(Rect2(568,608,642,52),"",19,GOLD,0)
	update_counts()
	button(Rect2(300,704,330,54),"开始对战",fight)
	button(Rect2(650,704,330,54),"返回地图",maps)

func picker():
	var overlay = put(ColorRect.new(),Rect2(0,0,1280,800))
	overlay.name = "Picker"
	overlay.color = Color(0,0,0,0.78)
	panel(Rect2(290,84,700,632),Color("212121"),overlay)
	text(Rect2(318,104,644,46),"添加角色 · "+COLORS[team]+"队",25,Simulation.COLORS[team],1,overlay)
	var query = field(Rect2(324,166,632,50),"","搜索角色或预设名称",overlay)
	var list = put(ItemList.new(),Rect2(324,232,632,378),overlay)
	list.fixed_icon_size = Vector2i(48,48)
	list.add_theme_constant_override("v_separation",10)
	var accept = func():
		var selected = list.get_selected_items()
		if selected.is_empty():
			return
		var id = list.get_item_metadata(selected[0])
		db.teams[team][id] = mini(40,int(db.teams[team].get(id,0))+1)
		setup()
		persist()
	var btn = button(Rect2(324,632,306,52),"添加",accept,overlay)
	button(Rect2(650,632,306,52),"取消",overlay.queue_free,overlay)
	var filter = func(q):
		list.clear()
		var term = q.strip_edges().to_lower()
		for p in db.presets:
			var kind = p.get("kind","test")
			var role = {"test":"盔甲架","diamond_axe":"钻石斧","iron_sword":"铁剑","bow":"弓","trident":"三叉戟","minecart":"矿车","brewing_stand":"酿造台","enchanting_table":"附魔台","pickaxe":"矿镐","bee_nest":"蜂巢"}[kind]
			if term!="" and not (role+kind+p.name).to_lower().contains(term):
				continue
			var display = role if p.name==role else p.name+" · "+role
			var i = list.add_item("%s    HP %d    附魔 %.2fs" % [display,p.hp,p.cd] if kind=="enchanting_table" else "%s    HP %d    酿造 %.2fs" % [display,p.hp,p.get("brewSeconds",3)] if kind=="brewing_stand" else "%s    HP %d    伤害 %s" % [display,p.hp,damage_label(p)],icon_for(p))
			list.set_item_metadata(i,p.id)
		btn.disabled = list.item_count==0
		if not btn.disabled:
			list.select(0)
	query.text_changed.connect(filter)
	query.text_submitted.connect(func(_s): accept.call())
	list.item_activated.connect(func(_i): accept.call())
	filter.call("")
	query.grab_focus()

func update_counts():
	var total := 0
	for n in counts:
		total += int(n.text)
	message.text = "本队 %d 个     全场 %d / 40" % [total,db.lineup().size()]

func fight():
	var lineup = db.lineup()
	if lineup.is_empty() or lineup.size()>40:
		message.text = "全场需要 1 至 40 个小球"
		return
	arena = Arena.instantiate()
	if not arena.sim.configure(db.maps[chosen],lineup):
		arena.free()
		message.text = "出生空间不足，请减少数量或扩大地图"
		return
	screen = "battle"
	back = battle_menu
	clear()
	arena.recording.fps = movie_fps
	# Render at the export size. Only the preview is scaled to the menu canvas.
	var preview := SubViewportContainer.new()
	var surface := SubViewport.new()
	surface.size = movieSize
	surface.disable_3d = true
	surface.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	preview.add_child(surface)
	page.add_child(preview)
	var scaleFactor := minf(1280.0/movieSize.x,800.0/movieSize.y)
	preview.scale = Vector2.ONE*scaleFactor
	preview.position = (Vector2(1280,800)-Vector2(movieSize)*scaleFactor)*0.5
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	arena.setFrameSize(movieSize)
	surface.add_child(arena)
	arena.battle_over.connect(finish_battle)

func finish_battle(winner: int):
	screen = "ending"
	back = Callable()
	var wait_time = maxf(0.25,Sfx.END.get_length()+0.22-(Time.get_ticks_msec()-arena.end_time)/1000.0)
	await get_tree().create_timer(wait_time).timeout
	battle_menu(true,winner)

func battle_menu(ended:=false,winner:=-1):
	screen = "result" if ended else "paused"
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	var shade = put(ColorRect.new(),Rect2(0,0,1280,800))
	shade.color = Color(0.025,0.015,0.05,0.63)
	var title := "游戏暂停"
	if ended:
		title = "平局" if winner<0 else COLORS[winner]+"队获胜"
	text(Rect2(290,178,700,78),title,42,Simulation.COLORS[winner] if winner>=0 else Color.WHITE,1,shade)
	button(Rect2(369,306,542,62),"重新开始",fight,shade,25)
	button(Rect2(369,384,542,62),"返回队伍编辑",setup,shade,25)
	button(Rect2(369,462,542,62),"退出",home,shade,25)
	if ended:
		back = Callable()
		var rec = arena.recording
		rec.stop()
		var info = text(Rect2(90,612,1100,47),rec.reason,17,GOLD,1,shade)
		var export_button = button(Rect2(369,540,542,62),"保存录像  ·  %s  ·  %d × %d" % [movie_format.to_upper(),movieSize.x,movieSize.y],func(): choose_movie(shade,info),shade,23)
		export_button.disabled = rec.frames==0 or rec.reason!=""
	else:
		arena.recording.pause(true)
		back = func():
			arena.recording.pause(false)
			shade.queue_free()
			arena.process_mode = Node.PROCESS_MODE_INHERIT
			screen = "battle"
			back = battle_menu



func choose_movie(shade,info):
	var dialog := FileDialog.new()
	dialog.title = "保存对战录像"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.filters = PackedStringArray(["*."+movie_format+" ; "+movie_format.to_upper()+" 视频"])
	DirAccess.make_dir_recursive_absolute(movie_folder)
	dialog.current_dir = movie_folder
	dialog.current_file = "对战-"+Time.get_datetime_string_from_system().replace(":","-")+"."+movie_format
	shade.add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path):
		dialog.queue_free()
		if path.get_extension().to_lower()!=movie_format:
			info.text = "请选择 ."+movie_format+" 文件名"
			return
		save_movie(path,shade,info)
	)
	dialog.popup_centered(Vector2i(920,600))

func save_movie(path,shade,info):
	var rec = arena.recording
	if rec.worker.is_started():
		return
	for child in shade.get_children():
		if child is Button:
			child.disabled = true
	info.text = "正在编码录像…"
	var result = rec.worker.start(rec.encode.bind(path))
	if result==OK:
		while rec.worker.is_alive():
			await get_tree().process_frame
		result = rec.worker.wait_to_finish()
	for child in shade.get_children():
		if child is Button:
			child.disabled = false
	info.text = "已保存到 "+path if result==0 else "导出失败，请检查保存位置和可用空间"
