extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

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
var _spent := {}
var _wind := 0.0
var _roster: Dictionary


func generate(world: Dictionary, play: bool, landscape: FuelContact = null) -> void:
	unload()
	var planner := Survey.new()
	_roster = planner.roster
	plan = planner.survey(world)
	_cells = world.get("cells", {})
	vegetation = landscape
	var builder := Builder.new()
	for site: Dictionary in plan.sites:
		var model := builder.instantiate(site.species, site.variant)
		if _roster.trees.has(site.species):
			trees[site.key] = model
			model.transform = site.transform
			WorldObject.mount(self, model, site)
		else:
			var recipe: Dictionary = _roster.animals.get(site.species, _roster.monsters.get(site.species))
			var actor := Actor.new()
			actors[site.key] = actor
			actor.setup(site, model, Survey.BIOME.actor_recipe(site, recipe))
			WorldObject.mount(self, actor, site)
	_active = play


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
	if not _active or not trees.has(home) or _spent.has(home):
		return false
	var tree: StaticBody3D = trees[home]
	var id := home.get_slice("/", 1)
	if id == "dragon_tree" and not mature:
		return false
	_spent[home] = true
	var point := tree.position
	match id:
		"dragon_tree":
			var resin := tree.get_node("Resin") as Node3D
			point = tree.transform * resin.position
			resin.hide()
		"charred_snag":
			tree.get_node("Branch").hide()
			var support := tree.get_node("BranchSupport") as CollisionShape3D
			support.set_deferred("disabled", true)
			var branch := support.shape as ConvexPolygonShape3D
			point = tree.transform * branch.points[0]
			if hot and tree.has_node("Seam"):
				ignite(home, point)
		"volcanic_black_pine":
			tree.hide()
			tree.set_deferred("collision_layer", 0)
	drop.emit(home, _roster.trees[id].yield, point)
	return true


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


func _exit_tree() -> void:
	_cancel()


func _cancel() -> void:
	_active = false
	for actor: Actor in actors.values():
		actor.interrupt()
	for key in holds.keys():
		release(key)


func unload() -> void:
	_cancel()
	for child in actors.values() + trees.values():
		child.free()
	actors.clear()
	trees.clear()
	_spent.clear()
	_cells = {}
	vegetation = null
	_wind = 0.0
