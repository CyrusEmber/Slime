extends "res://tests/test_settlement_routes.gd"

## Compare the two generated entries, including the real terrain and PCG
## transforms. With --walk, drive the actual player through the installed lots.
const DISTRICTS := ["capital", "street", "court", "passage", "mill", "timber",
		"pottery", "harbour", "mine", "village"]
const Glazing := preload("res://tests/settlement_glazing.gd")
const Framing := preload("res://tests/settlement_framing.gd")
const Croft := preload("res://scripts/pcg/mill_croft.gd")
# Include the grazing angles where an apparently clear centre ray
# previously let the side of the Water body disappear behind a jamb.
const WATER_ANGLES := [2, 25, -60, 90, 105, -120, 126, 135, 160, 180]
const KITCHEN_FRAMES := [22, 48, 119, 228, 420]
const DRAIN_FRAMES := [25, 219, 308, 389, 611]

var outline: Framing
var glazing: Glazing
var windows := 0
var rooms := 0
var island: Node3D
var hosts := {}
var street_plan: City.Surface
var court_plan: Parcel
var outlook_dir := ""
var water_view_dir := ""
var water_images := 0
var views := {}


## Exercise the editor's other deck layout in memory, before either entry
## generates terrain or places residents. Leave the saved world untouched.
func _use_walled_layout(host: Node3D) -> void:
	var rules := Rules.new()
	if not rules.read_file(Rules.WORLD):
		_check(false, "walled_world_read")
		return
	for region in rules.regions:
		if region.kind == "village":
			region.kind = "city"
			host.pcg_plan = rules
			return
	_check(false, "walled_region")


func _run() -> void:
	_options()
	var args := OS.get_cmdline_user_args()
	if "--angles" in args:
		_check("--walk" in args and district == "water", "angles_need_water_route")
	for option in args:
		if option.begins_with("--water-views="):
			water_view_dir = option.trim_prefix("--water-views=")
			_check("--walk" in args and district == "water" and DisplayServer.get_name() != "headless"
					and not water_view_dir.is_empty() and DirAccess.dir_exists_absolute(water_view_dir),
					"water_capture_target")
		if option.begins_with("--outlooks="):
			outlook_dir = option.trim_prefix("--outlooks=")
			_check(not outlook_dir.is_empty() and DirAccess.dir_exists_absolute(outlook_dir)
					and DisplayServer.get_name() != "headless", "outlook_capture_target")
	seed(SEED)
	var preview: Node3D = load("res://scenes/pcg_test.tscn").instantiate()
	if district == "walled":
		_use_walled_layout(preview)
	root.add_child(preview)
	current_scene = preview
	await _ticks(4)
	var draft := _manifest(preview, false)
	# The island editor shows a cutaway. Play raises the capital above
	# the vault. On the mainland the landmark layer already raises both.
	var cutaway := not preview.has_node("EmberLandmarks")
	preview.free()
	hosts.clear()
	await _ticks(2)
	seed(SEED)
	var entry: Node = load("res://scenes/play_test.tscn").instantiate()
	if district == "walled":
		_use_walled_layout(entry.get_node("Islet"))
	root.add_child(entry)
	current_scene = entry
	island = entry.get_node("Islet")
	await _ticks(12)
	var mounted := _manifest(island, true)
	for key: String in DISTRICTS:
		if not mounted.has(key) or not draft.has(key):
			_check(false, key + "_missing_district")
			continue
		var expected: Transform3D = draft[key].mount
		if cutaway and key in ["capital", "street", "court", "passage"]:
			expected = expected.translated(Vector3.UP * City.Surface.LIFT)
		_check(expected.is_equal_approx(mounted[key].mount), key + "_world_origin")
		_check(mounted[key].parts == draft[key].parts, key + "_paired_mount")
	var plans := {}
	if not _failed:
		var free_nodes := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
		plans = _installed_plans()
		_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == free_nodes, "no_unmounted_colliders")
		var expected_rooms := 51 if district == "walled" else 46
		_check(rooms == expected_rooms and windows > 0, "installed_glazing")
		print("INSTALLED windows=", windows, " rooms=", rooms)
	if outlook_dir and not _failed:
		await _capture_outlooks()
	if "--walk" in args and not _failed:
		await _installed_routes(plans)
		_check(visits > 0, "installed_routes_selected")
		if district == "" and match_lot == "":
			# 46 doors, two trips on Inn Lane and two at the west gate,
			# two terrace flights, the abbey and the mill drain.
			_check(visits == 54, "all_installed_doors_stairs_abbey_and_drain")
		elif district == "court":
			_check(visits == 10, "all_installed_courtyard_doors")
		elif district == "street":
			_check(visits == 7, "all_installed_lane_doors")
		elif district == "walled" and match_lot == "":
			_check(visits == 13, "all_walled_doors")
		print("INSTALLED visits=", visits, " observed=", observed, " cargo=", cargo_mass)
	hosts.clear()
	current_scene = null
	entry.queue_free()
	await _ticks(3)
	print("PASS_SETTLEMENT_WORLD=", not _failed)
	quit(1 if _failed else 0)


func _manifest(world: Node3D, play: bool) -> Dictionary:
	var result := {}
	for layer: Node3D in world.find_children("Buildings", "Node3D", true, false):
		var host := layer.get_parent() as Node3D
		var key := ""
		if host is Fixture.Post:
			key = "village"
			_check(host.has_node("BuildingCollision") == play, "deck_contacts")
		elif host.name == "Surface" and host.get_parent() is City:
			var city := host.get_parent() as City
			key = "capital"
			_check(city.has_node("SurfaceCollision") == play and city.has_node("CourtyardCollision") == play,
					"capital_contacts")
			result.street = _parts(host, "street")
			result.court = _parts(host.get_node("Courtyard"), "court")
			_check(result.street.shells == 5 and result.court.shells == 8, "original_homes")
		elif host.name == "Courtyard":
			key = "passage"
		elif host.has_meta("site"):
			key = host.get_meta("site").kind
			var solid := host.find_children("*", "StaticBody3D", false, false)
			_check((not solid.is_empty()) == play, key + "_contacts")
		else:
			continue
		_check(not result.has(key), "unique_" + key)
		result[key] = _parts(layer, key)
		hosts[key] = host
	return result


## Exclude transient wetness and lighting. Compare stable shader choices,
## tint sources and pane optics as well as the vertex and instance data.
func _finish(material: Material, label: String) -> Array:
	if material is StandardMaterial3D:
		_check(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
				and material.cull_mode == BaseMaterial3D.CULL_BACK
				and material.albedo_color.a > 0 and material.albedo_color.a < 1, label + "_glass")
		return [material.transparency, material.albedo_color, material.roughness, material.cull_mode]
	if material is ShaderMaterial and material.shader:
		return [material.shader.resource_path, material.get_shader_parameter("use_vertex_tint"),
				material.get_shader_parameter("joinery"), material.get_shader_parameter("joinery_uv"),
				material.get_shader_parameter("roughness_dry"), material.get_shader_parameter("roughness_wet")]
	_check(false, label + "_material")
	return []


func _parts(layer: Node3D, key: String) -> Dictionary:
	var parts := {}
	var shells := 0
	var panes := 0
	var fittings := 0
	for node in layer.get_children():
		if node is MeshInstance3D and node.name.begins_with("House_"):
			var mesh: ArrayMesh = node.mesh
			var rows := [node.transform]
			for surface in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surface)
				rows.append(hash(arrays))
				var material: Material = node.get_active_material(surface)
				rows.append(_finish(material, key + "_" + node.name + "_" + str(surface)))
				if material is StandardMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					panes += 1
			parts[node.name] = rows
			shells += 1
		elif node is MultiMeshInstance3D and node.name.begins_with("Furniture"):
			var poses := [node.transform, _finish(node.material_override, key + "_" + node.name)]
			var source: Mesh = node.multimesh.mesh
			for surface in source.get_surface_count():
				poses.append(hash(source.surface_get_arrays(surface)))
			for i in node.multimesh.instance_count:
				poses.append(node.multimesh.get_instance_transform(i))
				if node.multimesh.use_colors:
					poses.append(node.multimesh.get_instance_color(i))
				if node.multimesh.use_custom_data:
					poses.append(node.multimesh.get_instance_custom_data(i))
			parts[node.name] = poses
			fittings += node.multimesh.instance_count
	_check(panes > 0 and (key == "passage" or fittings > 0), "complete_" + key)
	print("WORLD ", key, " shells=", shells, " glazed=", panes, " furniture=", fittings)
	return {"shells": shells, "parts": parts, "mount": layer.global_transform}


func _installed_plans() -> Dictionary:
	var plans := {}
	var rules: Rules = island.pcg_plan
	var lots: Array = rules.buildings.filter(func(s): return s.get("full_size", false))
	route_seed = lots[0].seed
	street_plan = City.Surface.new()
	street_plan.courtyard_enabled = true
	street_plan.build(route_seed, true)
	court_plan = generator.generate(route_seed)
	_check_rest_stops()
	glazing = Glazing.new(root.world_3d)
	_inspect_windows(hosts.capital, street_plan.houses, true)
	_inspect_windows(hosts.passage, court_plan.houses, true)
	_inspect_windows(hosts.passage.get_node("Buildings"), court_plan.buildings.models)
	plans.capital = street_plan.buildings.models
	sites.plan = rules
	for site in rules.valley.sites:
		if site.kind != "ruins":
			# Only fetch poses. The live site already owns the pier colliders.
			plans[site.kind] = sites.valley(site, false).buildings.models
	var walled := district == "walled"
	var kind := "city" if walled else "village"
	var camp: Array = rules.buildings.filter(func(s): return s.kind == kind)
	if camp.size() != 1:
		_check(false, kind + "_placement")
		return plans
	var post := Fixture.Post.new()
	root.add_child(post)
	plans.village = post._build_camp(walled, camp[0].seed).buildings.models
	post.free()
	for key: String in plans:
		_inspect_windows(hosts[key].get_node("Buildings"), plans[key])
	return plans


func _check_rest_stops() -> void:
	var life := hosts.passage.get_node("DailyLife") as City.Life
	_check(court_plan.landings.size() == 8 and not life.workers.is_empty(), "court_landing_count")
	for worker in life.workers:
		var point := Vector2(worker.seat.x, worker.seat.z)
		for landing in court_plan.landings:
			_check(not landing.grow(City.Life.WORKER_RADIUS).has_point(point),
					"court_seat_" + worker.name + "_" + str(point))


func _inspect_windows(layer: Node3D, models: Array, original := false) -> void:
	for model in models:
		var home: City.Surface.House = model
		var placed := layer.get_node("House_" + home.id) as MeshInstance3D
		if not placed or not placed.transform.is_equal_approx(home.pose):
			_check(false, home.id + "_mounted_pose")
			continue
		for window in home.windows:
			var pose: Transform3D = placed.global_transform * window
			if not glazing.clear_pane(pose):
				_check(false, home.id + "_blocked_at_" + str(pose.origin))
			windows += 1
		if original or (model.room and model.door.x > 0):
			var clear := glazing.outlooks(home, layer.global_transform)
			_check(not clear.is_empty(), home.id + "_installed_outlook")
			if outlook_dir and (district != "walled" or layer.get_parent() is Fixture.Post):
				_check(not views.has(home.id), home.id + "_unique_view")
				views[home.id] = clear
			rooms += 1


## Use the longest unobstructed lower-storey view in each mounted room.
## This is a glass inspection camera. Walking uses the existing follow rig.
func _capture_outlooks() -> void:
	_check(views.size() == (13 if district == "walled" else 46), "outlook_count")
	var previous := root.get_camera_3d()
	var camera := Camera3D.new()
	camera.cull_mask = previous.cull_mask
	camera.fov = 72
	root.add_child(camera)
	camera.make_current()
	island.weather.set_review_hour(9.0)
	for id: String in views:
		var best := -1.0
		for pose: Transform3D in views[id]:
			var centre := pose * Vector3(0.079, -0.135, -0.11)
			var axis := pose.basis.z.normalized()
			var hit := glazing.cast(centre + axis * 0.02, centre + axis * 20)
			var depth := centre.distance_to(hit.position) if not hit.is_empty() else 20.0
			if depth > best:
				best = depth
				camera.global_position = centre - axis * 0.58
				camera.look_at(pose * Vector3(0, -0.04, -0.11))
		for frame in 4:
			await physics_frame
			RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		_check(image.save_png(outlook_dir.path_join(id + ".png")) == OK, id + "_outlook_image")
	print("OUTLOOKS ", views.size())
	camera.free()
	previous.make_current()


func _installed_routes(plans: Dictionary) -> void:
	var morning := district == "water" or "--morning" in OS.get_cmdline_user_args()
	island.weather.set_review_hour(9.0 if morning else 23.0)
	island.course.player_state.form_changed.connect(_changed_body)
	island.course.resources.died.connect(func(): _check(false, visit_id + "_died"))
	if district == "water":
		await _kitchen_entry()
		await _crawl_passage("courtyard_water", hosts.passage, Parcel.DRAIN_EXIT, Parcel.DRAIN_TURN)
		var rounds := 1
		if "--angles" in OS.get_cmdline_user_args():
			for yaw: int in WATER_ANGLES:
				await _kitchen_entry(yaw)
				await _crawl_passage("courtyard_water", hosts.passage, Parcel.DRAIN_EXIT, Parcel.DRAIN_TURN, yaw)
				rounds += 1
		_check(visits == rounds * 2, "both_water_passages")
		if water_view_dir:
			_check(water_images == rounds * (KITCHEN_FRAMES.size() + DRAIN_FRAMES.size()), "water_views")
			print("WATER_IMAGES ", water_images)
		return
	if district in ["", "capital"]:
		await _district("capital", hosts.capital, plans.capital)
	if district in ["", "stairs"] and match_lot == "":
		await _terrace(false)
		await _terrace(true)
	if district in ["", "abbey"] and match_lot == "":
		await _abbey_route()
	for site in sites.plan.valley.sites:
		if site.kind == "ruins" or district not in ["", site.kind]:
			continue
		var models: Array[House] = plans[site.kind]
		var entry_models := models
		if morning and site.kind == "mill":
			entry_models = models.filter(func(home: House): return home.style != "kitchen")
			for home in models:
				if home.style == "kitchen" and (not match_lot or home.id.begins_with(match_lot)):
					await _kitchen_entry()
		await _district(site.kind, hosts[site.kind], entry_models)
	if district in ["", "drain"] and match_lot == "":
		await _drain_route(hosts.mill)
	if district in ["", "village", "walled"]:
		await _district("walled" if district == "walled" else "village", hosts.village, plans.village)
	if district in ["", "street"] and match_lot == "":
		route_origin = hosts.capital.global_position + Vector3.UP * City.Surface.STREET
		var start: Vector2 = City.Surface.INN_LANE[0]
		await _spawn_walker(route_origin + Vector3(start.x, 0.6, start.y))
		await _walk_inn_lane(street_plan, cargo_mass)
		_remove_walker()
	if district in ["", "court"] and match_lot == "":
		route_origin = hosts.passage.global_position
		var inn: Vector2 = City.Surface.INN_LANE[-1]
		var entry := inn - Vector2(City.Surface.COURT_CENTER.x, City.Surface.COURT_CENTER.z)
		await _spawn_walker(route_origin + Vector3(entry.x, 0.6, entry.y))
		await _walk_courtyard(court_plan, entry, cargo_mass)
		_remove_walker()


## At work time the front door is locked. The only kitchen entrance for
## this run is the low side bay under the pantry, just as in test_mill_croft.
func _kitchen_entry(yaw := 0) -> void:
	var croft := hosts.mill.get_node("Croft") as Croft
	await _ticks(300)
	_check(croft.door.visible, "occupied_kitchen_lock")
	await _crawl_passage("kitchen_water", croft, Vector2(3.92, 0), Vector2(1.12, 0), yaw)


func _crawl_passage(label: String, place: Node3D, start: Vector2, goal: Vector2, yaw := 0) -> void:
	if yaw:
		label = "%d_%s" % [yaw, label]
	var pose := place.global_transform
	route_origin = pose.origin
	var eye := pose * Vector3(start.x, 0.68, start.y)
	var state: Node3D = island.course.player_state
	state.water_learned = true
	state.volume_ratio = 1.0
	state.spawn("water", eye)
	follow = island.camera
	var forward := pose * Vector3(goal.x, 0.68, goal.y) - eye
	follow.arrive(eye, eye + forward.rotated(Vector3.UP, deg_to_rad(yaw)))
	await _ticks(45)
	_check(state.form_id == "water", label + "_form")
	_start_observation(label)
	Input.action_press("crawl")
	if await _move_local(pose, goal.x, goal.y):
		_apply_cargo(cargo_mass)
		await _move_local(pose, start.x, start.y)
	Input.action_release("crawl")
	for i in 60:
		await physics_frame
		_observe(actor.body_center())
	var resting := place.to_local(actor.body_center())
	print("Water ", label, " recovered ", resting)
	_check(resting.y > 0.4 and Vector2(resting.x, resting.z).distance_to(start) < 0.18,
			label + "_recovery")
	_check_view(cargo_mass)
	_check(max_camera_step < 0.3 and max_turn_deg < 5.0, label + "_continuity")
	_remove_walker()


func _start_observation(id: String) -> void:
	super(id)
	outline = Framing.new()


func _observe(p: Vector3) -> void:
	super(p)
	outline.sample(follow, actor, p, visit_id.ends_with("_water"))
	if water_view_dir:
		_capture_water()


## Grass, ledges and other visual details are not all present in the physics
## world. Sample the live follow view without moving or replacing the camera.
func _capture_water() -> void:
	var marks := KITCHEN_FRAMES if visit_id.ends_with("kitchen_water") else DRAIN_FRAMES
	if samples not in marks:
		return
	RenderingServer.force_draw(false)
	var path := water_view_dir.path_join("%s-%03d.png" % [visit_id, samples])
	var saved := root.get_texture().get_image().save_png(path) == OK
	_check(saved, visit_id + "_frame_%03d" % samples)
	if saved:
		water_images += 1


func _check_view(cargo: float) -> void:
	super(cargo)
	print("SKIN ", visit_id, " samples=", outline.samples, " clipped=", outline.clipped,
			" edge_hidden=", outline.obscured, " peak=", outline.peak)
	_check(outline.samples == samples and outline.clipped == 0 and outline.obscured == 0,
			visit_id + "_surface_in_frame")


func _spawn_walker(eye: Vector3) -> void:
	var state: Node3D = island.course.player_state
	state.volume_ratio = 1.0
	state.spawn("primitive", eye)
	follow = island.camera
	await _ticks(42)


func _changed_body(_form: String, body: Node3D) -> void:
	# Damage can resize the soft body without ending a visit.
	actor = body


func _apply_cargo(mass: float) -> void:
	island.course.player_state.apply_load(mass)


func _remove_walker() -> void:
	# Production owns the body, actor inventory and camera.
	island.course.player_state.apply_load(0.0)


func _terrace(manor: bool) -> void:
	# From the low end of the same flights as test_kingdom_stairs. Walk the
	# narrow landing in front of the loggia and return down the same stairs.
	route_origin = hosts.capital.global_position
	var x := 16.28 if manor else 0.0
	var door := 13.6 if manor else x
	var foot := -8.3 if manor else -6.1
	var top := -11.56 if manor else -9.6
	var rear := -15.21 if manor else -12.83
	var level := City.Surface.TERRACE + 1.34 if manor else City.Surface.DAIS
	await _spawn_walker(route_origin + Vector3(x, 3, foot))
	follow.arrive(actor.body_center(), actor.body_center() + Vector3.FORWARD)
	await _ticks(12)
	_start_observation("manor_flight" if manor else "hall_flight")
	await _walk(Vector2(x, top))
	if manor:
		await _inn_turn(PI / 2)
		await _walk(Vector2(door, top))
		await _inn_turn(-PI / 2)
	await _walk(Vector2(door, rear))
	_check(absf(actor.body_center().y - route_origin.y - level - 0.55) < 0.3, visit_id + "_entered")
	_apply_cargo(cargo_mass)
	await _inn_turn(PI)
	await _walk(Vector2(door, top))
	if manor:
		await _inn_turn(PI / 2)
		await _walk(Vector2(x, top))
		await _inn_turn(-PI / 2)
	await _walk(Vector2(x, foot))
	_check(absf(actor.body_center().y - route_origin.y - City.Surface.TERRACE - 0.55) < 0.3, visit_id + "_returned")
	_check_view(cargo_mass)
	_check(max_camera_step < 0.3 and max_turn_deg < 5, visit_id + "_continuity")
	_remove_walker()


func _abbey_route() -> void:
	# Match the nave, side opening and crystal turn in test_abbey, with
	# the live follow camera and cargo on the uphill leg.
	route_origin = hosts.capital.global_position
	var aisle := City.Surface.ABBEY.x
	var ramp := City.Surface.CRYPT_X
	await _spawn_walker(route_origin + Vector3(aisle, 3.08, -6.65))
	follow.arrive(actor.body_center(), actor.body_center() + Vector3.FORWARD)
	await _ticks(12)
	_start_observation("abbey_crystal")
	await _walk(Vector2(aisle, -15))
	await _inn_turn(-PI / 2)
	await _walk(Vector2(ramp, -15))
	await _inn_turn(-PI / 2)
	await _walk(Vector2(ramp, 0.91))
	_check(actor.body_center().y - route_origin.y < -2.0, "abbey_crystal_reached")
	_apply_cargo(cargo_mass)
	await _inn_turn(PI)
	await _walk(Vector2(ramp, -15))
	await _inn_turn(PI / 2)
	await _walk(Vector2(aisle, -15))
	await _inn_turn(PI / 2)
	await _walk(Vector2(aisle, -6.65))
	_check(actor.body_center().y - route_origin.y > City.Surface.TERRACE, "abbey_returned")
	_check_view(cargo_mass)
	_check(max_camera_step < 0.3 and max_turn_deg < 5, "abbey_continuity")
	_remove_walker()


func _drain_route(mill: Node3D) -> void:
	route_origin = mill.global_position
	await _spawn_walker(mill.to_global(Vector3(5.13, 0.82, -5.3)))
	follow.arrive(actor.body_center(), actor.body_center() + Vector3.FORWARD)
	await _ticks(12)
	_start_observation("mill_drain_roundtrip")
	await _walk(Vector2(5.13, -9.48))
	await _inn_turn(-PI / 2)
	await _walk(Vector2(11.3, -9.48))
	await _inn_turn(-PI / 2)
	await _walk(Vector2(11.3, -5.3))
	_apply_cargo(cargo_mass)
	await _inn_turn(PI)
	await _walk(Vector2(11.3, -9.48))
	await _inn_turn(PI / 2)
	await _walk(Vector2(5.13, -9.48))
	await _inn_turn(PI / 2)
	await _walk(Vector2(5.13, -5.3))
	_check_view(cargo_mass)
	_check(max_camera_step < 0.3 and max_turn_deg < 5, "mill_drain_continuity")
	_remove_walker()
