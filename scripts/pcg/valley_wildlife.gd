extends Node3D

const Survey := preload("res://scripts/pcg/wildlife_plan.gd")
const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const ACTIVE_M := Schedule.FAR_M
const Runtime := preload("res://scripts/activity/runtime.gd")

var _runtime: Runtime

var survey := Survey.new()
var ranges := {}
var _island: Node3D
var _cell := Vector2i.MAX
var _cells: Dictionary[Vector2i, Array] = {}
var _ordered: Array = []
var _nearby: Array[Dictionary] = []
var _batch := preload("res://scripts/activity/distance_batch.gd").new()


func sync(island: Node3D, plan: RefCounted, cells: Dictionary, plots: Dictionary, playable: bool) -> void:
	_island = island
	_runtime = Runtime.find(island) as Runtime
	_cell = Vector2i.MAX
	_nearby.clear()
	survey.build(plan, cells, plots)
	set_physics_process(playable)
	var keep := {}
	for group in survey.groups:
		keep[group.id] = true
		if ranges.has(group.id):
			if ranges[group.id].homes == group.homes:
				continue
			ranges[group.id].host.free()
		var host := Node3D.new()
		host.name = group.id
		add_child(host)
		var animals := {}
		var locations: Dictionary[String, Vector3] = {}
		for id: String in group.homes:
			var actor := Animal.new()
			host.add_child(actor)
			actor.settle(id, survey.recipes, group.homes[id], Survey.RANGE, survey.ground)
			locations[id] = actor.position
			animals[id] = actor
		ranges[group.id] = {"host": host, "at": group.at, "homes": group.homes,
				"animals": animals, "locations": locations}
	for id in ranges.keys():
		if not keep.has(id):
			ranges[id].host.free()
			ranges.erase(id)
	_ordered = ranges.values()
	_cells.clear()
	for i in _ordered.size():
		var cell := Vector2i((_ordered[i].at / ACTIVE_M).floor())
		_cells.get_or_add(cell, []).append(i)


func _physics_process(delta: float) -> void:
	var body = _island.course.player_state.body
	if not is_instance_valid(body):
		return
	advance(delta, body.body_center(), body.body_rid())


## Select visible groups without ticking the animals during loading.
func prepare_visibility(center: Vector3) -> void:
	var meter := _runtime.audit.habitats if _runtime and _runtime.audit else null
	var start := Time.get_ticks_usec() if meter else 0
	var at := Vector2(center.x, center.z)
	# Only the current cell and its eight neighbours can intersect the
	# activation circle. Preserve group order and the exact per-tick radius.
	var cell := Vector2i((at / ACTIVE_M).floor())
	if cell != _cell:
		# After sync every host may still be visible. Later moves need only
		# retire the previous shortlist, even across a long teleport.
		for group in (_ordered if _cell == Vector2i.MAX else _nearby):
			if group.host.visible:
				var offset := (Vector2i((group.at / ACTIVE_M).floor()) - cell).abs()
				if offset.x > 1 or offset.y > 1:
					group.host.hide()
		_cell = cell
		_nearby.clear()
		var indices := []
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell + Vector2i(x, y)
				if _cells.has(key):
					indices.append_array(_cells[key])
		indices.sort()
		var positions := PackedVector3Array()
		for i in indices:
			var group: Dictionary = _ordered[i]
			_nearby.append(group)
			positions.append(Vector3(group.at.x, 0.0, group.at.y))
		_batch.reset(positions)
	# Habitat activation uses only horizontal player distance, never the camera.
	var player := Vector3(at.x, 0.0, at.y)
	var levels := _batch.evaluate(player, player)
	if meter:
		meter.schedule_us += Time.get_ticks_usec() - start
		meter.visits += levels.size()
		meter.due += levels.count(Schedule.Level.FULL) + levels.count(Schedule.Level.MEDIUM)
		meter.batches += 1
	for i in _nearby.size():
		var group := _nearby[i]
		var active := levels[i] <= Schedule.Level.MEDIUM
		if group.host.visible != active:
			group.host.visible = active


func advance(delta: float, center: Vector3, body: RID) -> void:
	prepare_visibility(center)
	var meter := _runtime.audit.habitats if _runtime and _runtime.audit else null
	var start := Time.get_ticks_usec() if meter else 0
	for group in _nearby:
		if group.host.visible:
			Animal.step_group(group.animals, group.locations, center, body, delta)
			if meter:
				meter.delivered += 1
	if meter:
		meter.run_us += Time.get_ticks_usec() - start
