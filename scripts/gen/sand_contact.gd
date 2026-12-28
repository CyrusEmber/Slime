extends RefCounted
## Static terms of the island sand shader. Stamp only the support of each term.
const Cache := preload("res://scripts/gen/world_cache.gd")
const REVISION := 1
const DENSITY := 64.0
const WALL := Vector2(-10.7, -2.32)
var hit := false
var rect: Rect2
var image: Image


func prepare(patches: PackedVector4Array, stones: PackedVector3Array, folder: String) -> void:
	var bounds := Rect2(WALL.x - 0.3, -0.47, WALL.y - WALL.x + 0.6, 1.84)
	for p in patches:
		var radius := Vector2(p.z, p.w) * 1.35
		bounds = bounds.merge(Rect2(Vector2(p.x, p.y) - radius, radius * 2.0))
	for s in stones:
		var radius := Vector2.ONE * s.z * 1.6
		bounds = bounds.merge(Rect2(Vector2(s.x, s.y) - radius, radius * 2.0))
	# One neutral texel around the support, including the clamped outside region.
	var origin := (bounds.position * DENSITY).floor() - Vector2.ONE
	var size := Vector2i((bounds.end * DENSITY).ceil() + Vector2.ONE - origin)
	rect = Rect2(origin / DENSITY, Vector2(size) / DENSITY)
	var cache := Cache.new(folder, "island-sand", [REVISION, DENSITY, WALL, patches, stones])
	var bytes := cache.read(size.x * size.y * 2)
	hit = not bytes.is_empty()
	if hit:
		image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RH, bytes)
		return
	var values := PackedFloat32Array()
	values.resize(size.x * size.y)
	values.fill(1.0)
	for p in patches:
		_stamp(values, size.x, Vector2(p.x, p.y), Vector2(p.z, p.w), 0.55, 1.35, 0.34)
	for s in stones:
		_stamp(values, size.x, Vector2(s.x, s.y), Vector2.ONE * s.z, 0.55, 1.6, 0.42)
	for x in range(floori((WALL.x - 0.3) * DENSITY - origin.x), ceili((WALL.y + 0.3) * DENSITY - origin.x)):
		var px := (origin.x + x + 0.5) / DENSITY
		var z := 0.45 + 0.3 * sin(0.9 * px)
		var along := smoothstep(WALL.x - 0.3, WALL.x, px) * (1.0 - smoothstep(WALL.y, WALL.y + 0.3, px))
		for y in range(floori((z - 0.62) * DENSITY - origin.y), ceili((z + 0.62) * DENSITY - origin.y)):
			var distance := absf((origin.y + y + 0.5) / DENSITY - z)
			values[y * size.x + x] *= 1.0 - 0.40 * along * (1.0 - smoothstep(0.18, 0.62, distance))
	image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, values.to_byte_array())
	image.convert(Image.FORMAT_RH)
	if not folder.is_empty():
		cache.store(image.get_data())


func _stamp(values: PackedFloat32Array, width: int, center: Vector2, radius: Vector2,
		inner: float, outer: float, amount: float) -> void:
	var start := Vector2i(((center - radius * outer - rect.position) * DENSITY).floor())
	var end := Vector2i(((center + radius * outer - rect.position) * DENSITY).ceil())
	var scale := Vector2.ONE / (radius * DENSITY)
	var offset := (rect.position - center) * DENSITY + Vector2.ONE * 0.5
	for y in range(start.y, end.y):
		var dy := (y + offset.y) * scale.y
		for x in range(start.x, end.x):
			var dx := (x + offset.x) * scale.x
			var d := sqrt(dx * dx + dy * dy)
			values[y * width + x] *= 1.0 - amount * (1.0 - smoothstep(inner, outer, d))


func bind_to(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sand_contact_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	material.set_shader_parameter("sand_contact", ImageTexture.create_from_image(image))
