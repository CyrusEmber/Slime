extends RefCounted

## One terrain mask per survival island. Its lifetime is independent of the
## charred blades. Overlapping brush strokes form a continuous patch on slopes.
const SECONDS := 8.0
const PIXELS_PER_METRE := 16.0
const LEVELS := 64

var _origin: Vector2
var _image: Image
var _texture: ImageTexture
var _brushes := {}
var _until := {}
var _next_update := 0.0


func _init(ground: ShaderMaterial, plants: Dictionary) -> void:
	var bounds := Rect2()
	for point: Vector3 in plants:
		bounds = bounds.expand(Vector2(point.x, point.z))
	bounds = bounds.grow(1.0)
	_origin = bounds.position
	var size := Vector2i((bounds.size * PIXELS_PER_METRE).ceil())
	_image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_image)
	var metres := Vector2(size) / PIXELS_PER_METRE
	ground.set_shader_parameter("scorch_rect", Vector4(_origin.x, _origin.y, metres.x, metres.y))
	ground.set_shader_parameter("scorch_map", _texture)


func draw(burning: Dictionary, clock: float, changed: bool) -> void:
	if changed:
		for plant in burning:
			if clock - plant.started >= plant.delay(0):
				_until[plant] = INF
		for plant in _until:
			if _until[plant] == INF and not burning.has(plant):
				_until[plant] = clock + SECONDS
	elif clock < _next_update:
		return
	_next_update = INF
	_image.fill(Color.BLACK)
	for plant in _until.keys():
		var remaining: float = _until[plant] - clock
		if remaining <= 0.0:
			_until.erase(plant)
			continue
		if remaining < INF:
			_next_update = clock + 0.1
		var zone: RefCounted = plant.zones[0]
		var at := Vector2(zone.start.x, zone.start.z)
		var pixel := Vector2i(((at - _origin) * PIXELS_PER_METRE).floor())
		var radius := maxi(3, roundi(zone.radius * 1.85 * PIXELS_PER_METRE))
		var level := roundi(LEVELS * smoothstep(0.0, SECONDS * 0.8, remaining))
		var brush := _brush(radius, level)
		_image.blend_rect(brush, Rect2i(Vector2i.ZERO, brush.get_size()), pixel - Vector2i.ONE * radius)
	_texture.update(_image)


func _brush(radius: int, level: int) -> Image:
	var key := Vector2i(radius, level)
	if not _brushes.has(key):
		var side := 2 * radius + 1
		var brush := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		for y in side:
			for x in side:
				var d := Vector2(x - radius, y - radius).length() / radius
				var alpha := 1.0 - smoothstep(0.38, 1.0, d)
				brush.set_pixel(x, y, Color(1, 0, 0, alpha * level / LEVELS))
		_brushes[key] = brush
	return _brushes[key]
