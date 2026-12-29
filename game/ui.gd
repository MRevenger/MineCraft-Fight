extends Control

const Board = preload("res://game/board.gd")
const Sfx = preload("res://game/sfx.gd")
const TEST = preload("res://art/mc/GRASS_BLOCK.png")
const DIRT = preload("res://art/ui/dirt.png")
const NORMAL = preload("res://art/ui/button.png")
const HOVER = preload("res://art/ui/button_highlighted.png")
const DISABLED = preload("res://art/ui/button_disabled.png")
const GOLD := Color("ffe270")
const SOFT := Color("cccccc")
const INK := Color("121212")
var page: Control

func bevel(state: String) -> StyleBoxTexture:
	var active := state in ["hover","pressed","hover_pressed"]
	var down := state in ["pressed","hover_pressed"]
	var source = DISABLED if state=="disabled" else (HOVER if active else NORMAL)
	var stone: Image = source.get_image()
	stone.convert(Image.FORMAT_RGBA8)
	stone.resize(400,44,Image.INTERPOLATE_NEAREST)
	var img := Image.create(400,48,false,Image.FORMAT_RGBA8)
	var y := 4 if down else 0
	var h := 44-y
	img.fill_rect(Rect2i(0,6,400,42),Color(0,0,0,0.61))
	img.fill_rect(Rect2i(0,y,400,h),Color("101010"))
	if active:
		img.fill_rect(Rect2i(2,y+2,396,h-4),Color("fffdea"))
	var inset := 4 if active else 2
	var face := Rect2i(inset,y+inset,400-2*inset,h-inset*2)
	img.blit_rect(stone,Rect2i(6,6,388,32),Vector2i(6,6+y))
	# Fixed-width bevels stay sharp on short and wide buttons.
	var light := Color("dadada") if active else Color("b6b6b6")
	var dark := Color("474747")
	if state=="disabled":
		light = Color("626262")
		dark = Color("292929")
	if down:
		light = Color("414141")
		dark = Color("aaa9a9")
	img.fill_rect(Rect2i(face.position,Vector2i(face.size.x,4)),light)
	img.fill_rect(Rect2i(face.position,Vector2i(4,face.size.y)),light)
	img.fill_rect(Rect2i(face.end.x-4,face.position.y,4,face.size.y),dark)
	img.fill_rect(Rect2i(face.position.x,face.end.y-5,face.size.x,5),dark)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	box.set_texture_margin_all(10)
	box.expand_margin_bottom = 4
	box.content_margin_top = 6 if down else 0
	box.content_margin_bottom = 0 if down else 2
	return box

func setup_theme():
	theme = Theme.new()
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	theme.default_font = font
	theme.default_font_size = 21
	for state in ["normal","hover","pressed","disabled","hover_pressed"]:
		var box = bevel(state)
		for type in ["Button","OptionButton"]:
			theme.set_stylebox(state,type,box)
	for type in ["Button","OptionButton"]:
		var focus = box_style(Color.TRANSPARENT,Color("ffffff98"),2)
		theme.set_stylebox("focus",type,focus)
	for type in ["Button","Label"]:
		theme.set_color("font_shadow_color",type,Color("000000b0"))
		theme.set_constant("shadow_offset_x",type,2)
		theme.set_constant("shadow_offset_y",type,2)
		theme.set_color("font_color",type,Color.WHITE)
	theme.set_color("font_hover_color","Button",GOLD)
	theme.set_color("font_disabled_color","Button",Color("959595"))
	for type in ["LineEdit","ItemList"]:
		for state in ["normal","focus","panel"]:
			theme.set_stylebox(state,type,box_style(Color("090909ed"),Color("eeeeee") if state=="focus" else Color("666666"),2))

func box_style(color,border=Color.BLACK,w=0):
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(w)
	style.content_margin_left = 9
	style.content_margin_right = 9
	return style

func put(node: Control,r: Rect2,parent=null):
	if node is OptionButton:
		node.pressed.connect(Sfx.click)
		node.item_selected.connect(func(_i): Sfx.click())
	elif node is ItemList:
		node.item_selected.connect(func(_i): Sfx.click())
	(parent if parent!=null else page).add_child(node)
	node.position = r.position
	node.size = r.size
	return node

func panel(r,color,parent=null):
	var n = put(ColorRect.new(),r,parent)
	n.color = color
	n.mouse_filter = MOUSE_FILTER_IGNORE
	return n

func picture(r,texture,parent=null):
	var n = TextureRect.new()
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.texture = texture
	n.mouse_filter = MOUSE_FILTER_IGNORE
	return put(n,r,parent)

func text(r,s,px=22,color=Color.WHITE,align=HORIZONTAL_ALIGNMENT_CENTER,parent=null):
	var n = Label.new()
	n.text = s
	n.clip_text = true
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.horizontal_alignment = align
	n.add_theme_font_size_override("font_size",px)
	n.add_theme_color_override("font_color",color)
	n.mouse_filter = MOUSE_FILTER_IGNORE
	return put(n,r,parent)

func button(r,s,action,parent=null,px=21):
	var n = Button.new()
	n.text = s
	n.clip_text = true
	n.add_theme_font_size_override("font_size",px)
	n.pressed.connect(Sfx.click)
	n.pressed.connect(action)
	return put(n,r,parent)

func field(r,s,hint="",parent=null):
	var n = LineEdit.new()
	n.placeholder_text = hint
	n.text = s
	n.max_length = 32
	n.clear_button_enabled = true
	return put(n,r,parent)

func spin(r,val,low,high,step=1):
	var n = SpinBox.new()
	n.min_value = low
	n.max_value = high
	n.step = step
	n.value = val
	n.update_on_text_changed = false
	n.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			Sfx.click()
	)
	return put(n,r)

func highlight(btn,on):
	btn.add_theme_stylebox_override("normal",theme.get_stylebox("hover" if on else "normal","Button"))
	btn.add_theme_color_override("font_color",GOLD if on else Color.WHITE)

func clear():
	if is_instance_valid(page):
		remove_child(page)
		page.queue_free()
	page = Control.new()
	add_child(page)
	page.size = Vector2(1280,800)

func background(title):
	clear()
	var dirt = picture(Rect2(0,0,1280,800),DIRT)
	dirt.stretch_mode = TextureRect.STRETCH_TILE
	dirt.scale = Vector2(5,5)
	dirt.size = Vector2(256,160)
	dirt.modulate = Color(0.38,0.38,0.38)
	text(Rect2(0,15,1280,48),title,28)

func confirm(question,action):
	var overlay = put(ColorRect.new(),Rect2(0,0,1280,800))
	overlay.name = "Confirm"
	overlay.color = Color(0,0,0,0.78)
	text(Rect2(160,292,960,82),question,26,Color.WHITE,1,overlay)
	var cancel = button(Rect2(650,415,240,52),"取消",overlay.queue_free,overlay)
	cancel.grab_focus()
	button(Rect2(390,415,240,52),"确定",func():
		overlay.queue_free()
		action.call()
	,overlay)




