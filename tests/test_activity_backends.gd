extends "res://tests/batch_case.gd"

const Schedule := preload("res://scripts/activity/schedule.gd")
const Batch := preload("res://scripts/activity/distance_batch.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, condition: bool) -> void:
	if not condition:
		push_error(label)
		passed = false


func _run() -> void:
	var query: RefCounted = Batch.new().native
	if not query or not query.has_method(&"set_vectorized"):
		_check("activity module required", OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") != "1")
		print("ACTIVITY_BACKENDS unavailable")
	else:
		_equivalence(query)
		_frozen(query)
		_views(query)
		_waking(query)
		_measure(query)
	print("PASS_activity_backends=", passed)
	_case_done(0 if passed else 1)


func _equivalence(query: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2485
	var points := PackedVector3Array()
	for i in 2003:
		var at := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		points.append(at * ((24.0 if i % 2 else 64.0) + (i % 5 - 2) * 0.000002))
	var edge := PackedVector3Array([Vector3(24, 0, 0), Vector3(64, 0, 0), Vector3(-24.01, 0, 0),
			Vector3(0, 0, 64.01), Vector3.ZERO, Vector3(-100, -200, -300)])
	for eye in [Vector3.INF, Vector3.ZERO, Vector3(6, -7, -11)]:
		for input in [PackedVector3Array(), edge, points, points.slice(0, 1), points.slice(0, 4), points.slice(0, 131)]:
			var reference := PackedByteArray()
			for point in input:
				reference.append(Schedule.distance_level(point, Vector3.ZERO, eye))
			for simd in [false, true]:
				query.set_vectorized(simd)
				for parallel in [false, true]:
					var result: PackedByteArray = query.classify(input, Vector3.ZERO, eye,
							Schedule.NEAR_SQ, Schedule.FAR_SQ, parallel)
					_check("distance boundary or tail mismatch", result == reference)
	var near_threshold := 24.0 * 24.0 - 0.0000001
	_check("non-representable threshold", query.classify(edge, Vector3.ZERO,
			Vector3.INF, near_threshold, Schedule.FAR_SQ, false)[0] == 1)


func _views(query: RefCounted) -> void:
	var group := Node3D.new()
	root.add_child(group)
	var batch := preload("res://scripts/activity/view_batch.gd").new()
	batch.bind([0, 1, 2, 3, 4, 5, 6])
	for i in batch.members.size():
		var node := Node3D.new()
		group.add_child(node)
		batch.visuals[i] = node
		var distance: float = [24.0, 24.01, 64.0, -64.01, 30.0, 1.0, 2.0][i]
		node.position.x = distance
		if i == 4:
			batch.notifiers[i] = VisibleOnScreenNotifier3D.new()
			node.add_child(batch.notifiers[i])
		if i == 5:
			node.hide()
		if i == 6:
			node.free()
	var reference := PackedByteArray([0, 1, 1, 2, 3, 4, 4])
	for backend in [query, null]:
		batch._native = backend
		_check("visual levels", batch.levels(Vector3.ZERO, Vector3.ZERO) == reference)
		_check("teleported camera", batch.levels(Vector3.ZERO, Vector3.RIGHT * 30)[4] == 0)
	group.free()


func _waking(query: RefCounted) -> void:
	var remote := preload("res://scripts/activity/remote.gd").new()
	var camera := Camera3D.new()
	root.add_child(camera)
	var sites := {3: {"at": Vector3(0, 0, -64)}, 2: {"at": Vector3(64.01, 0, 0)},
			9: {"at": Vector3(0, 0, 90)}}
	for i in 40:
		sites[i + 10] = {"at": Vector3.RIGHT.rotated(Vector3.UP, i * 0.157) * 100.0}
	var order := remote.prepare(sites)
	for mode in [Camera3D.PROJECTION_ORTHOGONAL, Camera3D.PROJECTION_PERSPECTIVE]:
		camera.projection = mode
		for i in 8:
			camera.rotation.y = i * PI / 4.0
			var center := Vector3.RIGHT * i * 15.0
			var frame := Transform3D(Basis(Vector3.UP, -0.3 * i), Vector3.BACK * i)
			var reference := PackedInt32Array()
			var planes := camera.get_frustum()
			for j in order.size():
				if not remote.outside(frame * remote.points[j], center, camera.global_position, planes):
					reference.append(j)
			remote.native = null
			_check("script pruning matches full scan", remote.waking(frame, center,
					camera.global_position, camera) == reference)
			remote.native = query
			_check("turn, frame transform, frustum", remote.waking(frame, center,
					camera.global_position, camera) == reference)
	_check("no camera, far boundary", remote.waking(Transform3D.IDENTITY,
			Vector3.ZERO, Vector3.INF, null) == PackedInt32Array([0]))
	remote.invalidate()
	sites.erase(3)
	sites[3] = {"at": Vector3.ZERO}
	remote.prepare(sites)
	_check("snapshot not mutated", order[0].at.z == -64 and remote.members.back().at == Vector3.ZERO)
	_check("same count, changed order", remote.waking(Transform3D.IDENTITY,
			Vector3.ZERO, Vector3.INF, null) == PackedInt32Array([sites.size() - 1]))
	camera.free()


func _frozen(query: RefCounted) -> void:
	var a := RigidBody3D.new()
	var b := RigidBody3D.new()
	var c := RigidBody3D.new()
	var members: Array[RigidBody3D] = [a, b, c]
	b.freeze = true
	_check("mobile order", query.mobile_indices(members) == PackedInt32Array([0, 2]))
	_check("mobile", not query.all_frozen(members))
	a.freeze = true
	c.freeze = true
	_check("frozen", query.all_frozen(members) and query.mobile_indices(members).is_empty())
	b.freeze = false
	_check("release", query.mobile_indices(members) == PackedInt32Array([1]))
	_check("detached", query.detached_indices(members, [b, c]) == PackedInt32Array([0, 1]))
	_check("empty", query.detached_indices(members, []) == PackedInt32Array([0, 1, 2]))
	b.freeze = true
	c.free()
	_check("stale seat", query.detached_indices(members, [a, b]) == PackedInt32Array([2]))
	_check("freed seats", not query.all_frozen(members))
	a.free()
	b.free()


func _measure(query: RefCounted) -> void:
	for count in [7, 32, 1024, 131072, 524287]:
		var points := PackedVector3Array()
		points.resize(count)
		for i in count:
			points[i] = Vector3(i % 197 - 98, i % 43, i % 59 - 29)
		var repetitions := clampi(2000000 / count, 8, 320)
		var workers := 0
		var samples := [[], [], [], []]
		var reference: PackedByteArray = query.classify(points, Vector3.ZERO, Vector3.RIGHT, 576, 4096, false)
		for round_index in 8:
			for j in 4:
				var mode := j if round_index % 2 == 0 else 3 - j
				var parallel := mode >= 2
				query.set_vectorized(mode % 2 == 1)
				var result: PackedByteArray = query.classify(points, Vector3.ZERO, Vector3.RIGHT, 576, 4096, parallel)
				_check("worker order", result == reference)
				var start := Time.get_ticks_usec()
				for i in repetitions:
					query.classify(points, Vector3.LEFT * (i % 11), Vector3.RIGHT, 576, 4096, parallel)
				var elapsed := Time.get_ticks_usec() - start
				workers = maxi(workers, query.get_threads_used())
				if round_index > 0:
					samples[mode].append(float(elapsed) / repetitions)
		var timings := []
		for series in samples:
			series.sort()
			timings.append(series[3])
		query.set_timed(true)
		query.set_vectorized(true)
		query.classify(points, Vector3.ZERO, Vector3.RIGHT, 576, 4096, true)
		print("BACKENDS count=", count, " us=", timings, " workers=", workers, " detail=", query.get_timing())
		query.set_timed(false)
		if count == 131072 and OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
			_check("real workers", workers > 1)
