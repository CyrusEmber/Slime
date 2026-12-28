extends "res://tests/batch_case.gd"

const Forest := preload("res://scripts/pcg/forest_hlod.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _original(pixels: float, previous: int) -> int:
	var level := previous
	while level < Forest.CUTS.size() and pixels < Forest.CUTS[level] * (1.0 - Forest.MARGIN):
		level += 1
	while level > 0 and pixels > Forest.CUTS[level - 1] * (1.0 + Forest.MARGIN):
		level -= 1
	return level


func _run() -> void:
	_check_motion()
	for cut: float in Forest.CUTS:
		for factor: float in [1.0 - Forest.MARGIN, 1.0 + Forest.MARGIN]:
			for offset: float in [-1e-10, 0.0, 1e-10]:
				var pixels := cut * factor + offset
				for previous in 5:
					_check(Forest.level_for(pixels, previous) == _original(pixels, previous),
							"LOD threshold changed at %s from %d" % [pixels, previous])
	_check(Forest.level_for(0.0, 0) == 4 and Forest.level_for(10000.0, 4) == 0,
			"camera jump crosses multiple levels")
	var a := SubViewport.new()
	var b := SubViewport.new()
	root.add_child(a)
	root.add_child(b)
	a.size = Vector2i(960, 540)
	b.size = Vector2i(512, 512)
	var camera := Camera3D.new()
	var alternate := Camera3D.new()
	var second := Camera3D.new()
	a.add_child(camera)
	a.add_child(alternate)
	b.add_child(second)
	camera.position = Vector3(12, 4, -6)
	second.set_orthogonal(8.0, 0.1, 200.0)
	camera.make_current()
	second.make_current()
	var left := Forest.new()
	var right := Forest.new()
	var mirror := Forest.new()
	a.add_child(left)
	a.add_child(right)
	b.add_child(mirror)
	right.position = Vector3(2, 3, 4)
	_read(left, camera)
	camera.position.x += 1.0
	_read(right, camera)
	# Each reader is new to this frame, so only camera input changes invalidate the sample.
	camera.fov = 60.0
	var after_fov := Forest.new()
	a.add_child(after_fov)
	_read(after_fov, camera)
	a.size = Vector2i(800, 450)
	var after_resize := Forest.new()
	a.add_child(after_resize)
	_read(after_resize, camera)
	_read(mirror, second)
	_read(left, camera)
	alternate.make_current()
	_read(right, alternate)
	alternate.fov = 55
	alternate.position.x += 2.0
	a.size = Vector2i(640, 480)
	_read(right, alternate)
	a.free()
	b.free()
	print("PASS_FOREST_SELECTION=", not _failed)
	_case_done(1 if _failed else 0)


func _check_motion() -> void:
	var forest := Forest.new()
	forest._local = Node3D.new()
	forest._town = true  # Keep the dummy batch key in zone 0 at every level.
	# Shared dummy parts keep this check independent of GPU batches.
	for center in [Vector3(0, 0, -10), Vector3(20, 0, 2)]:
		forest._centers.append(center)
		forest._heights.append(1.0)
		forest._levels.append(1)
		forest._zones.append(0)
		var parts := []
		for level in 5:
			parts.append([null, null])
		forest._parts.append(parts)
	var expected := forest._levels.duplicate()
	forest.select_detail(Transform3D.IDENTITY, 1000.0, false, 0.5)
	var anchor := forest._anchor_center
	_check(forest._slack > 0.0, "stable cell has a motion bound")
	for i in 200:
		var view := Transform3D(Basis(Vector3.UP, i * 0.01), Vector3(0, 0, -i * 0.05))
		var scale := 1000.0 if i < 80 else (25.0 if i < 130 else 5000.0)
		var edge := 0.5 if i < 60 else 0.8
		forest.select_detail(view, scale, false, edge)
		if i == 1:
			_check(forest._anchor_center == anchor, "small steps must accumulate from the full scan")
		for j in expected.size():
			var p := view * forest._centers[j]
			expected[j] = _original(scale / maxf(maxf(p.length() * edge, -p.z), 0.01), expected[j])
		_check(forest._levels == expected, "cell diverged at motion step %d" % i)
	forest.select_detail(Transform3D.IDENTITY, 10.0, true)
	_check(forest._slack == 0.0 and forest._levels.count(4) == 2, "orthographic invalidation")
	forest.select_detail(Transform3D.IDENTITY.scaled(Vector3(1, 2, 1)), 10000.0, false, 0.5)
	_check(forest._slack == 0.0 and forest._levels.count(0) == 2, "non-rigid invalidation")
	forest._local.free()
	forest.free()


func _read(forest: Forest, camera: Camera3D) -> void:
	forest._process(0.0)
	var projection := camera.get_camera_projection()
	var scale := camera.get_viewport().get_visible_rect().size.y * projection.y.y * 0.5
	var edge := 1.0 / sqrt(1.0 + 1.0 / (projection.x.x * projection.x.x)
			+ 1.0 / (projection.y.y * projection.y.y))
	_check(forest._last_view == camera.get_camera_transform().affine_inverse() * forest.global_transform
			and forest._last_scale == scale and forest._edge_cosine == edge
			and forest._orthogonal == (camera.projection == Camera3D.PROJECTION_ORTHOGONAL),
			"camera data crossed viewports or used stale projection")
