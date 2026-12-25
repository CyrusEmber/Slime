extends SceneTree

## Disposable A/B/C/D experiment. Run with profile-town-trees.ps1.
const Entry := preload("res://scenes/play_test.tscn")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const MODES := ["base", "cells", "hlod", "proxy"]
const CELL := 16.0
const SAMPLES := 31
var _sun: DirectionalLight3D
var _original: Array[Node3D] = []
var _cells: Array[Node3D] = []
var _forests: Array[Forest] = []
var _proxies: Array[Node3D] = []
var _count := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	var city: Node3D = island.course.colony.kingdom
	var gate: Vector3 = island.course.player_state.body.body_center()
	var bridge := Vector3.INF
	for link in island.pcg_plan.valley.routes.bridges:
		if link.causeway:
			bridge = link.start + Vector3.UP * 0.85
			break
	var yard := city.get_node_or_null("Surface/Courtyard") as Node3D
	if not yard or not bridge.is_finite() or not RenderingServer.get_rendering_device() or not root.use_occlusion_culling:
		push_error("Requires playable city, GPU and native occlusion")
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for n in 8:
		await process_frame
	_sun = island._weather_rig._sun
	print("INFO ", root.size, " ", RenderingServer.get_current_rendering_method(),
			" distance=", _sun.directional_shadow_max_distance, " mode=", _sun.directional_shadow_mode,
			" split=", _sun.directional_shadow_split_1, " fade=", _sun.directional_shadow_fade_start)
	if not _sun.shadow_enabled or _sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
			or not is_equal_approx(_sun.directional_shadow_max_distance, 30.0):
		push_error("Expected Balanced shadows")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var court := yard.global_position
	var views := [
		["gate", gate + Vector3(5, 4, 11), gate + Vector3(0, 1, -8)],
		["street", gate + Vector3(-5, 1, -10), gate + Vector3(-14, 1, -11)],
		["court", court + Vector3(4, 6, 10), court + Vector3(0, 2, -5)],
		["bridge", bridge + Vector3(0, 2, 3), gate + Vector3(0, 1, -8)],
	]
	camera.look_at_from_position(views[0][1], views[0][2], Vector3.UP)
	for n in 300:
		await process_frame
	for host: Node3D in [city.get_node("Surface"), yard]:
		var current := host.get_node_or_null("TownForestHLOD")
		if current:
			current.free()
		if not _prepare(host.get_node("Trees"), island._material_library):
			push_error("Tree recipe or placement mismatch")
			quit(1)
			return
	print("INFO trees=", _count, " cells=", _cells.size(), " resolution=", root.size)
	print("COLUMNS view pass mode cpu_ms gpu_ms draws shadow_draws shadow_primitives main_primitives")
	for k in views.size():
		var view: Array = views[k]
		camera.look_at_from_position(view[1], view[2], Vector3.UP)
		for n in 90:
			await process_frame
		paused = true
		_select()
		var levels := [0, 0, 0, 0, 0]
		for forest in _forests:
			for level in forest._levels:
				levels[level] += 1
		print("LEVEL ", view[0], " ", levels)
		for mode in MODES:
			_apply(mode)
			for n in 15:
				await process_frame
			await _isolate(view[0], mode)
		for cycle in 4:
			for index in [0, 1, 3, 2]:
				var mode: String = MODES[(cycle + index) % 4]
				_apply(mode)
				await _sample(view[0], cycle, mode)
		if "--capture" in OS.get_cmdline_user_args():
			await _capture(k, camera, view[1], view[2])
		_apply("base")
		paused = false
	camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	if _failed:
		push_error("Invalid tree comparison")
	quit(1 if _failed else 0)


func _prepare(original: Node3D, library: RefCounted) -> bool:
	# Recover each exact variant and pose from the paired full-detail batches.
	var recipes := Batch.tree_recipes(library)
	var lookup := {}
	for asset in recipes._variants:
		for seed_index in recipes._variants[asset].size():
			var pair := recipes.get_parts(asset, seed_index)
			lookup[pair.back().mesh] = [asset, seed_index, pair.front().mesh]
	var trunks := {}
	var bins := {}
	var total := 0
	var first := original.get_child(0) as MultiMeshInstance3D
	for node in original.get_children():
		if not node is MultiMeshInstance3D:
			continue
		var multi: MultiMesh = node.multimesh
		if multi.use_colors or multi.use_custom_data or not node.transform.is_equal_approx(Transform3D.IDENTITY):
			return false
		for i in multi.instance_count:
			var pose := multi.get_instance_transform(i)
			if not lookup.has(multi.mesh):
				trunks[pose] = multi.mesh
				continue
			var info: Array = lookup[multi.mesh]
			var pos := pose.origin
			var key := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
			var empty: Array[Dictionary] = []
			bins.get_or_add(key, empty).append({"asset": info[0], "seed": info[1], "transform": pose})
			total += 1
	if total == 0 or total != trunks.size():
		return false
	_original.append(original)
	_count += total
	for samples: Array[Dictionary] in bins.values():
		for sample in samples:
			var parts := recipes.get_parts(sample.asset, sample.seed)
			if trunks.get(sample.transform) != parts.front().mesh:
				return false
			trunks.erase(sample.transform)
		var parent := Node3D.new()
		parent.transform = original.transform
		parent.hide()
		original.get_parent().add_child(parent)
		if not Batch.attach_trees(parent, samples, library, false):
			return false
		var local := parent.get_node("Trees") as Node3D
		for node in local.get_children():
			node.layers = first.layers
		var forest := Forest.new()
		forest.setup(local, samples, library)
		parent.add_child(forest)
		forest.set_process(false)
		_cells.append(parent)
		_forests.append(forest)
		var proxy := Node3D.new()
		parent.add_child(proxy)
		_proxies.append(proxy)
		var groups := {}
		for i in samples.size():
			for part in 2:
				var mesh: Mesh = forest._parts[i][3][part]
				var empty: Array[Transform3D] = []
				groups.get_or_add([mesh, part], empty).append(samples[i].transform)
		for key in groups:
			var batch := Batch.build(key[0], forest._foliage if key[1] else forest._bark, groups[key])
			if key[1]:
				batch.set_instance_shader_parameter(&"distant_crown", true)
			batch.layers = first.layers
			batch.extra_cull_margin = first.extra_cull_margin
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			proxy.add_child(batch)
	return trunks.is_empty()


func _select() -> void:
	for forest in _forests:
		forest._process(0.0)


func _apply(mode: String) -> void:
	for original in _original:
		original.visible = mode == "base"
	for i in _cells.size():
		var forest := _forests[i]
		var local := mode == "cells" or forest._levels.count(0) == forest._levels.size()
		_cells[i].visible = mode != "base"
		forest._local.visible = local
		forest.visible = not local
		_proxies[i].visible = mode == "proxy"
		for group in [forest, forest._local]:
			for node in group.get_children():
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode == "proxy" \
						else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _counter(shadow: bool, draws := false) -> int:
	var kind := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW if shadow else RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var info := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME if draws else RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(), kind, info)


func _isolate(view: String, mode: String) -> void:
	var casters := {}
	var visible := 0
	var copies := 0
	for host: Node3D in (_original if mode == "base" else _cells):
		for node: MultiMeshInstance3D in host.find_children("*", "MultiMeshInstance3D", true, false):
			if not node.is_visible_in_tree():
				continue
			var multi := node.multimesh
			var count := multi.visible_instance_count if multi.visible_instance_count >= 0 else multi.instance_count
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				visible += count
			if node.cast_shadow:
				copies += count
				casters[node] = node.cast_shadow
	if visible != 2 * _count or copies != visible:
		push_error("Expected one trunk and crown per visible and shadow tree")
		_failed = true
	var before := Vector2i(_counter(true, true), _counter(true))
	for node in casters:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n in 8:
		await process_frame
	var change := before - Vector2i(_counter(true, true), _counter(true))
	print("TREE ", view, " ", mode, " ", change.x, " ", change.y)
	for node in casters:
		node.cast_shadow = casters[node]


func _sample(view: String, cycle: int, mode: String) -> void:
	for n in 18:
		await process_frame
	var rid := root.get_viewport_rid()
	var cpu := []
	var gpu := []
	for n in SAMPLES:
		await process_frame
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	cpu.sort()
	gpu.sort()
	var mid := SAMPLES >> 1
	if cpu[mid] <= 0 or gpu[mid] <= 0 or _counter(true) <= 0:
		_failed = true
	print("DATA %s %d %s %.3f %.3f %.0f %d %d %d" % [view, cycle, mode, cpu[mid], gpu[mid],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			_counter(true, true), _counter(true), _counter(false)])


func _capture(k: int, camera: Camera3D, eye: Vector3, target: Vector3) -> void:
	# Advance all controllers along the same path even for the two non-HLOD views.
	for n in 10:
		var shift: float = [0.0, 0.11, 0.16, 0.0][k]
		camera.look_at_from_position(eye.lerp(target, shift + n * 0.023), target, Vector3.UP)
		_select()
		for i in MODES.size():
			_apply(MODES[i])
			for q in 10:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("TMP").path_join("v%d-%03d.rgba" % [i + 1, k * 10 + n])
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(shot.get_data())
			file.close()
