"""Stage a browser-only copy of the desktop snapshot. Run from game root."""
from pathlib import Path
import re, zipfile
root = Path('distribution/toy/project')
with zipfile.ZipFile(root.parent/'release.zip') as archive:
    archive.extractall(root)

def between(s, first, last, body=''):
    start=s.index(first)
    return s[:start]+body+s[s.index(last,start):]

def game(name):
    return root/'game'/(name+'.gd')

def read(name):
    return game(name).read_text(encoding='utf8')

def write(name,s):
    game(name).write_text(s,encoding='utf8')

for name in ['ui','arena','board']:
    s=read(name).replace('SystemFont.new()', 'preload("res://art/toy-ui.ttf")')
    s=re.sub(r'^\s*font\.font_names = .*$', '', s, flags=re.M)
    write(name,s)
write('ui',read('ui').replace('		remove_child(page)','		page.hide()'))
s=read('arena')
s=s.replace('var recording = preload("res://game/recording.gd").new()','').replace('\tadd_child(recording)','')
s=between(s,'\t\t# Hold the initial pose','\t\tSfx.play(self,Sfx.START','''		intro_left -= _delta
		if intro_left>0.000001:
			return
		intro_left = 0
''')
# Sample playback is unavailable in some mobile WebViews.
s=s.replace('func _ready() -> void:', 'func _ready() -> void:\n\tfire_audio.playback_type = AudioServer.PLAYBACK_TYPE_STREAM\n\trollingAudio.playback_type = AudioServer.PLAYBACK_TYPE_STREAM')
write('arena',s)
write('sfx',read('sfx').replace('player.stream = stream','player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM\n\tplayer.stream = stream'))
game('recording').unlink()
game('recording').with_suffix('.gd.uid').unlink(missing_ok=True)
write('tuning',between(read('tuning'),'	var root := ProjectSettings.globalize_path','static func migrateFire','	return "user://config.json"\n\n'))
s=read('main')
s=between(s,'const FORMATS','var options :=')
s=between(s,'var movie_folder','var volume','var movieSize := Vector2i(1280,800)\n')
s=between(s,'func videos_path','func set_volume')
s=between(s,'	movie_folder =','	set_volume(volume)')
s=between(s,'	text(Rect2(652,126','	text(Rect2(652,266','''	text(Rect2(640,126,410,48),"游戏速度",22,GOLD)
	text(Rect2(640,180,410,48),"慢放  ·  0.25× 至 4×  ·  快进",20,SOFT)
''')
s=between(s,'	text(Rect2(214,337','	options_note = text','''	text(Rect2(200,364,880,44),"对战操作",24,GOLD)
	text(Rect2(200,425,880,44),"拖动移动镜头    滚轮缩放    Home 恢复全景",21,SOFT)
	text(Rect2(200,480,880,44),"对战时也可以用画面两侧的按钮控制速度和镜头",20,SOFT)
''')
s=between(s,'		var folder =','		options.set_value("game","keys"')
s=between(s,'		options.set_value("video"','		if options.save')
s=s.replace('func _ready():\n','''func fitScreen():
	var win := get_window()
	var portrait := win.size.y>win.size.x
	rotation = PI/2 if portrait else 0.0
	position = Vector2(800,0) if portrait else Vector2.ZERO

func _ready():
	fitScreen()
	get_window().size_changed.connect(fitScreen,CONNECT_DEFERRED)
''')
s=s.replace('"退出游戏",get_tree().quit','"快速对战",quickPlay')
s=s.replace('func persist():','''func quickPlay():
	if db.maps.is_empty() or db.lineup().is_empty() or db.lineup().size()>40:
		maps()
		return
	chosen = clampi(chosen,0,db.maps.size()-1)
	setup()
	fight()

func persist():''')
s=s.replace('	arena.recording.fps = movie_fps','')
s=s.replace('	arena.battle_over.connect(finish_battle)','''	arena.battle_over.connect(finish_battle)
	# Touch controls occupy the edge outside the main action.
	button(Rect2(10,10,102,60),"暂停",func():
		if screen=="battle": battle_menu()
	,null,22)
	for i in 2:
		button(Rect2(10,88+i*72,102,60),["慢放","快进"][i],func():
			arena.rate = clampi(arena.rate>>1 if i==0 else arena.rate*2,1,16)
			arena.rate_until = Time.get_ticks_msec()+1300
		,null,21)
		button(Rect2(1180,88+i*72,90,60),["＋","－"][i],func():
			arena.camera_zoom = clampf(arena.camera_zoom*(1.18 if i==0 else 1/1.18),arena.fit_zoom*0.45,arena.fit_zoom*4)
			arena.update_camera()
		,null,27)
	button(Rect2(1180,10,90,60),"全景",arena.fit_camera,null,21)''')
s=s[:s.index('		var rec = arena.recording')]+'''	else:
		back = func():
			shade.queue_free()
			arena.process_mode = Node.PROCESS_MODE_INHERIT
			screen = "battle"
			back = battle_menu
		button(Rect2(369,540,542,62),"继续游戏",back,shade,25)
'''
write('main',s)
p=root/'project.godot'
p.write_text(p.read_text(encoding='utf8').replace('window/stretch/mode="canvas_items"','window/stretch/mode="disabled"')+'''
[input_devices]
pointing/emulate_mouse_from_touch=true

[gui]
theme/custom_font="res://art/toy-ui.ttf"
''',encoding='utf8')
(root/'export_presets.cfg').write_text('''[preset.0]
name="Toy"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter="config.json"
exclude_filter=""
export_path="../site/toy/fight/index.html"
script_export_mode=2

[preset.0.options]
variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/export_icon=false
html/canvas_resize_policy=0
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=true
progressive_web_app/enabled=false
''',encoding='utf8')
s=read('board').replace('var pan := Vector2.ZERO','var pan := Vector2.ZERO\nvar touchPan := false')
s=s.replace('	if e is InputEventMouseMotion:','''	if touchPan and e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pan += e.relative
		queue_redraw()
		accept_event()
		return
	if touchPan and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		accept_event()
		return
	if e is InputEventMouseMotion:''')
write('board',s)
s=read('editor')
s=s.replace('["微软雅黑","宋体","楷体","Consolas"]','["思源黑体"]')
s=re.sub(r'	text\(Rect2\(36,744,866,30\).*', '''	text(Rect2(36,744,580,30),"单击两次确定范围    右拖平移    滚轮缩放    Ctrl + Z 撤销",15,SUB,0)
	var panToggle = button(Rect2(629,742,132,36),"拖动画布",func(): pass,null,16)
	panToggle.pressed.connect(func():
		board.touchPan = not board.touchPan
		board.reset_tool()
		panToggle.text = "返回编辑" if board.touchPan else "拖动画布"
	)
	button(Rect2(771,742,135,36),"旋转方块",func():
		board.turns = (board.turns+1)%4
		board.queue_redraw()
		refresh()
	,null,16)''',s)
write('editor',s)
