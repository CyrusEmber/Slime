extends RefCounted

## A small top-down cover map for the generated structures. Height is in world metres.
## Cells outside the deck and roofs are open. A PCG edit can remove the last building.
const RESOLUTION := 512
const OPEN := -1000.0
var bounds := Rect2()
var texture: ImageTexture
var _map: Image
var _pieces: Array[AABB] = []


func add_cover(box: AABB) -> void:
	var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	bounds = bounds.merge(rect) if not _pieces.is_empty() else rect
	_pieces.append(box)


func build() -> void:
	if _pieces.is_empty():
		return
	bounds = bounds.grow(0.04)
	_map = Image.create_empty(RESOLUTION, RESOLUTION, false, Image.FORMAT_RF)
	_map.fill(Color(OPEN, 0, 0))
	_pieces.sort_custom(func(a, b): return a.end.y < b.end.y)
	for box in _pieces:
		var first := _cell(box.position)
		var last := _cell(box.end)
		_map.fill_rect(Rect2i(first, last - first + Vector2i.ONE), Color(box.end.y, 0, 0))
	texture = ImageTexture.create_from_image(_map)


func _cell(point: Vector3) -> Vector2i:
	var uv := (Vector2(point.x, point.z) - bounds.position) / bounds.size
	return Vector2i((uv * RESOLUTION).floor())


func height(point: Vector3) -> float:
	if not _map or not bounds.has_point(Vector2(point.x, point.z)):
		return OPEN
	var cell := _cell(point)
	return _map.get_pixel(cell.x, cell.y).r


func exposed(point: Vector3) -> bool:
	return point.y + 0.012 >= height(point)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("weather_shelter", texture)
	material.set_shader_parameter("weather_bounds",
			Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
