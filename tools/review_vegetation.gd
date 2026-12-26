extends SceneTree

## Run through review-vegetation.ps1 on a hidden desktop.
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const SIZE := Vector2i(3840, 2160)

var _failed := false
var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(360.0, true, false, true).timeout.connect(func(): quit(2))
	if _args.size() != 3 or not RenderingServer.get_rendering_device():
		quit(1)
		return
	var species := _args[0]
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Batch.TREES))
	var library := Batch.MaterialLibrary.new()
	if not table.has(species) or not library.load_config() or not Batch.tree_recipes(library):
		quit(1)
		return
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.fov = 34
	var env := Environment.new()
	camera.environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("afc3d0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e4efff")
	env.ambient_light_energy = 0.72
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	var height := float(table[species].shape.height)
	var focus := Vector3.UP * height * 0.52
	var host := Node3D.new()
	view.add_child(host)
	var samples: Array[Dictionary] = [{"asset": species, "seed": 0, "transform": Transform3D.IDENTITY}]
	if not Batch.attach_trees(host, samples, library, false):
		quit(1)
		return
	camera.look_at_from_position(Vector3(0, height * 0.29, height * 2.1), focus)
	await _shot(view, "day")
	sun.visible = false
	env.ambient_light_energy = 0.0
	env.background_color = Color.WHITE
	await _shot(view, "silhouette")
	sun.visible = true
	env.ambient_light_energy = 0.72
	env.background_color = Color("afc3d0")
	var forest := Forest.new()
	forest.setup(host.get_node("Trees"), samples, library)
	host.add_child(forest)
	forest.set_process(false)
	var seen := {}
	camera.far = 5000
	for i in 96:
		var distance := height * 2.1 * pow(170.0, i / 95.0)
		camera.look_at_from_position(focus + Vector3.BACK * distance, focus)
		forest._process(0.0)
		var level := forest._levels[0]
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if not seen.has(level):
			seen[level] = true
			_save(image, _args[1], "level%d" % level)
		image.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
		_save(image, _args[2], "%03d" % i)
	if seen.size() != 5:
		push_error("Incomplete forest sweep: %s" % [seen])
		_failed = true
	host.free()
	var count := int(table[species].variant_count)
	samples.clear()
	var spacing := float(table[species].shape.span) * 3.2
	for i in count:
		var origin := Vector3.RIGHT * (i - (count - 1) * 0.5) * spacing
		samples.append({"asset": species, "seed": i, "transform": Transform3D(Basis.IDENTITY, origin)})
	var lineup := Node3D.new()
	view.add_child(lineup)
	if not Batch.attach_trees(lineup, samples, library, false):
		quit(1)
		return
	camera.look_at_from_position(focus + Vector3.BACK * maxf(height * 2.2, spacing * count), focus)
	await _shot(view, "variants")
	view.free()
	await _landscape()
	quit(1 if _failed else 0)


func _landscape() -> void:
	seed(2485)
	var entry := preload("res://scenes/pcg_test.tscn").instantiate()
	entry.playable = true
	entry.weather_seed_override = 2485
	change_scene_to_node(entry)
	await scene_changed
	paused = true
	var camera: Camera3D = entry.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var recipes := Batch.tree_recipes(entry._material_library)
	var mesh: Mesh = recipes.get_parts(_args[0], 0).front().mesh
	var anchor := Vector3(-281, 5.8, 235.4)
	var nearest := INF
	var target := Vector3.ZERO
	var height := 0.0
	var trees := PackedVector3Array()
	for forest in entry.find_children("*", "Node3D", true, false):
		if forest is Forest:
			for center in forest._centers:
				trees.append(forest.to_global(center))
	var offset := Vector3(0.45, 0.04, 1.45)
	for forest in entry.find_children("*", "Node3D", true, false):
		if forest is not Forest:
			continue
		for i in forest._parts.size():
			if forest._parts[i][0][0] != mesh:
				continue
			var point: Vector3 = forest.to_global(forest._centers[i])
			var distance := point.distance_squared_to(anchor)
			if distance < nearest and _clear_view(point, point + offset * forest._heights[i], trees):
				nearest = distance
				target = point
				height = forest._heights[i]
	if nearest == INF:
		push_error("Missing forest specimen")
		_failed = true
		return
	print("Review target ", target, " height ", height)
	camera.look_at_from_position(target + offset * height, target)
	for node in entry.find_children("*", "Node3D", true, false):
		if node is Forest:
			node._process(0.0)
	for hour in [12.0, 0.0]:
		entry.weather.set_review_hour(hour)
		await _shot(root, "mixed" if hour else "night")


func _clear_view(target: Vector3, eye: Vector3, trees: PackedVector3Array) -> bool:
	for point in trees:
		if point == target or point.distance_squared_to(target) > 625.0:
			continue
		var closest := Geometry3D.get_closest_point_to_segment(point, target, eye)
		if closest.distance_squared_to(point) < 25.0:
			return false
	return true


func _shot(view: Viewport, label: String) -> void:
	for frame in 3:
		await RenderingServer.frame_post_draw
	_save(view.get_texture().get_image(), _args[1], label)


func _save(image: Image, folder: String, label: String) -> void:
	if (folder == _args[1] and image.get_size() != SIZE) or image.save_png(folder.path_join(label + ".png")) != OK:
		push_error("Invalid vegetation capture %s %s" % [label, image.get_size()])
		_failed = true
