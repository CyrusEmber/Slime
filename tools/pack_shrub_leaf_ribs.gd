extends SceneTree

## Bake the shared lookup once, outside world generation.
func _initialize() -> void:
	var ribs := preload("res://scripts/pcg/shrub_leaf_detail.gd").texture()
	var image := ribs.get_image()
	if not image or not image.has_mipmaps():
		push_error("Bake shrub veins with a rendering device")
		quit(1)
		return
	quit(ResourceSaver.save(ribs, "res://assets/textures/shrub_leaf_ribs.res", ResourceSaver.FLAG_COMPRESS))
