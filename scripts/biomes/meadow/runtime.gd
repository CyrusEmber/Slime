extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

## Integrator entry. Mount under the valley after Wildlife.sync(), then call sync().
## Preview never advances actions. Keep the same owner while crossing habitats.
const Survey := preload("res://scripts/biomes/meadow/survey.gd")
const Encounter := preload("res://scripts/biomes/meadow/encounter.gd")
const MeadowTree := preload("res://scripts/biomes/meadow/tree.gd")
const Models := preload("res://assets/models/biomes/meadow/creatures.gd")
const Trees := preload("res://assets/models/biomes/meadow/trees.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")

var survey := Survey.new()
var groups := {}
var trees := {}
var emit_item: Callable
var _island: Node
var _shared := {}
var _previous := Vector3.ZERO
var _body_id := 0
var _play := false
var _last := {}


func sync(island: Node, region: Node, playable: bool, prepared: Survey = null) -> void:
	_island = island
	if prepared:
		survey = prepared
	else:
		survey.build(region.world, region.wildlife.survey, region.cells)
	var keep := {}
	var bag: Node = island.course.resources if playable else null
	if _shared.is_empty():
		_shared.mushroom = Models.mushroom()
	for site in survey.sites:
		keep[site.id] = site
		if _play == playable and _last.get(site.id) == site:
			continue
		_remove(site.id)
		var habitat := Encounter.new()
		add_child(habitat)
		habitat.setup(site, region.wildlife.survey, _shared, bag, survey.definitions)
		groups[site.id] = habitat
		for record in site.trees:
			if not _shared.has(record.variant):
				var index: int = survey.roster.trees[record.species].find(record.variant)
				_shared[record.variant] = Trees.new().build(record.species, index)
			var tree := MeadowTree.new()
			WorldObject.mount(self, tree, record, -1, {&"strike": tree.strike.bind(drop)} if playable else {})
			tree.setup(record, _shared[record.variant], playable)
			trees[record.id] = tree
	for key in _last:
		if not keep.has(key):
			_remove(key)
	_last = keep
	_play = playable
	set_physics_process(playable)


func _remove(id: String) -> void:
	if not groups.has(id):
		return
	groups[id].free()
	groups.erase(id)
	for record in _last[id].trees:
		trees[record.id].free()
		trees.erase(record.id)


## The shared catalog currently has only fruit and wood equivalents. Keep the
## regional model and key on the loose object. A catalog owner can supply emit_item.
func drop(kind: String, point: Vector3, mesh: Mesh) -> bool:
	if emit_item.is_valid():
		return emit_item.call(kind, point, mesh)
	if not _play:
		return false
	var bag: Node = _island.course.resources
	var equivalent := "wood" if kind == "bark" else "berry"
	var item: RigidBody3D = bag.add_item(kind if bag.settings.types.has(kind) else equivalent, point)
	item.set_meta("meadow_yield", kind)
	var visual := item.get_child(1) as MeshInstance3D
	visual.mesh = mesh
	visual.position = -mesh.get_aabb().get_center()
	item.linear_velocity = Vector3.UP * 0.24
	return true


func _physics_process(delta: float) -> void:
	var player: Node = _island.course.player_state
	var body: Node3D = player.body
	if not is_instance_valid(body):
		for group in groups.values():
			group.interrupt()
		_body_id = 0
		return
	var center: Vector3 = body.body_center()
	var wind: float = _island.weather.state.air.wind_speed
	for tree in trees.values():
		tree.advance(delta, wind, tree.position.distance_squared_to(center) <= Schedule.FAR_SQ)
	for group in groups.values():
		group.step(delta, player)
	var velocity: Vector3 = body.body_velocity()
	if _body_id == body.get_instance_id():
		_impact(body, center, velocity)
	_body_id = body.get_instance_id()
	_previous = velocity


func _impact(body: Node, center: Vector3, velocity: Vector3) -> void:
	if _previous.length() < MeadowTree.Impacts.MIN_SPEED:
		return
	var axis := _previous.normalized()
	if (_previous - velocity).dot(axis) < 0.18:
		return
	var reach: float = body.body_extent(axis)
	var ray := PhysicsRayQueryParameters3D.create(center, center + axis * (reach + 0.095),
			body.body_collision_mask(), [body.body_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.get("collider") is MeadowTree and hit.collider.get_parent() == self:
		WorldObject.lookup(hit.collider).invoke(self, &"strike", [_previous.length()])
