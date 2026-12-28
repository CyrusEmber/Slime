extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

## Integration point for the generated valley owner. Pass null for preview.
const Schedule := preload("res://scripts/activity/schedule.gd")
const Survey := preload("res://scripts/biomes/lake/survey.gd")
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
			WorldObject.mount(self, tree, site)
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
			WorldObject.mount(self, rig, site, member)
			actors.append(actor)
			rigs.append(rig)
			if play and site.species == "pond_turtle":
				_shell(actor)
	set_physics_process(play)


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
	body.collision_layer = PhysicsLayers.WORLD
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


func _exit_tree() -> void:
	_cancel()


func visible_path(a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _floating_food() -> Array[Vector3]:
	var food: Array[Vector3] = []
	if is_instance_valid(_resources):
		for item in _resources.loose:
			if is_instance_valid(item) and not item.is_queued_for_deletion() and not item.collect_only \
					and item.kind in ["berry", "oatcake", "apple"] and absf(item.global_position.y - _water) < 0.16:
				food.append(item.global_position)
	return food


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_player.body):
		if _last_body:
			_cancel()
		return
	var body: Node3D = _player.body
	var id := body.get_instance_id()
	var center: Vector3 = body.body_center()
	if not actors.any(func(a): return a.pos.distance_squared_to(center) <= Schedule.FAR_SQ):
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
	_food_update -= dt
	if _food_update <= 0:
		_food = _floating_food()
		_food_update = 0.1
	var events := advance(dt, [target], _food, visible_path)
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


func advance(dt: float, targets: Array, food: Array, visible: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_transport = Vector3.ZERO
	_time += dt
	for id in locks.keys():
		locks[id] -= dt
		if locks[id] <= 0:
			locks.erase(id)
			_sources.erase(id)
	for i in _crowns.size():
		_crowns[i].rotation.z = 0.009 * sin(_time * 1.52 + i) + 0.004 * sin(_time * 2.73 + i)
	for i in actors.size():
		var a := actors[i]
		var nearest := Vector3.INF
		if a.species == "koi":
			for p: Vector3 in food:
				if p.distance_squared_to(a.origin) < nearest.distance_squared_to(a.origin):
					nearest = p
		var seen := targets
		if shells.has(a):
			seen = targets.duplicate(true)
			for t in seen:
				var height: float = t.bottom - a.pos.y - Actor.SHELL_TOP
				t.on_shell = height >= -0.09 and height < 0.12 and not t.rising \
						and (t.pos - a.pos).slide(Vector3.UP).length() < 0.49
		a.step(dt, seen, visible, nearest)
		if shells.has(a):
			var shell: AnimatableBody3D = shells[a]
			shell.collision_layer = PhysicsLayers.WORLD if a.supporting() else 0
			if a.rider and a.supporting() and dt > 0:
				for t in seen:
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
		Creatures.pose(rigs[i], a, dt)
	return events
