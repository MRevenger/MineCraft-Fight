extends RefCounted

const FALLBACK := [
	preload("res://art/heart_empty.png"),
	preload("res://art/heart_half.png"),
	preload("res://art/heart_full.png"),
]
const HUD_PATH := "textures/gui/sprites/hud/heart"

# All fill states use the container silhouette. Tint this mask per team.
static func outline(container: Texture2D) -> Texture2D:
	var src := container.get_image()
	var mask := Image.create(11,11,false,Image.FORMAT_RGBA8)
	for y in 9:
		for x in 9:
			if src.get_pixel(floori((x+0.5)*src.get_width()/9),floori((y+0.5)*src.get_height()/9)).a>0.5:
				for offset in [Vector2i.ZERO,Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
					mask.set_pixelv(Vector2i(x+1,y+1)+offset,Color.WHITE)
	return ImageTexture.create_from_image(mask)

static func load_icons() -> Array:
	return FALLBACK
