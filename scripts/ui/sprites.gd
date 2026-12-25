class_name Sprites
extends RefCounted
## Turns the SVG drawings in assets/ into textures at the exact size they are
## shown at, painted in a side's colour. A drawing marks the parts that take
## the side's colour with pure magenta (light and dark variants below), and
## faces right.
##
## The drawings are read as text, so their .import files say "keep".

const UNIT_DIR := "res://assets/units/"
const SHIP_DIR := "res://assets/ships/"
const ICON_DIR := "res://assets/icons/"
const TERRAIN_DIR := "res://assets/terrain/"
const SIDE_MAIN := "#ff00ff"
const SIDE_LIGHT := "#ff80ff"
const SIDE_DARK := "#800080"
## Textures kept before the cache is emptied; resizing the window adds sizes.
const CACHE_LIMIT := 400

static var _sources: Dictionary = {}
static var _cache: Dictionary = {}


## A unit type's figure, or null if nobody has drawn one.
static func unit(type_id: String, height: int, colour: Color, facing_left := false) -> Texture2D:
	return _texture(UNIT_DIR + type_id + ".svg", height, colour, facing_left)


## A ship seen from above, to be turned any way on the sector map.
static func ship(hull: String, height: int, colour: Color) -> Texture2D:
	return _texture(SHIP_DIR + hull + ".svg", height, colour, false)


static func terrain(prop: String, height: int) -> Texture2D:
	return _texture(TERRAIN_DIR + prop + ".svg", height, Color.WHITE, false)


## A symbol for the interface, all in one colour.
static func icon(symbol: String, height: int, colour := Color.WHITE) -> Texture2D:
	return _texture(ICON_DIR + symbol + ".svg", height, colour, false)


static func _texture(path: String, height: int, colour: Color, flipped: bool) -> Texture2D:
	var source := _source(path)
	if source == "":
		return null
	height = maxi(height, 4)
	var key := "%s|%d|%s|%s" % [path, height, colour.to_html(), flipped]
	if _cache.has(key):
		return _cache[key]
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	var svg := source.replace(SIDE_MAIN, "#" + colour.to_html(false)) \
		.replace(SIDE_LIGHT, "#" + colour.lightened(0.35).to_html(false)) \
		.replace(SIDE_DARK, "#" + colour.darkened(0.45).to_html(false))
	var img := Image.new()
	if img.load_svg_from_string(svg, height / _drawn_height(source)) != OK:
		return null
	if flipped:
		img.flip_x()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


static func _source(path: String) -> String:
	if not _sources.has(path):
		_sources[path] = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	return _sources[path]


static func _drawn_height(source: String) -> float:
	return source.get_slice(" height=\"", 1).to_float()
