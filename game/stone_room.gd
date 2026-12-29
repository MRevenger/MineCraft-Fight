extends RefCounted

const STONE := preload("res://art/mc/STONE.png")
const BRICKS := preload("res://art/mc/STONE_BRICKS.png")
const MOSS := preload("res://art/mc/MOSSY_STONE_BRICKS.png")
const CRACKS := preload("res://art/mc/CRACKED_STONE_BRICKS.png")
const CARVED := preload("res://art/mc/CHISELED_STONE_BRICKS.png")

# Sample the 16 x 16 texel centers on the top face of a 256 px inventory render.
static func top_face(texture: Texture2D) -> Image:
	var source := texture.get_image()
	var tile := Image.create(16, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 16:
			var u := roundi(127.5 + (x-y) * 7.05)
			var v := roundi(1.5 + (x+y+1) * 3.525)
			tile.set_pixel(15-y, x, source.get_pixel(u, v))
	return tile

static func build(field: Rect2) -> Texture2D:
	var stone := top_face(STONE)
	var walls := [top_face(BRICKS), top_face(MOSS), top_face(CRACKS)]
	var carved := top_face(CARVED)
	var room := Image.create(320, 200, false, Image.FORMAT_RGB8)
	var area := Rect2i(field.position / 4, field.size / 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 382
	for j in 13:
		for i in 20:
			var at := Vector2i(i*16,j*16)
			var tile := walls[rng.rand_weighted(PackedFloat32Array([7,2,1]))] as Image
			if j == 12:
				at.y = area.end.y
			if (i == 0 or i == 19) and (j == 0 or j == 12):
				tile = carved
			room.blit_rect(tile, Rect2i(0,0,16,16), at)
	for y in room.get_height():
		for x in room.get_width():
			var point := Vector2i(x,y)
			var c := room.get_pixel(x,y)
			if area.has_point(point):
				var edge := mini(mini(x-area.position.x,area.end.x-x-1),mini(y-area.position.y,area.end.y-y-1))
				c = stone.get_pixel(x%16,y%16) * Color(0.43,0.47,0.52)
				c *= 1.0 - 0.50 * pow(maxf(0.0, 1.0-edge/12.0), 2)
			elif y >= 16 and y < area.position.y and x >= 16 and x < area.end.x:
				c *= 0.53
			elif y == area.end.y or x == 15 or x == 304:
				c *= 0.78
			room.set_pixel(x,y,c)
	return ImageTexture.create_from_image(room)

