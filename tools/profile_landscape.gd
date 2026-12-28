extends "res://tools/check_room_visibility.gd"
## Frozen 4K ABBA. Render submissions, per-view primitive counts, measured GPU
## and readbacks use separate frames. Run in the same player as play_test.
const Cluster := preload("res://scripts/render/building_hlod.gd")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")
const SAMPLES := 48
var _ok := true
var _eye := Camera3D.new()
var _clusters: Array[Node]
var _forests: Array[Forest] = []
var _sunset: Node
var _grass := {}
var _bank: Cards


func _run() -> void:
	if not RenderingServer.get_rendering_device() or root.size != Vector2i(3840, 2160):
		push_error("Requires a 4K renderer")
		quit(1)
		return
	_secondary.free()
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for n in 75:
		await RenderingServer.frame_post_draw
	var city: Node3D = island.course.colony.kingdom
	var start := city.global_position + Vector3(1.7, 1.0, 15.0)
	island.course.player_state.spawn("primitive", start)
	island.camera.arrive(start, city.global_position)
	_eye.fov = island.camera.fov
	_eye.near = island.camera.near
	_eye.far = island.camera.far
	_eye.cull_mask = island.camera.cull_mask
	root.add_child(_eye)
	_eye.make_current()
	_eye.look_at_from_position(city.to_global(Vector3(26, 22, 100)), city.to_global(Vector3(0, 3.5, -3)))
	for n in 50:
		await RenderingServer.frame_post_draw
	paused = true
	_sunset = island._weather_rig
	_clusters = get_nodes_in_group(Cluster.GROUP)
	for node in get_nodes_in_group("entry_lod"):
		if node is Forest:
			_forests.append(node)
	if "--forest" in OS.get_cmdline_user_args():
		await _grove(island)
	elif "--grass" in OS.get_cmdline_user_args():
		await _blades(island, city)
	else:
		await _buildings(city)
	_eye.free()
	paused = false
	unload_current_scene()
	for i in 5:
		await process_frame
	print("PASS_landscape=", _ok)
	quit(0 if _ok else 1)


func _grove(island: Node3D) -> void:
	var grove: Forest = island.valley_region.get_node("Cell_1_6/Cover/ForestHLOD")
	var center := grove.to_global(grove._center)
	_bank = grove._cards
	if not _bank or not _bank.tracked:
		_ok = false
		return
	var count := 0
	var solids := island.find_children("*", "CollisionShape3D", true, false).size()
	for forest in _forests:
		count += forest._poses.size()
		_ok = _ok and forest._cards == _bank
	print("FOREST_BUILD trees=", count, " baked=", _bank.cards.size(),
			" bytes=", _bank.bytes, " bake_us=", _bank.bake_usec, " bind_us=", _bank.bind_usec)
	if _bank.cards.is_empty():
		_ok = false
		return
	for row in [["front", 0.70, 486.0], ["side", 2.27, 486.0], ["behind", 3.84, 486.0],
			["cross", 0.70, 329.0], ["near", 0.70, 28.0], ["far", 0.70, 486.0]]:
		var offset := Vector3(sin(row[1]), 0.25, cos(row[1])) * float(row[2])
		_eye.look_at_from_position(center + offset, center)
		for forest in _forests:
			forest.update_detail()
			for key in forest._batches:
				var batch: MultiMeshInstance3D = forest._batches[key]
				var card: Cards.Card = _bank.cards.get(key[0])
				_ok = _ok and batch.multimesh.mesh == (card.mesh if card else key[0])
				_ok = _ok and batch.multimesh.visible_instance_count == forest._owners[key].size()
				if card:
					_ok = _ok and batch.material_override == card.material
				else:
					_ok = _ok and batch.material_override in [forest._foliage, forest._bark]
		await _pair(row[0], _cards, false)
		_cards(true)
	_ok = _ok and solids == island.find_children("*", "CollisionShape3D", true, false).size()
	var missing := false
	for forest in _forests:
		for key in forest._batches:
			if not _bank.cards.has(key[0]):
				continue
			var batch: MultiMeshInstance3D = forest._batches[key]
			var card: Cards.Card = _bank.cards[key[0]]
			_ok = _ok and _bank.apply(batch, key[0], forest._foliage, true)
			var saved := card.atlas
			card.atlas = null
			missing = not _bank.apply(batch, key[0], forest._foliage, true) \
					and batch.multimesh.mesh == key[0] and batch.material_override == forest._foliage
			card.atlas = saved
			break
		if missing:
			break
	_ok = _ok and missing and not RenderingServer.get_rendering_device().get_device_name().is_empty()


func _cards(active: bool) -> void:
	for forest in _forests:
		for key in forest._batches:
			if _bank.cards.has(key[0]):
				_bank.apply(forest._batches[key], key[0], forest._foliage, active)


func _blades(island: Node3D, city: Node3D) -> void:
	var sources := {}
	var top: RefCounted
	var bytes := 0
	for batch in island.get_node("PropLod").batches:
		var mesh: ArrayMesh = batch.multi.mesh
		if not mesh.has_meta(&"grass_index_count"):
			continue
		if batch.node.get_parent().name == "Meadow" and (not top or top.transforms.size() < batch.transforms.size()):
			top = batch
		if not sources.has(mesh):
			# Construct the unindexed reference once and keep the original per-instance data.
			var data := mesh.surface_get_arrays(0)
			data[Mesh.ARRAY_INDEX] = null
			var full := ArrayMesh.new()
			full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
			sources[mesh] = full
			var counts: Vector3i = mesh.get_meta(&"grass_index_count")
			bytes += (counts.x + counts.y + counts.z) * (2 if counts.x <= 65536 else 4)
		_grass[batch.multi] = [sources[mesh], mesh]
	print("GRASS_BUILD cells=", _grass.size(), " variants=", sources.size(), " indices_bytes=", bytes)
	if not top:
		_ok = false
		return
	var center: Vector3 = top.node.global_transform * top.transforms[top.transforms.size() / 2].origin
	var dry := center
	for pose: Transform3D in top.transforms:
		var p: Vector3 = top.node.global_transform * pose.origin
		if p.y > dry.y:
			dry = p
	_eye.look_at_from_position(city.to_global(Vector3(26, 22, 100)), city.to_global(Vector3(0, 3.5, -3)))
	await _pair("island", _show_indices, false)
	for d in [54.0, 27.0, 11.0, 1.0, 97.0]:
		_eye.look_at_from_position(dry + Vector3(0.08, 0.68, 1.0) * d + Vector3.UP * 0.33, dry + Vector3.UP * 0.11)
		await _pair("blades_%d" % d, _show_indices, false)
	_show_indices(true)


func _show_indices(active: bool) -> void:
	for mesh: MultiMesh in _grass:
		mesh.mesh = _grass[mesh][int(active)]


func _buildings(city: Node3D) -> void:
	if _clusters.is_empty():
		push_error("No building proxies loaded")
		_ok = false
		return
	var bytes := 0
	var build := 0
	var bind := 0
	for cluster in _clusters:
		bytes += cluster.payload
		build += cluster.build_usec
		bind += cluster.bind_usec
		print("PROXY ", cluster.get_path(), " lots=", cluster.detail.size(), " faces=", cluster.triangles)
	print("PROXY_BUILD bytes=", bytes, " merge_us=", build, " bind_us=", bind)
	for row in [["vista", Vector3(26, 22, 100), Vector3(0, 3.5, -3)],
			["side", Vector3(-106, 24, 43), Vector3(-28, 4, -3)],
			["entry", Vector3(0, 1.8, 10.1), Vector3(0, 1.45, 2.1)],
			["back", Vector3(0, 1.8, 5.6), Vector3(0, 1.45, 13.6)],
			["return", Vector3(26, 22, 100), Vector3(0, 3.5, -3)]]:
		_eye.look_at_from_position(city.to_global(row[1]), city.to_global(row[2]))
		await _pair(row[0], _build, row[0] in ["entry", "back"])
	for cluster in _clusters:
		cluster.retire()
		cluster.enable(true)
		_ok = _ok and not cluster.visible
		for house in cluster.detail:
			_ok = _ok and house.visibility_parent.is_empty() and house.visible


func _build(enable: bool) -> void:
	for cluster in _clusters:
		cluster.enable(enable)


func _pair(label: String, toggle: Callable, exact: bool) -> void:
	var vp := root.get_viewport_rid()
	var base := Vector4i.ZERO
	var reference: Image
	_sunset._update_shelter()
	_sunset._update_local_shadows()
	for forest in _forests:
		forest.update_detail()
	for active in [false, true, true, false]:
		toggle.call(active)
		for i in 22:
			await RenderingServer.frame_post_draw
		var times := PackedFloat32Array()
		var submission := PackedFloat32Array()
		for i in SAMPLES:
			await RenderingServer.frame_post_draw
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			submission.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		times.sort()
		submission.sort()
		var counts := _info(root)
		var image := root.get_texture().get_image()
		var rmse := 0.0
		if not reference:
			base = counts
			reference = image
		else:
			rmse = image.compute_image_metrics(reference, false).root_mean_squared / 255.0
			if rmse > 0.012 or ((exact or not active) and counts != base):
				_ok = false
		_ok = _ok and times[24] > 0.0 and counts.x > 0 and counts.y > 0
		print("LAND ", label, " proxy=", active, " counts=", counts, " cpu=", submission[24],
				" gpu=", times[24], " p95=", times[45], " rmse=", rmse)
