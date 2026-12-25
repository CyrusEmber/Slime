extends "res://scripts/gen/island_outpost.gd"

## One club patrol, in the croft's local frame. The doorway is the only
## walkable link between the kitchen and the road for both humans.
const POST := Vector3(-2.0, 0, 3.5)
const PORCH := Vector3(0, 0, 2.75)
const SEARCH := Vector3(0, 0, 0.5)

var alarm := 0.0
var destination := SEARCH


func station(colony: Node3D) -> void:
	_player = colony.player
	_resources = colony.resources
	_settings = colony.settings.outpost
	_player.form_changed.connect(func(_id, _body): _body_frame = Engine.get_physics_frames())
	_grid.region = Rect2i(-10, -3, 21, 53)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for z in range(_grid.region.position.y, _grid.region.end.y):
		for x in range(_grid.region.position.x, _grid.region.end.x):
			var wall := z in range(5, 11) and absi(x) > 2
			var furniture := z < 5 and (x < -4 or x > 6 or (z < -2 and x >= -1))
			# The narrow paved strip between the handcart and the well leads to the stall.
			var off_lane := z > 16 and (x < -6 or x > 0)
			if wall or furniture or off_lane:
				_grid.set_point_solid(Vector2i(x, z))
	_arrow = Node3D.new()
	add_child(_arrow)
	_person(CLUB, [POST, Vector3(-0.75, 0, 3.5)])


func audible(at: Vector3, listener: Vector3, reach: float) -> bool:
	if at.distance_to(listener) > reach:
		return false
	var eye := to_global(listener) + Vector3.UP * 1.25
	var ray := PhysicsRayQueryParameters3D.create(eye, to_global(at) + Vector3.UP * 1.25, PhysicsLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func heard_call(at: Vector3, incident := SEARCH) -> bool:
	var body: Resident = people[0].body
	if body.rest > 0 or not body.can_process() or not audible(at, body.position, 3.5):
		return false
	destination = incident
	alarm = 9.0
	return true


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_center = _player.body.body_center()
	var local := to_local(_center)
	alarm = maxf(0, alarm - delta)
	var nearby := absf(local.x) < 2.55 and local.z > -1.85 and local.z < 4.5
	if destination.z > 4.0:
		nearby = local.x > -1.5 and local.x < 0.25 and local.z >= 3.0 and local.z < 12.25
	_inside = alarm > 0 and nearby and local.y < 2.4 and local.y > 0
	_update_people(delta)


func _patrol_interrupted() -> bool:
	return alarm > 0


func _on_duty(_body: Resident) -> bool:
	return true


func alert(person: Dictionary, delta: float) -> void:
	alarm = 9.0
	super(person, delta)


func can_watch(person: Dictionary) -> bool:
	return alarm <= 0.0 and super(person)


func can_pause(person: Dictionary) -> bool:
	return alarm <= 0.0 and super(person)


func walk_route(person: Dictionary, delta: float) -> void:
	person.sign.hide()
	if alarm > 0:
		_move(person, destination, RUN_SPEED, delta)
		if person.body.position.is_equal_approx(destination):
			person.anim.stop()
		return
	if person.wait > 0:
		person.wait -= delta
		return
	var goal: Vector3 = person.path[person.index]
	_move(person, goal, 1.2, delta)
	if person.body.position.is_equal_approx(goal):
		person.anim.stop()
		person.erase("target")
		person.index = 1 - person.index
		person.wait = 2.5
		person.state = "patrol"
