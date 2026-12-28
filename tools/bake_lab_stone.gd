extends SceneTree

## Run headless. Four repeats of chapel pigment per stain tile.
## Pack pigment, stain, warped cloud and streaks in one linear texture.
const SIZE := 1024
const GRAIN_SIZE := 256
const METRES := 4.0 / 0.91
const Stone := preload("res://scripts/render/lab_stone.gd")
var _folder := Stone.FOLDER


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_folder = arg.trim_prefix("--output=")
	if "--response-only" in OS.get_cmdline_user_args():
		var stone := Stone.new()
		stone.prepare(_folder, false)
		if not stone.minerals:
			push_error("Minerals are absent or stale. Bake both maps first.")
			quit(1)
			return
		quit(_response(stone.minerals.get_image()))
		return
	var source := Stone.GRAIN.get_image()
	if source.get_format() != Image.FORMAT_RG8 or source.get_size() != Vector2i(512, 512):
		quit(1)
		return
	var grain := source.get_data().slice(source.get_mipmap_offset(1), source.get_mipmap_offset(2))
	source.clear_mipmaps()
	source.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	var stain := source.get_data()
	var pixels := PackedByteArray()
	pixels.resize(SIZE * SIZE * 4)
	var coords := PackedVector2Array()
	coords.resize(SIZE * SIZE)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var g := grain[2 * ((y % GRAIN_SIZE) * GRAIN_SIZE + x % GRAIN_SIZE)]
			var s := stain[2 * i]
			pixels[4 * i] = g
			pixels[4 * i + 1] = s
			coords[i] = Vector2(x + 0.5, y + 0.5) / SIZE + Vector2(g, s) * (0.14 / (255 * METRES))
	var cloud := PackedFloat32Array()
	var streak := PackedFloat32Array()
	cloud.resize(SIZE * SIZE)
	streak.resize(SIZE * SIZE)
	_layer(cloud, coords, Vector2i(7, 7), 0.50)
	_layer(cloud, coords, Vector2i(21, 21), 0.30)
	_layer(cloud, coords, Vector2i(59, 59), 0.20)
	_layer(streak, coords, Vector2i(31, 4), 1.0, 12.6)
	for i in cloud.size():
		pixels[4 * i + 2] = roundi(cloud[i] * 255)
		pixels[4 * i + 3] = roundi(streak[i] * 255)
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels)
	if image.generate_mipmaps() != OK:
		quit(1)
		return
	var err := ResourceSaver.save(ImageTexture.create_from_image(image),
			_folder.path_join(Stone.MINERALS), ResourceSaver.FLAG_COMPRESS)
	quit(_response(image) if err == OK else err)


func _response(image: Image) -> Error:
	# Evaluate nonlinear terms after filtering each level. Averaging the
	# moss mask itself changes the colour of the distant stair opening.
	var src := image.get_data()
	var dst := PackedByteArray()
	dst.resize(src.size())
	for i in range(0, src.size(), 4):
		var pigment := src[i] / 255.0
		var stain := src[i + 1] / 255.0
		dst[i] = roundi(255.0 * (1.28 * pigment + 0.7 * stain) / 1.98)
		dst[i + 1] = roundi(255.0 * (0.42 * pigment + 0.34 * stain) / 0.76)
		dst[i + 2] = roundi(255.0 * smoothstep(0.43, 0.68, stain + 0.34 * (pigment - 0.5)))
		dst[i + 3] = roundi(255.0 * smoothstep(0.39, 0.65, pigment))
	var result := Image.create_from_data(SIZE, SIZE, true, Image.FORMAT_RGBA8, dst)
	var response := _folder.path_join(Stone.RESPONSE)
	var err := ResourceSaver.save(ImageTexture.create_from_image(result), response, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		return err
	# Publish last. A failed or interrupted bake can't pair unrelated versions.
	var index := Resource.new()
	index.set_meta(&"recipe", Stone.VERSION)
	index.set_meta(&"source", Stone.signature(Stone.SOURCE))
	index.set_meta(&"minerals", Stone.signature(_folder.path_join(Stone.MINERALS)))
	index.set_meta(&"response", Stone.signature(response))
	return ResourceSaver.save(index, _folder.path_join(Stone.INDEX))


func _layer(result: PackedFloat32Array, coords: PackedVector2Array, period: Vector2i,
		weight: float, offset := 0.0) -> void:
	var grid := PackedFloat32Array()
	for y in period.y:
		for x in period.x:
			var cell := Vector2(x, y) + Vector2.ONE * floorf(offset)
			var h := cell.dot(Vector2(0.1031, 0.11369))
			h -= floorf(h)
			h *= h + 33.33
			grid.append(fposmod(2.0 * h * h, 1.0))
	for i in coords.size():
		var v := coords[i].y * period.y + offset - floorf(offset)
		var a := floori(v) % period.y * period.x
		var b := (floori(v) + 1) % period.y * period.x
		var fy := smoothstep(0.0, 1.0, v - floorf(v))
		var u := coords[i].x * period.x + offset - floorf(offset)
		var left := floori(u) % period.x
		var right := (left + 1) % period.x
		var fx := smoothstep(0.0, 1.0, u - floorf(u))
		result[i] += weight * lerpf(lerpf(grid[a + left], grid[a + right], fx),
				lerpf(grid[b + left], grid[b + right], fx), fy)
