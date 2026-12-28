extends "res://tests/test_phase_three.gd"

const Mill := preload("res://scripts/pcg/valley_mill.gd")

var island: Node3D
var mill: Mill
var state: Node3D
var ok := true


func _verify(result: bool, label: String) -> void:
	if not result:
		push_error("Mill " + label + " at " + str(_pos()))
		ok = false


func _pos() -> Vector3:
	return mill.to_local(state.body.body_center())


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _start(at: Vector3, direction: Vector3) -> void:
	var point := mill.to_global(at)
	state.spawn("primitive", point)
	island.camera.arrive(point, point + direction * 5)
	await _wait(32)


func _mill_press(action: String) -> void:
	Input.action_press(action)
	await _wait(2)
	Input.action_release(action)
	await _wait(3)


func _run() -> void:
	seed(2485)
	var entry := current_scene
	if not entry:
		entry = _start_play()
		# Let the initial spawn settle before replacing it for the timed silo approach.
		await _wait(5)
	island = entry.get_node("Islet")
	state = island.course.player_state
	mill = island.valley_region.places[7].get_node("Threshing")
	var bag := mill.bag
	_verify(bag.carried.is_empty() and is_equal_approx(state.volume_ratio, island.course.colony.settings.player_start_volume)
			and mill.travel == 0 and mill.grinding == 0, "clean arrival")
	await _start(Vector3(5.13, 0.82, -5.3), Vector3.FORWARD)
	Input.action_press("move_forward")
	for i in 220:
		await physics_frame
		if _pos().z <= -9.35:
			break
	Input.action_release("move_forward")
	_verify(_pos().z <= -9.35, "enter west silo")
	await _wait(12)
	var turn := mill.to_global(_pos())
	island.camera.arrive(turn, turn + Vector3.RIGHT * 5)
	await _wait(8)
	Input.action_press("move_forward")
	var low := INF
	for i in 480:
		await physics_frame
		low = minf(low, _pos().y)
		var nearest := bag._nearby([])
		if nearest and nearest.kind == "mill_amber":
			await _mill_press("cargo_collect")
		if _pos().x > 11.1:
			break
	Input.action_release("move_forward")
	_verify(low < 0.1 and _pos().x > 11.1, "cross drain, lowest %s" % low)
	_verify(bag.select_items({"mill_amber": 1}).size() == 1, "collect amber")
	await _wait(12)
	turn = mill.to_global(_pos())
	island.camera.arrive(turn, turn + Vector3.BACK * 5)
	await _wait(8)
	Input.action_press("move_forward")
	await _wait(230)
	Input.action_release("move_forward")
	_verify(_pos().z > -6.6, "exit east silo")
	await _start(Vector3(-8.48, 0.82, 2.2), Vector3.BACK)
	Input.action_press("move_forward")
	await _wait(330)
	Input.action_release("move_forward")
	_verify(mill.travel == Mill.STROKE, "push roller %s" % mill.travel)
	_verify(bag.loose.filter(func(item): return item.kind == "oats").size() == 1, "single harvest")
	await _mill_press("cargo_collect")
	_verify(bag.select_items({"oats": 1}).size() == 1, "harvest oats")
	await _start(Vector3(-4.25, 0.82, -7.3), Vector3.FORWARD)
	var cue: Node3D = island.valley_region.get_node("InteractionKey")
	_verify(mill.grinding == 0 and cue.visible and cue.text == "Q", "bare key for voluntary feed")
	await _mill_press("cargo_release")
	_verify(mill.grinding > 0 and not cue.visible, "quiet while grinding")
	var cakes := bag.loose.filter(func(item): return item.kind == "oatcake")
	_verify(cakes.size() == 1 and cakes[0] == mill.get_parent().get_node("Croft").supplies.oatcake,
			"household stock separate from grinder")
	await _wait(160)
	_verify(bag.loose.filter(func(item): return item.kind == "oatcake" and item not in cakes).size() == 1, "single cake")
	await _mill_press("cargo_collect")
	_verify(bag.select_items({"oatcake": 1}).size() == 1, "collect cake")
	var before: float = state.volume_ratio
	await _mill_press("cargo_eat")
	_verify(is_equal_approx(state.volume_ratio, before + 0.1), "eat cake")
	_verify(bag.select_items({"mill_amber": 1}).size() == 1, "retain treasure")
	_verify(mill.rest > 0 and mill.rest < Mill.FALLOW, "rest away from field")
	mill._roll(_pos(), Mill.FALLOW)
	_verify(mill.rest == 0 and mill.travel == 0, "new harvest")
	if not batch_finished.is_valid():
		unload_current_scene()
		await _wait(4)
	print("PASS_MILL_FORAGING=", ok)
	_case_done(0 if ok else 1)
