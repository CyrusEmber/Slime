extends "res://tests/batch_case.gd"

const Planner := preload("res://scripts/ai/patrol_routes.gd")
const Post := preload("res://scripts/gen/island_outpost.gd")

var _ok := true


func _check(label: String, good: bool) -> void:
	print("PASS_", label, "=", good)
	_ok = _ok and good


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var post := Post.new()
	root.add_child(post)
	post.set_physics_process(false)
	var grid := post._grid
	grid.region = Rect2i(-16, -8, 32, 16)
	grid.cell_size = Vector2.ONE * Post.CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var a := Vector2i(-12, 0)
	var b := Vector2i(13, 0)
	for y in range(-8, 8):
		if y:
			grid.set_point_solid(Vector2i(0, y))
	var routes := post._direct
	var steps := routes.path(a, b)
	_check("passable", steps == grid.get_id_path(a, b) and steps.has(Vector2i.ZERO))
	steps.pop_front()
	_check("not_consumed", routes.path(a, b).front() == a and routes.hits == 1)
	_check("wide", routes.path(a, b, 1).is_empty())
	var lane := routes.path(a, a + Vector2i(1, 0))
	var agent := Post.Resident.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	agent.add_child(shape)
	agent.add_solid(shape, 5.0)
	agent.add_child(agent.lod)
	agent.encounter.attach(agent, Post.Encounter.Kind.HUMAN, 1.22)
	post.add_child(agent)
	agent.position = Vector3(a.x * Post.CELL, 0, 0)
	var person := {"body": agent, "anim": null, "state": "alert"}
	var goal := Vector3(b.x * Post.CELL, 0, 0)
	post._move(person, goal, 1.0, 0.01)
	_check("walk", person.arrives and not person.route.is_empty())
	var here := agent.position
	post.set_passage(Vector2i.ZERO, false)
	post.set_passage(Vector2i.ZERO, false)
	post._move(person, goal, 1.0, 0.01)
	_check("door_shut", routes.version == 1 and person.route.is_empty()
			and not person.arrives and here == agent.position and routes.disconnected == 1)
	var searches := routes.searches
	_check("unaffected", routes.path(a, a + Vector2i(1, 0)) == lane and searches == routes.searches)
	post.set_passage(Vector2i.ZERO, true)
	post._move(person, goal, 1.0, 0.01)
	_check("opened", person.arrives and agent.position != here)
	agent.extra_clearance = 1
	post._move(person, goal, 1.0, 0.01)
	_check("clearance", not person.arrives)
	post.set_passage(Vector2i.UP, true)
	post.set_passage(Vector2i.DOWN, true)
	post._move(person, goal, 1.0, 0.01)
	_check("widened", person.arrives and person.route.has(Vector2i.ZERO))
	routes.set_weight(Vector2i.ZERO, 30)
	_check("cost", routes.path(a, b) == grid.get_id_path(a, b) and not routes.path(a, b).has(Vector2i.ZERO))
	routes.set_blocked(Vector2i(-1, 0), true)
	_check("obstacle", routes.path(a, b) == grid.get_id_path(a, b))
	for i in Planner.CAPACITY + 30:
		routes.path(Vector2i(i % 11 - 15, floori(i / 11.0) - 7), b)
	_check("bounded", routes._paths.size() <= Planner.CAPACITY)
	post.free()
	print("PASS_patrol_routes=", _ok)
	_case_done(0 if _ok else 1)
