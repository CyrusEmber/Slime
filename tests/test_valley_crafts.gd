extends "res://tests/batch_case.gd"

const Craft := preload("res://scripts/pcg/valley_craft.gd")

var island: Node3D
var craft: Craft
var state: Node3D
var ok := true
var cue: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(result: bool, label: String) -> void:
	if not result:
		push_error("Craft " + label + (" at " + str(_pos()) if craft else ""))
		ok = false


func _pos() -> Vector3:
	return craft.to_local(state.body.body_center())


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _start(at: Vector3, direction: Vector3) -> void:
	var point := craft.to_global(at)
	state.spawn("primitive", point)
	island.camera.arrive(point, point + direction * 5)
	await _wait(32)


func _ground_key(binding: String) -> void:
	# Spawn drops the body above the surface. Wait for a supported frame
	# before checking keys that deliberately disappear in mid-air.
	for tick in 60:
		await physics_frame
		if state.body.body_is_grounded() and cue.visible:
			break
	_check(state.body.body_is_grounded() and cue.visible and cue.text == binding,
			"expected %s, got %s, visible=%s, grounded=%s" % [
				binding, cue.text, cue.visible, state.body.body_is_grounded()])


func _press(action: String) -> void:
	Input.action_press(action)
	await _wait(2)
	Input.action_release(action)
	await _wait(3)



func _take(id: String) -> void:
	var bag := craft.bag
	var matches := bag.loose.filter(func(item): return item.kind == id)
	print(id, " count=", matches.size(), " pos=", _pos(), " progress=", craft.progress)
	_check(matches.size() == 1, "single " + id)
	if matches.size() != 1:
		return
	var hint: Control = bag.pickup_hint
	_check(hint.active and hint.visible and not cue.visible and hint.binding == "E"
			and hint.item_name == tr(bag.item_label(id)), "name and separate pickup key " + id)
	_check(hint.world_point.distance_to(matches[0].global_position) < 0.55, "name follows item")
	await _press("cargo_collect")
	_check(matches[0] in bag.carried, "collect " + id)
	await _wait(8)
	var next: Node3D = bag.reachable_pickup()
	_check(hint.active == (next != null) and (not next or (next != matches[0]
			and hint.item_name == tr(bag.item_label(next.kind))
			and hint.world_point.distance_to(next.global_position) < 0.55)), "retarget after " + id)
	_check(not bag.loose.any(func(item): return item.kind == id), "no duplicate " + id)


func _run() -> void:
	seed(2485)
	var entry := current_scene if current_scene else _start_play()
	island = entry.get_node("Islet")
	state = island.course.player_state
	_check(island.course.resources.carried.is_empty() and is_equal_approx(
			state.volume_ratio, island.course.colony.settings.player_start_volume), "clean arrival")
	var sites: Dictionary = island.valley_region.places
	cue = island.valley_region.get_node("InteractionKey")
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	for id in ["pine_resin", "glazed_ring", "native_copper", "river_pearl", "lock_token"]:
		var item := load("res://data/items/%s.tres" % id)
		for source: String in [item.label, item.category.to_upper(), item.description]:
			_check(tr(source) != source, "translate " + source)
	TranslationServer.set_locale("en")
	_check(tr("Pine resin") == "Pine resin", "English item name")
	TranslationServer.set_locale(locale)
	craft = sites[8].get_node("Workshop")
	await _start(Vector3(0, 0.83, 1.9), Vector3.FORWARD)
	_check(not cue.visible, "no saw instructions")
	_check(not island.course.colony.hud.has_node("TopLeft/Controls")
			and island.course.colony._hint().is_empty(), "quiet HUD")
	Input.action_press("move_forward")
	await _wait(235)
	Input.action_release("move_forward")
	await _wait(70)
	await _take("pine_resin")

	craft = sites[9].get_node("Workshop")
	var clay := craft.bag.loose.filter(func(item):
		return item.kind == "clay" and item.global_position.distance_to(craft.global_position) < 12)
	_check(clay.size() == 1, "village clay")
	if clay.size() == 1:
		var p := craft.to_local(clay[0].global_position)
		await _start(p + Vector3(0.48, 0.71, -0.34), Vector3.BACK)
		await _press("cargo_collect")
		_check(clay[0] in craft.bag.carried, "collect clay")
	await _start(Vector3(0, 0.82, 1.58), -craft.global_basis.z)
	_check(craft.remaining == 0, "no automatic firing")
	_check(cue.visible and cue.text == "Q", "kiln accepts last cargo")
	await _press("cargo_release")
	_check(craft.remaining > 0 and not cue.visible, "silent firing")
	await _wait(165)
	await _take("glazed_ring")

	craft = sites[10].get_node("Workshop")
	await _start(Vector3.UP * 0.8, Vector3.LEFT)
	_check(not craft.spent, "no mining on arrival")
	await _ground_key("Space")
	await _press("jump")
	await _wait(95)
	await _take("native_copper")

	craft = sites[11].get_node("Workshop")
	await _start(Vector3(0, 0.82, 0), Vector3.RIGHT)
	_check(not craft.spent, "trap needs pull")
	await _ground_key("S")
	Input.action_press("move_back")
	for i in 160:
		await physics_frame
		if craft.spent:
			break
	Input.action_release("move_back")
	await _wait(24)
	await _take("river_pearl")

	craft = sites[12].get_node("Workshop")
	await _start(Vector3(0, 0.82, 1.75), craft.global_basis.z)
	_check(not craft.spent and not cue.visible, "no hint of seal order")
	await _start(Vector3(0, 0.82, -0.74), craft.global_basis.z)
	Input.action_press("move_forward")
	for i in 180:
		await physics_frame
		if craft.spent:
			break
	Input.action_release("move_forward")
	await _wait(23)
	await _take("lock_token")
	_check(craft.bag.carried.size() == 5, "keep all five treasures")
	_check(not sites[9].get_node("Workshop").spent, "kiln ready for next clay")
	for id in [8, 10, 11]:
		var workshop: Craft = sites[id].get_node("Workshop")
		_check(workshop.spent and workshop.away > 0, "rest after harvest %s" % id)
		workshop._physics_process(45.0)
		_check(not workshop.spent and workshop.progress == 0, "reset %s" % id)
	craft._physics_process(45.0)
	_check(craft.spent, "no reset while standing by the seal")
	if not batch_finished.is_valid():
		unload_current_scene()
		await _wait(4)
	print("PASS_VALLEY_CRAFTS=", ok)
	_case_done(0 if ok else 1)
