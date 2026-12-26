extends RefCounted

## Shared lookup for midrib and secondary veins.
const SIZE := 256

static var _map: ImageTexture


# UV2 runs across the blade (u) and from base to tip (v).
static func _ridge(x: float, y: float) -> Vector2:
	var r := absf(x)
	var center := exp(-pow(r / lerpf(0.025, 0.006, y), 2.0)) * (1.0 - smoothstep(0.76, 0.99, y))
	var lateral := 0.0
	for i in 4:
		var root := 0.105 + 0.169 * i + (0.034 if x < 0.0 else 0.0)
		var u := r / (0.435 - 0.032 * i)
		var delta := y - root - u * (0.137 + 0.083 * u)
		var falloff := (1.0 - smoothstep(0.42, 1.0, u)) * smoothstep(0.0, 0.06, u)
		lateral += exp(-pow(delta / 0.009, 2.0)) * falloff
	return Vector2(center + 0.52 * lateral, center + 0.34 * lateral)


static func _bake() -> ImageTexture:
	var field := PackedVector2Array()
	for y in SIZE:
		for x in SIZE:
			field.append(_ridge((x + 0.5) / SIZE - 0.5, (y + 0.5) / SIZE))
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var dx := field[i + int(x < SIZE - 1)].y - field[i - int(x > 0)].y
			var dy := field[i + SIZE * int(y < SIZE - 1)].y - field[i - SIZE * int(y > 0)].y
			image.set_pixel(x, y, Color(0.5 - dx, 0.5 - dy, field[i].x, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func texture() -> ImageTexture:
	if not _map:
		_map = _bake()
	return _map
