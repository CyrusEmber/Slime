extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

## Integration point for the generated valley owner. Pass null for preview.
const Schedule := preload("res://scripts/activity/schedule.gd")
const Activity := preload("res://scripts/activity/runtime.gd")
const Survey := preload("res://scripts/biomes/lake/survey.gd")
const School := preload("res://scripts/biomes/lake/school.gd")
const Actor := preload("res://scripts/biomes/lake/actor.gd")
const Trees := preload("res://assets/models/biomes/lake/trees.gd")
const Creatures := preload("res://assets/models/biomes/lake/creatures.gd")
const Brush := preload("res://assets/models/biomes/lake/brush.gd")
const GROUP := {"pond_turtle": 1, "swan": 2, "koi": 3, "crystal_jellyfish": 1}

var actors: Array[Actor] = []
var rigs: Array[Node3D] = []
var shells := {}
var locks := {}
var _sources := {}
var _crowns: Array[Node3D] = []
var _food: Array[Vector3] = []
var _food_update := 0.0
var _player: Node
var _resources: Node
var _transport := Vector3.ZERO
var _last_body := 0
var _dry := true
var _records: Array = []
var _time := 0.0
var _water := 0.0
var _trees := Trees.new()
var _models := Creatures.new()
var _brush := Brush.new()
# Chosen at registration. A continuously swimming school stays unfiltered.
var koi_filter := 0
var _koi: SlimeECS
var _school := School.new()
var _animals: Activity.Animals
var _query := 0
var _range_query := 0
var _members := PackedInt64Array()


func sync(island: Node3D, playable: bool, claims := []) -> Dictionary:
	var survey := Survey.new()
	var region: Node = island.valley_region
	var result := survey.resolve(survey.sample(island.pcg_plan, region.cells, claims, region.cover.rock_at))
	var player: Node = island.course.player_state if playable else null
	if _records != result.records or player != _player or (playable and _resources != island.course.resources):
		build(result, player, island.course.resources if playable else null)
	return result


func build(result: Dictionary, player: Node = null, resources: Node = null) -> void:
	clear()
	_records = result.records.duplicate(true)
	_player = player
	_resources = resources
	var play := player != null
	var survey := Survey.new()
	for site in result.records:
		_water = site.surface
		if site.tree:
			var variant: int = survey.entries[site.species].variants.find(site.variant)
			var tree := _trees.build(site, variant, play)
			if not WorldObject.mount(self, tree, site):
				tree.free()
				continue
			for stem in tree.get_children():
				_crowns.append(stem.get_node("Crown"))
			continue
		if site.species == "swan":
			_nest(site.landing)
		elif site.species == "koi":
			_plants(site)
		for member in GROUP[site.species]:
			var actor := Actor.new(site, member)
			var rig := _models.build(actor)
			if not WorldObject.mount(self, rig, site, member):
				rig.free()
				continue
			actors.append(actor)
			rigs.append(rig)
			if play and site.species == "pond_turtle":
				_shell(actor)
	if play and is_inside_tree():
		_register_school()
	preload("res://scripts/environment/survival_finish.gd").mark_batch(self)
	set_physics_process(play)


## Register one ordered school within the regional roster.
func _register_school() -> bool:
	if _animals or actors.is_empty():
		return true
	var birds := PackedInt32Array()
	var indices := PackedInt32Array()
	for i in actors.size():
		if actors[i].species == "koi":
			indices.append(i)
		elif actors[i].species == "swan":
			birds.append(i)
	var group := Activity.animals_for(self)
	var store := group.store
	if not store:
		return false
	var runtime := Activity.find(self)
	var fields: Activity.LakeFields = runtime.lake_fields if runtime else Activity.LakeFields.new()
	group._native_views = OS.get_environment("SLIME_ECS_LAKE_VIEWS") != "0"
	var query := 0
	if not indices.is_empty():
		query = fields.query(store, koi_filter)
		if not query:
			push_warning("Lake school query unavailable, using local actors")
			return false
	var motion: Actor.SwanMotion
	var range_query := 0
	if fields.swans and not birds.is_empty():
		var writes := [&"LakeMotion.position", &"LakeMotion.speed", &"LakeMotion.yaw", &"LakeMotion.phase"]
		var core := [&"agent", &"region"]
		var writer := store.compile_query(core + writes, [], [&"KoiSchoolMember", &"KoiBehavior"], [], writes)
		range_query = store.compile_query(core, [], [], [&"LakeMotion.position"])
		if not writer or not range_query:
			return false
		motion = Actor.SwanMotion.new(store, group.region, writer)
	var members := PackedInt64Array()
	for i in actors.size():
		var koi := actors[i].species == "koi"
		var row := _koi_row(actors[i], members.size(), fields) if koi else {}
		if motion and actors[i].species == "swan":
			var bird := actors[i]
			row[&"LakeMotion.position"] = bird.pos
			row[&"LakeMotion.speed"] = bird._speed
			row[&"LakeMotion.yaw"] = bird.yaw
			row[&"LakeMotion.phase"] = bird.phase
		if not group.add(rigs[i], row):
			group.release()
			return false
		if koi:
			members.append(group.members[i])
	_animals = group
	_range_query = range_query
	if motion:
		for i in birds:
			actors[i].swan_id = group.members[i]
			actors[i].swan_motion = motion
	if members.is_empty():
		return true
	_koi = store
	_query = query
	_members = members
	for order in indices.size():
		var i := indices[order]
		actors[i].koi_key = fields.key
		actors[i].koi_id = members[order]
		actors[i].koi_pose_pending = true
		actors[i].koi_store = store
		actors[i].koi_region = group.region
	return true


func _koi_row(actor: Actor, order: int, fields: Activity.LakeFields) -> Dictionary:
	var key := fields.key
	var row := {&"KoiBehavior": null} if fields.grouped else fields.state.duplicate()
	row[key.order] = order
	row[key.member] = actor.index
	row[key.origin] = actor.origin
	row[key.surface] = float(actor.site.surface)
	row[key.position] = actor.pos
	row[key.yaw] = actor.yaw
	if not actor.enabled:
		# Reattaching a cancelled region preserves time and the last meal.
		row[key.clock] = actor.clock
		row[key.phase] = actor.phase
		row[key.fed] = int(actor._fed)
		row[key.action] = Actor.KOI_ACTIONS.find("paused")
		row[key.cooldown] = actor._cooldown
	return row


func _release_koi() -> void:
	if _animals:
		if _range_query:
			for actor in actors:
				actor.swan_motion = null
				actor.swan_id = 0
			_range_query = 0
		_animals.release()
		_animals = null
	if not _members.is_empty():
		_members.clear()
		_koi = null
		_query = 0
		for i in actors.size():
			var actor := actors[i]
			if not actor.koi_id:
				continue
			actor.koi_store = null
			actor.koi_id = 0


func _nest(landing: Vector3) -> void:
	_brush.part(self, "shore", "Nest", landing)
	for i in 16:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 16)
		var b := a.rotated(Vector3.UP, 1.2)
		_brush.band(a * 0.52 + Vector3.UP * 0.12, b * 0.46, 0.052, 0.046, Color("af8048"), 6)
	for i in 3:
		_brush.oval(Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 3) * 0.12 + Vector3.UP * 0.08,
				Vector3(0.077, 0.106, 0.077), Color("f6eacc"))
	_brush.finish()


func _plants(site: Dictionary) -> void:
	_brush.part(self, "bed", "Pondweed", Vector3(site.at.x, site.bed, site.at.y))
	for i in 26:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var start := axis * (0.09 + 0.05 * (i % 7)) - Vector3.UP * 0.13
		var tip := start + Vector3.UP * (0.26 + 0.047 * (i % 6)) + axis * 0.16
		_brush.band(start, tip, 0.064, 0.012, Color("527f47").lightened(0.032 * (i % 5)), 5, 0.45)
	_brush.finish()


func _shell(actor: Actor) -> void:
	var body := AnimatableBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.collision_mask = PhysicsLayers.PLAYER
	body.position = actor.pos
	body.sync_to_physics = false
	var contact := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = 0.435
	disc.height = 0.15
	contact.shape = disc
	contact.position.y = Actor.SHELL_TOP - disc.height * 0.5
	body.add_child(contact)
	add_child(body)
	shells[actor] = body


func clear() -> void:
	_cancel()
	_release_koi()
	for child in get_children():
		child.free()
	actors.clear()
	rigs.clear()
	shells.clear()
	_records = []
	_crowns.clear()
	_time = 0.0
	_food_update = 0.0
	_food.clear()
	_player = null
	_resources = null
	set_physics_process(false)


func interrupt(actor: Actor) -> void:
	actor.interrupt()
	if shells.has(actor):
		shells[actor].collision_layer = 0
	for id in _sources.keys():
		if _sources[id] == actor:
			_sources.erase(id)
			locks.erase(id)


func _cancel() -> void:
	for actor in actors:
		interrupt(actor)
	_transport = Vector3.ZERO
	_last_body = 0


func _enter_tree() -> void:
	if is_instance_valid(_player) and not _animals:
		_register_school()


func _exit_tree() -> void:
	_cancel()
	if _koi:
		for actor in actors:
			if actor.owns_koi():
				actor._fed = bool(_koi.read(actor.koi_id, actor.koi_key.fed))
	_release_koi()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_koi()


func visible_path(a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _floating(item: Variant) -> bool:
	return is_instance_valid(item) and not item.collect_only and item.kind in ["berry", "oatcake", "apple"] \
			and absf(item.global_position.y - _water) < Actor.SURFACE_TOLERANCE and (_resources.local_food or _resources.can_take_loose(item))


func _school_meals() -> Dictionary[Vector3, Vector3]:
	var meals: Dictionary[Vector3, Vector3] = {}
	var seen: Dictionary[Vector3, bool] = {}
	for actor in actors:
		if actor.species != "koi" or not actor.enabled or seen.has(actor.origin):
			continue
		var origin := actor.origin
		seen[origin] = true
		var best := Actor.FOOD_REACH * Actor.FOOD_REACH
		for item in _resources.food_candidates(origin, Actor.FOOD_REACH):
			if not _floating(item):
				continue
			var point: Vector3 = item.global_position
			var distance := point.distance_squared_to(origin)
			if distance < best:
				meals[origin] = point
				best = distance
	return meals


func _advance_feeding(dt: float, targets: Array, visible: Callable) -> Array[Dictionary]:
	if not is_instance_valid(_resources):
		return advance(dt, targets, [], visible)
	if _resources.local_food:
		return advance(dt, targets, [], visible, _school_meals())
	# Reference replay only. A fresh world starts with an empty timer and point list.
	_food_update -= dt
	if _food_update <= 0:
		_food.clear()
		for item in _resources.food_candidates(Vector3.ZERO, Actor.FOOD_REACH):
			if _floating(item):
				_food.append(item.global_position)
		_food_update = 0.1
	return advance(dt, targets, _food, visible)


func _in_range(center: Vector3) -> bool:
	if _range_query:
		var active := _animals.store.lake_in_range(_range_query, _animals.region, _animals.members,
				actors, center, Schedule.FAR_SQ)
		if active >= 0:
			return active == 1
	return actors.any(func(a): return a.pos.distance_squared_to(center) <= Schedule.FAR_SQ)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_player.body):
		if _last_body:
			_cancel()
		return
	var body: Node3D = _player.body
	var id := body.get_instance_id()
	var center: Vector3 = body.body_center()
	if not _in_range(center):
		if _last_body:
			_cancel()
		return
	if not _last_body:
		for actor in actors:
			if not actor.enabled:
				actor.resume()
	var velocity: Vector3 = body.body_velocity()
	var bottom: float = center.y - body.body_extent(Vector3.DOWN)
	var solid: Node3D = body if body is RigidBody3D else body._slime
	var mass: float = solid.mass if solid is RigidBody3D else solid.total_mass
	if _last_body != id:
		locks.erase(_last_body)
		_sources.erase(_last_body)
		_dry = bottom > _water
		_last_body = id
	var target := {"id": id, "pos": center, "bottom": bottom, "mass": mass, "form": _player.form_id,
			"speed": velocity.length(), "splash": _dry and bottom <= _water and velocity.y < -1.0,
			"rising": velocity.y > 1.0}
	_dry = bottom > _water
	var events := _advance_feeding(dt, [target], visible_path)
	# Jolt soft bodies do not inherit the horizontal velocity of a moving
	# support. Match the deck with a bounded impulse. Steering or jumping
	# releases the assist and no force is ever applied along the dive axis.
	if not _transport.is_zero_approx() and not locks.has(id) and not target.rising \
			and Input.get_vector("move_left", "move_right", "move_forward", "move_back").is_zero_approx():
		solid.apply_central_impulse((_transport - velocity.slide(Vector3.UP)).limit_length(0.75) * mass)
	for event in events:
		if event.target == id and event.kind == "repel":
			solid.apply_central_impulse(event.impulse * mass)
	if locks.has(id):
		# Cancel horizontal motion only. Never override the input map, gravity,
		# buoyancy or the body profile, including on form change or owner exit.
		solid.apply_central_impulse(-velocity.slide(Vector3.UP).limit_length(3.0) * mass)


## Called only after native preflight rejected the entire batch, before any
## clock advanced. Retire lost handles and rebuild order from surviving views.
func _repair_koi() -> bool:
	var changed := false
	for i in range(actors.size() - 1, -1, -1):
		var actor := actors[i]
		if not actor.koi_id or _koi.read(actor.koi_id, &"region") == get_instance_id():
			continue
		var old_id := actor.koi_id
		actor.koi_store = null
		actor.koi_id = 0
		actor.interrupt()
		var rig := rigs[i]
		actors.remove_at(i)
		rigs.remove_at(i)
		var binding = WorldObject.lookup(rig)
		var discard: bool = binding != null and binding.entity == old_id \
				and rig.get_parent() == self and not _koi.alive(old_id)
		_animals.forget(i)
		if discard:
			rig.free()
		changed = true
	var members := PackedInt64Array()
	for actor in actors:
		if not actor.koi_id:
			continue
		if _koi.read(actor.koi_id, actor.koi_key.order) != members.size():
			if _koi.write(actor.koi_id, actor.koi_key.order, members.size()):
				changed = true
		members.append(actor.koi_id)
	if members != _members:
		_members = members
		changed = true
	if _members.is_empty():
		_koi = null
	return changed


func advance(dt: float, targets: Array, food: Array, visible: Callable, school_food := {}) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_transport = Vector3.ZERO
	var batch := []
	var offset := 0
	if _koi:
		batch = _school.step(_koi, _query, get_instance_id(), _members, dt, targets, food, school_food)
		if batch.is_empty() and _repair_koi() and _koi:
			batch = _school.step(_koi, _query, get_instance_id(), _members, dt, targets, food, school_food)
	_time += dt
	for id in locks.keys():
		locks[id] -= dt
		if locks[id] <= 0:
			locks.erase(id)
			_sources.erase(id)
	for i in _crowns.size():
		_crowns[i].rotation.z = 0.009 * sin(_time * 1.52 + i) + 0.004 * sin(_time * 2.73 + i)
	# Members of one school are built together and feed around the same origin.
	# Keep the nearest point only for this snapshot. Ties keep the first item.
	var school := Vector3.INF
	var meal := Vector3.INF
	for i in actors.size():
		var a := actors[i]
		if not _koi and a.species == "koi" and a.origin != school:
			school = a.origin
			meal = School.nearest(school, food, school_food)
		var shell: AnimatableBody3D = shells.get(a)
		var before := a.pos
		var was_feeding := a.action == "feed"
		if a.koi_store:
			if batch.is_empty():
				a.events.clear()
				continue
			_school.deliver(a, batch, offset)
			offset += School.Row.STRIDE
		else:
			a.step(dt, targets, visible, meal, shell != null)
		if shell:
			shell.collision_layer = PhysicsLayers.SOLID_WORLD if a.supporting() else 0
			if a.rider and a.supporting() and dt > 0:
				for t in targets:
					if t.id == a.rider:
						var travel: Vector3 = (a.pos - shell.position) / dt
						_transport = (travel + (a.pos - t.pos) * 4.5).slide(Vector3.UP).limit_length(1.6)
			shell.position = a.pos
		for event in a.events:
			if event.kind == "interrupt":
				if locks.has(event.target):
					continue
				locks[event.target] = Actor.STUN_S
				_sources[event.target] = a
			events.append(event)
		# Events and wake positions have already advanced. A hidden or detached
		# rig may only consume the latest snapshot once its own binding is back.
		var rig := rigs[i]
		if not is_instance_valid(rig) or (_animals and not _animals.accepts(i, rig)):
			a.koi_pose_pending = true
			continue
		if a.species == "koi":
			if not rig.is_visible_in_tree():
				a.koi_pose_pending = true
				continue
			if _animals:
				if _animals.members[i] != a.koi_id:
					a.koi_pose_pending = true
					continue
			else:
				var binding: WorldObject = WorldObject.lookup(rig)
				if rig.is_queued_for_deletion() or rig.get_parent() != self or not binding or binding.entity:
					a.koi_pose_pending = true
					continue
			# Yaw and tail phase only change on movement. Allow the last
			# feeding blend step through even when it crosses the endpoint.
			if not a.koi_pose_pending and before == a.pos and was_feeding == (a.action == "feed") \
					and (not was_feeding or a.elapsed - dt >= 0.28):
				continue
			a.koi_pose_pending = false
		Creatures.pose(rig, a, dt)
	return events
