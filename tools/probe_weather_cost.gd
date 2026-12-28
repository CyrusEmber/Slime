extends SceneTree
## Run with tools/capture.py at fixed 60 Hz, optionally passing -- --4k.
## The CPU sample uses the live F5 receivers with the two automatic drivers detached.
const STEP := 1.0 / 60.0
const HEAT := preload("res://scripts/slime_forms/family_heat.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var high := "--4k" in OS.get_cmdline_user_args()
	var size := Vector2i(3840, 2160) if high else Vector2i(1280, 720)
	root.mode = Window.MODE_WINDOWED
	root.size = size
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	entry.get_node("Islet").pilgrim_armor = true
	root.add_child(entry)
	current_scene = entry
	root.mode = Window.MODE_WINDOWED
	root.size = size
	var island := entry.get_node("Islet")
	var weather: Node = island.weather
	var knight := island.get_node("WestTerrace/Hero1")
	var armor: RefCounted = weather.surfaces.moving[knight.get_instance_id()]
	var plants := island.get_node("SurvivalLandscape")
	for frame in 55:
		await process_frame
	print("WX counts: ", armor.meshes.size(), " plants ", plants.plants.size(),
			" targets ", weather.surfaces.moving.size(), " size ", root.size)
	if root.size != size or not island.get_node("WeatherRig")._sun.shadow_enabled:
		push_error("Unexpected viewport size or missing shadow caster")
		quit(1)
		return
	if not high:
		var driver: Node
		for node in island.find_children("*", "Node", true, false):
			if node.get_script() == HEAT and node.vegetation == plants:
				driver = node
				break
		if not driver:
			push_error("Missing vegetation driver")
			quit(1)
			return
		driver.vegetation = null
		weather.set_physics_process(false)
		await _ticks(weather, armor, plants)
		weather.set_physics_process(true)
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for view in ["shore", "cape"]:
		if view == "shore":
			camera.global_transform = Transform3D(Basis(Vector3(0.978148, 0.0, 0.207912),
					Vector3(0.077885, 0.927184, -0.366421), Vector3(-0.192772, 0.374607, 0.906923)
					).orthonormalized(), Vector3(1.6279452, 2.93143749, 1.0613439))
			camera.fov = 28
		else:
			camera.global_transform = Transform3D(Basis(Vector3(-0.691479, 0.0, -0.722396),
					Vector3(-0.071454, 0.995096, 0.068396), Vector3(0.718854, 0.098913, -0.688088)
					).orthonormalized(), Vector3(-9.582446, 2.01, 5.046016))
			camera.fov = 38
		var reference := camera.global_transform
		for phase in ["dry", "sleet", "sleet", "dry"]:
			island.set_weather("sunset" if phase == "dry" else "sleet")
			weather.inspect("cover", float(phase == "sleet"))
			weather.inspect("wetness", float(phase == "sleet"))
			var rows := [[], [], [], [], []]
			var start := Time.get_ticks_usec()
			for frame in (82 if high else 104):
				await RenderingServer.frame_post_draw
				var end := Time.get_ticks_usec()
				if frame >= (40 if high else 44):
					rows[0].append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
					rows[1].append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
					rows[2].append((end - start) / 1000.0)
					rows[3].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
					rows[4].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
				start = end
			print("WX ", view, " ", phase, " GPU CPU POST draws prim ", _report(rows),
					" match=", reference.is_equal_approx(camera.global_transform),
					" h=", camera.is_position_in_frustum(armor.position()), " wet=", armor.wet, " snow=", armor.snow)
	entry.queue_free()
	await process_frame
	await process_frame
	quit()


func _ticks(weather: Node, armor: RefCounted, plants: Node) -> void:
	for phase in ["dry", "rain", "saturated", "drying", "dry2"]:
		if phase == "rain":
			weather.change({"rain": 1.0})
		if phase == "drying":
			weather.change({"rain": 0.0})
		if phase == "dry2":
			weather.advance(25.0)
			plants.step(25.0)
		var times := [[], [], [], [], [], []]
		for tick in 80:
			await process_frame
			var start := Time.get_ticks_usec()
			weather.advance(STEP)
			var advanced := Time.get_ticks_usec()
			armor.publish()
			var bound := Time.get_ticks_usec()
			weather.publish()
			var published := Time.get_ticks_usec()
			plants.step(STEP)
			var end := Time.get_ticks_usec()
			if tick >= 8:
				var row := [advanced - start, bound - advanced, published - bound,
						end - published, end - start, published - start]
				for column in row.size():
					times[column].append(row[column])
		print("WX us ", phase, " advance/hero/publish/vegetation/combined/weather ", _report(times))
	var edges := [[], [], [], []]
	for trial in 24:
		await process_frame
		weather.state.adjust({"rain": 0.0})
		plants.step(6.1)
		weather.state.adjust({"rain": 1.0})
		var start := Time.get_ticks_usec()
		plants.step(STEP)
		var wet := Time.get_ticks_usec()
		plants.step(STEP)
		var steady := Time.get_ticks_usec()
		weather.state.adjust({"rain": 0.0})
		plants.step(5.99)
		var stopped := Time.get_ticks_usec()
		plants.step(STEP)
		var end := Time.get_ticks_usec()
		for column in 4:
			edges[column].append([wet - start, steady - wet, stopped - steady, end - stopped][column])
	print("WX us wet/steady/end/expiry ", _report(edges))


func _report(times: Array) -> String:
	var result := ""
	for samples in times:
		samples.sort()
		result += " %s/%s" % [samples[samples.size() / 2], samples[floori(samples.size() * 0.95)]]
	return result
