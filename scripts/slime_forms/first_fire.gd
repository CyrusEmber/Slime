extends "res://scripts/slime_forms/campfire.gd"

## Local to the laboratory floor, between the ford and the locked sluice.
const HEARTH := Vector3(1.65, 0, 3.92)
const COST := 2
const WOOD := [Vector3(0.04, 0, 4.04), Vector3(0.5, 0, 2.68), Vector3(1.31, 0, 3.08)]
var introduced := false
var prompt := preload("res://scripts/slime_forms/pickup_prompt.gd").new()
var _camera: Camera3D
var _room: Transform3D


func prepare(family: Node3D, room: Transform3D, camera: Camera3D) -> void:
	setup(family, room * HEARTH)
	_camera = camera
	family.hud.add_child(prompt)
	_room = room
	global_basis = room.basis
	restore(false, false)
	_scatter()


func _scatter(legacy_mask := 0) -> void:
	for i in WOOD.size():
		var item: RigidBody3D = _family.resources.add_item("wood", _room * WOOD[i] + Vector3.UP * 0.145)
		item.freeze = true
		if legacy_mask & (1 << i):
			_family.resources.collect_item(item)


func wood_count() -> int:
	var count := 0
	for item in _family.resources.carried:
		if item.kind == "wood":
			count += 1
	return count


func prioritize_ignition(center: Vector3) -> bool:
	return in_reach(center) and (_camera.framing_fire() or (not introduced and wood_count() >= COST))


func refresh_prompt(center: Vector3, preview: bool) -> void:
	var text := "" if preview else hint(center)
	if text.is_empty():
		prompt.dismiss()
	else:
		prompt.present(text, "", global_position + Vector3.UP * (0.95 if lit else 0.55))


func hint(center: Vector3) -> String:
	if _camera.framing_fire() or center.distance_squared_to(global_position) > 25.0:
		return ""
	if not introduced:
		return tr("Branches %d/%d") % [mini(wood_count(), COST), COST]
	if not in_reach(center) or _family.resources.reachable_pickup():
		return ""
	return tr("{key.cargo_collect}  Put out campfire") if lit else tr("{key.cargo_collect}  Rekindle campfire")


func use_nearby(center: Vector3) -> bool:
	if not in_reach(center):
		return false
	if _camera.framing_fire():
		return true
	if not introduced:
		if not _family.resources.consume_carried("wood", COST):
			return false
		introduced = true
		_family.resources.pickup_card.finish_reading(_family.resources.item_label("wood"))
		_camera.frame_fire(global_position + Vector3.UP * 0.42, _room * (HEARTH + Vector3(0.86, 1.03, 1.74)))
	toggle()
	return true


func load_progress(state: Dictionary, restored_world: bool) -> void:
	introduced = state.get("introduced", false)
	# Older worlds only saved a three-bit collection mask, without loose wood.
	if restored_world and not introduced and not state.has("physical"):
		_scatter(int(state.get("wood", 0)))
	restore(introduced, state.get("lit", false))
