extends SceneTree
## Run through tools/capture.py. Only a greyscale angular distribution is saved.

const SIZE := 32
const AXES := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const UPS := [Vector3.UP, Vector3.UP, Vector3.FORWARD, Vector3.BACK, Vector3.UP, Vector3.UP]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().size() != 1:
		push_error("Expected output Cubemap path, e.g. res://assets/textures/hero1/armor_reflections.res")
		quit(1)
		return
	seed(2485)
	root.size = Vector2i(512, 512)
	var entry := (load("res://scenes/play_test.tscn") as PackedScene).instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var hero := island.get_node("WestTerrace/Hero1") as Node3D
	island.weather.set_automatic(false)
	for i in 55:
		await process_frame
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	hero.hide()
	for kind in ["CanvasLayer", "Control", "Label3D"]:
		for ui in entry.find_children("*", kind, true, false):
			ui.visible = false
	root.size = Vector2i(512, 512)
	root.scaling_3d_scale = 1.0
	camera.fov = 90.0
	var origin := hero.to_global(Vector3(0.0, 0.88, 0.0))
	var samples := PackedFloat32Array()
	var rays := PackedVector3Array()
	var weights := PackedFloat32Array()
	for face in 6:
		camera.look_at_from_position(origin, origin + AXES[face], UPS[face])
		for i in 8:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.get_width() != image.get_height():
			quit(2)
			return
		# Camera right is opposite to the cubemap's increasing U on each face.
		image.flip_x()
		image.convert(Image.FORMAT_RGB8)
		image.srgb_to_linear()
		image.resize(SIZE, SIZE, Image.INTERPOLATE_TRILINEAR)
		for y in SIZE:
			for x in SIZE:
				var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) * (2.0 / SIZE) - Vector2.ONE
				var ray: Vector3 = AXES[face] - AXES[face].cross(UPS[face]) * uv.x - UPS[face] * uv.y
				rays.append(ray.normalized())
				weights.append(1.0 / pow(ray.length(), 3))
				samples.append(image.get_pixel(x, y).get_luminance())
	var cube := _prefilter(rays, weights, samples)
	if not cube:
		quit(3)
		return
	quit(ResourceSaver.save(cube, OS.get_cmdline_user_args()[0]))


func _prefilter(rays: PackedVector3Array, weights: PackedFloat32Array, samples: PackedFloat32Array) -> Cubemap:
	# Integrate across faces. For V=N, (N dot H)^2 = (1 + N dot L) / 2.
	const ALPHA2 := 0.36 * 0.36 * 0.36 * 0.36
	var images: Array[Image] = []
	var values := PackedFloat32Array()
	for direction in rays:
		var light := 0.0
		var total := 0.0
		for j in rays.size():
			var cosine := direction.dot(rays[j])
			if cosine > 0.0:
				var denom := 1.0 + (ALPHA2 - 1.0) * 0.5 * (1.0 + cosine)
				var weight := weights[j] * cosine / (denom * denom)
				light += samples[j] * weight
				total += weight
		values.append(light / total)
	var sorted := values.duplicate()
	sorted.sort()
	print("REFLECTION min/median/max ", sorted[0], " ", sorted[sorted.size() >> 1], " ", sorted[-1])
	if sorted[-1] - sorted[0] < 0.01:
		return null
	for face in 6:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_R8)
		for y in SIZE:
			for x in SIZE:
				var value := values[face * SIZE * SIZE + y * SIZE + x]
				image.set_pixel(x, y, Color(value, value, value))
		images.append(image)
	var cube := Cubemap.new()
	if cube.create_from_images(images) != OK:
		return null
	return cube
