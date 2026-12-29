extends Node

# Only the game's viewport and Master bus are sampled. Nothing is read from
# the desktop or microphone. MJPEG lets the user decide whether to encode.
var fps := 30
const SIZE := Vector2i(1280,800)
var frames := 0
var clock := 0.0
var reason := ""
var prefix := ""
var video: FileAccess
var audio: FileAccess
var capture: AudioEffectCapture
var worker := Thread.new()
var sample_rate := 0
var next_check := 0
var last_time := 0
var paused := false
static var encoder := ""

static func locate() -> String:
	var local := ProjectSettings.globalize_path("res://tools/ffmpeg.exe")
	for path in [OS.get_environment("FFMPEG_EXE"),local,OS.get_executable_path().get_base_dir().path_join("ffmpeg.exe")]:
		if FileAccess.file_exists(path):
			return path
	var name := "ffmpeg.exe" if OS.get_name()=="Windows" else "ffmpeg"
	for folder in OS.get_environment("PATH").split(";" if OS.get_name()=="Windows" else ":",false):
		var path := folder.path_join(name)
		if FileAccess.file_exists(path):
			return path
	var root := OS.get_environment("LOCALAPPDATA").path_join("Programs/Python")
	if DirAccess.dir_exists_absolute(root):
		for python in DirAccess.get_directories_at(root):
			var bin := root.path_join(python).path_join("Lib/site-packages/imageio_ffmpeg/binaries")
			if DirAccess.dir_exists_absolute(bin):
				for file in DirAccess.get_files_at(bin):
					if file.begins_with("ffmpeg-") and file.ends_with(".exe"):
						return bin.path_join(file)
	return ""

func _ready():
	if DisplayServer.get_name()=="headless":
		reason = "无图形画面"
		return
	if encoder.is_empty():
		encoder = locate()
	if encoder.is_empty():
		reason = "未找到 FFmpeg，请将 ffmpeg.exe 放入 tools 后重启游戏"
		return
	start()
	RenderingServer.frame_post_draw.connect(record_frame)

func start():
	stop()
	discard()
	if encoder.is_empty() or DisplayServer.get_name()=="headless":
		return
	reason = ""
	next_check = 0
	clock = 0
	frames = 0
	last_time = 0
	prefix = ProjectSettings.globalize_path("user://match_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	video = FileAccess.open(prefix+".mjpg",FileAccess.WRITE)
	audio = FileAccess.open(prefix+".pcm",FileAccess.WRITE)
	if not video or not audio:
		reason = "无法写入录像缓存"
		stop()
		return
	sample_rate = int(AudioServer.get_mix_rate())
	capture = AudioEffectCapture.new()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0,capture)

func drain():
	if capture and capture.get_frames_available()>0:
		audio.store_buffer(capture.get_buffer(capture.get_frames_available()).to_byte_array())

func pause(value: bool):
	paused = value
	last_time = 0
	if capture:
		capture.clear_buffer()

func record_frame():
	if not video or paused or not is_inside_tree():
		return
	var now := Time.get_ticks_usec()
	if last_time!=0:
		clock += (now-last_time)/1000000.0
	last_time = now
	drain()
	var due := 1+floori(clock*fps)-frames
	if due<=0:
		return
	if frames>=next_check:
		next_check = frames+fps
		if DirAccess.open("user://").get_space_left()<512*1024*1024:
			reason = "磁盘剩余空间不足，录像已停止"
			stop()
			discard()
			return
	var image := get_viewport().get_texture().get_image()
	if image==null:
		return
	var w := image.get_width()
	var h := image.get_height()
	if image.get_size()!=SIZE:
		var dims := Vector2i(SIZE*minf(float(w)/SIZE.x,float(h)/SIZE.y))
		image = image.get_region(Rect2i((image.get_size()-dims)/2,dims))
		image.resize(SIZE.x,SIZE.y,Image.INTERPOLATE_BILINEAR)
	var data := image.save_jpg_to_buffer(0.89)
	for i in due:
		video.store_buffer(data)
		frames += 1
	if video.get_error()!=OK or audio.get_error()!=OK:
		reason = "录像缓存写入失败"
		stop()

func stop():
	if capture:
		drain()
		for i in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0,i)==capture:
				AudioServer.remove_bus_effect(0,i)
				break
		capture = null
	video = null
	audio = null

func encode(path: String) -> int:
	var args := ["-hide_banner","-loglevel","error","-nostdin","-f","mjpeg","-framerate",str(fps),"-i",prefix+".mjpg"]
	var pcm := FileAccess.open(prefix+".pcm",FileAccess.READ)
	if not pcm or not FileAccess.file_exists(prefix+".mjpg"):
		return ERR_FILE_NOT_FOUND
	if pcm.get_length()>0:
		args.append_array(["-f","f32le","-ar",str(sample_rate),"-ac","2","-i",prefix+".pcm","-af","apad","-shortest","-c:a","aac","-ar","48000","-b:a","160k"])
	var temp := path+".%d.tmp." % Time.get_ticks_usec()+path.get_extension()
	args.append_array(["-c:v","libx264","-threads","4","-preset","veryfast","-crf","18","-pix_fmt","yuv420p"])
	if path.get_extension().to_lower()!="mkv":
		args.append_array(["-movflags","+faststart"])
	args.append(temp)
	var log := []
	var result := OS.execute(encoder,args,log,true)
	if result==0:
		result = DirAccess.rename_absolute(temp,path)
	if result!=0:
		push_warning(str(log))
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
	return result

func discard():
	if prefix.is_empty():
		return
	for ext in [".mjpg",".pcm"]:
		if FileAccess.file_exists(prefix+ext):
			DirAccess.remove_absolute(prefix+ext)

func _exit_tree():
	if RenderingServer.frame_post_draw.is_connected(record_frame):
		RenderingServer.frame_post_draw.disconnect(record_frame)
	stop()
	if worker.is_started():
		worker.wait_to_finish()
	discard()
