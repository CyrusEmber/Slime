extends "res://tests/batch_case.gd"

const Index := preload("res://scripts/activity/spatial_index.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if not ok:
		passed = false
		push_error(label)


func _exact(index: Index, at: Vector3, extent: Vector3, out: PackedInt64Array) -> PackedInt64Array:
	index.collect(at, extent, out)
	var hits := PackedInt64Array()
	for id in out:
		var position := index.positions[index.slot(id)]
		if at.distance_squared_to(position) <= extent.x * extent.x:
			hits.append(id)
	return hits


func _run() -> void:
	var owner := Node3D.new()
	var index := Index.new(4.0)
	var out := PackedInt64Array()
	var handles := PackedInt64Array()
	for i in 1024:
		handles.append(index.insert(owner, Vector3(i % 32, 0, i / 32) * 0.125, 0.2))
	var extent := Vector3(0.5, 0, 0.5)
	var at := Vector3(1, 0, 1)
	index.use_bvh = false
	var expected := _exact(index, at, extent, out)
	index.use_bvh = true
	var start := Time.get_ticks_usec()
	for i in Index.STABLE_QUERIES:
		index.collect(at, extent, out)
	var build := Time.get_ticks_usec() - start
	_check("built", index._dense.has(Vector2i.ZERO) and out.size() < 100)
	_check("same effective order", _exact(index, at, extent, out) == expected)
	var cell := index._dense[Vector2i.ZERO]
	var timings := [[], []]
	for n in 6:
		for mode in [n % 2, 1 - n % 2]:
			index.use_bvh = mode > 0
			start = Time.get_ticks_usec()
			var count := 0
			for i in 150:
				count += _exact(index, at, extent, out).size()
			timings[mode].append((Time.get_ticks_usec() - start) / 150.0)
			_check("stable count", count == 150 * expected.size())
	for series in timings:
		series.sort()
	print("DENSE grid_us=", timings[0][3], " bvh_us=", timings[1][3],
			" prepare_us=", build, " payload_bytes=", cell.payload_bytes())
	index.use_bvh = true
	index.relocate(handles[0], at)
	_check("same cell move", handles[0] in _exact(index, at, extent, out))
	index.relocate(handles[0], Vector3(-0.1, 0, 0))
	_check("crossed boundary", handles[0] not in _exact(index, at, extent, out))
	index.remove(handles[1])
	var replacement := index.insert(owner, at, 1.0)
	for i in Index.STABLE_QUERIES + 1:
		index.collect(at, extent, out)
	_check("replacement", replacement in out and handles[1] not in out)
	_check("same handle once", out.count(replacement) == 1)
	var coincident := Index.new(4.0)
	for i in 128:
		coincident.insert(owner, at, 0.5)
	for i in Index.STABLE_QUERIES + 1:
		coincident.collect(at, Vector3.ZERO, out)
	_check("coincident", out.size() == 128)
	owner.free()
	print("PASS_dense_activity=", passed)
	_case_done(0 if passed else 1)
