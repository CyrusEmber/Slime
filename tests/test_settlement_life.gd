extends "res://tests/test_phase_three.gd"

const NightRoute := preload("res://scripts/ai/night_route.gd")

var _late_furniture := {}


func _watch_housing(node: Node) -> void:
	if not (node is MultiMeshInstance3D or node is StaticBody3D):
		return
	var parent := node.get_parent()
	while parent:
		# Guard actors have their own solid body under the encounter area.
		if parent is Area3D:
			return
		if parent.name == &"DailyLife":
			_late_furniture[parent.get_path()] = node.get_path()
			return
		parent = parent.get_parent()


## Validate the generated path against actual solids independently of PCG.
func _clear_lanes(site: Node3D) -> bool:
	var space := site.get_world_3d().direct_space_state
	for record in site._housing.navigation.routes:
		var path: PackedVector3Array = record[1]
		for i in range(1, path.size()):
			var a := site.to_global(path[i - 1])
			var b := site.to_global(path[i])
			for height in [0.42, 1.24]:
				var lift := Vector3.UP * float(height)
				var ray := PhysicsRayQueryParameters3D.create(a + lift, b + lift, PhysicsLayers.WORLD)
				if not space.intersect_ray(ray).is_empty():
					print("Blocked night lane ", site.get_parent().name, " ", a, " -> ", b)
					return false
	return true


func _resting_worker(person: Node3D) -> void:
	var arrival := person.transform
	var start: float = person.clock
	var hitbox: Transform3D = person._hurtbox.transform
	await _ticks(4)
	_check("stationary_clock", person.clock > start and person.transform == arrival and person.night.asleep
			and person._hurtbox.transform == hitbox and person._solid.collision_layer == 0)
	# An offscreen resident can have an outdated presentation at exactly the
	# same anchor. Refresh on waking, without waiting for another movement.
	var sleeping_pose: Transform3D = person.rig.body
	var decisions: int = person.lod.decisions
	person.rig.pose_sleeping = true
	person.rig.body = Transform3D.IDENTITY
	person.lod.last_tick = -1
	await _ticks(1)
	_check("refresh_stationary_pose", not person.rig.pose_sleeping and person.rig.body == sleeping_pose
			and sleeping_pose != Transform3D.IDENTITY and person.lod.decisions == decisions + 1
			and person._hurtbox.transform == hitbox and not person.encounter.visible)
	# A displacement must still go through the original lane on the very next tick.
	person.position += Vector3.RIGHT * 0.25
	await _ticks(1)
	_check("night_displacement", person.position == arrival.origin and not person.walk_velocity.is_zero_approx())
	await _ticks(1)
	_check("rest_velocity", person.walk_velocity == Vector3.ZERO)
	person.focus = person.position
	person.checking = 0.05
	await _ticks(1)
	_check("urgent_night_wake", person.ai.current == &"investigate" and not person.night.asleep
			and person.encounter.visible and person._solid.collision_layer == PhysicsLayers.IMPACT_SOLID)
	await _ticks(75)
	_check("resettled", person.night.asleep and person.walk_velocity == Vector3.ZERO
			and person._solid.collision_layer == 0 and not person.encounter.visible)


# Use real residents and exactly one call per site and physical tick. Exclude
# loading, bedtime travel and the transition back to daytime from timing.
func _profile_workers(island: Node3D) -> void:
	var places := island.find_children("DailyLife", "", true, false)
	var workers := []
	for site in places:
		workers.append_array(site.workers)
	_check("profile_population", places.size() >= 9 and workers.size() >= 30)
	var commits := "--profile-commits" in OS.get_cmdline_user_args()
	var reverse := "--reverse" in OS.get_cmdline_user_args()
	print("POP ", places.size(), " ", workers.size())
	for phase: String in ["initial", "night", "return"]:
		island.weather.set_review_hour(23.0 if phase == "night" else 9.0)
		await _ticks(160 if phase == "initial" else 1650)
		var sleeping := phase == "night"
		_check(phase, workers.all(func(p): return p.night and p.night.asleep == sleeping))
		for site in places:
			site.set_physics_process(false)
			site.reuse_stationary = commits
		var totals := []
		for block in (48 if commits else 4):
			var enabled := block % 4 in [1, 2]
			if commits and ((block % 8 >= 4) != reverse):
				enabled = not enabled
			for site in places:
				if commits:
					site.reuse_stationary = enabled
				else:
					site.reuse_rest = enabled
			var costs := PackedInt64Array()
			for sample in (12 if commits else 120):
				await physics_frame
				var start := Time.get_ticks_usec()
				for site in places:
					site._physics_process(1.0 / Engine.physics_ticks_per_second)
				costs.append(Time.get_ticks_usec() - start)
			if commits:
				var total := 0
				for cost in costs:
					total += cost
				totals.append(total)
				continue
			costs.sort()
			print("WORKERS ", phase, " count=", workers.size(), " reuse=", enabled,
					" median_us=", costs[60], " p95_us=", costs[113])
		if commits:
			print("COMMITS ", phase, " ", "BAAB" if reverse else "ABBA", " ", totals)
		for site in places:
			site.set_physics_process(true)
	_check("returned_from_bed", workers.all(func(p): return p.night.along == 0.0))


func _run() -> void:
	seed(2485)
	var island: Node3D = _start_at_den().get_node("Islet")
	if "--profile-workers" in OS.get_cmdline_user_args() or "--profile-commits" in OS.get_cmdline_user_args():
		await _profile_workers(island)
		_case_done(0 if _passed else 1)
		return
	var sites: Dictionary = island.valley_region.places
	var timber: Node3D = sites[8].get_node("DailyLife")
	var camp: Node3D = island.course.get_node("Outpost")
	# Capture only beds already supplied by PCG, before the first physics tick.
	# The miller sleeps in another site, so match claims in world space.
	var available: Array[Transform3D] = []
	for place in island.find_children("DailyLife", "", true, false):
		for frame in place.get_parent().get_meta(&"resident_beds", []):
			available.append(place.global_transform * NightRoute.sleeping_pose(frame))
	node_added.connect(_watch_housing)
	island.weather.set_review_hour(14.0)
	await _ticks(50)
	var places := island.find_children("DailyLife", "", true, false)
	var workers := []
	for place in places:
		workers.append_array(place.workers)
		print("site ", place.get_parent().name, " people=", place.workers.size(), " watch=", place.guard != null)
	_check("playable_people", places.size() >= 9 and workers.size() >= 30
			and island.course.has_node("DailyLife"))
	var expect_phase := not OS.has_environment("SLIME_ECS_ACTOR_PHASE") or OS.get_environment(
			"SLIME_ECS_ACTOR_PHASE") in ["default", "resident"]
	for worker in workers:
		_check("resident_phase", worker.lod.phase_family == &"resident" and (worker.lod._binding != null) == expect_phase)
	_check("solitary", places.all(func(site): return site.workers.size() > 1 or site.workers[0].partner == null))
	var pool := preload("res://scripts/activity/runtime.gd").find(island)
	_check("shared_appearances", pool and places.all(func(place): return place._poses == pool.poses)
			and pool.poses.metrics().in_use > 0 and pool.poses.metrics().in_use <= pool.profile.resident_limit)
	var navigation_queries := {}
	for site in places:
		_check("nav_ready_" + str(site.get_parent().name), site.housing_ready and _clear_lanes(site))
		navigation_queries[site] = site._housing.queries
	_check("authored_mill", sites[7].get_node("DailyLife")._housing.queries == 0)
	var witness: Node3D = timber.workers[1]
	var seller: Node3D = timber.workers[0]
	var watch: Node3D = timber.guard
	_check("conversation", witness.ai != seller.ai and witness.partner == seller
			and seller.partner == witness and seller.ai.current == &"talk" and seller.sign.text != "")
	timber.noise(witness.global_position + Vector3.UP * 1.25 + Vector3.BACK * 0.25, 3.5)
	var before: Vector3 = witness.position
	_check("preview", witness.ai.evaluate() == &"investigate" and witness.ai.current == &"talk"
			and witness.position == before and witness.checking == 3.6)
	await _ticks(5)
	_check("interrupt_pair", not witness.partner and not seller.partner
			and witness.ai.current == &"investigate" and watch.alarm == 0)
	await _ticks(220)
	_check("resume_job", witness.ai.current == &"work" and watch.alarm == 0)
	island.weather.set_review_hour(12.0)
	await _ticks(60)
	_check("meal", workers.all(func(p): return p.ai.current == &"meal" and not p.sign.text.is_empty()))
	_check("meal_cover", camp.people.filter(func(person): return person.body.ai.current == &"Break").size() == 1)
	island.weather.set_review_hour(23.0)
	await _ticks(60)
	_check("rest", workers.all(func(p): return p.ai.current == &"rest"))
	_check("remote_animation", workers.any(func(p): return p.rig.pose_interval > 0.0))
	_check("walking_to_bed", seller.night != null and seller.night.along > 0.0
			and not seller.night.asleep and seller.sign.text.is_empty())
	# Check arrivals in small batches without scanning every resident every tick.
	for batch in 150:
		await _ticks(10)
		if workers.all(func(p): return p.night != null and p.night.asleep and not p.encounter.visible) \
				and camp.people.all(func(p): return p.night != null) \
				and camp.people.filter(func(p): return p.night.asleep).size() == 1:
			break
	var occupied: Array[Vector3] = []
	for place in places:
		var host: Node3D = place.get_parent()
		_check("no_road_shelters_" + str(host.name),
				place.find_children("Shelter*", "", false, false).is_empty())
		var residents := []
		residents.append_array(place.workers)
		if place.guard:
			residents.append(place.guard)
		for person in residents:
			var match_index := available.find_custom(func(pose):
				return person.night != null and pose.is_equal_approx(place.global_transform * person.night.bed))
			_check("indoor_bed_" + str(host.name) + str(person.name), match_index >= 0)
			if match_index >= 0:
				available.remove_at(match_index)
		for worker in place.workers:
			if not worker.night:
				_check("assigned_" + str(place.get_parent().name) + str(worker.name), false)
				continue
			var at: Vector3 = place.to_global(worker.night.bed.origin)
			_check("bed_" + str(place.get_parent().name) + str(worker.name),
					worker.night.asleep and worker.position.distance_to(worker.home) > 1.0
					and not occupied.has(at) and not worker.encounter.visible)
			occupied.append(at)
		if place.guard:
			_check("watch_quarters_" + str(place.get_parent().name), place.guard.night != null)
	_check("camp_bunk", camp.people.all(func(p): return p.night != null)
			and camp.people.filter(func(p): return p.night.asleep).size() == 1)
	_check("no_hidden_labels", workers.all(func(p): return p.sign.label == null)
			and camp.people.all(func(p): return p.sign.label == null))
	var debug := island.course.get_node("SlimePhysics").find_child("Debug", true, false) as Button
	debug.button_pressed = true
	debug.pressed.emit()
	await process_frame
	var rest_mesh: TriangleMesh = seller.sign.label.generate_triangle_mesh()
	await _ticks(3)
	_check("stable_rest_label", rest_mesh != null and seller.sign.label.generate_triangle_mesh() == rest_mesh
			and seller.sign.label.text == timber.tr("Zzz"))
	debug.button_pressed = false
	debug.pressed.emit()
	_check("release_rest_label", seller.sign.label == null)
	await _resting_worker(seller)
	_check("night_cover", camp.people.filter(func(person): return person.body.ai.current == &"Break").size() == 1
			and camp.people.any(func(person): return person.body.ai.current == &"Patrol"))
	island.weather.set_review_hour(9.0)
	await _ticks(100)
	_check("day_jobs", workers.all(func(p): return p.ai.current == &"work" and p.sign.text.is_empty()))
	_check("leaving_bed", not seller.night.asleep and seller.night.along > 0.0)
	for batch in 145:
		await _ticks(10)
		if workers.all(func(p): return p.night != null and p.night.along == 0) \
				and camp.people.all(func(p): return p.night.along == 0):
			break
	_check("returned", workers.all(func(p): return p.night != null and p.night.along == 0))
	_check("camp_return", camp.people.all(func(p): return p.night.along == 0))
	node_added.disconnect(_watch_housing)
	for site in _late_furniture:
		print("Late geometry under ", site, ": ", _late_furniture[site])
	_check("no_runtime_housing_queries", places.all(func(p): return navigation_queries[p] == p._housing.queries))
	_check("no_runtime_housing_geometry", _late_furniture.is_empty())
	var incident: Vector3 = witness.position
	witness.water_hit(1, Vector3.LEFT)
	_check("interrupt_shared_stride", witness.rig.priority
			== preload("res://scripts/activity/pose_pool.gd").Priority.CRITICAL and witness.rig.next_pose == 0.0)
	_check("cry", witness.ai.evaluate() == &"report" and witness.ai.current == &"work")
	for frame in 300:
		await physics_frame
		if watch.alarm > 0:
			break
	_check("report_location", watch.alarm > 0 and watch.destination.is_equal_approx(incident)
			and watch.people[0].body.ai.current != &"Alert")
	_check("urgent_animation", witness.rig.pose_interval == 0.0)
	_check("local_only", sites[9].get_node("DailyLife").guard.alarm == 0)
	await _ticks(570)
	_check("calm", watch.alarm == 0 and witness.ai.current == &"work")
	watch.people[0].body.rest = 10.0
	witness.water_hit(1, Vector3.LEFT)
	await _ticks(500)
	_check("unanswered", watch.alarm == 0 and witness.calling == 0 and witness.ai.current == &"shelter")
	# Recovery ends before the walk back to the patrol point. Breaks cannot
	# interrupt either action, regardless of where the patrol stopped.
	var sentry: Node3D = watch.people[0].body
	_check("recovery_first", sentry.ai.current == &"Recover")
	for frame in 600:
		await physics_frame
		if sentry.ai.current == &"Patrol":
			break
	_check("return_to_post", sentry.ai.current == &"Patrol")
	island.weather.set_review_hour(12.0)
	await _ticks(5)
	_check("quiet_post", sentry.ai.current == &"Break" and watch.alarm == 0)
	var nearby := sentry.global_position + Vector3.UP * 0.55 + Vector3.RIGHT * 0.85
	island.course.player_state.spawn("primitive", nearby)
	await _ticks(5)
	_check("neutral_until_called", sentry.ai.current == &"Break")
	_check("heard_during_break", watch.heard_call(sentry.position + Vector3.RIGHT * 0.85, sentry.position))
	await _ticks(3)
	_check("interrupt_break", sentry.ai.current == &"Alert")
	# Check clearance with the authored primitive body. The survival preset
	# shrinks its geometry at setup, which also changes soft-body travel speed.
	island.weather.set_review_hour(18.36)
	var player: Node3D = island.course.player_state
	island.course.camera.reset_orbit()
	var survival_scale: float = player.body_volume_scale
	var survival_profile = player.profiles.primitive
	player.body_volume_scale = 1.0
	player.profiles.primitive = player.Profiles.load_form("primitive")
	player.spawn("primitive", Vector3(-47.51, 5.70, -13.64))
	await _ticks(30)
	Input.action_press("move_forward")
	await _ticks(240)
	Input.action_release("move_forward")
	var end: Vector3 = player.body.body_center()
	print("south arch exit ", end)
	_check("through_south_arch", end.z < -19.0 and absf(end.x + 47.51) < 1.0 and end.y > 5.0)
	for hour: float in [5.9, 11.9, 12.9, 18.9, 20.9, 23.95]:
		island.weather.set_review_hour(hour)
		await _ticks(1)
		var matches := true
		for person in workers:
			var local_hour := fposmod(hour + 0.055 * (person.get_index() % 4), 24.0)
			if person.period != preload("res://scripts/ai/human_routine.gd").period(local_hour):
				matches = false
		_check("shift_" + str(hour), matches)
	# A quiet patrol still honours a disabled leaf at its next decision.
	island.weather.set_review_hour(9.0)
	await _ticks(3)
	var patrol: Dictionary = camp.people[0]
	var guard: Node3D = patrol.body
	_check("quiet_patrol", guard.ai.current == &"Patrol" and not camp._inside)
	var tree: BTTask = guard.brain.get_bt_instance().get_root_task()
	var leaf := tree.get_child(tree.get_child_count() - 1)
	var score: float = leaf.score
	leaf.score = 0.0
	guard.lod.last_tick = -1
	await _ticks(1)
	_check("disabled_patrol", guard.ai.current == &"" and not guard.ai.reuse_once)
	leaf.score = score
	await _ticks(1)
	_check("resumed_patrol", guard.ai.current == &"Patrol")
	# The workshop spawns a new body using the original survival preset.
	player.body_volume_scale = survival_scale
	player.profiles.primitive = survival_profile
	island.weather.set_review_hour(-1.0)
	_case_done(0 if _passed else 1)
