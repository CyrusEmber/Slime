extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")
const Activity := preload("res://scripts/activity/runtime.gd")

## A generated owner. Preview and play consume identical records, only play ticks.
signal contact(home: String, action: String, target: String, point: Vector3)
signal attachment(home: String, target: String, active: bool)
signal drop(home: String, item: String, point: Vector3)

const Builder := preload("res://assets/models/biomes/volcano/builder.gd")
const Actor := preload("actor.gd")
const Survey := preload("survey.gd")
const FuelContact := preload("res://scripts/environment/vegetation_contact.gd")

var actors := {}
var trees := {}
var holds := {}
var plan: Dictionary
var vegetation: FuelContact
var _active := false
var _cells: Dictionary
var _harvests: SlimeECS
var _previous_world: WeakRef
var _detached_spent := {}
var _wind := 0.0
var _roster: Dictionary


func generate(world: Dictionary, play: bool, landscape: FuelContact = null) -> void:
	var planner := Survey.new()
	mount_survey(planner, planner.survey(world), world, play, landscape)


func mount_survey(planner: Survey, result: Dictionary, world: Dictionary,
		play: bool, landscape: FuelContact) -> void:
	unload()
	_roster = planner.roster
	plan = result
	_cells = world.get("cells", {})
	vegetation = landscape
	var builder := Builder.new()
	for site: Dictionary in plan.sites:
		var model := builder.instantiate(site.species, site.variant)
		if _roster.trees.has(site.species):
			model.transform = site.transform
			if not WorldObject.mount(self, model, site):
				model.free()
				continue
			if play and site.species == "volcanic_black_pine":
				model.set_meta(&"original_layer", model.collision_layer)
			trees[site.key] = model
		else:
			var recipe: Dictionary = _roster.animals.get(site.species, _roster.monsters.get(site.species))
			var actor := Actor.new()
			actor.setup(site, model, Survey.BIOME.actor_recipe(site, recipe))
			if not WorldObject.mount(self, actor, site):
				actor.free()
				continue
			actors[site.key] = actor
	if play and not _register_harvests(Activity.store_for(self), {}):
		push_error("Volcano harvest registration failed")


func _register_harvests(store: SlimeECS, spent: Dictionary) -> bool:
	_harvests = store
	for key: String in trees:
		var tree: Node3D = trees[key]
		var binding: WorldObject = WorldObject.lookup(tree)
		if not binding or binding.entity or not binding.valid(self):
			_cancel(false, key)
			return false
		binding.entity = store.spawn({&"spent": int(spent.has(key)), &"view": tree.get_instance_id()},
				"volcano/" + key)
		if not binding.entity:
			_cancel(false, key)
			return false
	_active = true
	return true


func _handle(key: String) -> int:
	var tree: Node3D = trees.get(key)
	if not _harvests or not is_instance_valid(tree):
		return 0
	var binding: WorldObject = WorldObject.lookup(tree)
	if not binding or not binding.entity or binding.entity != _harvests.resolve_key("volcano/" + key) \
			or _harvests.read(binding.entity, &"view") != tree.get_instance_id():
		return 0
	return binding.entity


func advance(delta: float, frame: Dictionary) -> void:
	if not _active or delta <= 0.0:
		return
	_wind += delta
	for tree: Node3D in trees.values():
		var foliage := tree.get_node_or_null("Foliage") as Node3D
		if foliage:
			foliage.rotation.z = sin(_wind * 2.1 + tree.position.x) * 0.025
	for actor: Actor in actors.values():
		actor.advance(delta, frame)


func projectile(start: Vector3, end: Vector3, radius: float) -> bool:
	if not _active:
		return false
	var nearest: Actor
	var best := INF
	for actor: Actor in actors.values():
		if actor.site.species != "spark_spirit" or actor.action in ["dark", "fall"]:
			continue
		var point := Geometry3D.get_closest_point_to_segment(actor.position, start, end)
		if actor.position.distance_to(point) <= radius + 0.17 and point.distance_to(start) < best:
			nearest = actor
			best = point.distance_to(start)
	return nearest != null and nearest.water_hit(start, end, radius)


func hold(home: String, target: String) -> bool:
	if not _active or not actors.has(home) or target.is_empty() or holds.has(home) or target in holds.values():
		return false
	holds[home] = target
	attachment.emit(home, target, true)
	return true


func release(home: String) -> void:
	if holds.has(home):
		var target: String = holds[home]
		holds.erase(home)
		attachment.emit(home, target, false)


func harvest(home: String, mature := true, hot := false) -> bool:
	var handle := _handle(home)
	if not _active or not handle or _harvests.read(handle, &"spent") != 0:
		return false
	var tree: StaticBody3D = trees[home]
	var id := home.get_slice("/", 1)
	if id == "dragon_tree" and not mature:
		return false
	if not _harvests.write(handle, &"spent", 1):
		return false
	var point := _apply_harvest(tree, id, true)
	if hot and id == "charred_snag" and tree.has_node("Seam"):
		ignite(home, point)
	drop.emit(home, _roster.trees[id].yield, point)
	return true


func spent_keys() -> Dictionary:
	if not _active:
		return _detached_spent.duplicate()
	var changed := {}
	for key: String in trees:
		var handle := _handle(key)
		if handle and _harvests.read(handle, &"spent") == 1:
			changed[key] = true
	return changed


func restore_spent(saved: Dictionary) -> void:
	if _previous_world:
		_detached_spent.clear()
		for key: String in trees:
			if saved.has(key):
				_detached_spent[key] = true
		return
	if not _active:
		return
	for key: String in trees:
		var handle := _handle(key)
		if not handle:
			continue
		var spent := saved.has(key)
		if _harvests.read(handle, &"spent") != int(spent) and _harvests.write(handle, &"spent", int(spent)):
			_apply_harvest(trees[key], key.get_slice("/", 1), spent)


## Both restore and harvest update the view. Only harvest emits a drop or fire.
func _apply_harvest(tree: StaticBody3D, id: String, spent: bool) -> Vector3:
	var point := tree.position
	match id:
		"dragon_tree":
			var resin := tree.get_node("Resin") as Node3D
			point = tree.transform * resin.position
			resin.visible = not spent
		"charred_snag":
			tree.get_node("Branch").visible = not spent
			var support := tree.get_node("BranchSupport") as CollisionShape3D
			support.set_deferred("disabled", spent)
			var branch := support.shape as ConvexPolygonShape3D
			point = tree.transform * branch.points[0]
		"volcanic_black_pine":
			tree.visible = not spent
			tree.set_deferred("collision_layer", 0 if spent else tree.get_meta(&"original_layer"))
	return point


func ignite(home: String, point: Vector3) -> void:
	if _active and is_instance_valid(vegetation):
		vegetation.ignite(point, point, 0.18)
		contact.emit(home, "heat", "", point)


func supported(site: Dictionary) -> bool:
	var c: Dictionary = _cells.get(site.cell, {})
	return c.get("sheltered", false) and c.passage and is_equal_approx(c.ceiling, site.transform.origin.y)


func ground_height(at: Vector3) -> float:
	var key := Vector2i(roundi(at.x), roundi(at.z))
	return _cells[key].position.y if _cells.has(key) else at.y - 0.14


func at_heat(at: Vector3) -> bool:
	var key := Vector2i(roundi(at.x), roundi(at.z))
	for d in [Vector2i.ZERO] + Survey.DIRECTIONS:
		var c: Dictionary = _cells.get(key + d, {})
		if c.get("owner") == "volcano" and c.heat and c.surface in ["vent", "lava"] \
				and c.position.distance_to(at) <= 1.15:
			return true
	return false


func _enter_tree() -> void:
	if not _previous_world:
		return
	var store := Activity.store_for(self)
	if store != _previous_world.get_ref():
		_detached_spent.clear()
	if not _register_harvests(store, _detached_spent):
		push_error("Volcano harvest registration failed on reentry")
		return
	for key: String in trees:
		_apply_harvest(trees[key], key.get_slice("/", 1), _detached_spent.has(key))
	_previous_world = null
	_detached_spent.clear()


func _exit_tree() -> void:
	if _active:
		_previous_world = weakref(_harvests)
	_cancel(_active)


func _cancel(detaching := false, stop_before := "") -> void:
	_active = false
	if _harvests:
		for key: String in trees:
			# Registration visits this same insertion order. A failed attempt
			# only owns the prefix before the conflict.
			if key == stop_before:
				break
			var handle := _harvests.resolve_key("volcano/" + key)
			if not handle or _harvests.read(handle, &"view") != trees[key].get_instance_id():
				continue
			if detaching and _harvests.read(handle, &"spent") == 1:
				_detached_spent[key] = true
			_harvests.destroy(handle)
			var binding: WorldObject = WorldObject.lookup(trees[key])
			if binding and binding.entity == handle:
				binding.entity = 0
		_harvests = null
	for actor: Actor in actors.values():
		actor.interrupt()
	for key in holds.keys():
		release(key)


func unload() -> void:
	_cancel()
	_previous_world = null
	_detached_spent.clear()
	for child in actors.values() + trees.values():
		child.free()
	actors.clear()
	trees.clear()
	_cells = {}
	vegetation = null
	_wind = 0.0
