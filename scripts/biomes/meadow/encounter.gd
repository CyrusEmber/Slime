extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

const Actor := preload("res://scripts/biomes/meadow/actor.gd")
const Mushroom := preload("res://scripts/biomes/meadow/bounce_mushroom.gd")
const Motion := Actor.Motion
const Brush := Actor.Brush
const Survey := preload("res://scripts/biomes/meadow/survey.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const FLAT := Actor.FLAT
const LIGHT_KG := 1.05
const BITE_S := 0.85

var actors := {}
var cap := Mushroom.new()
var hunt := Motion.new()
var bites := 0
var catches := 0
var rider := 0
var nudges := 0
var burrow: Vector3
var tunnel: Vector3
var bite := 0.0
var carried: RigidBody3D
var _food: RigidBody3D
var _bag: Node
var _clock := 0.0
var _hide := 0.0
var _rest := 0.0
var _carry := 0.0
var _scan := 0.0
var _danger := false
var _flee := false
var _back: AnimatableBody3D
var _top := 0.0
var _nudge := 0.0
var _release := 0.0
var _active := false
var _ground: Callable
var _trunks: Array[Dictionary] = []
var _to_young := true
var _forage_scan := 0.0


func setup(site: Dictionary, wild: RefCounted, shared: Dictionary, bag: Node,
		definitions := Survey.BIOME) -> void:
	name = site.id
	_bag = bag
	_ground = wild.ground
	_trunks = site.trees
	WorldObject.mount(self, cap, site.cap)
	cap.transform = site.cap.transform
	cap.setup(shared.mushroom, bag != null)
	for key in site.homes:
		var actor := Actor.new()
		WorldObject.mount(self, actor, site.homes[key])
		var home: Dictionary = site.homes[key]
		var definition := definitions.member(home.definition_id) if home.has("definition_id") else null
		actor.setup(home, wild.recipes, _walkable, shared, definition)
		actors[key] = actor
	if actors.has("rabbit"):
		burrow = actors.rabbit.home
		var path := burrow.direction_to(actors.red_fox.home)
		tunnel = burrow + path * 1.35
		var earth := Brush.new()
		for hole: Vector3 in [burrow, tunnel]:
			var radius := 0.5 if hole == burrow else 0.28
			earth.oval(hole - burrow, Vector3(radius, 0.14, radius), Color("93664b"))
			earth.oval(hole - burrow + Vector3.UP * 0.079,
					Vector3(radius * 0.75, 0.09, radius * 0.76), Color("49372c"))
		Brush.mount(self, earth.bake(), burrow)
	if actors.has("adult") and bag:
		_back = AnimatableBody3D.new()
		_back.sync_to_physics = false
		_back.collision_layer = PhysicsLayers.SOLID_WORLD
		_back.collision_mask = 0
		var seat := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.52, 0.29, 0.91)
		seat.shape = shape
		_back.add_child(seat)
		add_child(_back)
		_top = 0.858 * actors.adult.pose.scale.y
		_move_back()


func _walkable(p: Vector2, radius: float) -> float:
	var offset := p.distance_to(Vector2(cap.position.x, cap.position.z))
	if offset < Mushroom.TOP + radius or offset > Survey.Wildlife.RANGE * 1.9:
		return INF
	for tree in _trunks:
		var wood := 1.3 if tree.species == "white_oak" else 0.7
		if p.distance_to(Survey._xz(tree)) < radius + wood:
			return INF
	return _ground.call(p, radius)


func _move_back() -> void:
	var deer: Actor = actors.adult
	_back.transform = deer.transform.translated_local(Vector3(0, _top - 0.145, -0.1))


func interrupt() -> void:
	cap.interrupt()
	rider = 0
	_release = 0.0
	_nudge = 0.0
	for actor in actors.values():
		actor.motion.cancel()
	_food = null
	bite = 0.0
	if hunt.phase != Motion.Phase.IDLE:
		_rest = actors.red_fox.recipe.hunt.retry_s
	hunt.cancel()
	_drop()
	_active = false


func _exit_tree() -> void:
	interrupt()


func _drop() -> void:
	if is_instance_valid(carried) and is_instance_valid(_bag) and _bag.is_inside_tree():
		_bag._release(carried, carried.global_position, Vector3.ZERO)
	carried = null
	_carry = 0.0


func edible(item: Variant) -> bool:
	return edible_berry(item, _bag)


static func edible_berry(item: Variant, bag: Node) -> bool:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or item.kind != "berry":
		return false
	if item.collect_only or item.delivery_pending or item.cultivated or item.freeze or not item.sleeping:
		return false
	if item not in bag.loose:
		return false
	if bag.colony:
		var protected: Node = bag.colony.foraging
		if protected and item in [protected.cargo, protected.reserve, protected.fruit]:
			return false
	return true


func _find_food(from: Vector3, limit: float) -> RigidBody3D:
	var best: RigidBody3D
	for item in _bag.loose:
		if not edible(item):
			continue
		var at: Vector3 = item.global_position
		var distance := at.distance_to(from)
		if distance >= limit or absf(at.y - from.y) > 0.35 or at.distance_to(burrow) < 0.55:
			continue
		var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.23, at, PhysicsLayers.WORLD)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			best = item
			limit = distance
	return best


func _rabbit(delta: float, center: Vector3, alarm: bool) -> void:
	_scan -= delta
	var rabbit: Actor = actors.rabbit
	var fox: Actor = actors.red_fox
	var proximity := center.distance_to(rabbit.position + Vector3.UP * 0.32)
	var danger: bool = alarm or proximity < rabbit.recipe.alert_m
	if hunt.phase == Motion.Phase.ACTIVE or (hunt.phase == Motion.Phase.PREPARE and hunt.progress() > 0.35):
		danger = danger or fox.position.distance_to(rabbit.position) < rabbit.recipe.alert_m
	if danger or _hide > 0:
		_flee = true
		_food = null
		bite = 0
	if _flee:
		rabbit.drive(&"dive", burrow, rabbit.recipe.speed * 2.6, delta)
		if rabbit.position.distance_to(burrow) < 0.06:
			rabbit.hide()
			if _hide <= 0 and not danger and proximity > rabbit.recipe.safe_m:
				_flee = false
				rabbit.show()
				rabbit.drive(&"peek", tunnel, 0, delta)
		return
	if rabbit.action == &"peek" and rabbit.time < 0.75:
		rabbit.drive(&"peek", tunnel, 0, delta)
		return
	if not edible(_food):
		bite = 0
		_food = null
		if _scan <= 0:
			_scan = 0.25
			_food = _find_food(burrow, rabbit.recipe.safe_m)
	if _food:
		var target := _food.global_position.move_toward(burrow, 0.4)
		var eating := ((rabbit.position - target) * FLAT).length() < 0.08
		rabbit.drive(&"nibble" if eating else &"bound", target, 0 if eating else rabbit.recipe.speed, delta)
		bite = bite + delta if eating else 0.0
		if bite >= BITE_S and edible(_food):
			_bag.loose.erase(_food)
			_food.queue_free()
			_food = null
			bites += 1
			bite = 0
	else:
		var t := fmod(_clock, 7.0)
		var goal := tunnel if t < 4.8 else burrow
		var intent := &"rear" if t < 1.0 else (&"sniff" if t < 2.0 else &"bound")
		rabbit.drive(intent, goal, rabbit.recipe.speed if t >= 2.0 else 0.0, delta)


func _fox(delta: float, center: Vector3, flame: bool, small: bool) -> void:
	var fox: Actor = actors.red_fox
	var rabbit: Actor = actors.rabbit
	var config: Dictionary = fox.recipe.hunt
	var distance := fox.position.distance_to(center)
	_forage_scan -= delta
	var alert: float = fox.recipe.safe_m if _danger or flame else fox.recipe.alert_m
	_danger = distance < alert
	if _danger:
		if hunt.phase != Motion.Phase.IDLE:
			_rest = config.retry_s
		hunt.cancel()
		_drop()
		var away := (fox.position - center).slide(Vector3.UP).normalized()
		fox.drive(&"flee", fox.position + away, fox.recipe.speed * 2.6, delta, hunt)
		return
	if is_instance_valid(carried):
		_carry -= delta
		fox.drive(&"carry", fox.home, fox.recipe.speed, delta, hunt)
		carried.global_position = fox.pose.parts.head.to_global(Vector3(0, -0.09, 0.36))
		if _carry <= 0:
			_drop()
		return
	var exposed := rabbit.visible and not _flee and rabbit.position.distance_to(burrow) > 0.61
	var sight: bool = exposed and fox.position.distance_to(rabbit.position) < config.sight_m
	if sight and _rest <= 0 and hunt.phase == Motion.Phase.IDLE:
		hunt.begin(&"hunt", config.stalk_s, fox.rotation.y)
	if hunt.phase in [Motion.Phase.ACTIVE, Motion.Phase.PREPARE]:
		if not sight or hunt.elapsed >= config.max_s:
			hunt.recover(config.search_s)
			_rest = config.retry_s
		else:
			hunt.advance(delta)
			var pounce := hunt.phase == Motion.Phase.ACTIVE
			fox.drive(&"pounce" if pounce else &"crouch", rabbit.position,
					config.speed_mps if pounce else 0.26, delta, hunt)
			if pounce and fox.position.distance_to(rabbit.position) <= fox.recipe.radius + rabbit.recipe.radius:
				catches += 1
				_hide = config.repopulate_s
				_rest = config.fed_s
				_food = null
				bite = 0.0
				hunt.cancel()
			return
	if hunt.phase == Motion.Phase.RECOVER:
		hunt.advance(delta)
		fox.drive(&"search", tunnel, 0.35, delta, hunt)
		return
	if small and distance < fox.recipe.safe_m:
		fox.drive(&"observe", center, 0.0, delta, hunt)
		return
	if _forage_scan <= 0.0:
		_forage_scan = 0.25
		var snack := _find_food(fox.position, 0.73)
		if snack and snack != _food:
			_bag.loose.erase(snack)
			_bag._pack(snack)
			carried = snack
			carried.show()
			_carry = 3.0
	var t := fmod(_clock, 11.0)
	var action := &"sniff" if t < 1.2 else (&"patrol" if t < 7.0 else (&"shake" if t < 7.7 else &"curl"))
	var goal := fox.home.move_toward(tunnel, 0.52) if t < 4.0 else fox.home
	fox.drive(action, goal, fox.recipe.speed if action == &"patrol" else 0.0, delta, hunt)


## Return a velocity change, never a stored body reference. A jump invalidates
## the ride before this stride can impart its horizontal displacement.
func deer_step(delta: float, id: int, center: Vector3, bottom: float, mass: float,
		velocity: Vector3, jump: bool) -> Vector3:
	var deer: Actor = actors.adult
	var fawn: Actor = actors.fawn
	var before := deer.position
	var relative := _back.to_local(center)
	var gap := bottom - (deer.position.y + _top)
	_release = maxf(0.0, _release - delta)
	var supported := absf(relative.x) < 0.37 and absf(relative.z) < 0.55 and absf(gap) < 0.15
	if jump or rider != 0 and rider != id:
		_release = 0.42
	if not supported or _release > 0.0 or mass > LIGHT_KG or velocity.y > 1.45:
		rider = 0
	elif id != 0:
		rider = id
	var time := fmod(_clock, 16.0)
	var threat := center.distance_to(fawn.position) < 1.55 and rider == 0 and _release <= 0.0
	var push := Vector3.ZERO
	if threat:
		_nudge += delta
		deer.drive(&"lower", center, 0.0 if _nudge < 0.55 else 1.35, delta)
		if _nudge >= 0.55 and _nudge < 1.4 and center.distance_to(deer.position) < 1.32:
			push = (center - deer.position).slide(Vector3.UP).normalized() * 1.65 + Vector3.UP * 0.52
			_nudge = 1.4
			nudges += 1
	else:
		_nudge = 0.0
		var turn := deer.home.move_toward(fawn.home, 1.65)
		if rider:
			if deer.position.distance_to(turn if _to_young else deer.home) < 0.12:
				_to_young = not _to_young
		else:
			_to_young = time < 8.0
		var goal := turn if _to_young else deer.home
		var walking := time < 3.0 or time > 8.0 and time < 11.0 or rider != 0
		var intent := &"guide" if walking else (&"drink" if time < 8.0 else &"graze")
		if not rider and _release == 0 and center.distance_to(deer.position) < deer.recipe.alert_m \
				and not (absf(relative.x) < 0.65 and absf(relative.z) < 0.75 and gap > 0.0):
			intent = &"flee"
			goal = turn if turn.distance_to(center) > deer.home.distance_to(center) else deer.home
			walking = true
		var pace: float = deer.recipe.speed * (2.6 if intent == &"flee" else 1.0)
		deer.drive(intent, goal, pace if walking else 0.0, delta)
	var watch := deer.position.distance_to(fawn.position)
	var follow := watch > 2.5
	var follow_goal := deer.position.move_toward(fawn.position, 2.0)
	fawn.drive(&"follow" if follow else &"graze", follow_goal, fawn.recipe.speed if follow else 0, delta)
	_move_back()
	if rider:
		var stride := (deer.position - before) / delta
		push = ((stride - velocity) * FLAT).limit_length(12.0 * delta)
	return push


func step(delta: float, player: Node) -> void:
	var body: Node3D = player.body
	var center: Vector3 = body.body_center()
	var radial := ((cap.position - center) * FLAT).length()
	if radial > Schedule.FAR_M:
		if _active:
			interrupt()
		hide()
		return
	show()
	_active = true
	_clock += delta
	_rest = maxf(0, _rest - delta)
	_hide = maxf(0, _hide - delta)
	var rigid := body is RigidBody3D
	var solver: Node3D = body if rigid else body.get_node("Slime")
	var mass: float = solver.mass if rigid else solver.total_mass
	var velocity: Vector3 = body.body_velocity()
	var bottom: float = center.y - body.body_extent(Vector3.DOWN)
	var id := body.get_instance_id()
	var launch := cap.sample(id, bottom - cap.position.y, radial, velocity.y, mass, delta)
	var change := Vector3.ZERO
	if actors.has("adult"):
		change = deer_step(delta, id, center, bottom, mass, velocity, body.rider_push_active())
	if launch > 0:
		# Like XPBD's own jump, finish the previous landing's absorption before
		# applying a new impulse. Otherwise the solver cancels it one tick later.
		if not rigid:
			solver.cancel_jump_charge()
			solver._absorb_left = 0.0
		change = Vector3.UP * maxf(0.0, launch - velocity.y)
		rider = 0
	if not change.is_zero_approx():
		solver.apply_central_impulse(change * mass)
	if actors.has("rabbit"):
		_rabbit(delta, center, false)
		_fox(delta, center, player.form_id == "fire", mass <= LIGHT_KG)
