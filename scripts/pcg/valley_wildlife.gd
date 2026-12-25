extends Node3D

const Survey := preload("res://scripts/pcg/wildlife_plan.gd")
const Animal := preload("res://scripts/ai/meadow_animal.gd")
const ACTIVE_M := 64.0

var survey := Survey.new()
var ranges := {}
var _island: Node3D


func sync(island: Node3D, plan: RefCounted, cells: Dictionary, plots: Dictionary, playable: bool) -> void:
	_island = island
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


func _physics_process(delta: float) -> void:
	var body = _island.course.player_state.body
	if not is_instance_valid(body):
		return
	advance(delta, body.body_center(), body.body_rid())


func advance(delta: float, center: Vector3, body: RID) -> void:
	var at := Vector2(center.x, center.z)
	for group in ranges.values():
		var active := at.distance_squared_to(group.at) <= ACTIVE_M * ACTIVE_M
		group.host.visible = active
		if active:
			Animal.step_group(group.animals, group.locations, center, body, delta)
