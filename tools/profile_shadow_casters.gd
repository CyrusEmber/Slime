extends SceneTree

## Measure the marginal cost of leaving one caster category out of a frozen frame.
const Entry := preload("res://scenes/play_test.tscn")
const SAMPLES := 21
const FAMILIES := {
	"building": ["house", "kit", "blocks", "boxes", "furniture"],
	"roads": ["bridge", "paving"],
	"terrain": ["ground"],
	"tree": ["forest", "town_bark", "town_crown", "town_tree", "palm_bark", "palm_crown"],
	"grass": ["sedge", "blades", "bloom", "reed", "fern", "hedge"],
	"rock": ["shore_stone", "stones", "scree", "crag"],
	"actor": ["hero", "npc", "gel"],
	"water": ["water"],
	"other": ["other"],
}
var _sun: DirectionalLight3D
var _materials := {}
var _sets := {}
var _original := {}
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
	for id in island._material_library._materials:
		_materials[island._material_library._materials[id]] = id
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
	for n in 420:
		await process_frame
	print("COLUMNS view pass mode cpu_ms gpu_ms draws shadow_draws shadow_primitives")
	for view in views:
		camera.look_at_from_position(view[1], view[2], Vector3.UP)
		for n in 90:
			await process_frame
		paused = true
		_index(entry)
		await _measure(view[0])
		_sets.clear()
		_original.clear()
		paused = false
	camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	if _failed:
		push_error("Inconsistent shadow counters")
	quit(1 if _failed else 0)


func _category(node: GeometryInstance3D) -> String:
	var path := str(node.get_path())
	var label := str(node.name)
	if "/Water/" in path or label == "Water":
		return "water"
	if "/Cover/ForestHLOD/" in path:
		return "forest"
	var material: String = _materials.get(node.material_override, "")
	if "/Trees/" in path or "/TownForestHLOD/" in path:
		return {"beach_bark": "town_bark", "beach_frond": "town_crown"}.get(material, "town_tree")
	if "/SurvivalLandscape/" in path:
		return {"beach_bark": "palm_bark", "beach_frond": "palm_crown", "beach_stone": "shore_stone",
				"beach_sedge": "sedge"}.get(material, "other")
	if "/Cover/" in path and label.to_lower() in ["rock", "scree", "crag", "grass", "bloom", "fern", "hedge", "reed"]:
		return {"grass": "blades", "rock": "stones"}.get(label.to_lower(), label.to_lower())
	if label.begins_with("Ground_") or label == "SandPoint":
		return "ground"
	if "/Hero" in path:
		return "hero"
	if "/DailyLife/" in path or "/Skeleton3D/" in path or "/Encounters/" in path or "/Colony/" in path:
		return "npc"
	if "GelSkin" in path or "/WestTerrace/@Node3D" in path:
		return "gel"
	if "/Bridge_" in path:
		return "bridge"
	if label.begins_with("House_"):
		return "house"
	if label.begins_with("Furniture"):
		return "furniture"
	if "_paving" in label or "_step" in label:
		return "paving"
	if label.begins_with("outpost_") or "/Buildings/" in path:
		if "_box" in label:
			return "boxes"
		if "_block" in label:
			return "blocks"
		return "kit"
	return "other"


func _index(entry: Node) -> void:
	for node: GeometryInstance3D in entry.find_children("*", "GeometryInstance3D", true, false):
		if node.is_visible_in_tree() and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_original[node] = node.cast_shadow
			var key := _category(node)
			_sets.get_or_add(key, []).append(node)
			if key.begins_with("town_") and node is MultiMeshInstance3D:
				var mm: MultiMesh = node.multimesh
				print("TREE ", node.get_path(), " ", key, " ", mm.instance_count, " ", mm.mesh.get_faces().size() / 3, " ", mm.get_aabb().size)
	for family in FAMILIES:
		var nodes := []
		for sub in FAMILIES[family]:
			nodes.append_array(_sets.get(sub, []))
		_sets[family] = nodes
	_sets["all"] = _original.keys()


func _mute(key: String, disabled: bool) -> void:
	for node: GeometryInstance3D in _sets.get(key, []):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if disabled else _original[node]


func _counts() -> Vector2i:
	var rid := root.get_viewport_rid()
	var kind := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	return Vector2i(RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))


func _measure(view: String) -> void:
	for n in 12:
		await process_frame
	var base := _counts()
	var total := Vector2i.ZERO
	var active := []
	for family in FAMILIES:
		var subtotal := Vector2i.ZERO
		for key in FAMILIES[family]:
			_mute(key, true)
			for n in 5:
				await process_frame
			var delta := base - _counts()
			subtotal += delta
			print("PART ", view, " ", family, " ", key, " ", _sets.get(key, []).size(), " ", delta.x, " ", delta.y)
			_mute(key, false)
		total += subtotal
		if subtotal != Vector2i.ZERO:
			active.append(family)
	_mute("all", true)
	for n in 8:
		await process_frame
	print("CHECK ", view, " base=", base, " sum=", total, " residual=", _counts())
	if base.y <= 0 or _counts() != Vector2i.ZERO or total != base:
		_failed = true
	_mute("all", false)
	active.append("all")
	for cycle in 5:
		await _sample(view, cycle, "base", base)
		for key in active:
			_mute(key, true)
			await _sample(view, cycle, key, base)
			_mute(key, false)
			await _sample(view, cycle, "base", base)
		active.reverse()


func _sample(view: String, cycle: int, mode: String, base: Vector2i) -> void:
	for n in 12:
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
	var counts := _counts()
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if gpu[mid] <= 0 or cpu[mid] <= 0 or (mode == "base" and counts != base):
		_failed = true
	print("DATA %s %d %s %.3f %.3f %.0f %d %d" % [view, cycle, mode, cpu[mid], gpu[mid], draws, counts.x, counts.y])
