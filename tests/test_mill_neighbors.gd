extends "res://tests/test_mill_croft.gd"


func _run() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	island = entry.get_node("Islet")
	state = island.course.player_state
	bag = island.course.resources
	room = island.valley_region.places[7].get_node("Croft")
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
	island.weather.set_review_hour(23.0)
	await _wait(425)
	_check(room._asleep and seller.gait.resting and seller.ai.current == &"rest", "night")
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
	unload_current_scene()
	await _wait(5)
	quit(0 if passed else 1)
