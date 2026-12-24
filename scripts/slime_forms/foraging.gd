extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

## The far patches, the bush and the cache have separate refill rules.
## Keep the same pickup when the resident takes it off the bush and delivers it.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const ForageView := preload("res://scripts/slime_forms/forage_view.gd")
const UtilitySelector := preload("res://scripts/ai/utility_selector.gd")

var fruit: RigidBody3D
var cargo: RigidBody3D
var reserve: RigidBody3D
var bush: Vector3
var leaf: Vector3
var burrow: Vector3
var rabbit: Vector3
var fled := false
var rabbit_ai := UtilitySelector.new()
var _rabbit_food: RigidBody3D
var _player_distance := 0.0
var _bag: Node3D
var _settings: Dictionary
var _view := ForageView.new()
var _regrow := 0.0
var _late := true
var _wait := 0.0
var _bite := 0.0
var _retry := 0.0


func setup(bag: Node3D, config: Dictionary, origin: Vector3, den: Vector3) -> void:
	_bag = bag
	_settings = config
	bush = origin + _point(config.bush)
	burrow = origin + _point(config.burrow)
	leaf = den + _point(config.leaf_offset)
	rabbit = burrow
	rabbit_ai.register(&"flee", _flee_score, _flee)
	rabbit_ai.register(&"eat", _eat_score, _approach_food)
	rabbit_ai.register(&"search_food", _search_score, _search_food)
	rabbit_ai.register(&"rest", func(): return 10.0, _return_home)
	add_child(_view)
	_view.setup(burrow, leaf)
	_ripen()


func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _ripen() -> void:
	fruit = _bag.add_item("berry", bush + Vector3.UP * 0.62)
	fruit.freeze = true
	_wait = _settings.late_start_s if _late else 0.0
	_late = not _late
	fled = false


func _picked() -> void:
	fruit = null
	_regrow = _settings.regrow_s


func refresh_fruit(delta: float) -> void:
	_retry = maxf(0.0, _retry - delta)
	# Resources processes E and C first. Never award an already collected fruit.
	if not is_instance_valid(reserve) or not _bag.loose.has(reserve) or not reserve.freeze:
		reserve = null
	if _regrow > 0.0:
		_regrow -= delta
		if _regrow <= 0.0:
			_ripen()
	elif not is_instance_valid(fruit) or not _bag.loose.has(fruit) or not fruit.freeze:
		_picked()


func step_rabbit(delta: float, center: Vector3, adult: bool) -> void:
	_wait = maxf(0.0, _wait - delta)
	_player_distance = center.distance_to(rabbit + Vector3.UP * 0.32)
	if not is_instance_valid(_rabbit_food) or _rabbit_food != fruit:
		_rabbit_food = null
		_bite = 0.0
	rabbit_ai.step(delta)
	_view.refresh(rabbit, _bite > 0.0, adult)


func _blocked(at: Vector3, target: Vector3) -> bool:
	var direction := (target - at).normalized()
	if direction.is_zero_approx():
		return false
	var query := PhysicsRayQueryParameters3D.create(at, at + direction * 0.56, 1,
			[_bag.player.body.body_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func can_gather() -> bool:
	return fruit != null and cargo == null and reserve == null and _retry <= 0.0


func route_blocked(home: Companion, target: Vector3) -> bool:
	if not _blocked(home.position, Vector3(target.x, home.position.y, target.z)):
		return false
	_retry = 2.0
	return true


func travel(home: Companion, gathering: bool, delta: float) -> void:
	var target := leaf + (bush - leaf).normalized() * 0.66
	if gathering:
		target = bush + (leaf - bush).normalized() * 0.68
	if route_blocked(home, target):
		if cargo != null:
			cargo.freeze = false
			_bag.loose.append(cargo)
			cargo = null
		return
	var arrived := home.forage(target, _settings.home_mps, delta)
	if gathering and arrived and can_gather():
		cargo = fruit
		_bag.loose.erase(cargo)
		_picked()
	if cargo == null:
		return
	if arrived and not gathering:
		reserve = cargo
		cargo = null
		reserve.position = leaf + Vector3.UP * 0.22
		Sounds.play_at(self, "delivery", reserve.position)
		reserve.collect_only = true
		_bag.loose.append(reserve)
	else:
		cargo.position = home.position + Vector3.UP * 0.68


func _search_score() -> float:
	return 40.0 if not fled and _wait <= 0.0 else 0.0


func _eat_score() -> float:
	return 70.0 if _rabbit_food != null else 0.0


func _flee_score() -> float:
	if fruit == null or fled or _wait > 0.0:
		return 0.0
	return 100.0 if _player_distance < float(_settings.scare_m) else 0.0


func _flee(delta: float) -> void:
	fled = true
	Sounds.play_at(self, "flee", rabbit)
	_return_home(delta)


func _return_home(delta: float) -> void:
	_rabbit_food = null
	_bite = 0.0
	rabbit = rabbit.move_toward(burrow, float(_settings.rabbit_mps) * delta * 1.6)


func _search_food(delta: float) -> void:
	_rabbit_food = fruit
	if _rabbit_food == null:
		_return_home(delta)
	else:
		_approach_food(delta)


func _approach_food(delta: float) -> void:
	var target := bush + (burrow - bush).normalized() * 0.45
	rabbit = rabbit.move_toward(target, float(_settings.rabbit_mps) * delta)
	if not rabbit.is_equal_approx(target):
		_bite = 0.0
		return
	_bite += delta
	if _bite >= float(_settings.bite_s):
		Sounds.play_at(self, "bite", rabbit)
		_bag.loose.erase(fruit)
		fruit.queue_free()
		_picked()
		_rabbit_food = null
		_bite = 0.0
