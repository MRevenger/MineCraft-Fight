extends "res://game/ui.gd"

signal leave
signal saved(data)
const Terrain = preload("res://game/terrain.gd")
const MODES := [["平面填充","圆形填充","圆形边框","矩形边框","单个放置"],["单个删除","框选删除"],["单个选择","区域选择","多个选择"]]
var board
var title
var layers := []
var modes := []
var tools := []
var blocks
var icons
var search
var block_label
var status
var actions := []
var settings
var original: Dictionary
var geometry
var dims := []
var caption := []
var themes
var dirty := false

var environments
var env_note
var palette := []
var inspector
var content
var face
var format_buttons := []
var pixels
var ink
var text_list
var zoom_label
var env_label
var undo
var redo
var grid_button
var current
var recents := []
var tray := []
var sample
const ACCENT := Color("64ecd0")
const SUB := Color("9baec2")

func surface(bg: Color,border: Color):
	var box = box_style(bg,border,1)
	box.set_corner_radius_all(5)
	box.border_width_bottom = 3
	box.content_margin_left = 5
	box.content_margin_right = 5
	return box

func style_editor():
	for kind in ["Button","OptionButton","LineEdit","ItemList","TextEdit"]:
		for state in ["normal","panel","hover","pressed","disabled","focus"]:
			var box = surface(Color("243444"),Color("384e60"))
			if kind in ["LineEdit","ItemList","TextEdit"]:
				box = surface(Color("0e1824"),Color("2b3e52"))
			if state=="hover" or state=="pressed":
				box = surface(Color("155250"),Color("45bbad"))
			if state=="disabled":
				box = surface(Color("192736"),Color("223546"))
			if state=="focus":
				box = box_style(Color.TRANSPARENT,ACCENT,1)
				box.set_corner_radius_all(5)
			theme.set_stylebox(state,kind,box)
		theme.set_color("font_hover_color",kind,ACCENT)
		theme.set_constant("shadow_offset_y",kind,1)
		theme.set_constant("shadow_offset_x",kind,0)
	theme.default_font_size = 18
	theme.set_stylebox("selected","ItemList",surface(Color("205451"),ACCENT))
	theme.set_stylebox("selected_focus","ItemList",surface(Color("205451"),ACCENT))

func open(data,is_new):
	setup_theme()
	style_editor()
	clear()
	original = data.duplicate(true)
	panel(Rect2(0,0,1280,800),Color("0b131e"))
	panel(Rect2(0,0,1280,79),Color("182637"))
	panel(Rect2(0,78,1280,2),Color("314559"))
	picture(Rect2(23,20,38,38),TEST)
	title = field(Rect2(76,17,328,46),"新地图" if is_new else data.name,"地图名称")
	title.text_changed.connect(func(_s): dirty=true)
	button(Rect2(420,17,146,46),"地图设置",open_settings,null,18)
	button(Rect2(587,17,140,46),"复位视角",reset_view,null,18)
	undo = button(Rect2(740,17,96,46),"撤销",func(): board.history(true),null,18)
	redo = button(Rect2(846,17,96,46),"重做",func(): board.history(false),null,18)
	var save = button(Rect2(965,17,153,46),"保存地图",save_map,null,19)
	save.add_theme_stylebox_override("normal",surface(Color("107867"),Color("2abfa4")))
	button(Rect2(1130,17,128,46),"取消",cancel,null,18)
	panel(Rect2(20,96,902,585),Color("314558"))
	panel(Rect2(21,97,900,46),Color("172535"))
	env_label = text(Rect2(39,99,555,40),"",16,ACCENT,0)
	grid_button = button(Rect2(606,102,80,36),"网格",func():
		board.show_grid = not board.show_grid
		board.queue_redraw()
		refresh()
	,null,16)
	button(Rect2(718,102,44,36),"−",func(): scale_view(1/1.15),null,20)
	zoom_label = text(Rect2(765,101,88,36),"100%",16)
	button(Rect2(856,102,44,36),"+",func(): scale_view(1.15),null,20)
	var canvas = panel(Rect2(21,143,900,537),Color("0c141f"))
	canvas.clip_contents = true
	board = put(Board.new(),Rect2(0,0,900,537),canvas)
	board.editable = true
	board.data = data.duplicate(true)
	board.mouse_exited.connect(func():
		board.hover = Board.NONE
		board.queue_redraw()
	)
	board.changed.connect(refresh)
	board.text_clicked.connect(edit_text)
	panel(Rect2(940,96,318,685),Color("172535"))
	for i in 3:
		layers.append(button(Rect2(952+i*100,105,94,39),["障碍层","地面层","文字层"][i],func():
			board.layer = ["walls","floor","texts"][i]
			board.reset_tool()
			if i==2:
				edit_text(-1,Board.NONE)
		,null,17))
	for i in 3:
		modes.append(button(Rect2(952+i*100,155,94,43),["放置","删除","选择"][i],func(): set_mode(i),null,18))
	for i in 5:
		var slot := Rect2(952+(i%2)*150,208+floori(i/2.0)*46,144,41)
		if i==Board.SINGLE:
			slot = Rect2(952,300,294,40)
		tools.append(button(slot,"",func():
			board.shape = i
			board.reset_tool()
		,null,17))
	search = field(Rect2(952,349,294,42),"","搜索方块名称 / ID")
	search.text_changed.connect(filter)
	icons = put(ItemList.new(),Rect2(952,401,294,305))
	icons.fixed_icon_size = Vector2i(40,40)
	icons.max_columns = 5
	icons.fixed_column_width = 46
	icons.add_theme_constant_override("h_separation",6)
	icons.add_theme_constant_override("v_separation",8)
	icons.item_selected.connect(func(i): select_block(icons.get_item_metadata(i)))
	current = picture(Rect2(957,722,40,40),Board.tile(board.block))
	block_label = text(Rect2(1009,718,230,46),"",18,ACCENT,0)
	palette = modes+tools+[icons,search,current,block_label]
	panel(Rect2(20,692,902,89),Color("172535"))
	text(Rect2(36,700,76,38),"快捷栏",16,SUB,0)
	recents = ["stone_bricks","grass_block","oak_log","moss_block","sand","amethyst_block","sea_lantern","obsidian"]
	for i in recents.size():
		var n = button(Rect2(112+i*48,698,43,43),"",func(): select_block(recents[i]))
		n.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.expand_icon = true
		tray.append(n)
	status = text(Rect2(510,698,385,43),"",16,SUB,0)
	text(Rect2(36,744,866,30),"右拖平移     左键放置     R 旋转方块     滚轮缩放     两次单击确定范围     Ctrl + Z 撤销     Esc 取消",15,SUB,0)
	actions.append(button(Rect2(634,696,139,40),"替换选中",func(): board.apply(board.selected.keys(),false),null,17))
	actions.append(button(Rect2(781,696,139,40),"删除选中",func(): board.apply(board.selected.keys(),true),null,17))
	make_inspector()
	filter("")
	set_mode(0)
	reset_view()
	if is_new:
		open_settings()

func reset_view():
	board.reset_camera()
	var bounds = Terrain.bounds(board.data)
	board.zoom = maxf(1,minf(34/(bounds.size.x+2),20/(bounds.size.y+2)))
	board.pan = board.size/2-board.transform_grid()*bounds.get_center()
	board.queue_redraw()
	refresh()

func scale_view(ratio):
	board.zoom = clampf(board.zoom*ratio,0.35,8)
	board.queue_redraw()
	refresh()

func select_block(id):
	board.block = id
	if not recents.has(id):
		recents.push_front(id)
		recents.pop_back()
	if board.layer=="texts":
		board.layer = "walls"
		set_mode(0)
	board.queue_redraw()
	refresh()

func make_inspector():
	inspector = put(Control.new(),Rect2(952,155,294,615))
	text(Rect2(0,0,294,30),"单击地图添加文字 · 拖动文字移位",16,SUB,0,inspector)
	content = put(TextEdit.new(),Rect2(0,38,294,100),inspector)
	content.placeholder_text = "输入文字，支持换行"
	content.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	face = put(OptionButton.new(),Rect2(0,150,176,42),inspector)
	for family in ["微软雅黑","宋体","楷体","Consolas"]:
		face.add_item(family)
	pixels = spin(Rect2(185,150,109,42),32,8,144)
	pixels.reparent(inspector,false)
	pixels.suffix = "px"
	for i in 3:
		var b = button(Rect2(i*62,204,61,41),["粗体","斜体","下划线"][i],update_sample,inspector,16)
		b.toggle_mode = true
		format_buttons.append(b)
	ink = put(ColorPickerButton.new(),Rect2(187,204,107,41),inspector)
	ink.color = Color("ffed9a")
	ink.edit_alpha = false
	sample = text(Rect2(0,254,294,56),"文字预览",24,Color.WHITE,1,inspector)
	button(Rect2(0,320,142,44),"应用修改",apply_text,inspector,17)
	button(Rect2(152,320,142,44),"删除文字",remove_text,inspector,17)
	text(Rect2(0,378,294,32),"文字对象",17,ACCENT,0,inspector)
	text_list = put(ItemList.new(),Rect2(0,415,294,196),inspector)
	text_list.item_selected.connect(func(i): edit_text(i,Board.NONE))
	content.text_changed.connect(update_sample)
	face.item_selected.connect(func(_i): update_sample())
	ink.color_changed.connect(func(_c): update_sample())
	pixels.value_changed.connect(func(_v): update_sample())

func spec() -> Dictionary:
	var style := 0
	for i in 3:
		if format_buttons[i].button_pressed:
			style |= 1<<i
	return {"value":content.text.strip_edges(),"font":face.selected,"size":int(pixels.value),"style":style,"color":ink.color.to_html()}

func update_sample():
	var s := spec()
	sample.text = s.value.get_slice("\n",0) if s.value!="" else "文字预览"
	sample.add_theme_color_override("font_color",ink.color)
	sample.add_theme_font_override("font",Board.typeface(s.font,s.style))
	sample.add_theme_font_size_override("font_size",mini(34,s.size))
	for n in format_buttons:
		highlight(n,n.button_pressed)

func edit_text(index,cell):
	if index<0 and cell!=Board.NONE:
		board.checkpoint()
		var s = spec()
		if s.value=="":
			s.value = "新文字"
		s.x = cell.x
		s.y = cell.y
		index = board.data.texts.size()
		board.data.texts.append(s)
	board.active_text = index
	if index>=0:
		var item = board.data.texts[index]
		content.text = item.value
		face.select(int(item.font))
		ink.color = Color(item.color)
		pixels.value = item.size
		for j in 3:
			format_buttons[j].button_pressed = (int(item.style)&(1<<j))!=0
		if cell!=Board.NONE and not board.dragging:
			content.grab_focus()
			content.select_all()
	update_sample()
	refresh()
	board.queue_redraw()

func apply_text():
	if pixels.get_line_edit().has_focus():
		pixels.apply()
	if board.active_text<0:
		status.text = "请单击地图放置文字"
		return
	var s = spec()
	if s.value.is_empty():
		status.text = "请输入文字内容"
		return
	board.checkpoint()
	board.data.texts[board.active_text].merge(s,true)
	board.queue_redraw()
	refresh()

func remove_text():
	if board.active_text>=0:
		board.checkpoint()
		board.data.texts.remove_at(board.active_text)
		content.text = ""
		board.reset_tool()

func set_mode(i):
	board.mode = i
	board.shape = 0
	board.reset_tool()

func filter(q):
	icons.clear()
	for id in Board.NAMES:
		if not q.strip_edges().is_empty() and not (id+Board.NAMES[id]).contains(q.strip_edges().to_lower()):
			continue
		var i = icons.add_item("",Board.tile(id))
		icons.set_item_metadata(i,id)
		icons.set_item_tooltip(i,Board.NAMES[id]+"  /  "+id)
		if id==board.block:
			icons.select(i)

func refresh():
	var writing = board.layer=="texts"
	for node in palette:
		node.visible = not writing
	inspector.visible = writing
	if writing:
		text_list.clear()
		for item in board.data.texts:
			var index = text_list.add_item(item.value.get_slice("\n",0))
			text_list.set_item_custom_fg_color(index,Color(item.color))
		if board.active_text>=0:
			text_list.select(board.active_text)
	for i in 3:
		highlight(layers[i],board.layer==["walls","floor","texts"][i])
	for i in tray.size():
		tray[i].icon = Board.tile(recents[i])
		tray[i].tooltip_text = Board.NAMES[recents[i]]
		highlight(tray[i],board.block==recents[i])
	zoom_label.text = "%d%%" % roundi(board.zoom*100)
	highlight(grid_button,board.show_grid)
	undo.disabled = board.undo_stack.is_empty()
	redo.disabled = board.redo_stack.is_empty()
	env_label.text = Terrain.description(board.data)
	current.texture = Board.tile(board.block,board.turns)
	for i in 3:
		highlight(modes[i],i==board.mode)
	var shapes = MODES[board.mode]
	for i in tools.size():
		tools[i].visible = not writing and i<shapes.size()
		if tools[i].visible:
			tools[i].text = shapes[i]
			highlight(tools[i],i==board.shape)
	for a in actions:
		a.visible = not writing and board.mode==2
		a.disabled = board.selected.is_empty()
	block_label.text = Board.NAMES[board.block]+("   %d°" % (board.turns*90) if board.mode==0 else "")
	status.text = "已选 %d" % board.selected.size() if actions[0].visible else "障碍 %d     地面 %d     文字 %d" % [board.data.walls.size(),board.data.floor.size(),board.data.texts.size()]

func open_settings():
	if is_instance_valid(settings):
		return
	settings = put(ColorRect.new(),Rect2(0,0,1280,800))
	settings.color = Color(0,0,0,0.74)
	panel(Rect2(285,103,710,592),Color("324a5f"),settings)
	panel(Rect2(287,105,706,588),Color("162435"),settings)
	panel(Rect2(287,105,706,4),ACCENT,settings)
	panel(Rect2(353,181,574,2),Color("324a5f"),settings)
	text(Rect2(300,126,680,48),"地图设置",27,Color.WHITE,1,settings)
	geometry = put(OptionButton.new(),Rect2(565,205,342,52),settings)
	geometry.add_item("矩形")
	geometry.add_item("圆形")
	geometry.select(1 if board.data.circle else 0)
	text(Rect2(360,205,150,52),"地图形状",21,SOFT,0,settings)
	dims.clear()
	caption.clear()
	for i in 3:
		var y := 278+(i%2)*66
		caption.append(text(Rect2(360,y,200,50),["宽度  6 – 36","高度  6 – 21","半径  3 – 10"][i],20,SOFT,0,settings))
		var v = spin(Rect2(565,y,342,50),board.data[["width","height","radius"][i]],[6,6,3][i],[36,21,10][i])
		v.reparent(settings)
		dims.append(v)
	geometry.item_selected.connect(show_dims)
	show_dims(geometry.selected)
	text(Rect2(360,423,165,52),"背景",21,SOFT,0,settings)
	themes = put(OptionButton.new(),Rect2(565,423,342,52),settings)
	for name_ in Terrain.THEMES:
		themes.add_icon_item(Board.tile(Terrain.THEMES[name_][0]),name_)
	themes.select(Terrain.THEMES.keys().find(board.data.theme))
	text(Rect2(360,486,150,48),"环境规则",20,SOFT,0,settings)
	environments = put(OptionButton.new(),Rect2(565,486,342,48),settings)
	for env in Terrain.EFFECTS:
		environments.add_item(env)
	env_note = text(Rect2(310,537,660,36),"",17,ACCENT,1,settings)
	choose_env(Terrain.environment(board.data))
	themes.item_selected.connect(func(i): choose_env(Terrain.default_env(Terrain.THEMES.keys()[i])))
	environments.item_selected.connect(func(i): choose_env(Terrain.EFFECTS.keys()[i]))
	button(Rect2(353,581,274,54),"应用",apply_settings,settings)
	button(Rect2(653,581,274,54),"取消",settings.queue_free,settings)

func choose_env(env):
	environments.select(Terrain.EFFECTS.keys().find(env))
	env_note.text = Terrain.EFFECTS[env]

func show_dims(i):
	for j in 3:
		dims[j].visible = (j==2)==(i==1)
		caption[j].visible = dims[j].visible

func apply_settings():
	board.checkpoint()
	board.data.circle = geometry.selected==1
	for i in 3:
		dims[i].apply()
		board.data[["width","height","radius"][i]] = int(dims[i].value)
	board.data.theme = Terrain.THEMES.keys()[themes.selected]
	board.data.environment = Terrain.EFFECTS.keys()[environments.selected]
	board.reset_tool()
	reset_view()
	settings.queue_free()

func save_map():
	var s = title.text.strip_edges()
	if s.is_empty():
		status.text = "请输入地图名称"
		return
	if board.layer=="texts" and board.active_text>=0:
		if content.text.strip_edges().is_empty():
			status.text = "请输入文字或删除文字对象"
			return
		apply_text()
	board.data.name = s
	saved.emit(board.data)

func cancel():
	if page.has_node("Confirm"):
		page.get_node("Confirm").queue_free()
	elif is_instance_valid(settings):
		settings.queue_free()
	elif board.anchor!=Board.NONE or not board.selected.is_empty():
		board.reset_tool()
	elif dirty or original!=board.data:
		confirm("放弃未保存的修改？",leave.emit)
	else:
		leave.emit()

func _input(e):
	if not e is InputEventKey or not e.pressed or e.echo or is_instance_valid(settings) or page.has_node("Confirm"):
		return
	if e.keycode==KEY_R and not e.ctrl_pressed and not e.alt_pressed and board.mode==0 and board.layer!="texts":
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		board.turns = (board.turns+1)%4
		board.queue_redraw()
		refresh()
		get_viewport().set_input_as_handled()

func _unhandled_key_input(e):
	if not e.pressed or e.echo or is_instance_valid(settings) or page.has_node("Confirm"):
		return
	if e.keycode==KEY_DELETE and board.layer=="texts":
		remove_text()
	elif e.keycode==KEY_DELETE and board.mode==2:
		board.apply(board.selected.keys(),true)
	if e.ctrl_pressed and e.keycode==KEY_S:
		save_map()
	if e.ctrl_pressed and e.keycode in [KEY_Z,KEY_Y]:
		board.history(e.keycode==KEY_Z)


