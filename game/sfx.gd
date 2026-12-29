extends RefCounted

const CLICK = preload("res://art/fx/click.ogg")
const START = preload("res://art/fx/levelup.ogg")
const END = preload("res://art/fx/anvil_use.ogg")
const PLACE = preload("res://art/fx/stone1.ogg")
const REMOVE = preload("res://art/fx/stone2.ogg")
const AXE_HITS = [preload("res://art/fx/crit1.ogg"),preload("res://art/fx/crit2.ogg"),preload("res://art/fx/crit3.ogg")]
const SHIELD_BREAK = preload("res://art/fx/break.ogg")
const POOF = preload("res://art/fx/pop.ogg")
const HITS = [preload("res://art/fx/hit1.ogg"),preload("res://art/fx/hit2.ogg"),preload("res://art/fx/hit3.ogg")]

static func play(parent: Node, stream: AudioStream, db: float, pitch:=1.0):
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = db
	player.pitch_scale = pitch
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player

static func click():
	play(Engine.get_main_loop().root,CLICK,-13)

