extends SceneTree

const Garden := preload("res://scripts/slime_forms/garden_view.gd")
const Plant := preload("res://scripts/environment/harvest_lod.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool) -> void:
	if not ok:
		push_error(name)
		passed = false


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var garden := Garden.new()
	root.add_child(garden)
	for node in [garden._pool, garden._nest, garden._bed, garden._sac]:
		garden.add_child(node)
	var batch := garden._detail
	if not batch.query:
		if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1" and OS.get_environment("SLIME_HARVEST_BATCH") != "0":
			_check("missing native projection", false)
	var plots: Array[Node3D] = []
	var crops: Array[Plant] = []
	for i in 64:
		var type: String = ["plant_wheat", "plant_chia", "plant_berry_bush", "plant_fungi"][i % 4]
		var plan := {"shape": "bush" if i % 4 == 2 else "cluster", "model_id": type,
				"plant_model": load(Plant.DATA % type)}
		var at := Vector3((i % 8) - 4.0, sin(0.1 * i), -floorf(i / 8.0) * 5.0)
		var plot := garden.patch(plan, at, "", true)
		plots.append(plot)
		crops.append(plot.get_child(0))
	for i in 2:
		await process_frame
	var native := batch.query != null
	_check("single callback", garden.is_processing() == native and batch.members.size() == (64 if native else 0))
	for crop in crops:
		_check("one owner", crop.is_processing() != native)
	plots[5].hide()
	plots[7].process_mode = Node.PROCESS_MODE_DISABLED
	for projection in [Camera3D.PROJECTION_PERSPECTIVE, Camera3D.PROJECTION_ORTHOGONAL, Camera3D.PROJECTION_FRUSTUM]:
		camera.projection = projection
		camera.frustum_offset = Vector2(-0.06, 0.03)
		for tick in 92:
			camera.position = Vector3(2.0, 1.7, 8.0 + 38.0 * cos(TAU * tick / 92.0))
			camera.rotation = Vector3(-0.2, 0.42 * sin(0.16 * tick), 0.1)
			camera.size = 0.4 + 16.0 * (1.0 - cos(0.21 * tick))
			for k in [0, 4, 16]:
				crops[k].scale = Vector3(1, 0.51 + 0.49 * cos(0.1 * tick), 1)
			_pair(batch, camera, crops)
	plots[5].show()
	plots[7].process_mode = Node.PROCESS_MODE_INHERIT
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3.BACK * 64.0
	camera.rotation = Vector3.ZERO
	camera.size = 10.0
	# Exercise either side of the hysteresis band and nearly equal cases.
	for boundary in Plant.BOUNDARIES:
		for gain in [0.8, 0.91, 0.910001, 1.0, 1.09, 1.090001, 1.18]:
			for crop in crops:
				crop.scale = Vector3.ONE * camera.size * boundary * gain / crop._height
			_pair(batch, camera, crops)
	garden.remove_child(plots[17])
	_check("removed", not native or (batch.members.size() == 63 and crops[17]._slot == -1))
	garden.add_child(plots[17])
	await process_frame
	_check("back", not native or (batch.members.size() == 64 and not crops[17].is_processing()))
	crops[63].select_level(3)
	_pair(batch, camera, crops)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	if native and "--profile" in OS.get_cmdline_user_args():
		_bench(batch, camera, crops)
	for plot in plots:
		plot.free()
	_check("empty", not garden.is_processing() and batch.members.is_empty())
	garden.free()
	print("PASS_screen_lod=", passed)
	quit(0 if passed else 1)


func _pair(batch: Plant.Batch, camera: Camera3D, crops: Array[Plant]) -> void:
	var expected := PackedByteArray()
	for crop in crops:
		var current := crop.level
		if crop.can_process() and crop.is_visible_in_tree():
			crop._update_for_camera(camera)
		expected.append(crop.level)
		if batch.query:
			crop.select_level(current)
	if batch.query:
		batch.update(camera)
	for i in crops.size():
		var plant := crops[i]
		if plant.level != expected[i]:
			_check("screen level at %s: %d vs %d" % [plant.global_position, plant.level, expected[i]], false)
			return
		_check("base", plant.base.mesh == plant._model.bases[plant.level])
		for item in plant.items:
			_check("socket", item.mesh == plant._model.items[plant.level])


func _bench(batch: Plant.Batch, camera: Camera3D, crops: Array[Plant]) -> void:
	for motion in [false, true]:
		var data := [[], []]
		for cycle in 7:
			for mode in [cycle % 2, 1 - cycle % 2]:
				camera.position = Vector3.BACK * 45.0
				batch.update(camera)
				var start := Time.get_ticks_usec()
				for i in 120:
					if motion:
						camera.position.z = 23.0 + 21.0 * cos(TAU * i / 120.0)
					if not mode:
						for plant in crops:
							plant._process(1.0 / 60.0)
					else:
						batch.update(root.get_camera_3d())
				if cycle:
					data[mode].append((Time.get_ticks_usec() - start) / 120.0)
		for samples in data:
			samples.sort()
		print("HARVEST_US moving=", motion, " count=", crops.size(), " reference=",
				(data[0][2] + data[0][3]) * 0.5, " batched=", (data[1][2] + data[1][3]) * 0.5)
