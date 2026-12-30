extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

## The far patches, the bush and the cache have separate refill rules.
## Keep the same pickup when the resident takes it off the bush and delivers it.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const ForageView := preload("res://scripts/slime_forms/forage_view.gd")
const UtilitySelector := preload("res://scripts/ai/utility_selector.gd")
const Brain := preload("res://scripts/ai/island_brain.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Branch := preload("res://scripts/ai/meadow_branch.gd")
const RABBIT_TREE := preload("res://scripts/ai/forage_rabbit.tres")
const MeadowAnimal := preload("res://scripts/ai/meadow_animal.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const PEEK_SECONDS := 0.46

var fruit: RigidBody3D
var cargo: RigidBody3D
var reserve: RigidBody3D
var gathered := false
var bush: Vector3
var leaf: Vector3
var burrow: Vector3
var rabbit: Vector3
var fled := false
var rabbit_brain: BTPlayer
var rabbit_slot: Runtime.Objects
var rabbit_lod: ActorLOD
var rabbit_encounter: Encounter
var rabbit_ai: UtilitySelector
var rabbit_motion := Motion.new()
var animals: Dictionary[String, MeadowAnimal] = {}
var _locations: Dictionary[String, Vector3] = {}
var _rabbit_food_id := 0
var _rabbit_food: RigidBody3D:
	get:
		return _bag.pickup_for(_rabbit_food_id) if _rabbit_food_id else null
	set(item):
		_rabbit_food_id = item.entity if item else 0
var _player_distance := 0.0
var _bag: Node3D
var _settings: Dictionary
var _view := ForageView.new()
var _regrow := 0.0
var _late := true
var _wait := 0.0
var _bite := 0.0
var _retry := 0.0
var _fox: MeadowAnimal
var _hunt: Dictionary
var _rabbit_spec: Dictionary
var _fox_rest := 0.0
var _chase := 0.0
var _hide_time := 0.0
var _scan := 0.0


func setup(bag: Node3D, config: Dictionary, origin: Vector3, den: Vector3) -> void:
	_bag = bag
	_settings = config
	bush = origin + _point(config.bush)
	burrow = origin + _point(config.burrow)
	leaf = den + _point(config.leaf_offset)
	rabbit = burrow
	add_child(_view)
	var recipes: Dictionary = preload("res://data/world/catalog.tres").meadow_recipes()
	_view.setup(burrow, leaf, recipes.rabbit)
	_rabbit_spec = recipes.rabbit
	if is_inside_tree():
		_register_burrow()
	tree_entered.connect(_register_burrow)
	_attach_rabbit()
	_hunt = recipes[_rabbit_spec.predator].hunt
	for species: String in recipes:
		if not recipes[species].has("habitat"):
			continue
		var animal := MeadowAnimal.new()
		if species == _rabbit_spec.predator:
			_fox = animal
			animal.hunt = _pursue
			animal.can_hunt = _can_hunt
		animals[species] = animal
		add_child(animal)
		animal.setup(species, recipes, bag.terrain, burrow, bush)
	_ripen()


func _register_burrow() -> void:
	var service := Runtime.find(self) as Runtime
	if service:
		rabbit_slot = Runtime.Objects.logical_actor(service.entities, ["rabbit", burrow])
		tree_exiting.connect(rabbit_slot.release, CONNECT_ONE_SHOT)
	else:
		rabbit_slot = null


func _bind_rabbit() -> void:
	if rabbit_slot and not Runtime.attach_view(rabbit_slot, _view._rabbit, rabbit_lod):
		push_error("Cannot bind the foraging rabbit to its burrow")


func _attach_rabbit() -> void:
	var actor := _view._rabbit
	rabbit_encounter = Encounter.new()
	rabbit_encounter.attach(actor, Encounter.Kind.ANIMAL, 0.32)
	rabbit_lod = ActorLOD.new()
	rabbit_lod.attach(actor, ["rabbit", burrow])
	rabbit_lod.tree_entered.connect(_bind_rabbit)
	if rabbit_lod.is_inside_tree():
		_bind_rabbit()
	rabbit_brain = Brain.attach(actor, RABBIT_TREE, self)


func _release_rabbit() -> void:
	_view.release_rabbit()
	rabbit_brain = null
	rabbit_ai = null
	rabbit_lod = null
	rabbit_encounter = null


func bind_behaviors(branch: Branch) -> void:
	rabbit_ai = branch.ai
	branch.bind_action(&"flee", _flee, _can_flee)
	branch.bind_action(&"eat", _approach_food, _can_eat)
	branch.bind_action(&"search_food", _search_food, _can_leave)
	branch.bind_action(&"rest", _return_home)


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


func restore(delivered: bool, stocked: bool, remaining: float, returning := false) -> void:
	gathered = delivered
	if remaining > 0.0:
		_bag.consume_loose(fruit)
		fruit = null
		_regrow = remaining
	if stocked:
		reserve = _bag.add_item("berry", leaf + Vector3.UP * 0.22)
		reserve.freeze = true
		reserve.collect_only = true
	if returning:
		cargo = _bag.restore_held("berry", bush + Vector3.UP * 0.62, self)


# A pickup can already be freed before refresh. Check it before any object type conversion.
func _available(item: Variant) -> bool:
	return is_instance_valid(item) and item.freeze and _bag.can_take_loose(item)


func refresh_fruit(delta: float) -> void:
	_retry = maxf(0.0, _retry - delta)
	# Resources processes E and C first. Never award an already collected fruit.
	if not _available(reserve):
		reserve = null
	if _regrow > 0.0:
		_regrow -= delta
		if _regrow <= 0.0:
			_ripen()
	elif not _available(fruit):
		_picked()


func step_rabbit(delta: float, center: Vector3, adult: bool) -> void:
	_hide_time = maxf(0.0, _hide_time - delta)
	_scan = maxf(0.0, _scan - delta)
	_wait = maxf(0.0, _wait - delta)
	if not rabbit_brain:
		# A catch leaves only the burrow's clocks. The cache still follows the adult.
		if not _can_leave() and _peek() == 0.0:
			_view.refresh(rabbit, false, adult, delta, rabbit_motion, 0.0)
			return
		_view.mount_rabbit(_rabbit_spec)
		_attach_rabbit()
	_player_distance = center.distance_to(rabbit + Vector3.UP * 0.32)
	rabbit_encounter.sense(delta, rabbit != burrow, not rabbit_lod.near)
	var waiting := rabbit == burrow and not _can_leave() and rabbit_ai.current == &"rest"
	var decide := rabbit_lod.begin(delta, to_global(center),
			_chase > 0.0 or rabbit_motion.action == &"flee", null, ActorLOD.Mode.ACTIVE)
	rabbit_lod.tick_tree(rabbit_brain, rabbit_ai, delta, decide or not waiting)
	var peek := _peek()
	if peek > 0.0:
		rabbit_motion.heading = atan2(bush.x - burrow.x, bush.z - burrow.z)
	var visitor := Vector3.INF
	if rabbit_encounter.interested():
		visitor = to_local(rabbit_encounter.target.global_position)
	_view.refresh(rabbit, _bite > 0.0, adult, delta, rabbit_motion, peek, visitor,
			rabbit_lod.pose_due or peek > 0.0)


func _peek() -> float:
	var delay := maxf(_wait, _hide_time)
	if rabbit == burrow and not fled and delay > 0.0 and delay < PEEK_SECONDS and _available(fruit):
		return 1.0 - delay / PEEK_SECONDS
	return 0.0


func step_animals(delta: float, center: Vector3) -> void:
	_fox_rest = maxf(0.0, _fox_rest - delta)
	var body: RID = _bag.player.body.body_rid()
	if rabbit == burrow:
		_locations.erase("rabbit")
	else:
		_locations.rabbit = rabbit
	MeadowAnimal.step_group(animals, _locations, center, body, delta)
	if _chase > 0.0 and _fox.ai.current != &"hunt":
		_end_chase()


func _blocked(at: Vector3, target: Vector3) -> bool:
	var direction := (target - at).normalized()
	if direction.is_zero_approx():
		return false
	var query := PhysicsRayQueryParameters3D.create(at, at + direction * 0.56, PhysicsLayers.WORLD,
			[_bag.player.body.body_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func can_gather() -> bool:
	return cargo == null and reserve == null and _retry <= 0.0 and _available(fruit)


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
		if cargo != null and _bag.return_held(cargo, self):
			_bag.thaw_loose(cargo)
			cargo = null
		return
	var arrived := home.forage(target, _settings.home_mps, delta)
	if arrived and not gathering and cargo == null:
		home.greet_visitor(delta)
	if gathering and arrived and can_gather() and _bag.hold_loose(fruit, self):
		cargo = fruit
		_picked()
	if cargo == null:
		return
	if arrived and not gathering:
		if not _bag.return_held(cargo, self):
			return
		gathered = true
		reserve = cargo
		cargo = null
		reserve.position = leaf + Vector3.UP * 0.22
		reserve.collect_only = true
		Sounds.play_at(self, "delivery", reserve.position)
	else:
		cargo.position = home.position + Vector3.UP * 0.68


## The fox uses its normal selector and movement constraints. Only this terrace
## has a burrow, a competing food source and a recoverable rabbit population.
func _clear_path(start: Vector3, end: Vector3) -> bool:
	var lift := Vector3.UP * 0.32
	var ray := PhysicsRayQueryParameters3D.create(start + lift, end + lift, PhysicsLayers.WORLD,
			[_bag.player.body.body_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _can_hunt() -> bool:
	# Wait for the rabbit to commit to the open ground. Never enter the burrow.
	var cover := 0.45 if _chase > 0.0 or _bite > 0.0 else burrow.distance_to(bush) * 0.5
	return _fox_rest <= 0.0 and _fox.visible and rabbit.distance_to(burrow) > cover \
			and _fox.position.distance_to(rabbit) < _hunt.sight_m and _clear_path(_fox.position, rabbit)


func _pursue(delta: float) -> void:
	_chase += delta
	if _fox.pursue(rabbit, _hunt.speed_mps, delta):
		# The fox takes the rabbit, never its unfinished meal.
		_fox_rest = _hunt.fed_s
		_hide_time = _hunt.repopulate_s
		_chase = 0.0
		_rabbit_food = null
		_bite = 0.0
		rabbit = burrow
		rabbit_motion.cancel()
		_locations.erase("rabbit")
		# Ordinary escapes retain the same actor. Only a catch ends this life.
		_release_rabbit()
	elif _chase >= _hunt.max_s:
		_end_chase()


func _end_chase() -> void:
	_chase = 0.0
	_fox_rest = _hunt.retry_s


func _can_leave() -> bool:
	return not fled and _wait <= 0.0 and _hide_time <= 0.0


func _edible(item: Variant, checked := false) -> bool:
	if not is_instance_valid(item) or item.is_queued_for_deletion():
		return false
	if item == fruit:
		return _available(item)
	if item.kind != "berry" or item.freeze or item.collect_only or item.delivery_pending or item.cultivated:
		return false
	return (checked or _bag.can_take_loose(item)) and item.sleeping and absf(item.position.y - burrow.y) < 0.35 \
			and item.position.distance_to(burrow) <= _rabbit_spec.safe_m


func _can_eat() -> bool:
	return _can_leave() and _edible(_rabbit_food)


func _can_flee() -> bool:
	if not _can_leave():
		return false
	if rabbit != burrow and to_global(rabbit).distance_to(rabbit_encounter.threat) < _rabbit_spec.alert_m:
		return true
	if _player_distance < float(_settings.scare_m):
		return _available(fruit) or _edible(_rabbit_food)
	# The first quiet look is not a charge. Once the fox starts stalking,
	# the rabbit can notice the approach before the pounce.
	return _chase >= _hunt.stalk_s * 0.35 and rabbit.distance_to(_fox.position) < _rabbit_spec.alert_m \
			and _clear_path(rabbit, _fox.position)


func _flee(delta: float) -> void:
	if _player_distance < float(_settings.scare_m):
		fled = true
	else:
		_hide_time = _hunt.hide_s
	Sounds.play_at(self, "flee", rabbit)
	rabbit_motion.begin(&"flee", 0.14, rabbit_motion.heading)
	_return_home(delta)


func _return_home(delta: float) -> void:
	_rabbit_food = null
	_bite = 0.0
	if rabbit == burrow:
		if rabbit_motion.phase == Motion.Phase.RECOVER:
			rabbit_motion.advance(delta)
		else:
			rabbit_motion.cancel()
		return
	if rabbit_motion.action != &"flee" and rabbit_motion.action != &"return":
		rabbit_motion.begin(&"return", 0.0, rabbit_motion.heading)
	_move_rabbit(burrow, float(_settings.rabbit_mps) * 1.6, delta)
	if rabbit == burrow:
		rabbit_motion.recover(0.28)


func _move_rabbit(target: Vector3, pace: float, delta: float) -> void:
	rabbit_motion.advance(delta)
	var offset := target - rabbit
	if rabbit_motion.phase == Motion.Phase.PREPARE:
		pace = 0.0
	var step := rabbit_motion.steer(offset, pace, 24.0, 16.0, delta)
	if step.is_equal_approx(offset) or offset.length_squared() < 0.000001:
		rabbit = target
		rabbit_motion.speed = 0.0
	else:
		rabbit += step


func _food_at(item: RigidBody3D) -> Vector3:
	return bush if item == fruit else Vector3(item.position.x, burrow.y, item.position.z)


func _search_food(delta: float) -> void:
	_rabbit_food = null
	_bite = 0.0
	var best := INF
	if _available(fruit) and _clear_path(rabbit, bush):
		_rabbit_food = fruit
		best = rabbit.distance_squared_to(bush)
	# A ripe crop is always noticed immediately. Check loose fruit less often when idle.
	if _scan <= 0.0 or _rabbit_food_id:
		_scan = 0.25
		for item in _bag.food_candidates(burrow, _rabbit_spec.safe_m, true):
			if item == fruit or not _edible(item, _bag.local_food):
				continue
			var at := _food_at(item)
			var distance := rabbit.distance_squared_to(at)
			if distance < best and at.distance_to(burrow) > 0.55 and _clear_path(rabbit, at):
				best = distance
				_rabbit_food = item
	if _rabbit_food_id:
		_approach_food(delta)
	else:
		_return_home(delta)


func _approach_food(delta: float) -> void:
	var meal := _rabbit_food
	if not meal:
		_bite = 0.0
		return
	var at := _food_at(meal)
	var target := at + (burrow - at).normalized() * 0.45
	if rabbit_motion.action != &"forage":
		var facing := atan2(target.x - rabbit.x, target.z - rabbit.z) if rabbit == burrow else rabbit_motion.heading
		rabbit_motion.begin(&"forage", 0.0, facing)
	_move_rabbit(target, _settings.rabbit_mps, delta)
	if not rabbit.is_equal_approx(target):
		_bite = 0.0
		return
	_bite += delta
	if _bite < float(_settings.bite_s) or not _edible(meal):
		return
	if not _bag.consume_loose(meal, _rabbit_food_id):
		return
	if meal == fruit:
		_picked()
	else:
		_hide_time = _hunt.hide_s
	_rabbit_food = null
	_bite = 0.0
	Sounds.play_at(self, "bite", rabbit)
