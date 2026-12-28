extends "res://tests/batch_case.gd"
## Start with the real play entry. Never respawn, teleport, or reset the camera.
## For a full walk, pass --fixed-fps 60 before --script and -- --tour after it.
## Append --shoal to walk the alternate coast with an extended quay.

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Plan := Rules.Valley
const Controller := preload("res://scripts/slime/xpbd_controller.gd")
# Both fixtures visit the pottery spur twice and return by the loop.
# Negative indices walk the respective road in reverse.
const TOUR := [0, 1, 2, -2, 3, 4, 5, -6, 7]

var _island: Node3D
var _body: Node3D
var _routes: Plan.Routes
var _lowest := INF
var _distance := 0.0
var _previous := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _level_run():
		push_error("Lost support alignment on the flat after a slope")
		_case_done(1)
		return
	seed(2485)
	# The walk starts at the kingdom sign. Letting the entry load its own
	# plan would instead spawn the player inside the mainland laboratory.
	var plan := Rules.new()
	if not plan.read_file(Rules.WORLD):
		push_error("Failed to load the valley walk plan")
		_case_done(1)
		return
	if "--shoal" in OS.get_cmdline_user_args():
		plan.valley = Plan.new(76)
	var entry := _start_play(true, plan)
	_island = entry.get_node("Islet")
	if "--shoal" in OS.get_cmdline_user_args() and _island.pcg_plan.valley.terrain_seed != 76:
		push_error("The play entry replaced the harbour regression plan")
		_case_done(1)
		return
	_routes = _island.pcg_plan.valley.routes
	_body = _island.course.player_state.body
	for tick in 4:
		await physics_frame
	var start: Vector3 = _body.body_center()
	var sign: Vector3 = _island.course.colony.kingdom.to_global(Vector3(0, 0, Plan.Routes.Surface.WAYPOST.y))
	if Vector2(start.x, start.z).distance_to(Vector2(sign.x, sign.z)) >= 2.0:
		push_error("Valley walk must start at the kingdom sign")
		_case_done(1)
		return
	_previous = Vector2(start.x, start.z)
	var passed := await _leave_town()
	if passed:
		passed = await _follow_roads("--tour" in OS.get_cmdline_user_args())
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(action)
	for tick in 6:
		await physics_frame
	var finish: Variant = _body.body_center() if is_instance_valid(_body) else null
	print("TRAVEL distance_m=", _distance, " lowest=", _lowest, " end=", finish)
	if not batch_finished.is_valid():
		unload_current_scene()
		for tick in 6:
			await process_frame
	print("PASS_VALLEY_TRAVEL=", passed)
	_case_done(0 if passed else 1)


## On the flat after a bank, the tiny rotation axis can lose precision
## when squared. The remaining tilt must keep decaying at the same rate.
func _level_run() -> bool:
	var up := Vector3(-0.142, 1, -0.000111).normalized()
	var step := 1.0 / 60.0
	for i in 174:
		var previous := up
		up = Controller._align_support(previous, Vector3.UP, step)
		if not up.is_normalized() or absf(up.x) >= absf(previous.x):
			return false
		if absf(previous.x) < 0.00001 and not is_equal_approx(up.x / previous.x, exp(-step / Controller.BELLY_ALIGNMENT_TIME)):
			return false
	return true


func _leave_town() -> bool:
	var city: Node3D = _island.course.colony.kingdom
	for link in _routes.bridges:
		if not link.causeway:
			continue
		var drawbridge := city.to_global(Vector3(0, 0, Plan.Routes.Surface.BRIDGE_START))
		for goal: Vector3 in [drawbridge, link.start, link.end]:
			var pos: Vector3 = _body.body_center()
			if not await _walk(Vector2(goal.x, goal.z), 0.16, ceili(pos.distance_to(goal) * 57.0) + 120):
				return false
			pos = _body.body_center()
			print("TRAVEL from_spawn goal=", goal, " end=", pos, " lowest=", _lowest)
			if pos.distance_to(goal) >= 2.0:
				push_error("Missed the surface at %s" % goal)
				return false
		return true
	push_error("Missing mainland causeway")
	return false


func _follow_roads(full: bool) -> bool:
	var at := _routes.landing
	var visited := {}
	for road: int in TOUR:
		if absi(road) >= _routes.roads.size() or _routes.roads[absi(road)].size() < 2:
			push_error("Missing road %d" % road)
			return false
		var path := _routes.roads[absi(road)].duplicate()
		if road < 0:
			path.reverse()
		if path[0] != at:
			push_error("Road %d does not start at %s" % [road, at])
			return false
		for i in range(1, path.size()):
			var radius := 0.28 if i == path.size() - 1 else 0.51
			if not await _walk(path[i], radius, ceili(_previous.distance_to(path[i]) * 72) + 144):
				return false
			# Include the climb and the turn off the last plank in every run.
			if not full and i == 3:
				return true
		at = path[-1]
		visited[absi(road)] = true
		print("TRAVEL road=", road, " end=", at, " distance_m=", _distance)
	if visited.size() != _routes.roads.size() or at != _routes.spring or not _routes.jetty.is_finite():
		push_error("Incomplete network or missing lake pavilion")
		return false
	return await _walk(_routes.jetty, 0.28, ceili(_previous.distance_to(_routes.jetty) * 72) + 144)


func _walk(at: Vector2, radius: float, ticks: int) -> bool:
	for i in ticks:
		await physics_frame
		if not is_instance_valid(_body) or _body != _island.course.player_state.body:
			push_error("Lost the original body on the way to %s" % at)
			return false
		var pos: Vector3 = _body.body_center()
		_lowest = minf(_lowest, pos.y)
		if _lowest <= 0.0:
			push_error("Fell off the dry route at %s" % pos)
			return false
		var xz := Vector2(pos.x, pos.z)
		_distance += _previous.distance_to(xz)
		_previous = xz
		var diff := Vector3(at.x - pos.x, 0, at.y - pos.z)
		if diff.length() < radius:
			return true
		var d: Vector3 = _island.camera.movement_basis().inverse() * diff.normalized()
		for pair in [["move_right", d.x], ["move_left", -d.x], ["move_forward", -d.z], ["move_back", d.z]]:
			if pair[1] > 0.01:
				Input.action_press(pair[0], pair[1])
			else:
				Input.action_release(pair[0])
	push_error("Stuck at %s on the way to %s" % [_previous, at])
	return false
