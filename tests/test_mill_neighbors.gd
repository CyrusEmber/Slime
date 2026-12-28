extends "res://tests/test_mill_croft.gd"


func _run() -> void:
	var after_harvest := current_scene != null
	_start_mill()
	if after_harvest:
		_check(bag.consume_carried("mill_amber", 1) and bag.carried.is_empty(), "unload_harvest")
		state.volume_ratio = island.course.colony.settings.player_start_volume
		state.spawn("primitive", state.checkpoint)
		# Harvest can span an earlier garden visit. Start the greeting with
		# the same chore phase and visit cooldown as a fresh household.
		room._routine = 0.0
		room._next_visit = 0.0
	var seller := room.baker
	var patrol := room.guard
	var food: Node3D = room.supplies.oatcake
	island.weather.set_review_hour(14.0)
	await _wait(350)
	_check(seller.ai != room.resident.ai and seller.ai.current == &"talk"
			and room.resident.ai.current == &"talk" and room.resident.gait.speaking, "greeting")
	var clock := room._chat
	var at := seller.position
	_check(room.resident.ai.evaluate() == &"talk" and seller.ai.evaluate() == &"talk"
			and room._chat == clock and seller.position == at, "preview")
	await _wait(105)
	_check(seller.gait.speaking and not room.resident.gait.speaking, "answer")
	var language := root.get_node("Language")
	var original: String = TranslationServer.get_locale()
	language.set_language("en", false)
	await _wait(2)
	var english := seller.sign.text
	language.set_language("zh_CN", false)
	await _wait(2)
	_check(not english.is_empty() and seller.sign.text != english, "translated_reply")
	language.set_language(original, false)
	room._eating(room.to_global(seller.WELL + Vector3.UP * 0.6), false)
	await _wait(15)
	_check(room._chat == 0 and seller.ai.current == &"investigate" and seller.position != at
			and patrol.alarm == 0, "investigate_not_alarm")
	await _wait(285)
	_check(patrol.alarm == 0 and seller.ai.current != &"investigate", "harmless")
	island.weather.set_review_hour(12.0)
	await _wait(145)
	_check(seller.ai.current == &"meal" and seller.gait.eating and food == room.supplies.oatcake
			and food in bag.loose and food.freeze, "personal_meal")
	var village := room.get_parent()
	var life := village.get_node("DailyLife")
	var watch: Node3D = life.guard
	var workers: Array = life.workers.duplicate()
	workers.append(village.get_node("Threshing")._worker)
	for actor: Node3D in workers + [seller, patrol, watch]:
		_check_lane(actor)
	island.weather.set_review_hour(23.0)
	await _wait(425)
	_check(room._asleep and seller.gait.resting and seller.ai.current == &"rest", "night")
	_check(seller.night.asleep and seller.visual.transform != Transform3D.IDENTITY
			and seller.position.distance_to(seller.lane.get_point_position(0)) > 3.0, "seller_in_bed")
	# The porch guard starts farther from the shared door than the baker.
	await _wait(210)
	_check(patrol.night.asleep and watch.people[0].duty == &"patrol", "first_watch")
	island.weather.set_review_hour(1.85)
	await _wait(1050)
	for worker: Node3D in workers:
		_check(worker.night.asleep and not worker.encounter.visible
				and worker.position.distance_to(worker.home) > 3.0, "workers_in_bed_" + str(worker.name))
	_check(watch.night.asleep and patrol.people[0].duty == &"patrol"
			and patrol.night.along == 0, "second_watch")
	var post: Vector3 = patrol.people[0].body.position
	await _wait(200)
	_check(post.distance_to(patrol.people[0].body.position) > 0.05, "night_patrol_moves")
	var sleeper: Node3D = watch.people[0].body
	_check(watch.heard_call(sleeper.position + Vector3.BACK * 0.15), "night_alarm")
	await _wait(10)
	_check(not watch.night.asleep and watch.night.along < watch.night.lane.get_baked_length(), "wake_guard")
	var worker: Node3D = workers[0]
	life.noise(worker.global_position + Vector3.UP * 1.25, 1.0)
	await _wait(5)
	_check(worker.ai.current == &"investigate" and not worker.night.asleep, "wake_worker")
	watch.alarm = 0
	island.weather.set_review_hour(9.0)
	await _wait(355)
	_check(room.door.visible and seller.ai.current == &"work", "morning")
	_check(not patrol.audible(Croft.TABLE, seller.MEETING, 5.5), "closed_door")
	var incident := seller.position
	seller.water_hit(1, Vector3.LEFT)
	await _wait(4)
	_check(seller.ai.current == &"report" and patrol.alarm == 0 and seller.position != incident, "no_remote_alarm")
	for i in 250:
		await physics_frame
		if patrol.alarm > 0:
			break
	_check(patrol.alarm > 0 and patrol.destination.is_equal_approx(incident)
			and seller.position.distance_to(patrol.people[0].body.position) <= 3.6, "report_reached_guard")
	await _wait(230)
	_check(patrol.people[0].body.position.distance_to(incident) < 0.35 and patrol.people[0].state != "alert"
			and room.door.visible, "search_without_combat")
	await _wait(335)
	_check(patrol.alarm == 0 and seller.ai.current == &"work", "return_to_work")
	patrol.people[0].body.rest = 10.0
	seller.water_hit(1, Vector3.LEFT)
	await _wait(490)
	_check(patrol.alarm == 0 and seller.ai.current == &"work", "unanswered_call_expires")
	_check(workers.all(func(p): return p.night.along == 0 and p.position.distance_to(p.home) < 0.1),
			"back_at_work")
	# Return together after the morning rounds. Relay a cry before the householder reaches the porch.
	island.weather.set_review_hour(14.0)
	for i in 1600:
		await physics_frame
		if seller.ai.current == &"talk":
			break
	_check(seller.ai.current == &"talk", "meet_again")
	room.resident.water_hit(1, Vector3.LEFT)
	_check(seller.ai.evaluate() == &"report" and patrol.alarm == 0, "neighbor_heard")
	# The person who was hit cannot move or call the guard. Only the seller can relay it.
	room.resident.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(3)
	_check(patrol.alarm > 0 and patrol.destination == Croft.Guard.SEARCH
			and room.reaction == Croft.Reaction.FLEE, "relay_without_householder")
	room.resident.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(8)
	_check(room._chat == 0 and not seller.gait.speaking and patrol.alarm > 0
			and seller.ai.current == &"shelter", "interrupt_and_shelter")
	island.weather.set_review_hour(1.85)
	await _wait(1800)
	var combat: Node3D = island.course.get_node("WaterCombat")
	for actor: Node3D in [seller, workers[1], sleeper, room.resident]:
		var pose: Transform3D = actor.sleeping_pose if actor == room.resident else (
				watch.night.bed if actor == sleeper else actor.night.bed)
		var chest: Vector3 = actor.get_parent().to_global(pose * Vector3(0, 0.88, 0))
		var hit: Dictionary = combat._trace(chest + Vector3.UP * 0.42, chest)
		_check(hit.get("collider") == actor, "sleeping_hitbox_" + str(actor.name))
		if hit.get("collider") == actor:
			hit.collider.water_hit(1, Vector3.DOWN)
	await _wait(5)
	_check(not seller.night.asleep and not workers[1].night.asleep and not room._asleep, "wake_from_hit")
	_check(not watch.night.asleep and watch.alarm > 0 and sleeper.health == sleeper.MAX_HEALTH - 1,
			"wake_watch_from_hit")
	await _finish_mill()


func _check_lane(actor: Node3D) -> void:
	var lane: Curve3D = actor.night.lane
	var space := actor.get_world_3d().direct_space_state
	for i in range(1, lane.point_count):
		var a: Vector3 = actor.get_parent().to_global(lane.get_point_position(i - 1))
		var b: Vector3 = actor.get_parent().to_global(lane.get_point_position(i))
		for side in [-0.25, 0.0, 0.25]:
			var offset := Vector3.UP * 0.55 + a.direction_to(b).cross(Vector3.UP) * float(side)
			var ray := PhysicsRayQueryParameters3D.create(a + offset, b + offset, PhysicsLayers.WORLD)
			_check(space.intersect_ray(ray).is_empty(), "night_lane_%s_%d" % [actor.name, i])
