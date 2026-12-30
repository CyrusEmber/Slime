extends RefCounted

## One contested harvest and one delivery between the leaf, sac and dish.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const RANGE := 6.0

var picker: Companion
var courier: Companion
var enabled := false
var home_plays := false
var _family: Node3D
var _field: Node3D
var _garden: Node3D
var _sac: Dictionary
var _dish: Dictionary
var _berry: RigidBody3D
var _berry_entity := 0
var _feeding := false
var _carrying := false


func setup(family: Node3D) -> void:
	_family = family
	_field = family.foraging
	_garden = family.garden


func assigned(child: Companion) -> bool:
	return child == picker or child == courier


func loaded(child: Companion) -> bool:
	return (child == picker and _field.cargo != null) or (child == courier and _carrying)


func _available(child: Companion) -> bool:
	if not child or not child.adult or child == _family.outing.adult or child.thermal.ai.current == &"flee_fire":
		return false
	return child != _family.home or (_family.dinner_cargo.is_empty()
			and _family.visit == _family.Visit.IDLE and _family.reunion <= 0.0)


func _worker(at: Vector3) -> Companion:
	var best: Companion
	for child: Companion in _family.residents:
		if not _available(child) or assigned(child):
			continue
		if not best or child.position.distance_squared_to(at) < best.position.distance_squared_to(at):
			best = child
	return best


func _sac_position() -> Vector3:
	return _garden._view._sac.global_position if _sac.is_empty() else _sac.at


func _storage() -> Array:
	return _garden.storage if _sac.is_empty() else _sac.storage


func _space() -> bool:
	return _storage().size() < _garden._structures.storage_sac.capacity


func _needs_food() -> bool:
	return not _family.bowl_full and not _family.all_grown() and (_family.bowl_ready or not _dish.is_empty())


func _valid() -> bool:
	if not is_instance_valid(_berry) or _berry.is_queued_for_deletion() or _berry.entity != _berry_entity:
		return false
	if _feeding:
		return _berry in _storage() and _needs_food()
	return _berry == _field.reserve and _field._available(_berry) and _space()


func _cancel() -> void:
	# Until arrival the source retains ownership, including when saving mid-trip.
	if _carrying and is_instance_valid(_berry) and _berry.entity == _berry_entity:
		if _feeding and _berry in _storage():
			_berry.hide()
		elif _berry == _field.reserve and _field._available(_berry):
			_berry.position = _field.leaf + Vector3.UP * 0.22
	courier = null
	_berry = null
	_berry_entity = 0
	_carrying = false


func prepare() -> void:
	if not courier:
		_sac = {} if _garden.installed.has("storage_sac") else _garden.sites.nearest(
				["storage_sac"], _family._den, RANGE)
		enabled = not _sac.is_empty() or _garden.installed.has("storage_sac")
	if not enabled:
		return
	if _field.cargo == null and (not _available(picker) or not _field.can_gather() or not _space()):
		picker = null
	if courier and (not _available(courier) or not _valid()):
		_cancel()
	if _field.cargo != null and not picker:
		picker = _worker(_field.cargo.position)
	home_plays = _available(_family.home) and not _family.can_visit()
	if _field._retry > 0.0:
		return
	if not courier:
		_dish = {} if _family.bowl_ready else _garden.sites.nearest(["bowl", "nutrient_pool"], _family._den, RANGE)
		_feeding = false
		if _needs_food():
			for item in _storage():
				if item.kind == "berry":
					_berry = item
					_feeding = true
					break
		if not _feeding and _space():
			_berry = _field.reserve
		if is_instance_valid(_berry):
			courier = _worker(_sac_position() if _feeding else _field.leaf)
			if not courier:
				_berry = null
			else:
				_berry_entity = _berry.entity
	if not picker and _space() and _field.can_gather():
		picker = _worker(_field.bush)


func step(child: Companion, delta: float) -> void:
	if child == picker:
		_field.travel(child, _field.cargo == null, delta)
		return
	if not _valid():
		_cancel()
		return
	var sac := _sac_position()
	var bowl: Vector3 = _family._bowl - Vector3.UP * 0.12 if _dish.is_empty() else _dish.at
	var target: Vector3 = sac if _feeding else _field.leaf
	if _carrying:
		target = bowl if _feeding else sac
	var offset := (child.position - target) * Vector3(1, 0, 1)
	if offset.length() > 0.75:
		var goal := target + offset.normalized() * 0.68
		if _field.route_blocked(child, goal):
			_cancel()
			return
		child.forage(goal, _family.settings.foraging.home_mps, delta)
	elif not _carrying:
		_carrying = true
		_berry.show()
	else:
		_deliver()
		return
	if _carrying:
		_berry.global_position = child._body.global_position + Vector3.UP * 0.68


func _deliver() -> void:
	if _feeding:
		if not _garden.serve_stored(_berry, _storage(), _berry_entity, _dish):
			_cancel()
			return
	else:
		if not _family.resources.pack_loose(_berry, _storage(), _garden._structures.storage_sac.capacity):
			_cancel()
			return
		_field.reserve = null
	if not _sac.is_empty():
		_sac.node.scale = Vector3.ONE * (0.85 + _sac.storage.size() * 0.08)
	_cancel()
