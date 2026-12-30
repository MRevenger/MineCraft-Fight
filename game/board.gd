extends Control

signal changed
signal text_clicked(index: int, cell: Vector2i)
var show_grid := true
var active_text := -1
var moving := -1
var move_offset := Vector2i.ZERO
var label_bounds := []
const Rules = preload("res://game/block-rules.gd")
const NAMES = preload("res://game/block_names.gd").NAMES
const Terrain = preload("res://game/terrain.gd")
const Sfx = preload("res://game/sfx.gd")
const ICONS = {
	"lantern":preload("res://art/mc/lantern.png"),
	"soul_lantern":preload("res://art/mc/soul_lantern.png"),
	"copper_lantern":preload("res://art/mc/copper-lantern.png"),
	"exposed_copper_lantern":preload("res://art/mc/exposed-copper-lantern.png"),
	"oxidized_copper_lantern":preload("res://art/mc/oxidized-copper-lantern.png"),
	"weathered_copper_lantern":preload("res://art/mc/weathered-copper-lantern.png"),
	"torch":preload("res://art/mc/TORCH.png")
}
const ATLAS = preload("res://art/ui/blocks.png")
const GRID := Vector2i(36,21)
const CELLS := 756
const NONE := Vector2i(-1,-1)
static var cache := {}
var data := {}
var layer := "walls"
var block := "stone_bricks"
var mode := 0
var shape := 0
var turns := 0
const SINGLE := 4
var selected := {}
var undo_stack := []
var redo_stack := []
var zoom := 1.0
var pan := Vector2.ZERO
var anchor := NONE
var hover := NONE
var start := Vector2.ZERO
var dragging := false
var drawing := false
var editable := false

static func tile(id: String,rotationSteps: int=0) -> Texture2D:
	if rotationSteps:
		var key := id+"@"+str(rotationSteps)
		if not cache.has(key):
			var image := tile(id).get_image()
			for i in rotationSteps:
				image.rotate_90(CLOCKWISE)
			cache[key] = ImageTexture.create_from_image(image)
		return cache[key]
	if not cache.has(id):
		if ICONS.has(id):
			return ICONS[id]
		if id=="redstone_lamp":
			return preload("res://art/mc/lamp-on.png")
		if id=="piston":
			return preload("res://art/mc/piston-side.png")
		if id=="tnt":
			return preload("res://art/mc/tnt-side.png")
		var index := maxi(0,NAMES.keys().find(id))
		var tex := AtlasTexture.new()
		tex.atlas = ATLAS
		tex.region = Rect2(index%32*16,floori(index/32.0)*16,16,16)
		if id=="magma_block":
			tex.atlas = preload("res://art/mc/magma.png")
			tex.region = Rect2(0,0,16,16)
		cache[id] = tex
	return cache[id]

static func coords(key: String) -> Vector2i:
	return Vector2i(key.to_int()%36,floori(key.to_int()/36.0))

static func paint(target: CanvasItem, map: Dictionary, rect: Rect2,extended: Dictionary={}):
	var cell := rect.size / Vector2(GRID)
	var materials: Array = Terrain.THEMES[map.theme]
	var floorTurns: Dictionary = map.get("floorTurns",{})
	var wallTurns: Dictionary = map.get("wallsTurns",{})
	var fields: Dictionary = map.get("fields",{})
	var fieldTurns: Dictionary = map.get("fieldsTurns",{})
	var walls := {}
	var rim := {}
	for grid in Terrain.rim(map):
		rim[grid] = true
		walls[grid] = Terrain.RIMS[map.theme]
	# Keep shared edges identical at fractional zoom. Use one continuous
	# material per surface and shade only the exposed perimeter of walls.
	for y in GRID.y:
		for x in GRID.x:
			var grid := Vector2i(x,y)
			var key := str(y*36+x)
			var inside := Terrain.contains(map,Vector2(grid)+Vector2(0.5,0.5))
			var box := Rect2(rect.position+Vector2(grid)*cell,cell)
			var tone := (0.46 if map.theme=="洞穴" else 0.56) if inside else 0.22
			target.draw_texture_rect(tile(materials[0 if inside else 3]),box,false,Color(tone,tone,tone))
			if inside and map.floor.has(key):
				target.draw_texture_rect(tile(map.floor[key],floorTurns.get(key,0)),box,false,Color(0.59,0.59,0.59))
			if inside and fields.has(key) and fields[key] in Rules.FIELDS:
				var turnsHere := int(fieldTurns.get(key,0))
				target.draw_texture_rect(tile(fields[key],turnsHere),box,false,Color(0.8,0.8,0.8))
				var edges := []
				for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
					var other: Vector2i = grid+dir
					if not Rect2i(Vector2i.ZERO,GRID).has_point(other) or fields.get(str(other.y*36+other.x))!=fields[key]:
						edges.append(dir)
				Rules.fieldShadow(target,box,edges)
			if inside and map.walls.has(key):
				walls[grid] = map.walls[key]
	for grid in walls:
		var corner := rect.position+Vector2(grid)*cell
		for dir in [Vector2i.DOWN,Vector2i.RIGHT]:
			if walls.has(grid+dir):
				continue
			for i in 3:
				var band := cell*(Vector2(1.0,0.12) if dir==Vector2i.DOWN else Vector2(0.08,1.0))
				var edge := corner+cell-band+band*Vector2(dir)*(i+1)
				target.draw_rect(Rect2(edge,band),Color(0.02,0.025,0.06,0.34-i*0.105))
	for grid in walls:
		var p := rect.position+Vector2(grid)*cell
		if extended.has(grid):
			continue
		var tone := 1.12 if rim.has(grid) else 1.0
		target.draw_texture_rect(tile(walls[grid],0 if rim.has(grid) else wallTurns.get(str(grid.y*36+grid.x),0)),Rect2(p,cell),false,Color(tone,tone,tone))
		for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			if walls.has(grid+dir):
				continue
			var vertical: bool = dir.x==0
			var light: bool = dir.x+dir.y<0
			var band := cell*(Vector2(1,0.08) if vertical else Vector2(0.06,1))
			target.draw_rect(Rect2(p if light else p+cell-band,band),Color(1,1,1,0.28) if light else Color(0,0,0,0.48))

	paint_labels(target,map,rect)

const FONTS := ["Microsoft YaHei","SimSun","KaiTi","Consolas"]
static var fonts := {}
static func typeface(index: int, style: int) -> Font:
	var key := Vector2i(index,style)
	if not fonts.has(key):
		var font := SystemFont.new()
		font.font_names = PackedStringArray([FONTS[index],"Microsoft YaHei","Noto Sans CJK SC"])
		var variation := FontVariation.new()
		variation.base_font = font
		if style&1:
			variation.variation_embolden = 0.8
		if style&2:
			variation.variation_transform = Transform2D(Vector2.RIGHT,Vector2(-0.23,1),Vector2.ZERO)
		fonts[key] = variation
	return fonts[key]

static func paint_labels(target: CanvasItem,map: Dictionary,rect: Rect2):
	var cell := rect.size/Vector2(GRID)
	var editing: bool = target is Control and target.get("editable")==true
	if editing:
		target.label_bounds.clear()
	for item in map.get("texts",[]):
		var center := Vector2(item.x+0.5,item.y+0.5)
		if not Terrain.contains(map,center):
			if editing:
				target.label_bounds.append(Rect2())
			continue
		var face := typeface(item.font,item.style)
		var px := maxi(3,roundi(item.size*cell.y/32))
		var lines: PackedStringArray = item.value.split("\n")
		var h := face.get_height(px)
		var origin := rect.position+center*cell
		var w := 0.0
		for line in lines:
			w = maxf(w,face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)
		var bounds := Rect2(origin-Vector2(w,h*lines.size())/2,Vector2(w,h*lines.size()))
		if editing:
			if target.layer=="texts" and target.active_text==target.label_bounds.size():
				target.draw_rect(bounds.grow(4),Color("69f1db"),false,2)
			target.label_bounds.append(bounds.grow(5))
		var p := bounds.position+Vector2(0,face.get_ascent(px))
		for line in lines:
			target.draw_string_outline(face,p,line,HORIZONTAL_ALIGNMENT_CENTER,w,px,maxi(2,roundi(px/8.0)),Color("080d19de"))
			target.draw_string(face,p,line,HORIZONTAL_ALIGNMENT_CENTER,w,px,Color(item.color))
			if int(item.style)&4:
				target.draw_line(p+Vector2(0,2),p+Vector2(w,2),Color(item.color),maxf(1,px/16.0))
			p.y += h

func transform_grid() -> Transform2D:
	var s := zoom*minf((size.x-8)/36,(size.y-8)/21)
	var t := Transform2D(0,Vector2.ONE*s,0,size*0.5+pan)
	return t.translated_local(-Vector2(GRID)/2)

func reset_camera():
	pan = Vector2.ZERO
	zoom = 1
	queue_redraw()

func reset_tool():
	anchor = NONE
	moving = -1
	active_text = -1
	selected.clear()
	drawing = false
	queue_redraw()
	changed.emit()

func cells(a: Vector2i,b: Vector2i) -> Array:
	if mode==0 and shape==SINGLE:
		a = b
	var result := []
	var circle := mode==0 and shape in [1,2]
	var radius := Vector2(a).distance_to(Vector2(b))
	var lo := a.min(b)
	var hi := a.max(b)
	if circle:
		lo = (a-Vector2i.ONE*ceili(radius)).max(Vector2i.ZERO)
		hi = (a+Vector2i.ONE*ceili(radius)).min(GRID-Vector2i.ONE)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if not data.is_empty() and not Terrain.contains(data,Vector2(x+0.5,y+0.5)):
				continue
			var d := Vector2(x,y).distance_to(Vector2(a))
			if circle and (d>radius+0.5 or (shape==2 and d<radius-0.5)):
				continue
			if mode==0 and shape==3 and x!=lo.x and x!=hi.x and y!=lo.y and y!=hi.y:
				continue
			result.append(str(y*36+x))
	return result

func checkpoint():
	undo_stack.append(data.duplicate(true))
	if undo_stack.size()>60:
		undo_stack.pop_front()
	redo_stack.clear()

func history(back: bool):
	var src := undo_stack if back else redo_stack
	if src.is_empty():
		return
	var dst := redo_stack if back else undo_stack
	dst.append(data.duplicate(true))
	data = src.pop_back()
	reset_tool()

func apply(keys: Array, remove: bool):
	if keys.is_empty() or (layer=="fields" and not remove and block not in Rules.FIELDS):
		return
	Sfx.play(self,Sfx.REMOVE if remove else Sfx.PLACE,-13,0.85 if remove else 1.12)
	checkpoint()
	if not data.has(layer):
		data[layer] = {}
	var turnKey := layer+"Turns"
	var rotations: Dictionary = data.get(turnKey,{})
	for key in keys:
		if remove or turns==0:
			rotations.erase(key)
		else:
			rotations[key] = turns
		if remove:
			data[layer].erase(key)
		else:
			data[layer][key] = block
	if rotations.is_empty():
		data.erase(turnKey)
	else:
		data[turnKey] = rotations
	reset_tool()

func commit(a: Vector2i,b: Vector2i):
	var keys := cells(a,b)
	if mode==2:
		if shape!=2:
			selected.clear()
		for key in keys:
			if shape==2 and selected.has(key):
				selected.erase(key)
			elif data.get(layer,{}).has(key):
				selected[key] = true
		anchor = NONE
		changed.emit()
		queue_redraw()
	else:
		apply(keys,mode==1)

func cell_at(p: Vector2) -> Vector2i:
	var c := Vector2i((transform_grid().affine_inverse()*p).floor())
	return c if Rect2i(Vector2i.ZERO,GRID).has_point(c) else NONE

func _gui_input(e):
	if not editable:
		return
	if e is InputEventMouseMotion:
		if moving>=0 and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var cell := cell_at(e.position)-move_offset
			if Terrain.contains(data,Vector2(cell)+Vector2(0.5,0.5)) and start.distance_to(e.position)>4:
				if not dragging:
					checkpoint()
				dragging = true
				data.texts[moving].x = cell.x
				data.texts[moving].y = cell.y
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			pan += e.relative
		elif e.button_mask & MOUSE_BUTTON_MASK_LEFT and layer!="texts" and drawing and anchor==NONE and start.distance_to(e.position)>4:
			anchor = cell_at(start)
		hover = cell_at(e.position)
		queue_redraw()
	if not e is InputEventMouseButton:
		return
	var cell := cell_at(e.position)
	var single := (mode==0 and shape==SINGLE) or (mode==1 and shape==0) or (mode==2 and shape!=1)
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
		var world: Vector2 = transform_grid().affine_inverse()*e.position
		zoom = clampf(zoom*pow(1.15,1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1),0.35,8)
		pan += e.position-transform_grid()*world
	if e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			start = e.position
			dragging = false
			if layer=="texts":
				var local := transform_grid().affine_inverse()*start*transform_grid().x.length()
				for i in range(label_bounds.size()-1,-1,-1):
					if label_bounds[i].has_point(local):
						moving = i
						move_offset = cell-Vector2i(data.texts[i].x,data.texts[i].y)
						break
				return
			drawing = cell!=NONE and not single
			if drawing and e.shift_pressed:
				anchor = cell
		else:
			if layer=="texts":
				if moving>=0 or (not dragging and cell!=NONE and Terrain.contains(data,Vector2(cell)+Vector2(0.5,0.5))):
					text_clicked.emit(moving,cell)
				moving = -1
			elif cell!=NONE and not dragging:
				if single:
					commit(cell,cell)
				elif anchor==NONE:
					anchor = cell
				else:
					commit(anchor,cell)
			drawing = false
			dragging = false
	hover = cell
	changed.emit()
	queue_redraw()
	accept_event()

var lighting := preload("res://game/block-effects.gd").new()
var previewTime := 0.0
var overlay: Node2D

func _ready():
	if not editable:
		set_process(false)

func startPreview():
	if not overlay:
		overlay = Node2D.new()
		add_child(overlay)
		overlay.draw.connect(drawPreview)
	overlay.queue_redraw()

func drawPreview():
	var tr := transform_grid()
	lighting.lights(overlay,tr.origin,tr.x.length(),previewTime)

func _process(delta):
	if editable:
		previewTime += delta
		if not lighting.sources.is_empty():
			overlay.queue_redraw()

func _draw():
	if data.is_empty():
		return
	var t := transform_grid()
	var s := t.x.length()
	draw_set_transform_matrix(t.scaled_local(Vector2.ONE/s))
	var rect := Rect2(Vector2.ZERO,Vector2(GRID)*s)
	draw_rect(rect,Color("343a42"))
	paint(self,data,rect)
	if editable:
		lighting.collect(data)
		if overlay:
			overlay.queue_redraw()
	if not editable:
		return
	for x in (37 if show_grid else 0):
		draw_line(Vector2(x*s,0),Vector2(x*s,21*s),Color(0.1,0.15,0.19,0.22))
	for y in (22 if show_grid else 0):
		draw_line(Vector2(0,y*s),Vector2(36*s,y*s),Color(0.1,0.15,0.19,0.22))
	draw_rect(rect,Color("c6c6c6"),false,2)
	if layer=="texts":
		if hover!=NONE and moving<0:
			draw_rect(Rect2(Vector2(hover)*s,Vector2.ONE*s),Color("61ebcf"),false,2)
		return
	for key in selected:
		draw_rect(Rect2(Vector2(coords(key))*s,Vector2.ONE*s),Color(0.2,0.76,1,0.5))
	if hover!=NONE or anchor!=NONE:
		var end := hover if hover!=NONE else anchor
		for key in cells(anchor if anchor!=NONE else end,end):
			var r := Rect2(Vector2(coords(key))*s,Vector2.ONE*s)
			if mode==0:
				draw_texture_rect(tile(block,turns),r,false,Color(1,1,1,0.7))
				if layer=="fields":
					Rules.fieldShadow(self,r,[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN])
			draw_rect(r,[Color("c5ff94"),Color("ff6969"),Color("8adfff")][mode],false,1.8)



