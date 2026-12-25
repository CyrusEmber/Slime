extends "res://scripts/pcg/croft_guard.gd"

## Local patrol for open settlements. The croft owns a grid for its doorway.
## Elsewhere use the actual surface and stop at walls and drops.
func post(colony: Node3D, line: Array) -> void:
	_player = colony.player
	_resources = colony.resources
	_settings = colony.settings.outpost
	_player.form_changed.connect(_changed)
	_arrow = Node3D.new()
	add_child(_arrow)
	_person(CLUB, line)


func _changed(_id: String, _body: Node3D) -> void:
	_body_frame = Engine.get_physics_frames()


func _physics_process(delta: float) -> void:
	if people.is_empty() or _body_frame == Engine.get_physics_frames() or not is_instance_valid(_player.body):
		return
	_center = _player.body.body_center()
	alarm = maxf(0, alarm - delta)
	var local := to_local(_center)
	_inside = alarm > 0 and local.distance_to(destination) < 5.5 and absf(local.y - destination.y) < 2.4
	_update_people(delta)


func _move(person: Dictionary, goal: Vector3, speed: float, delta: float) -> void:
	var body: Resident = person.body
	var here := body.position
	goal.y = here.y
	if here.distance_to(goal) < 0.1:
		person.anim.stop()
		return
	var step := Routine.walkable(self, here, here.move_toward(goal, speed * delta))
	if step.is_finite():
		_step(person, step, speed, delta)
	else:
		person.anim.stop()
		_face(person, goal - here, delta)


func walk_route(person: Dictionary, delta: float) -> void:
	person.sign.hide()
	if alarm > 0:
		_move(person, destination, RUN_SPEED, delta)
		return
	if person.wait > 0.0:
		person.wait -= delta
		return
	var goal: Vector3 = person.path[person.index]
	var before: Vector3 = person.body.position
	_move(person, goal, 1.2, delta)
	if before.is_equal_approx(person.body.position):
		person.state = "patrol"
		person.index = 1 - person.index
		person.wait = 2.5
