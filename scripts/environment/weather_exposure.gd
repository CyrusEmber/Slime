extends RefCounted

## A small top-down cover map for the generated structures. Height is in world metres.
## Cells outside the deck and roofs are open. A PCG edit can remove the last building.
const RESOLUTION := 512
const OPEN := -1000.0
# Keep the island's original 512² at the top left. Store the extra roof
# heights in 16 m tiles, with an index immediately below the island.
const TILE := 256
const PER_M := 16
const INDEX := 64
const DATA_Y := RESOLUTION + INDEX
const ISLAND := Rect2(-96, -96, 160, 144)
var bounds := Rect2()
var texture: ImageTexture
var _map: Image
var _pieces: Array[AABB] = []
var _remote: Array[AABB] = []
var _pages := {}
var _cols := 0


func add_cover(box: AABB, extended := false) -> void:
	var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	# F7 also allows traditional buildings to move out onto the mainland.
	# Do not stretch the original island texture over a distant settlement.
	if extended and not ISLAND.encloses(rect):
		add_remote_cover(box)
		return
	bounds = bounds.merge(rect) if not _pieces.is_empty() else rect
	_pieces.append(box)


func add_remote_cover(box: AABB) -> void:
	_remote.append(box)
	var first := _page(box.position)
	var last := _page(box.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not _pages.has(key):
				_pages[key] = _pages.size()


static func _page(point: Vector3) -> Vector2i:
	return Vector2i((Vector2(point.x, point.z) * PER_M / TILE).floor())


func _tile_offset(page: Vector2i) -> Vector2i:
	var slot: int = _pages[page]
	return Vector2i(slot % _cols, slot / _cols) * TILE + Vector2i(0, DATA_Y)


func build() -> void:
	if _pieces.is_empty() and _remote.is_empty():
		return
	if not _pieces.is_empty():
		bounds = bounds.grow(0.04)
	var size := Vector2i(RESOLUTION, RESOLUTION)
	if not _pages.is_empty():
		_cols = maxi(2, ceili(sqrt(_pages.size())))
		size = Vector2i(_cols * TILE, DATA_Y + ceili(float(_pages.size()) / _cols) * TILE)
	_map = Image.create_empty(size.x, size.y, false, Image.FORMAT_RF)
	_map.fill(Color(OPEN, 0, 0))
	_pieces.sort_custom(func(a, b): return a.end.y < b.end.y)
	for box in _pieces:
		var first := _cell(box.position)
		var last := _cell(box.end)
		_map.fill_rect(Rect2i(first, last - first + Vector2i.ONE), Color(box.end.y, 0, 0))
	for page: Vector2i in _pages:
		_map.set_pixel(page.x + INDEX / 2, RESOLUTION + page.y + INDEX / 2, Color(_pages[page], 0, 0))
	_remote.sort_custom(func(a, b): return a.end.y < b.end.y)
	for box in _remote:
		var first := Vector2i((Vector2(box.position.x, box.position.z) * PER_M).floor())
		var last := Vector2i((Vector2(box.end.x, box.end.z) * PER_M).floor())
		var area := Rect2i(first, last - first + Vector2i.ONE)
		for page: Vector2i in _pages:
			var tile := Rect2i(page * TILE, Vector2i.ONE * TILE)
			if tile.intersects(area):
				var cut := tile.intersection(area)
				cut.position += _tile_offset(page) - tile.position
				_map.fill_rect(cut, Color(box.end.y, 0, 0))
	texture = ImageTexture.create_from_image(_map)


func _cell(point: Vector3) -> Vector2i:
	var uv := (Vector2(point.x, point.z) - bounds.position) / bounds.size
	return Vector2i((uv * RESOLUTION).floor())


func height(point: Vector3) -> float:
	if not _map:
		return OPEN
	var ceiling := OPEN
	var at := Vector2(point.x, point.z)
	if bounds.has_point(at):
		var cell := _cell(point)
		ceiling = _map.get_pixelv(cell).r
	var page := _page(point)
	if _pages.has(page):
		var cell := Vector2i((at * PER_M).floor()) - page * TILE
		ceiling = maxf(ceiling, _map.get_pixelv(_tile_offset(page) + cell).r)
	return ceiling


func exposed(point: Vector3) -> bool:
	return point.y + 0.012 >= height(point)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("weather_shelter", texture)
	material.set_shader_parameter("weather_bounds",
			Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
