extends SceneTree

## Run with python tools/capture.py --script res://tools/check_canopy_tiles.gd
## Inject one float32 step of interpolation error on either side of tile 6.
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Cards := preload("res://scripts/environment/tree_cards.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(256, 256)
	RenderingServer.set_default_clear_color(Color.WHITE)
	var library := Batch.MaterialLibrary.new()
	if not library.load_config(Batch.MaterialLibrary.CONFIG_PATH, ["beach_bark", "beach_frond"]):
		quit(1)
		return
	var recipes := Batch.tree_recipes(library)
	if not recipes:
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position.z = 2.0
	camera.set_orthogonal(1.6, 0.1, 10.0)
	var card := MeshInstance3D.new()
	card.material_override = library.get_material("beach_frond")
	root.add_child(card)
	var reference := PackedByteArray()
	for tile in [6.0, 5.999999523162842, 6.000000476837158, 7.0]:
		card.mesh = _card(tile)
		for frame in 3:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_L8)
		var mask := image.get_data()
		var count := 0
		for i in mask.size():
			mask[i] = int(mask[i] < 128)
			count += mask[i]
		print("tile ", tile, " covered pixels ", count)
		if count == 0 or count == mask.size():
			push_error("Missing canopy silhouette")
			quit(1)
			return
		if tile == 6.0:
			reference = mask
		elif (mask == reference) != (tile < 7.0):
			push_error("Canopy tile changed with interpolation error or ignored the tile ID")
			quit(1)
			return
	quit()


func _card(tile: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	surface.set_custom(0, Color(0, 0, 0, 1))
	surface.set_uv2(Vector2(4, tile))
	surface.set_normal(Vector3.BACK)
	surface.set_color(Color.BLACK)
	for uv: Vector2 in Cards.UVS:
		surface.set_uv(uv)
		surface.add_vertex(Vector3(uv.x - 0.5, uv.y - 0.5, 0))
	for index in [0, 1, 2, 0, 2, 3]:
		surface.add_index(index)
	return surface.commit()
