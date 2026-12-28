extends "res://tests/slime_physics_fixture.gd"

const City = preload("res://scripts/gen/kingdom.gd")
const Library = preload("res://scripts/materials/material_library.gd")
const Block = preload("res://scripts/pcg/ember/commoners_block.gd")
const Rules = preload("res://scripts/gen/poi_regions.gd")
const Parcel = Block.Parcel
const Plan = Block.Plan
const Follow = preload("res://scripts/camera/camera_follow.gd")
const SEED := 2485

var generator := Block.new()
var route_origin := Vector3.ZERO
var route_seed := SEED


class Ground extends Node3D:
	var course := {"resources": null}

	func height_at(_x: float, _z: float) -> float:
		return 1.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capital" in args or "--inn" in args:
		await _capital("--unloaded" in args, "--inn" in args)
		print("PASS_CAPITAL_COURTYARD=", not _failed)
	elif args.size() == 1 and args[0] == "--plans":
		var kit := _parcel()
		if kit != null:
			_check_generation(kit)
		print("PASS_EMBER_PLANS=", not _failed)
	elif args.size() == 3:
		await _capture(args)
	else:
		if "--jumps" in args or "--all" in args:
			await _trials()
		if "--jumps" not in args:
			await _routes("--routes" in args or "--all" in args)
	quit(1 if _failed else 0)


func _capture(args: PackedStringArray) -> void:
	var library := Library.new()
	_check(library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood"]), "library")
	var kit: Parcel
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.scale = Vector3(36, 1, 30)
	ground.position.y = -0.5
	var grass := StandardMaterial3D.new()
	grass.albedo_color = City.Surface.MOSS
	ground.material_override = grass
	root.add_child(ground)
	if args[0] != "v1":
		ground.visible = false
		kit = _parcel()
		if kit == null:
			return
		var host := Node3D.new()
		root.add_child(host)
		kit.attach(host)
		City.Surface.bind(host, library)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("aec4d4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.48
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-42, -35, 0)
	if args[0] in ["follow", "follow_movie"]:
		if args[0] == "follow_movie":
			movie_folder = args[1]
		follow_folder = args[2]
		RenderingServer.render_loop_enabled = false
		await _routes(false)
		if movie_folder != "":
			_check(movie_frame == 140, "follow_movie")
		RenderingServer.render_loop_enabled = true
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 50
	if args[0] == "furniture":
		await _furniture_views(camera, kit, args)
		return
	if args[0] == "homes":
		await _home_views(camera, args)
		return
	var views := ["court", "balcony", "lane", "porch"]
	for i in 100:
		camera.position = Vector3(0, 25, 34).rotated(Vector3.UP, PI * i / 95.0)
		var target := Vector3.ZERO
		if i >= 96:
			camera.position = [Vector3(1, 3.3, 6), Vector3(-2, 4, 0),
					Vector3(-14, 1.2, 0), Vector3(2, 1.7, 1)][i - 96]
			target = [Vector3(0, 2.2, -9), Vector3(-9, 2.3, -8),
					Vector3(1, 2.4, 0), Vector3(-5, 2.2, 9)][i - 96]
		camera.look_at(target)
		await RenderingServer.frame_post_draw
		var file := args[1] + "/%03d.png" % i
		if i >= 96:
			file = args[2] + "/" + views[i - 96] + ".png"
		if root.get_texture().get_image().save_png(file) != OK:
			_failed = true
			return


func _furniture_views(camera: Camera3D, kit: Parcel, args: PackedStringArray) -> void:
	camera.fov = 66
	var seen := {}
	var index := 0
	for id in kit.plans:
		var lot: Transform3D = kit.lots[id]
		for item in kit.plans[id].furniture:
			if seen.has(item.asset) or item.asset not in ["table", "bench", "oven", "chest", "cupboard", "bed", "counter"]:
				continue
			seen[item.asset] = true
			var box: AABB = item.box
			var target := box.get_center()
			target.y += 0.1
			print("view ", item.asset, " ", id, " ", target)
			for i in 12:
				var angle := (i - 5.5) * 0.057
				var delta := Vector3(-item.side * 1.47, 0.62, 0).rotated(Vector3.UP, angle)
				camera.position = lot * (target + delta)
				camera.look_at(lot * target)
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				if shot.save_png(args[1] + "/%03d.png" % index) != OK:
					_failed = true
					return
				if i == 5:
					_check(shot.save_png(args[2] + "/" + item.asset + ".png") == OK, item.asset)
				index += 1
	_check(seen.size() == 7, "furniture_views")


func _home_views(camera: Camera3D, args: PackedStringArray) -> void:
	camera.fov = 75
	for i in 144:
		var t := (i % 72) / 71.0
		var south := i >= 72
		var pose := Transform3D(Basis(Vector3.UP, PI if south else 0.0),
				Vector3(-5.5, 0, 10.9) if south else Vector3(12.5, 0, -12.45))
		var climb := smoothstep(0.53, 0.93, t) if south else 0.0
		var local := Vector3(1.25 * smoothstep(0.38, 0.53, t) if south else 0.0,
				1.18 + climb * 2.1, 5.6 - 4.45 * smoothstep(0, 0.52, t) - 2.45 * climb)
		camera.position = pose * local
		var yaw := 0.0 if south else PI * smoothstep(0.52, 1.0, t)
		camera.look_at(camera.position + pose.basis * Vector3(sin(yaw), -0.22, -cos(yaw)))
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot.save_png(args[1] + "/%03d.png" % i) != OK:
			_failed = true
			return
		if i in [6, 50, 71, 78, 119, 143]:
			_check(shot.save_png(args[2] + "/view-%03d.png" % i) == OK, "still")


func _trials() -> void:
	_check(Engine.physics_ticks_per_second == 60, "trial_clock")
	for held in [3, 21, 40]:
		await _jump(held, 0.6, 0, 0, 5, 1, 0)
	for held in [21, 40]:
		for distance in [0.5, 0.6, 0.7]:
			for rise in ([0.2, 0.25, 0.3, 0.35] if held == 21 else [0.25]):
				await _jump(held, distance, rise, 0, 4, 1, 0)
	for specimen in [[0.4, 1.1, 1.0, 0.0], [0.4, 4, 1.0, 0.0], [0.8, 4, 0.8, 0.0],
			[0.8, 4, 1.2, 0.0], [0.8, 4, 1.0, 0.35]]:
		await _jump(21, 0.6, 0.2, specimen[0], specimen[1], specimen[2], specimen[3])
	print("PASS_EMBER_TRIALS=", not _failed)


func _jump(held: int, approach: float, rise: float, gap: float, depth: float, volume: float, load_kg: float) -> void:
	var start := _add_floor(Vector3(0, -0.5, 3), Vector3(4, 1, 6))
	var end := _add_floor(Vector3(0, rise - 0.5, -gap - depth / 2), Vector3(4, 1, depth))
	var yard := _add_floor(Vector3(0, -1.5, 0), Vector3(5, 1, 16))
	var body := WaterForm.new()
	body.setup(Profiles.load_form("primitive"), Vector3(0, 0.65, approach), Vector3.ZERO, volume, {})
	root.add_child(body)
	body.set_cargo_load(load_kg)
	await _ticks(60)
	Input.action_press("jump")
	await _ticks(held)
	Input.action_press("move_forward")
	Input.action_release("jump")
	var peak := -INF
	var drive := true
	for tick in 135:
		await physics_frame
		var belly := INF
		for p in body.body_surface_points():
			belly = minf(belly, p.y)
		peak = maxf(peak, belly)
		if drive and (body.body_center().z < -gap - minf(depth * 0.5, 1.15) or tick == 68):
			drive = false
			Input.action_release("move_forward")
	# Wait through the soft body oscillation for a settled contact sample.
	for tick in 60:
		if body._slime.is_grounded() and absf(body.body_velocity().y) < 0.1:
			break
		await physics_frame
	var settled := body.body_center()
	var stable: bool = body._slime.is_grounded() and absf(body.body_velocity().y) < 0.1
	Input.action_press("move_forward")
	await _ticks(36)
	Input.action_release("move_forward")
	for tick in 12:
		if body._slime.is_grounded():
			break
		await physics_frame
	var exit := body.body_center()
	var success: bool = stable and settled.z < -gap and exit.z > -gap - depth and exit.z < settled.z - 0.1 \
			and exit.y > rise + 0.25 and body._slime.is_grounded()
	print("JUMP ", [held, approach, rise, gap, depth, volume, load_kg], " peak=%.3f" % peak,
			" stable=", stable, " rest=", settled, " exit=", exit, " supported=", success)
	if rise == 0.0:
		_check(success, "flat_exit_%d" % held)
	if not is_finite(peak) or not exit.is_finite() or exit.y < -1:
		_failed = true
	body.free()
	start.free()
	end.free()
	yard.free()
	await _ticks(2)


func _parcel() -> Parcel:
	var kit := generator.generate(SEED)
	if kit == null:
		_failed = true
		push_error(generator.error)
	return kit


var actor: WaterForm
var follow_folder := ""
var movie_folder := ""
var movie_frame := 0
var visit_id := ""
var follow: Follow
var samples := 0
var occluded := 0
var outside := 0
var cropped := 0
var nearest := INF
var max_camera_step := 0.0
var max_turn_deg := 0.0
var last_rotation := Quaternion.IDENTITY
var last_camera := Vector3.ZERO
var clearance := Vector2(4, 1.7).length()


func _start_observation(id: String) -> void:
	visit_id = id
	samples = 0
	occluded = 0
	outside = 0
	cropped = 0
	nearest = INF
	max_camera_step = 0.0
	max_turn_deg = 0.0


func _check_view(cargo: float) -> void:
	print("follow ", visit_id, " cargo=", cargo, " samples=", samples,
			" hidden=", occluded, " offscreen=", outside,
			" cropped=", cropped, " nearest=", nearest, " max_step=", max_camera_step,
			" max_turn_deg=", max_turn_deg)
	_check(samples > 0 and occluded == 0 and outside == 0 and cropped == 0, "visibility_" + visit_id)


func _apply_cargo(mass: float) -> void:
	actor.set_cargo_load(mass)


func _visit(kit: Parcel, id: String, cargo: float) -> bool:
	var lot: Transform3D = kit.lots[id]
	var plan: Plan = kit.plans[id]
	var x := lot.origin.x
	var side := signf(x)
	var route: Array[Vector2] = []
	if lot.origin.z < 0:
		var lane := 4.33 if absf(x) < 9 else (11.93 if side < 0 else 13.56)
		if absf(x) < 9:
			route.append(Vector2(side * 1.8, -6.1))
			route.append(Vector2(side * lane, -6.1))
		else:
			route.append(Vector2(side * lane, 0))
		if x > 9:
			# Turn in front of the posts, not between a post and the wall.
			route.append(Vector2(lane, -8.08))
			route.append(Vector2(x, -8.08))
		else:
			route.append(Vector2(side * lane, -9.56))
	elif absf(x) > 9:
		route.append(Vector2(side * 10, 0))
		route.append(Vector2(side * 10, 6.72))
		route.append(Vector2(x, 6.72))
	else:
		if side > 0:
			route.append(Vector2(1.75, 6.5))
			route.append(Vector2(x, 6.57))
		else:
			route.append(Vector2(side * 5.35, 0))
	var local := [Vector2(0, 2.92), Vector2(0, 1.29), Vector2(0, -0.93)]
	if plan.stair_x:
		local = [Vector2(0, 2.92), Vector2(0, 1.12), Vector2(plan.stair_x, 1.3),
				Vector2(plan.stair_x, -1.41), Vector2(0, -1.41), Vector2(0, 0.32)]
	for point: Vector2 in local:
		var world := lot * Vector3(point.x, 0, point.y)
		route.append(Vector2(world.x, world.z))
	_start_observation(id)
	follow._orbit_yaw = lot.basis.get_euler().y
	print("seed=", route_seed, " lot=", id, " role=", plan.role, " stair=", plan.stair_x)
	for goal in route:
		if not await _walk(goal):
			return false
	var level := Plan.RISE if plan.stair_x else 0.0
	_check(absf(actor.body_center().y - route_origin.y - level - 0.55) < 0.3, id + "_level")
	for i in 60:
		follow._orbit_yaw += PI / 60
		await physics_frame
		_observe(actor.body_center())
	_apply_cargo(cargo)
	route.pop_back()
	route.reverse()
	route.append(Vector2.ZERO)
	for goal in route:
		if not await _walk(goal):
			return false
	_apply_cargo(0)
	_check_view(cargo)
	_check(max_camera_step < 0.3, "porch_camera_" + id)
	_check(max_turn_deg < 5.0, "porch_turn_" + id)
	return true


func _check_plans(kit: Parcel) -> void:
	_check(kit.plans.size() == 8 and kit.plans["-1_1_0"].stair_x != 0, "eight_homes_and_loft")
	var ids := kit.plans.keys()
	ids.reverse()
	var copy := Plan.new()
	var repaired := Plan.new()
	for id in ids:
		var original: Plan = kit.plans[id]
		_check(copy.build(kit.pool, SEED, id, original.width, original.height)
				and original.furniture == copy.furniture and original.partition == copy.partition
				and original.reserved == copy.reserved and original.retries == copy.retries
				and original.stair_x == copy.stair_x and original.role == copy.role, "reverse_" + id)
		_check(repaired.build(kit.pool, SEED, id, original.width, original.height, true)
				and repaired.retries > 0 and repaired.retries <= 12, "repair_" + id)
		for item in repaired.furniture:
			for region in repaired.reserved:
				if region.intersects(item.box):
					_check(false, "repair_conflict_" + id)


func _check_generation(kit: Parcel) -> void:
	_check_plans(kit)
	_check_inn_generation(kit.pool)
	var samples := kit.samples.duplicate(true)
	for detail in [76, 173, 2026]:
		var alternative := generator.generate(detail)
		_check(alternative != null, "clear_streets_%d" % detail)
		if alternative == null:
			push_error(generator.error)
			return
		var layout_changed := false
		var decor_changed := false
		for id in kit.plans:
			var a: Plan = kit.plans[id]
			var b: Plan = alternative.plans[id]
			layout_changed = layout_changed or a.partition != b.partition or a.stair_x != b.stair_x
			decor_changed = decor_changed or a.furniture != b.furniture
		_check(layout_changed and decor_changed, "varied_rooms_%d" % detail)
		_check(alternative.houses[0].contacts != kit.houses[0].contacts,
				"varied_houses_%d" % detail)
	var blocked := generator.generate(SEED, true)
	print("Forced obstruction ", generator.error)
	_check(blocked == null and "court -> east" in generator.error and str(SEED) in generator.error,
			"blocked_entry")
	var replay := _parcel()
	if replay == null:
		return
	_check(generator.error.is_empty() and kit != replay and kit.pool == replay.pool
			and kit.pool.mesh("table", 0) == replay.pool.mesh("table", 0), "shared_furniture_pool")
	_check(kit.samples == samples and replay.samples == samples and kit.lots == replay.lots
			and kit.trees == replay.trees and kit.lanterns == replay.lanterns
			and kit.paving == replay.paving and kit.motion.joints.size() == replay.motion.joints.size(),
			"parcel_rebuild")
	_check(kit.stairs == replay.stairs and kit.ramps == replay.ramps
			and kit.solid_chunks() == replay.solid_chunks(), "parcel_collision_rebuild")
	_check(kit._groups.keys() == replay._groups.keys(), "parcel_batch_keys")
	for key in kit._groups:
		if not replay._groups.has(key) or kit._groups[key].poses != replay._groups[key].poses \
				or kit._groups[key].tints != replay._groups[key].tints:
			_check(false, "parcel_batch_" + key)
	# Inject a real solid after planning to exercise the final assembled check.
	replay.frame = replay.lots["-1_1_0"]
	replay._box(Vector3(0, 0.5, 2.1), Vector3(1.6, 1, 0.25), City.Surface.STONE)
	_check(not replay._clear_homes(SEED) and "-1_1_0" in replay.error
			and "door -> room" in replay.error and kit._clear_homes(SEED), "sealed_threshold")


func _check_inn_generation(pool: Plan.Furniture) -> void:
	var original := City.Surface.new()
	original.pool = pool
	original._lane_homes(SEED)
	for detail in [76, 173, 2026, SEED]:
		var rebuilt := City.Surface.new()
		rebuilt.pool = pool
		rebuilt._lane_homes(detail)
		_check(rebuilt.plans.size() == 5 and rebuilt.weather_cover.size() >= 5,
				"inn_generated_%d" % detail)
		for plan: Plan in rebuilt.plans.values():
			_check(plan.furniture.size() >= 2 and plan.reserved[0].size.x >= Vector3(1.38, 0, 0).x,
					"inn_furnished_%d" % detail)
		var same_shell := original.houses[0].contacts == rebuilt.houses[0].contacts
		_check(same_shell == (detail == SEED) and (original.samples == rebuilt.samples) == same_shell,
				"inn_repeatability_%d" % detail)


func _capital(unloaded: bool, inn_only: bool) -> void:
	var ground := Ground.new()
	root.add_child(ground)
	var rules := Rules.new()
	var library := Library.new()
	_check(rules.read_file(Rules.WORLD) and rules.generate(ground.height_at, 0), "world_plan")
	_check(library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood",
			"beach_bark", "beach_frond"]), "capital_materials")
	var cities := rules.buildings.filter(func(b): return b.get("full_size", false))
	_check(cities.size() == 1 and cities[0].get("courtyard", false), "one_capital")
	if _failed:
		return
	var site: Dictionary = cities[0]
	_check_capital_region(rules, site, ground)
	route_seed = site.seed
	var kit := generator.generate(route_seed)
	_check(kit != null and kit.plans.size() == 8, "capital_homes")
	if _failed:
		return
	var weather := City.WeatherState.new()
	weather.air.wind_speed = 0.0
	var preview := City.new()
	ground.add_child(preview)
	preview.build_site(site, library, weather, false)
	var city := City.new()
	ground.add_child(city)
	city.build_site(site, library, weather, true)
	if inn_only:
		await _inn_lane(city, preview, unloaded)
		ground.free()
		return
	var block := city.get_node_or_null("Surface/Courtyard") as Node3D
	var model := preview.get_node_or_null("Surface/Courtyard") as Node3D
	_check(block != null and model != null, "both_surfaces")
	if _failed:
		return
	_check_houses(block, model, kit)
	route_origin = block.global_position
	var center := Vector2(route_origin.x, route_origin.z)
	_check(site.bounds.encloses(Rect2(center - City.Surface.COURT_HALF, City.Surface.COURT_HALF * 2))
			and rules.masked(center + Vector2.LEFT * 17), "reserved_court")
	_check(block.position == model.position and city.position == site.center + Vector3.UP * City.Surface.LIFT
			and preview.find_children("*", "StaticBody3D", true, false).is_empty(), "preview_no_physics")
	var count := 0
	for batch in block.get_children():
		if batch is MultiMeshInstance3D and batch.name.begins_with("Furniture"):
			count += batch.multimesh.instance_count
			var other := model.get_node_or_null(NodePath(batch.name)) as MultiMeshInstance3D
			_check(other != null and other.multimesh.instance_count == batch.multimesh.instance_count,
					"preview_" + batch.name)
	_check(count == kit.samples.size() and count > 0, "capital_furniture")
	_check(_placed_contacts(city, block, kit), "capital_furniture_contacts")
	for cover in kit.weather_cover:
		_check_cover(city, block.global_transform * cover)
	preview.free()
	if _failed:
		return
	var inn: Vector2 = City.Surface.INN_LANE[-1]
	var entry := inn - Vector2(City.Surface.COURT_CENTER.x, City.Surface.COURT_CENTER.z)
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("primitive"), route_origin + Vector3(entry.x, 0.6, entry.y), Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	follow = Follow.new()
	follow.follow_form(actor, Profiles.load_form("primitive").camera)
	root.add_child(follow)
	follow.make_current()
	await _walk_courtyard(kit, entry, 0.0 if unloaded else 0.35)
	follow.free()
	follow = null
	actor.free()
	ground.free()


## Also driven by the installed player and camera in test_settlement_world.
func _walk_courtyard(kit: Parcel, entry: Vector2, cargo: float) -> void:
	follow.arrive(actor.body_center(), route_origin)
	_start_observation("west_gate_in")
	if not await _walk(Vector2.ZERO):
		return
	_check(absf(actor.body_center().y - route_origin.y - 0.55) < 0.3, "inn_lane_to_court")
	_check_view(0.0)
	for id in kit.lots:
		if not await _visit(kit, id, cargo):
			return
	_apply_cargo(cargo)
	follow.arrive(actor.body_center(), route_origin + Vector3(entry.x, 0, entry.y))
	_start_observation("west_gate_out")
	_check(await _walk(entry) and absf(actor.body_center().y - route_origin.y - 0.55) < 0.3, "court_to_inn_lane")
	_check_view(cargo)


func _inn_lane(city: City, preview: City, unloaded: bool) -> void:
	var kit := City.Surface.new()
	kit.pool = generator.furniture_pool()
	kit._lane_homes(route_seed)
	_check_houses(city._ground, preview._ground, kit)
	_check(kit.plans.size() == 5 and kit.samples.size() >= 10, "inn_five_homes")
	_check(_placed_contacts(city, city._ground, kit), "inn_furniture_contacts")
	for cover in kit.weather_cover:
		_check_cover(city, city.global_transform * cover)
	for host in [city, preview]:
		var count := 0
		for batch in host._ground.get_children():
			if batch is MultiMeshInstance3D and batch.name.begins_with("Furniture"):
				count += batch.multimesh.instance_count
		_check(count == kit.samples.size(), "inn_furniture_%d" % count)
	_check(preview.find_children("*", "StaticBody3D", true, false).is_empty(), "inn_preview")
	preview.free()
	if _failed:
		return
	route_origin = city.global_position + Vector3.UP * City.Surface.STREET
	await physics_frame
	for id in kit.plans:
		var plan: Plan = kit.plans[id]
		var pose := city.global_transform * plan.pose
		_check(_room_clear(city, kit, plan, pose), "inn_free_of_other_buildings_" + id)
		for x in [-0.66, 0.0, 0.66, -1.14, 1.14]:
			var foot := Vector3(x, 0.26, plan.depth / 2)
			var ray := PhysicsRayQueryParameters3D.create(
					pose * (foot + Vector3.FORWARD * 0.25), pose * (foot + Vector3.BACK * 0.12), PhysicsLayers.WORLD)
			var clear := root.world_3d.direct_space_state.intersect_ray(ray).is_empty()
			_check(clear == (absf(x) < 0.82), "inn_%s_threshold_%s" % [id, x])
	var start: Vector2 = City.Surface.INN_LANE[0]
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("primitive"), route_origin + Vector3(start.x, 0.6, start.y), Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	follow = Follow.new()
	follow.follow_form(actor, Profiles.load_form("primitive").camera)
	root.add_child(follow)
	follow.make_current()
	await _walk_inn_lane(kit, 0.0 if unloaded else 0.35)
	follow.free()
	actor.free()


func _walk_inn_lane(kit: City.Surface, cargo: float) -> void:
	var lane := City.Surface.INN_LANE.duplicate()
	follow.arrive(actor.body_center(), actor.body_center() + Vector3.LEFT)
	_start_observation("inn_westbound")
	for point: Vector2 in lane:
		if not await _walk(point):
			return
	_check_view(0.0)
	for id: String in ["west", "rear", "uphill", "east", "corner"]:
		var plan: Plan = kit.plans[id]
		var door := plan.pose * Vector3(0, 0, plan.depth / 2)
		var crossing := City.Surface.lane(lane).get_closest_point(Vector2(door.x, door.z))
		var target := plan.pose * Vector3(0, 0, plan.reserved[0].position.z + 0.61)
		print("inn lot=", id, " role=", plan.role, " target=", target)
		_start_observation("inn_" + id)
		if not await _walk(crossing):
			return
		var yaw := plan.pose.basis.get_euler().y - atan2(follow.offset.x, follow.offset.z)
		var turn := angle_difference(follow._orbit_yaw, yaw)
		await _inn_turn(turn)
		if not await _walk(Vector2(door.x, door.z)) or not await _walk(Vector2(target.x, target.z)):
			return
		_check(absf(actor.body_center().y - route_origin.y - 0.55) < 0.3, id + "_level")
		await _inn_turn(PI)
		_apply_cargo(cargo)
		if not await _walk(Vector2(door.x, door.z)) or not await _walk(crossing):
			return
		_check_view(cargo)
		_check(max_camera_step < 0.3 and max_turn_deg < 5.0, "inn_camera_" + id)
		_apply_cargo(0)
	_start_observation("inn_eastbound")
	_apply_cargo(cargo)
	lane.reverse()
	for point: Vector2 in lane:
		if not await _walk(point):
			return
	_check_view(cargo)


func _inn_turn(angle: float) -> void:
	for i in 60:
		follow._orbit_yaw += angle / 60
		await physics_frame
		_observe(actor.body_center())


func _check_houses(play: Node3D, preview: Node3D, kit: City.Surface) -> void:
	for home in kit.houses:
		var path := NodePath("House_" + home.id)
		var a := play.get_node_or_null(path) as MeshInstance3D
		var b := preview.get_node_or_null(path) as MeshInstance3D
		_check(a != null and b != null and a.transform == home.pose and b.transform == home.pose
				and a.mesh.get_faces() == b.mesh.get_faces(), "same_house_" + home.id)


func _room_clear(city: City, kit: City.Surface, plan: Plan, pose: Transform3D) -> bool:
	# Query the full room including the space behind the furniture. The
	# street route alone cannot catch a tower protruding into a bed.
	var body := city.get_node("SurfaceCollision") as StaticBody3D
	var first_item := body.get_child_count() - kit.samples.size()
	var volume := BoxShape3D.new()
	volume.size = Vector3(plan.width - 0.44, 1.8, plan.depth - 0.44)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = volume
	query.transform = pose.translated_local(Vector3(0, 1, 0))
	query.collision_mask = PhysicsLayers.WORLD
	for hit in root.world_3d.direct_space_state.intersect_shape(query, 64):
		if hit.collider != body or hit.shape < first_item:
			print("room intrusion ", hit.collider, " shape=", hit.shape)
			return false
	return true


func _check_capital_region(rules: Rules, site: Dictionary, ground: Ground) -> void:
	var local := Rules.new()
	var zone: Dictionary = rules.regions.filter(func(r): return r.id == site.region_id)[0].duplicate()
	zone.rx = 35
	zone.rz = 32
	local.world_seed = rules.world_seed
	local.regions.append(zone)
	_check(local.generate(ground.height_at, 0) and local.buildings.is_empty()
			and not local.results[zone.id].blocked.is_empty(), "reject_clipped_court")
	zone.erase("courtyard")
	_check(local.generate(ground.height_at, 0) and local.buildings.size() == 1, "legacy_capital")
	if local.buildings.size() == 1:
		var old: Dictionary = local.buildings[0]
		_check(old.center == site.center and old.gate == site.gate and old.seed == site.seed
				and not old.has("courtyard") and old.bounds.size == Vector2(49, 42.25), "stable_gate")


func _placed_contacts(city: City, block: Node3D, kit: City.Surface) -> bool:
	var body := city.get_node_or_null(NodePath(block.name + "Collision")) as StaticBody3D
	if body == null or body.get_child_count() < kit.samples.size():
		return false
	# The surface appends one triangle soup per placement after the shell.
	var first := body.get_child_count() - kit.samples.size()
	var contacts := kit.pool.contacts(kit.samples)
	for i in contacts.size():
		var collider := body.get_child(first + i) as CollisionShape3D
		var shape := collider.shape as ConcavePolygonShape3D
		if not shape or shape.get_faces() != block.transform * contacts[i]:
			return false
	return true


func _check_cover(city: City, cover: AABB) -> void:
	if not city.weather_cover.has(cover):
		_check(false, "missing roof cover " + str(cover))


func _routes(extended: bool) -> void:
	var kit := _parcel()
	if kit == null:
		return
	_check_generation(kit)
	if _failed:
		return
	var host := City.new()
	root.add_child(host)
	host.add_child(host._ground)
	host._build_solids(host._ground, kit.solid_chunks())
	host._build_solids(host._ground, City.flight_chunks(kit.stairs)).add_to_group("stair_flights")
	host._build_solids(host._ground, City.flight_chunks(kit.ramps)).add_to_group("grip_ramps")
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("primitive"), Vector3.UP * 0.6, Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	var porch: Transform3D = kit.lots["-1_0_0"]
	var across_lamp := PhysicsRayQueryParameters3D.create(
			porch * Vector3(0.8, 1.64, 2.54), porch * Vector3(1.3, 1.64, 2.54), PhysicsLayers.WORLD)
	_check(not root.world_3d.direct_space_state.intersect_ray(across_lamp).is_empty(), "porch_lamp")
	var args := OS.get_cmdline_user_args()
	var visit_mode := not args.is_empty() and args[0] in ["--homes", "--unloaded", "--visibility"]
	if visit_mode or extended or follow_folder != "":
		follow = Follow.new()
		follow.follow_form(actor, Profiles.load_form("primitive").camera)
		root.add_child(follow)
		follow.make_current()
		var single := visit_mode and args.size() == 2
		if single and not kit.lots.has(args[1]):
			_check(false, "unknown_lot")
			return
		for id in kit.lots:
			if follow_folder != "" and id not in ["-1_1_0", "1_0_1"]:
				continue
			if single and args[1] != id:
				continue
			if not await _visit(kit, id, 0.0 if "--unloaded" in args else 0.35):
				return
		follow.free()
		follow = null
		clearance = Vector2(4, 1.7).length()
		print("PASS_HOMES=", not _failed)
		if not extended:
			return
	for key in Parcel.ENTRIES:
		if not await _walk(Parcel.ENTRIES[key]):
			return
		actor.set_cargo_load(0.35)
		if not await _walk(Vector2.ZERO):
			return
		actor.set_cargo_load(0)
	print("Main lane camera clearance=", clearance)
	_check(clearance > 1, "street_camera")
	if not extended:
		actor.free()
		host.free()
		return
	for p in [Vector2(4, 2.5), Vector2(4, -2.5), Vector2(-4, -2.5), Vector2(-4, 2.5),
			Vector2(4, 2.5), Vector2.ZERO, Vector2(-6.5, 0), Vector2(-6.5, -7.6), Vector2(-10, -7.6), Vector2(-10, 0),
			Vector2(-10, -7.6), Vector2(-11.0, -7.6)]:
		if not await _walk(p):
			return
		if p.y < -7:
			_check(actor.body_center().y > 1.8, "balcony")
	Input.action_press("move_left")
	Input.action_press("jump")
	await _ticks(3)
	Input.action_release("jump")
	await _ticks(40)
	Input.action_release("move_left")
	await _ticks(150)
	print("Missed jump ", actor.body_center())
	_check(actor.body_center().y < 1, "yard_landing")
	if not await _walk(Vector2(-11.93, -2)) or not await _walk(Vector2.ZERO):
		return
	for p in [Vector2(6.75, 0), Vector2(6.75, -7.1), Vector2(6.75, 0), Vector2(0, 0),
			Vector2(-5.5, 0), Vector2(-5.5, 7.8), Vector2(-5.5, 0)]:
		if not await _walk(p):
			return
		if p.y < -7:
			_check(actor.body_center().y < -0.4, "cellar")
	actor.free()
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("water"), Vector3(5, 0.6, 4.5), Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	Input.action_press("crawl")
	var entered := await _walk(Vector2(9, 4.5))
	var left := entered and await _walk(Vector2(5, 4.5))
	Input.action_release("crawl")
	_check(left, "water_drain")
	if left:
		await _ticks(60)
		var resting := actor.body_center()
		print("Water recovered ", resting)
		_check(resting.y > 0.4 and Vector2(resting.x, resting.z).distance_to(Parcel.DRAIN_EXIT) < 0.18,
				"water_drain_recovery")
	actor.free()
	host.free()
	print("PASS_EMBER_BLOCK=", not _failed)


func _observe(p: Vector3) -> void:
	samples += 1
	if follow_folder != "":
		var marks := [1030, 1100, 1180, 1250, 1330, 1410] if visit_id == "1_0_1" else [
				555, 630, 710, 840, 950, 1050, 1130, 1230, 1280, 1380, 1490]
		var start := 1040 if visit_id == "1_0_1" else 550
		var count := 40 if visit_id == "1_0_1" else 100
		var record := movie_folder != "" and samples >= start and samples < start + count * 10 and samples % 10 == 0
		if samples in marks or record:
			RenderingServer.force_draw(false)
			var shot := root.get_texture().get_image()
			if samples in marks:
				var file := "%s/%s-%04d.png" % [follow_folder, visit_id, samples]
				_check(shot.save_png(file) == OK, file)
			if record:
				if shot.save_jpg(movie_folder + "/%03d.jpg" % movie_frame, 0.95) != OK:
					_failed = true
				movie_frame += 1
	var eye := follow.global_position
	var rotation := follow.global_basis.get_rotation_quaternion()
	if samples > 1:
		if rad_to_deg(last_rotation.angle_to(rotation)) >= 5.0:
			print("camera turn ", visit_id, " frame=", samples, " actor=", p - route_origin,
					" from=", last_camera - route_origin, " to=", eye - route_origin,
					" clearance=", follow._clearance)
		max_turn_deg = maxf(max_turn_deg, rad_to_deg(last_rotation.angle_to(rotation)))
		nearest = minf(nearest, p.distance_to(eye))
		max_camera_step = maxf(max_camera_step, eye.distance_to(last_camera))
		if eye.distance_to(last_camera) >= 0.3 and visit_id.begins_with("inn_"):
			print("camera jump ", visit_id, " frame=", samples, " actor=", p - route_origin,
					" from=", last_camera - route_origin, " to=", eye - route_origin)
	last_camera = eye
	last_rotation = rotation
	var sight := PhysicsRayQueryParameters3D.create(eye, p, PhysicsLayers.WORLD, [actor.body_rid()])
	if not root.world_3d.direct_space_state.intersect_ray(sight).is_empty():
		occluded += 1
	if not follow.is_position_in_frustum(p):
		outside += 1
	for axis: Vector3 in [follow.global_basis.x, follow.global_basis.y]:
		if not follow.is_position_in_frustum(p + axis * 0.45) or not follow.is_position_in_frustum(p - axis * 0.45):
			cropped += 1
			break


func _walk(goal: Vector2) -> bool:
	goal += Vector2(route_origin.x, route_origin.z)
	var hidden_before := occluded
	var outside_before := outside
	var ok := false
	var ticks := 0
	for tick in 1500:
		ticks = tick
		await physics_frame
		var p := actor.body_center()
		if follow:
			_observe(p)
		var diff := goal - Vector2(p.x, p.z)
		if diff.length() < 0.18:
			ok = true
			break
		var d := diff.normalized()
		var eye := p + Vector3(-d.x * 4, 1.7, -d.y * 4)
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, eye, PhysicsLayers.WORLD))
		if not hit.is_empty():
			clearance = minf(clearance, p.distance_to(hit.position))
		if follow:
			var input := follow.movement_basis().inverse() * Vector3(d.x, 0, d.y)
			d = Vector2(input.x, input.z)
		for pair in [["move_right", d.x], ["move_left", -d.x], ["move_back", d.y], ["move_forward", -d.y]]:
			if pair[1] > 0.01:
				Input.action_press(pair[0], pair[1])
			else:
				Input.action_release(pair[0])
	for action in ["move_right", "move_left", "move_back", "move_forward"]:
		Input.action_release(action)
	if follow and (occluded > hidden_before or outside > outside_before):
		print("camera -> ", goal, " hidden=", occluded - hidden_before, " outside=", outside - outside_before)
	print("route ", goal, " ticks=", ticks, " end=", actor.body_center())
	if not ok:
		_failed = true
		push_error("seed=%d failed to reach %s" % [route_seed, goal])
	return ok
