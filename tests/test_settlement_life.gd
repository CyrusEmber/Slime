extends "res://tests/test_phase_three.gd"


func _run() -> void:
	seed(2485)
	var island: Node3D = _start_at_den().get_node("Islet")
	var sites: Dictionary = island.valley_region.places
	var timber: Node3D = sites[8].get_node("DailyLife")
	var camp: Node3D = island.course.get_node("Outpost")
	island.weather.set_review_hour(14.0)
	await _ticks(50)
	var places := island.find_children("DailyLife", "", true, false)
	var workers := []
	for place in places:
		workers.append_array(place.workers)
		print("site ", place.get_parent().name, " people=", place.workers.size(), " watch=", place.guard != null)
	_check("playable_people", places.size() >= 9 and workers.size() >= 30
			and island.course.has_node("DailyLife"))
	_check("solitary", places.all(func(site): return site.workers.size() > 1 or site.workers[0].partner == null))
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
	var rest_mesh: TriangleMesh = seller.sign.generate_triangle_mesh()
	await _ticks(3)
	_check("stable_rest_label", rest_mesh != null and seller.sign.generate_triangle_mesh() == rest_mesh
			and seller.sign.text == timber.tr("Zzz"))
	_check("night_cover", camp.people.filter(func(person): return person.body.ai.current == &"Break").size() == 1
			and camp.people.any(func(person): return person.body.ai.current == &"Patrol"))
	island.weather.set_review_hour(9.0)
	await _ticks(100)
	_check("day_jobs", workers.all(func(p): return p.ai.current == &"work" and p.sign.text.is_empty()))
	var incident: Vector3 = witness.position
	witness.water_hit(1, Vector3.LEFT)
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
	quit(0 if _passed else 1)
