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

enum Task { SIMULATE, PRESENT, ENCOUNTERS, IMPACT }

static var _order := Schedule.task_order([Task.SIMULATE, Task.PRESENT, Task.ENCOUNTERS, Task.IMPACT], {
	Task.PRESENT: [Task.SIMULATE],
	Task.ENCOUNTERS: [Task.PRESENT],
	Task.IMPACT: [Task.ENCOUNTERS],
})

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
var _growth: SlimeECS
var _timers: int
var _views: Array[MeadowTree] = []


func sync(island: Node, region: Node, playable: bool, prepared: Survey = null) -> void:
	_island = island
	if playable and not _growth:
		_growth = preload("res://scripts/activity/runtime.gd").store_for(island)
	var retained := {}
	if prepared:
		survey = prepared
	else:
		survey.build(region.world, region.wildlife.survey, region.cells)
	var keep := {}
	var rebuilt := false
	var bag: Node = island.course.resources if playable else null
	if _shared.is_empty():
		_shared.mushroom = Models.mushroom()
	for site in survey.sites:
		if _play == playable and _last.get(site.id) == site:
			keep[site.id] = site
			continue
		_remove(site.id, retained if playable else null)
		var habitat := Encounter.new()
		add_child(habitat)
		if not habitat.setup(site, region.wildlife.survey, _shared, bag, survey.definitions):
			habitat.free()
			continue
		keep[site.id] = site
		groups[site.id] = habitat
		rebuilt = true
		for record in site.trees:
			if not _shared.has(record.variant):
				var index: int = survey.roster.trees[record.species].find(record.variant)
				_shared[record.variant] = Trees.new().build(record.species, index)
			var tree := MeadowTree.new()
			var actions := {&"strike": tree.strike.bind(drop)} if playable else {}
			if not WorldObject.mount(self, tree, record, -1, actions):
				tree.free()
				continue
			tree.setup(record, _shared[record.variant], playable)
			if playable:
				var handle: int = retained.get(record.id, 0)
				if handle:
					retained.erase(record.id)
					_growth.write(handle, &"view", tree.get_instance_id())
					_growth.write(handle, &"tree_position", tree.position)
					_growth.write(handle, &"tree_shake", 0.0)
				else:
					handle = _growth.spawn({&"regrow": 0.0, &"region": get_instance_id(),
							&"tree_position": tree.position, &"tree_order": 0, &"tree_shake": 0.0,
							&"view": tree.get_instance_id()}, "meadow/" + record.id)
				if not handle:
					tree.free()
					push_error("Duplicate meadow tree %s" % record.id)
					continue
				tree.bind_growth(_growth, handle)
				WorldObject.lookup(tree).entity = handle
			trees[record.id] = tree
	for key in _last:
		if not keep.has(key):
			_remove(key)
	for handle in retained.values():
		_growth.destroy(handle)
	_last = keep
	if rebuilt:
		preload("res://scripts/environment/survival_finish.gd").mark_batch(self)
	_play = playable
	_views.clear()
	if playable:
		_prepare_trees()
	set_physics_process(playable)


## Re-evaluate only when the region roster changes. The small live grove
## uses the fused loop, larger groves can amortize a block summary and mask.
static func tree_filter(size: int) -> int:
	if size >= 256:
		return SlimeECS.FILTER_FRAGMENT | SlimeECS.FILTER_ROW_MASK
	return SlimeECS.FILTER_FRAGMENT if size >= 64 else 0


func _prepare_trees() -> void:
	_timers = _growth.compile_query([&"region", &"regrow", &"tree_position", &"tree_order", &"tree_shake"],
			[], [], [], [&"regrow", &"tree_shake"], tree_filter(trees.size()))
	# Publish the same order as trees.values() only when the region synchronizes.
	_views.assign(trees.values())
	for i in _views.size():
		_growth.write(_views[i].entity, &"tree_order", i)


func _exit_tree() -> void:
	if _growth:
		_views.clear()
		for tree: MeadowTree in trees.values():
			_growth.destroy(tree.entity)
			tree.entity = 0
		_growth = null
		_play = false


## Checkpoints persist only changed trees. Generated view objects keep their handles.
func remaining() -> Dictionary:
	var changed := {}
	if _play:
		for row in _growth.snapshot(_timers).rows:
			var key: String = row.key.trim_prefix("meadow/")
			if trees.has(key) and row.values.regrow > 0.0:
				changed[key] = row.values.regrow
	return changed


func restore_growth(saved: Dictionary) -> void:
	if not _play:
		return
	var ids := PackedInt64Array()
	var times := PackedFloat64Array()
	for key in trees:
		ids.append(trees[key].entity)
		times.append(saved.get(key, 0.0))
	if not _growth.write_many(ids, &"regrow", times):
		push_error("Invalid meadow regrowth snapshot")
		return
	for i in ids.size():
		var tree := instance_from_id(_growth.read(ids[i], &"view")) as MeadowTree
		tree.attached.visible = times[i] == 0.0


func _remove(id: String, retained: Variant = null) -> void:
	if not groups.has(id):
		return
	groups[id].free()
	groups.erase(id)
	for record in _last[id].trees:
		if not trees.has(record.id):
			continue
		var tree: MeadowTree = trees[record.id]
		if tree.entity:
			if retained != null:
				retained[record.id] = tree.entity
			else:
				_growth.destroy(tree.entity)
		tree.free()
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
	var batch: Array
	for task in _order:
		match task:
			Task.SIMULATE:
				batch = _growth.step_meadow(_timers, get_instance_id(), delta, center, Schedule.FAR_SQ)
				if batch.is_empty():
					push_error("Invalid meadow processor input")
					return
			Task.PRESENT:
				for index in batch[0]:
					_views[index].attached.show()
				var poses: PackedInt64Array = batch[1]
				if poses.is_empty():
					continue
				var shake: PackedFloat64Array = batch[2]
				var wind: float = _island.weather.state.air.wind_speed
				var phase_step := delta * (1.2 + wind * 0.24)
				var amplitude := 0.0025 * minf(9.0, wind)
				var windy := wind > 4.0
				if shake.is_empty():
					for index in poses:
						_views[index].present(phase_step, amplitude, windy, 0.0)
				else:
					for i in poses.size():
						_views[poses[i]].present(phase_step, amplitude, windy, shake[i])
			Task.ENCOUNTERS:
				for group in groups.values():
					group.step(delta, player)
			Task.IMPACT:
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
