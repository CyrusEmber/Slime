extends SceneTree

const Queries := preload("res://scripts/activity/physics_batch.gd")
const Routine := preload("res://scripts/ai/human_routine.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _box(host: Node3D, pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	host.add_child(body)
	return body


func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var world := PhysicsLayers.WORLD
	var blockers := PhysicsLayers.CAMERA_BLOCKER
	_box(host, Vector3.DOWN, Vector3(10, 2, 10), world)
	var wall := _box(host, Vector3(0, 1, -2), Vector3.ONE, world | blockers)
	var back := _box(host, Vector3(0, 1, -4), Vector3.ONE, blockers)
	var twins: Array[RID] = []
	for i in 2:
		twins.append(_box(host, Vector3(-2, 1, 0), Vector3.ONE, world).get_rid())
	await physics_frame
	await physics_frame
	var space := host.get_world_3d().direct_space_state
	var eye := Vector3.UP
	var end := eye + Vector3.FORWARD * 5
	var segments := PackedVector3Array([eye, eye + Vector3.RIGHT, eye, end, eye, Vector3.DOWN])
	var ray := PhysicsRayQueryParameters3D.create(eye, end, blockers)
	var probe := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.18
	probe.shape = sphere
	probe.transform.origin = eye
	probe.collision_mask = blockers
	var arms := PackedVector3Array()
	for i in 12:
		arms.append(Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0) * 5.0)
	var backend := Queries.native
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("batch_native", backend != null)
	var reference: Array = []
	for mode in [null, backend]:
		Queries.native = mode
		var hit := Queries.first_hit(space, segments, world)
		var excluded := Queries.first_hit(space, segments, blockers, [wall.get_rid()])
		var floor_hit := Queries.first_hit(space, segments, world, [wall.get_rid()])
		var tied := Queries.first_hit(space, PackedVector3Array([eye, eye + Vector3.LEFT * 3]), world)
		_check("tied", tied.get("rid") in twins)
		var limits := Queries.arm_limits(space, ray, probe, arms, 0.2)
		_check("ordered", hit.get("index") == 1 and hit.get("rid") == wall.get_rid())
		_check("exclude", excluded.get("rid") == back.get_rid() and floor_hit.get("index") == 2)
		_check("empty", Queries.first_hit(space, segments, 0).is_empty()
				and Queries.first_hit(space, PackedVector3Array(), world).is_empty())
		_check("probe", limits[0] < 1.5 and limits[6] == 5.0 and ray.to == end and probe.motion == Vector3.ZERO)
		_check("walk", Routine.walkable(host, Vector3.ZERO, Vector3.RIGHT).is_equal_approx(Vector3.RIGHT)
				and Routine.walkable(host, Vector3.ZERO, Vector3.FORWARD * 3) == Vector3.INF)
		var results := [hit, excluded, floor_hit, tied, limits]
		if reference.is_empty():
			reference = results
		else:
			_check("same_results", reference == results)
		if OS.get_environment("SLIME_PROBE_TIMING") == "1":
			var rays: Array[int] = []
			var sweeps: Array[int] = []
			for sample in 5:
				var start := Time.get_ticks_usec()
				for i in 300:
					Queries.first_hit(space, segments, world, [wall.get_rid()])
				rays.append(Time.get_ticks_usec() - start)
				start = Time.get_ticks_usec()
				for i in 100:
					Queries.arm_limits(space, ray, probe, arms, 0.2)
				sweeps.append(Time.get_ticks_usec() - start)
			rays.sort()
			sweeps.sort()
			print("batch native=", int(mode != null), " rays_us=", rays[2] / 300.0, " arms_us=", sweeps[2] / 100.0)
	wall.collision_layer = 0
	_check("same_step", Queries.first_hit(space, segments, blockers).get("rid") == back.get_rid())
	back.position.x = 4.0
	await physics_frame
	var moved := Queries.first_hit(space, segments, blockers)
	Queries.native = null
	_check("moved", moved.is_empty() and moved == Queries.first_hit(space, segments, blockers))
	Queries.native = backend
	host.free()
	quit(0 if passed else 1)
