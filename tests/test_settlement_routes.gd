extends "res://tests/test_kingdom_ember_block.gd"

## Walk the mounted kits with the production actor, movement basis and follow
## targets. The common courtyard fixture owns per-frame visibility checks.
const Fixture := preload("res://tests/settlement_fixture.gd")
const House := City.Surface.Buildings.House
var sites := Fixture.new()
var library := Library.new()
var visits := 0
var observed := 0
var cargo_mass := 0.35
var district := ""
var match_lot := ""


func _run() -> void:
	if not sites.load_world() or not library.load_config(Library.CONFIG_PATH,
			["outpost_masonry", "outpost_wood", "beach_bark", "beach_frond"]):
		quit(1)
		return
	_options()
	if district in ["", "capital"]:
		var ground := Ground.new()
		root.add_child(ground)
		var city := City.new()
		ground.add_child(city)
		city.courtyard_enabled = true
		var weather := City.WeatherState.new()
		weather.air.wind_speed = 0.0
		city.preview(Vector3.UP * City.Surface.LIFT, sites.detail, library, weather, true, true)
		var kit := City.Surface.new()
		kit.build(sites.detail, true)
		await _district("capital", city._ground, kit.buildings.models)
		ground.free()
	for site in sites.plan.valley.sites:
		if site.kind == "ruins" or district not in ["", site.kind]:
			continue
		var host := Node3D.new()
		root.add_child(host)
		var kit := sites.valley(site, true)
		kit.finish(host, library)
		var pad := _add_floor(Vector3.DOWN/2, Vector3(site.bounds.size.x, 1, site.bounds.size.y))
		await _district(site.kind, host, kit.buildings.models)
		pad.free()
		host.free()
	for name: String in ["village", "walled"]:
		if district not in ["", name]:
			continue
		var host := Fixture.Post.new()
		root.add_child(host)
		var kit := sites.deck(host, name == "walled", true)
		host.bind_weather(library)
		await _district(name, host, kit.buildings.models)
		host.free()
	_check(visits > 0, "settlement_routes_selected")
	if district == "" and match_lot == "":
		_check(visits == 46, "all_district_doors")
	print("SETTLEMENT visits=", visits, " observed=", observed, " cargo=", cargo_mass)
	print("PASS_SETTLEMENT_ROUTES=", not _failed)
	quit(1 if _failed else 0)


func _options() -> void:
	var args := OS.get_cmdline_user_args()
	if "--unloaded" in args:
		cargo_mass = 0
	for arg in args:
		if arg.begins_with("--site="):
			district = arg.get_slice("=", 1)
		if arg.begins_with("--lot="):
			match_lot = arg.get_slice("=", 1)


func _district(label: String, host: Node3D, models: Array[House]) -> void:
	await physics_frame
	for house in models:
		if house.room == null or house.door.x == 0 or (match_lot and not house.id.begins_with(match_lot)):
			continue
		var mounted := host.get_node_or_null("Buildings/House_" + house.id) as MeshInstance3D
		if not mounted or not mounted.transform.is_equal_approx(house.pose):
			_check(false, label + "_" + house.id + "_placement")
			continue
		var pose := mounted.global_transform
		var start := house.entry + 1.22
		var target := house.room.reserved[0].position.z + 0.62
		if house.style in ["deck", "bell"]:
			target = house.room.reserved[0].position.z + 0.45
		if house.style == "armoury":
			start = house.entry + 0.88
		elif house.style == "wing":
			start = house.entry + 0.91
		elif label == "walled" and absf(house.pose.origin.x) < 4 and house.pose.origin.z < -10:
			start = house.entry + 0.6
		if house.style == "manor":
			start = house.entry + 1.24
		route_origin = pose.origin
		var eye := pose * Vector3(0, 0.64, start)
		await _spawn_walker(eye)
		follow.arrive(actor.body_center(), actor.body_center() - pose.basis.z)
		await _ticks(12)
		_start_observation(label + "_" + house.id)
		var start_point := pose.affine_inverse() * actor.body_center()
		_check(absf(start_point.z - start) < 0.24 and absf(start_point.y - 0.5) < 0.31,
				visit_id + "_approach_" + str(start_point))
		if await _move_local(pose, 0, target):
			var p := pose.affine_inverse() * actor.body_center()
			_check(absf(p.y - 0.55) < 0.3 and p.z < house.entry - 0.44, visit_id + "_inside_" + str(p))
			if house.style == "hall":
				for side in [-1, 1]:
					if await _move_local(pose, side * 4.56, -0.48):
						await _move_local(pose, 0, -0.48)
			await _inn_turn(PI)
			_apply_cargo(cargo_mass)
			await _move_local(pose, 0, start)
			for i in 8:
				await physics_frame
				_observe(actor.body_center())
		_check_view(cargo_mass)
		_check(max_camera_step < 0.3 and max_turn_deg < 5.0, visit_id + "_continuity")
		_remove_walker()


func _spawn_walker(eye: Vector3) -> void:
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("primitive"), eye, Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(42)
	follow = Follow.new()
	if "--play-camera" in OS.get_cmdline_user_args():
		follow.configure_play()
	follow.follow_form(actor, Profiles.load_form("primitive").camera)
	root.add_child(follow)
	follow.make_current()


func _check_view(cargo: float) -> void:
	super(cargo)
	visits += 1
	observed += samples


func _remove_walker() -> void:
	follow.free()
	actor.free()


func _observe(p: Vector3) -> void:
	if samples and follow.global_position.distance_to(last_camera) >= 0.3:
		print("camera jump ", visit_id, " frame=", samples, " actor=", p - route_origin,
				" from=", last_camera - route_origin, " to=", follow.global_position - route_origin,
				" clearance=", follow._clearance)
	super(p)


func _move_local(pose: Transform3D, x: float, z: float) -> bool:
	var point := pose.basis * Vector3(x, 0, z)
	return await _walk(Vector2(point.x, point.z))
