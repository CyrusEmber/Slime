extends Node3D

const Pose := preload("res://scripts/environment/meadow_pose.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const Brain := preload("res://scripts/ai/island_brain.gd")
const Branch := preload("res://scripts/ai/meadow_branch.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const TREE := preload("res://scripts/ai/meadow.tres")
const Recipes := preload("res://scripts/environment/prop_recipes.gd")
const FLAT := Vector3(1, 0, 1)
const SOCIAL := [&"greet", &"accompany"]
const PURSUIT := [&"hunt", &"search"]
const SHELTER := [&"withdraw", &"tuck"]
const Schedule := preload("res://scripts/activity/schedule.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")

var brain: BTPlayer
var lod := ActorLOD.new()
var _player_local := Vector3.INF
var _player_center: Vector3:
	get:
		# Another member can move this parent between sensing and acting.
		var parent := get_parent_node_3d()
		return parent.to_global(_player_local) if _player_local.is_finite() and parent else _player_local
var _pending_turn := false
var _pose_travel := 0.0
var _pose_turn := 0.0
var _accumulate_turns := false
var ai: Selector
var encounter := Encounter.new()
var hunt: Callable
var can_hunt: Callable
var pursuit: Motion
var _last_seen: Vector3
var pose := Pose.new()
var _recipe: Dictionary
var _predator_id: String
var _alert_range: float
var _safe_range: float
var _speed: float
var _reaction: StringName
var _rest_action: StringName
var _terrain: Node3D
var _query := PhysicsShapeQueryParameters3D.new()
var _excluded_body := RID()
var _rng := RandomNumberGenerator.new()
var _home: Vector3
var _target: Vector3
var _threat: Vector3
var _predator := Vector3.INF
var _other := Vector3.INF
var _noticed := false
var _look_left := 0.0
var _locations: Dictionary[String, Vector3]
var _clearance: Dictionary[String, float] = {}
var _distance := INF
var _pause := 0.0
var _radius: float
var _range: float
var _probe_height: float
var _ground: Callable
var _social: StringName
var _friend := ""
var _focus: Vector3
var _social_left := 0.0
var _cooldown := 0.0
var _signal := Vector3.INF
var _visitor := Vector3.INF
var reuse_conditions := OS.get_environment("SLIME_ANIMAL_REUSE") != "0"
var _chosen_social: StringName
var _chosen_action: StringName
var _chosen_flags := -1
var locomotion := Motion.new()
var _aim := Vector3.ZERO
var _pace := 0.0


func setup(species: String, recipes: Dictionary, terrain: Node3D, burrow: Vector3, bush: Vector3) -> void:
	var along := ((bush - burrow) * FLAT).normalized()
	var span := burrow.distance_to(bush)
	var offset: Array = recipes[species].habitat
	_range = span * 0.82
	_home = burrow.lerp(bush, offset[0]) + along.cross(Vector3.UP) * span * float(offset[1])
	_terrain = terrain
	_init_species(species, recipes, hash(burrow))
	hide()


func settle(species: String, recipes: Dictionary, home: Vector3, roam_range: float, ground: Callable) -> void:
	_home = home
	_range = roam_range
	_ground = ground
	_init_species(species, recipes, hash(home))
	position = home
	_target = _spot()
	rotation.y = atan2(_target.x - home.x, _target.z - home.z)


func _init_species(species: String, recipes: Dictionary, placement: int) -> void:
	lod.prefer_near = true
	lod.use_ecs_phase = true
	name = species
	var recipe: Dictionary = recipes[species]
	_recipe = recipe
	_accumulate_turns = recipe.get("accumulate_turns", false)
	_predator_id = recipe.get("predator", "")
	_alert_range = recipe.alert_m
	_safe_range = recipe.safe_m
	_speed = recipe.speed
	_reaction = recipe.reaction
	_rest_action = recipe.rest
	_radius = recipe.radius
	for id: String in recipes:
		if id != species:
			_clearance[id] = _radius + recipes[id].radius
	var seed_value := Recipes.variant_seed(species, int(recipe.seed), placement)
	_rng.seed = seed_value
	add_child(pose)
	pose.assemble(species, recipe, seed_value)
	if recipe.rest in ["graze", "peck"]:
		# Lowered muzzles and beaks sweep below the body probe.
		var sweep := CylinderShape3D.new()
		sweep.height = recipe.shape.height
		sweep.radius = pose.grazing_reach()
		_query.shape = sweep
		_probe_height = sweep.height * 0.5
	else:
		var clearance := SphereShape3D.new()
		clearance.radius = _radius * 0.7
		_query.shape = clearance
		_probe_height = clearance.radius
	_query.collision_mask = PhysicsLayers.WORLD
	_probe_height += 0.045 + 0.21 * _query.shape.radius if _ground.is_valid() else 0.045
	encounter.attach(self, Encounter.Kind.ANIMAL, 0.32)
	preload("res://scripts/activity/runtime.gd").attach_actor(
			self, lod, [species, placement])
	brain = Brain.attach(self, TREE, self)


func bind_behaviors(branch: Branch) -> void:
	ai = branch.ai
	branch.bind_action(&"reaction", _react, _alert, _recipe.reaction, _danger_bonus)
	branch.bind_action(&"warned", _respond, func(): return _social == &"warned")
	branch.bind_action(&"observe", _observe, func(): return _look_left > 0.0)
	branch.bind_action(&"notice", _notice, func(): return _visitor.is_finite())
	branch.bind_action(&"track", _respond, func(): return _social == &"track")
	branch.bind_action(&"greet", _respond, func(): return _social == &"greet")
	branch.bind_action(&"accompany", _accompany, func(): return _social == &"accompany")
	branch.bind_action(&"rest", _rest, func(): return _pause > 0.0, _recipe.rest)
	branch.bind_action(&"roam", _roam)
	if not hunt.is_null():
		pursuit = Motion.new()
		branch.bind_action(&"hunt", hunt, can_hunt)
		branch.bind_action(&"search", _search, _lost_prey)


func _clear(at: Vector3) -> bool:
	# Stay on the dry terrace and test the animal's width against solid props.
	if not _ground.is_valid() and absf(_terrain.height_at(at.x, at.z) - _home.y) > 0.04:
		return false
	_query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * _probe_height)
	return get_world_3d().direct_space_state.intersect_shape(_query, 1).is_empty()


func _spot() -> Vector3:
	return _home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0.0, TAU)) \
			* _rng.randf_range(_range * 0.3, _range)


func sense(center: Vector3, locations: Dictionary[String, Vector3], delta := 0.0,
		observers: Encounter.Observers = null, grouped := false) -> void:
	_pending_turn = grouped
	_player_local = center
	_threat = center
	if _social in SOCIAL:
		_focus = locations.get(_friend, Vector3.INF)
		if position.distance_to(_focus) > (3.6 if _social == &"greet" else 4.5):
			_social = &""
	_predator = locations.get(_predator_id, Vector3.INF)
	_visitor = Vector3.INF
	if delta > 0.0 and is_visible_in_tree():
		encounter.sense(delta, true, not lod.near, observers)
		if encounter.interested():
			_visitor = get_parent_node_3d().to_local(encounter.target.global_position)
		if encounter.threat.is_finite():
			var visitor := get_parent_node_3d().to_local(encounter.threat)
			# Keep the two nearest threats for the existing escape bisector.
			if position.distance_squared_to(_threat) > position.distance_squared_to(_predator):
				_threat = _closer(_threat, visitor)
			else:
				_predator = _closer(_predator, visitor)
	_signal = _closer(_predator, _threat) if _predator.is_finite() else _threat
	if position.distance_to(_signal) >= _alert_range:
		_signal = Vector3.INF


func _closer(a: Vector3, b: Vector3) -> Vector3:
	return a if position.distance_squared_to(a) < position.distance_squared_to(b) else b


func _exit_tree() -> void:
	# Removing and reattaching the same node invalidates its sensed turn.
	_pending_turn = false


static func _present(animal: Variant) -> bool:
	if not is_instance_valid(animal):
		return false
	var node: Node3D = animal
	return not node.is_queued_for_deletion() and node.is_inside_tree()


## Read all direct threats before sharing warnings. Never forward a relayed alarm.
static func step_group(animals: Dictionary, locations: Dictionary[String, Vector3],
		center: Vector3, body: RID, delta: float) -> void:
	if animals.is_empty():
		return
	var ids := animals.keys()
	var members := animals.values()
	for i in range(members.size() - 1, -1, -1):
		var animal: Variant = members[i]
		if not _present(animal):
			locations.erase(ids[i])
			members.remove_at(i)
			ids.remove_at(i)
		elif animal._pending_turn:
			# An updated signal may request this group again during delivery.
			return
	if members.is_empty():
		return
	var view := Schedule.capture(members[0].get_viewport())
	var observers: Encounter.Observers = members[0].encounter.begin_batch() if members.size() > 1 else null
	for animal in members:
		animal.sense(center, locations, delta, observers, true)
	var nearest := closest_peers(members)
	for i in members.size():
		members[i]._encounter(animals, members, delta, nearest[i] if not nearest.is_empty() else -2)
	# Actions may interrupt or retire a later member. Keep the sensed roster,
	# but read danger and publish each new position at its original turn.
	for i in members.size():
		var id: String = ids[i]
		if is_instance_valid(members[i]) and members[i]._take_turn(animals, id, delta, body, locations, view):
			continue
		# A callback can replace a binding. Publish the replacement's current
		# position without delivering the old actor's turn to it.
		var current: Variant = animals.get(id)
		if is_instance_valid(current):
			var occupant: Node3D = current
			if not occupant.is_queued_for_deletion() and occupant.is_inside_tree() and occupant.visible:
				locations[id] = occupant.position
				continue
		locations.erase(id)


func _take_turn(animals: Dictionary, id: String, delta: float, body: RID,
		locations: Dictionary[String, Vector3], view: Schedule.View) -> bool:
	if _pending_turn and not is_queued_for_deletion() and animals.get(id) == self:
		step(delta, body, locations, view)
		if _pending_turn and not is_queued_for_deletion() and animals.get(id) == self and visible:
			_pending_turn = false
			locations[id] = position
			return true
	_pending_turn = false
	return false


static func closest_peers(members: Array) -> PackedInt32Array:
	var query := Queries.native
	if members.size() >= 3 and query and query.has_method(&"nearest_peers"):
		return query.nearest_peers(members, 4.5)
	return PackedInt32Array()


func _encounter(animals: Dictionary, members: Array, delta: float, peer := -2) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if not visible or _signal.is_finite() or ai.current == _reaction:
		return
	if _social in SOCIAL:
		var friend: Variant = animals.get(_friend)
		if not _present(friend) or not friend.visible:
			_social = &""
		elif friend._signal.is_finite():
			_begin(&"warned", friend._signal, 0.78)
			return
		elif _social == &"greet" and _social_left <= 0.0 and friend._social_left <= 0.0 \
				and ai.current == &"greet" and friend._social == &"greet" \
				and friend.ai.current == &"greet" and friend._friend == name and _radius < friend._radius:
			# One follower only. The larger partner keeps its own destination.
			_begin(&"accompany", friend.position, 2.6)
			return
	# Only a greeting can be interrupted by a new warning during cooldown.
	if _cooldown > 0.0 and _social != &"greet":
		return
	var nearest: Node3D
	var best := 4.5
	if peer >= 0:
		nearest = members[peer]
		best = position.distance_to(nearest.position)
	elif peer == -2:
		for other: Node3D in members:
			if other == self or not other.visible:
				continue
			var gap := position.distance_to(other.position)
			if gap < best:
				nearest = other
				best = gap
	if not nearest:
		return
	if nearest._signal.is_finite() and name != &"red_fox" and _social != &"warned" \
			and (_cooldown <= 0.0 or _social == &"greet"):
		_begin(&"warned", nearest._signal, 0.78)
	elif _cooldown <= 0.0 and _look_left <= 0.0 and not _noticed:
		if name == &"red_fox" and nearest._recipe.get("predator") == "red_fox":
			_begin(&"track", nearest.position, 1.6)
		elif name != &"red_fox" and nearest.name != &"red_fox" and best < 3.1:
			_friend = nearest.name
			_begin(&"greet", nearest.position, 1.1)


func _begin(action: StringName, target: Vector3, duration: float) -> void:
	_focus = target
	_social = action
	_social_left = duration
	_cooldown = duration + 5.0


func _respond(_delta: float) -> void:
	var offset := (_focus - position) * FLAT
	if _social == &"track":
		if offset.length() <= 0.95:
			_social_left = 0.0
		else:
			_aim = offset.limit_length(offset.length() - 0.95)
			_pace = _speed
		return
	_aim = offset


func _accompany(_delta: float) -> void:
	var offset := (_focus - position) * FLAT
	var room := offset.length() - _clearance[_friend] - 0.52
	_aim = offset
	if room > 0.04:
		_aim = offset.limit_length(room)
		_pace = _speed * smoothstep(0.0, 0.72, room)


func _crowded(at: Vector3) -> bool:
	if Queries.landing:
		return Queries.landing.overlaps_clearance(at, position, visible, _locations, _clearance)
	for id: String in _locations:
		var clearance: float = _clearance.get(id, 0.0)
		if clearance <= 0.0:
			continue
		var other := _locations[id]
		var gap := at.distance_to(other)
		# Allow an animal to move away if the rabbit just entered its space.
		if gap < clearance and (not visible or gap <= position.distance_to(other)):
			return true
	return false


func step(delta: float, body: RID, locations: Dictionary[String, Vector3], view: Schedule.View = null) -> void:
	if body != _excluded_body:
		_excluded_body = body
		_query.exclude = [body]
	_locations = locations
	if not visible:
		# Try several candidates before deferring placement in a crowded habitat.
		for i in 12:
			var start := _spot()
			if i >= 6:
				start = _home.lerp(start, 1.8)
			if _clear(start) and not _crowded(start):
				if not _clear(_home):
					_home = start
				position = start
				_target = _spot()
				show()
				break
		if not visible:
			return
	_other = _predator
	if _predator.is_finite() and position.distance_squared_to(_predator) < position.distance_squared_to(_threat):
		_other = _threat
		_threat = _predator
	_distance = position.distance_to(_threat)
	# Only the first approach interrupts a routine. Danger always preempts observation.
	var nearby := _distance < _safe_range
	var danger := _alert()
	if not nearby or danger:
		_look_left = 0.0
	elif not _noticed:
		_look_left = 0.65
	_noticed = nearby
	if danger or _social_left <= 0.0:
		_social = &""
	var previous := position
	var facing := rotation.y
	_aim = Vector3.ZERO
	_pace = 0.0
	var action := ai.current
	var urgent := danger or action in PURSUIT
	var quiet := not pursuit and _social == &"" and not nearby and not _visitor.is_finite() \
			and not _signal.is_finite() and (action == &"roam" or action == _rest_action)
	var mode := ActorLOD.Mode.PAUSABLE if quiet else ActorLOD.Mode.ACTIVE
	var decide := lod.begin(delta, _player_center, urgent, view, mode)
	if lod.level == Schedule.Level.DORMANT:
		_pose_travel = 0.0
		_pose_turn = 0.0
		return
	# Only reaction has a variable bonus. For a calm non-hunter the
	# winning leaf is stable while all its eligibility inputs are stable.
	# A moving focus is still read by the action on every physics step.
	if urgent or pursuit:
		_chosen_flags = -1
		lod.tick_tree(brain, ai, delta, true)
	elif reuse_conditions:
		var flags := int(_look_left > 0.0) | (int(_visitor.is_finite()) << 1) | (int(_pause > 0.0) << 2)
		var changed := flags != _chosen_flags or _social != _chosen_social or action != _chosen_action
		_chosen_flags = flags
		_chosen_social = _social
		# No threat, social cue, visitor, pause or hunt leaves only roam.
		# Respect live score edits and keep the normal BT update and signals.
		if decide and flags == 0 and _social == &"" and action == &"roam" and ai.selected:
			var score: float = ai.selected.score.call()
			ai.reuse_once = score > 0.0 and is_finite(score)
		lod.tick_tree(brain, ai, delta, decide or changed)
		_chosen_action = ai.current
	else:
		var routine: bool = _social == &"" and _look_left <= 0.0 and not _visitor.is_finite() \
				and action == (_rest_action if _pause > 0.0 else &"roam")
		lod.tick_tree(brain, ai, delta, decide or not routine)
	# The tree's updated signal can retire this actor or install a fresh
	# attachment. Entry resets last_tick until the new scheduler runs.
	if lod.last_tick < 0 or is_queued_for_deletion() or not is_inside_tree():
		return
	action = ai.current
	var planted := _pace == 0.0 and _pause > 0.0
	var braking := 0.0
	if action in PURSUIT:
		locomotion.cancel()
	else:
		if pursuit:
			pursuit.cancel()
		if _social in SOCIAL and action != _social:
			_social = &""
		if planted:
			braking = clampf(locomotion.speed / _speed, 0.0, 1.0)
		_move(delta, planted, action)
	_social_left = maxf(0.0, _social_left - delta)
	if lod.sleeping:
		_pose_travel = 0.0
		_pose_turn = 0.0
		return
	_record_motion(previous, facing)
	if not lod.pose_due:
		return
	delta = lod.pose_delta
	var travel := _pose_travel
	_pose_travel = 0.0
	if name == &"rabbit":
		pose.position.y = 0.0
		pose.hop(delta, travel, false, ai.current)
	else:
		pose.advance(delta, travel, ai.current)
		if pursuit:
			pose.fox_focus(pursuit, _last_seen - position, rotation.y, delta)
	var turn := _pose_turn
	_pose_turn = 0.0
	pose.finish_step(delta, previous, position, turn, _aim, rotation.y, braking, _ground)


func _record_motion(previous: Vector3, facing: float) -> void:
	_pose_travel += ((position - previous) * FLAT).length()
	var turn := angle_difference(facing, rotation.y)
	if _accumulate_turns and turn != 0.0:
		_pose_turn = signf(turn) * (absf(_pose_turn) + absf(turn))
	else:
		_pose_turn += turn


func _alert() -> bool:
	return _distance < (_safe_range if ai.current == _reaction else _alert_range)


func _danger_bonus() -> float:
	return 20.0 * (1.0 - _distance / _safe_range)


func _observe(delta: float) -> void:
	_look_left = maxf(0.0, _look_left - delta)
	_aim = (_threat - position) * FLAT


func _notice(_delta: float) -> void:
	_aim = (_visitor - position) * FLAT


func _react(delta: float) -> void:
	_pause = 0.55
	if _reaction in SHELTER:
		return
	var away := ((position - _threat) * FLAT).normalized()
	if away.is_zero_approx():
		away = Vector3.RIGHT
	# Bisect the two escape directions. Opposing approaches leave two lateral exits.
	_pace = _speed * 2.6
	var distance := _pace * delta
	if position.distance_to(_other) < _safe_range:
		var bisector := away + ((position - _other) * FLAT).normalized()
		if bisector.is_zero_approx():
			var lateral := away.cross(Vector3.UP)
			if _escape_route(lateral, distance) or _escape_route(-lateral, distance):
				return
		elif _escape_route(bisector.normalized(), distance):
			return
	for turn: float in [0.0, 0.72, -0.72, 1.45, -1.45]:
		var direction := away.rotated(Vector3.UP, turn)
		if _escape_route(direction, distance):
			return
	_pace = 0.0


func _escape_route(direction: Vector3, distance: float) -> bool:
	if not _landing(direction * distance).is_finite():
		return false
	_aim = direction * _safe_range
	return true


## Stop at body contact. A blocked step or a social encounter alone cannot catch prey.
func pursue(prey: Vector3, speed: float, delta: float) -> bool:
	_social = &""
	_social_left = 0.0
	_look_left = 0.0
	var offset := (prey - position) * FLAT
	var reach: float = _clearance.rabbit
	var remaining := offset.length() - reach
	_last_seen = prey
	if pursuit.phase == Motion.Phase.IDLE:
		pursuit.begin(&"hunt", _recipe.hunt.stalk_s, rotation.y)
	pursuit.advance(delta)
	if remaining > 0.001 and remaining <= speed * delta:
		# A rabbit already within one stride can be caught without winding up.
		_commit(offset.normalized() * (remaining - 0.0001))
	elif remaining > 0.001:
		var pace := speed
		if pursuit.phase == Motion.Phase.PREPARE:
			pace = 0.48 * smoothstep(0.25, 0.8, pursuit.progress())
		_steer(offset, pace, remaining, delta)
	if position.distance_to(prey) > reach + 0.001:
		return false
	pursuit.cancel()
	_pause = 2.2
	return true


func _steer(offset: Vector3, pace: float, limit: float, delta: float) -> void:
	var step := pursuit.steer(offset, pace, 15.0, 8.5, delta)
	if not step.is_zero_approx() and not _commit(step.limit_length(limit)):
		pursuit.speed = 0.0
	rotation.y = pursuit.heading


func _lost_prey() -> bool:
	return pursuit.action == &"hunt"


func _search(delta: float) -> void:
	if pursuit.phase != Motion.Phase.RECOVER:
		pursuit.recover(_recipe.hunt.search_s)
	var offset := (_last_seen - position) * FLAT
	var room := maxf(0.0, offset.length() - _radius)
	if room > 0.01:
		_steer(offset, 0.46 if pursuit.progress() < 0.55 else 0.0, room, delta)
	else:
		pursuit.speed = 0.0
	pursuit.advance(delta)
	if pursuit.phase == Motion.Phase.IDLE:
		_pause = 0.4
		_social = &""


func _rest(delta: float) -> void:
	_pause -= delta
	if _pause <= 0.0:
		_target = _spot()


func _roam(_delta: float) -> void:
	_aim = (_target - position) * FLAT
	var distance := _aim.length()
	if distance <= 0.08:
		_aim = Vector3.ZERO
		_pause = _rng.randf_range(0.85, 2.2)
	else:
		var room := distance - 0.08
		_pace = minf(_speed, sqrt(10.0 * _speed * room))


func _move(delta: float, planted: bool, action: StringName) -> void:
	var fleeing := action == &"flee"
	var facing := rotation.y
	locomotion.heading = facing
	if action in SHELTER or (fleeing and _pace == 0.0):
		locomotion.cancel()
		return
	var goal := _aim if not _aim.is_zero_approx() else basis.z
	# A planted animal can still turn to look, or be finishing a brake.
	if planted and locomotion.phase == Motion.Phase.IDLE and locomotion.speed == 0.0 \
			and locomotion.turn_speed == 0.0 and atan2(goal.x, goal.z) == facing:
		return
	var acceleration := _speed * (16.0 if fleeing else (9.0 if _pace == 0.0 else 5.0))
	var drive := locomotion.travel(action, _pace > 0.0, 0.0 if fleeing else 0.16, delta)
	var turn_rate := 15.0 if fleeing else 7.4
	var ramp := 0.068 if fleeing else 0.12
	var step: Vector3
	var simulation: SlimeActivityQuery = Queries.simulation
	if simulation:
		var proposal := simulation.animal_steer(goal, facing, locomotion.speed,
				locomotion.turn_speed, _pace * drive, acceleration, turn_rate, delta, ramp)
		locomotion.heading = proposal[0]
		locomotion.speed = proposal[1]
		locomotion.turn_speed = proposal[2]
		step = Vector3(proposal[3], 0.0, proposal[4])
	else:
		step = locomotion.steer(goal, _pace * drive, acceleration, turn_rate, delta, ramp)
	if facing != locomotion.heading:
		rotation.y = locomotion.heading
	if planted or step.is_zero_approx():
		return
	# Avoid stepping into a threat while turning around, or sliding a curled animal.
	if fleeing and (_toward_threat(step, _threat) or _toward_threat(step, _other)):
		locomotion.speed = 0.0
		return
	if not _commit(step):
		locomotion.cancel()
		if ai.current == &"roam":
			_pause = _rng.randf_range(0.85, 2.2)
		elif ai.current in [&"track", &"accompany"]:
			_social_left = 0.0


func _toward_threat(step: Vector3, threat: Vector3) -> bool:
	var distance := position.distance_to(threat)
	return distance < _safe_range and (position + step).distance_to(threat) < distance


func _commit(step: Vector3) -> bool:
	var next := _landing(step)
	if not next.is_finite():
		return false
	position = next
	return true


func _landing(step: Vector3) -> Vector3:
	var next := position + step
	if _ground.is_valid():
		next.y = _ground.call(Vector2(next.x, next.z), _radius)
		if not is_finite(next.y) or absf(next.y - position.y) > step.length() * 0.35 + 0.001:
			return Vector3.INF
	if next.distance_to(_home) > _range * 1.9 or _crowded(next) or not _clear(next):
		return Vector3.INF
	return next
