extends SceneTree

const Schedule := preload("res://scripts/activity/schedule.gd")
const Batch := preload("res://scripts/activity/distance_batch.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _run() -> void:
	var view := Schedule.capture(root)
	_check("no_camera", view.camera_id == 0 and view.eye == Vector3.INF)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var first := Schedule.capture(root)
	_check("shared", Schedule.capture(root) == first and view != first)
	_check("first_notifier_unknown", not first.visibility_known)
	if RenderingServer.get_rendering_device():
		await RenderingServer.frame_post_draw
		await process_frame
		_check("drawn", Schedule.capture(root).visibility_known)
		camera.position.x = 0.1
		_check("moving", Schedule.capture(root).visibility_known)
	camera.position.x = 100
	_check("teleport", Schedule.capture(root).eye.x == 100 and first.eye == Vector3.ZERO)
	_check("teleport_unknown", not Schedule.capture(root).visibility_known)
	if RenderingServer.get_rendering_device():
		await RenderingServer.frame_post_draw
		await process_frame
		var turned := Schedule.capture(root)
		camera.rotate_y(PI * 0.5)
		_check("turn_unknown", turned.visibility_known and not Schedule.capture(root).visibility_known)
		await RenderingServer.frame_post_draw
		await process_frame
		var zoom := Schedule.capture(root)
		camera.fov -= 10.0
		_check("zoom_unknown", zoom.visibility_known and not Schedule.capture(root).visibility_known)
		await RenderingServer.frame_post_draw
		await process_frame
		_check("zoom_resumes", Schedule.capture(root).visibility_known)
	var replacement_camera := Camera3D.new()
	root.add_child(replacement_camera)
	replacement_camera.transform = camera.transform
	replacement_camera.fov = camera.fov
	replacement_camera.make_current()
	_check("camera_cut", Schedule.capture(root).camera_id == replacement_camera.get_instance_id())
	_check("new_camera_unknown", not Schedule.capture(root).visibility_known)
	replacement_camera.free()
	_check("hidden", Schedule.resolve(1, true, false) == 3)
	_check("urgent", Schedule.resolve(2, true, true) == 0)
	_check("inactive", Schedule.resolve(1, false, false, false) == 4)
	for hz in [0, 1, 5, 7, 10, 15, 30, 60]:
		var calls := 0
		for tick in 600:
			calls += int(Schedule.due(tick, 17, hz, 60))
		_check("cadence_%d" % hz, calls == hz * 10)
	for level in Schedule.GROWTH.size():
		var counts := PackedInt32Array()
		for tick in 60:
			var count := 0
			for phase in 60:
				count += int(Schedule.due(tick, phase, Schedule.GROWTH[level], 60))
			counts.append(count)
		_check("growth_spread_%d" % level, counts.count(Schedule.GROWTH[level]) == 60)
	_view_delivery()
	var batch := Batch.new()
	var points := PackedVector3Array([Vector3(-24, 0, 0), Vector3(-24.01, 0, 0),
			Vector3(0, 0, 64), Vector3(0, 0, -64.01), Vector3(100, 0, 0)])
	for mode in [Batch.Backend.SCRIPT, Batch.Backend.NATIVE, Batch.Backend.PARALLEL]:
		batch.backend = mode
		batch.reset(PackedVector3Array())
		_check("empty_%d" % mode, batch.evaluate(Vector3.ZERO, first.eye).is_empty())
		batch.reset(points)
		var result := batch.evaluate(Vector3.ZERO, camera.position)
		_check("edges_%d" % mode, result == PackedByteArray([0, 1, 1, 2, 0]))
		var before := batch.evaluations
		batch.evaluate(Vector3.ZERO, camera.position)
		_check("clean_%d" % mode, before == batch.evaluations)
		var replacement := points.duplicate()
		replacement[0] = Vector3(0, 0, 90)
		batch.reset(replacement)
		_check("dirty_%d" % mode, batch.evaluate(Vector3.ZERO, camera.position)[0] == 2)
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native_available", batch.native != null)
	if batch.native:
		var workers := 0
		for count in [32, 1024, 131072]:
			points.resize(count)
			for i in count:
				points[i] = Vector3(i % 197 - 98, i % 43, i % 59 - 29)
			batch.reset(points)
			var reference: Array[PackedByteArray] = []
			for mode in [Batch.Backend.SCRIPT, Batch.Backend.NATIVE, Batch.Backend.PARALLEL]:
				batch.backend = mode
				var matches := true
				for i in 12:
					var result := batch.evaluate(Vector3.LEFT * i, camera.position)
					if mode == Batch.Backend.SCRIPT:
						reference.append(result.duplicate())
					elif result != reference[i]:
						matches = false
				_check("equal_%d_%d" % [count, mode], matches)
				var start := Time.get_ticks_usec()
				for i in 12:
					batch.evaluate(Vector3.LEFT * i, camera.position)
					if mode == Batch.Backend.PARALLEL:
						workers = maxi(workers, batch.native.get_threads_used())
				var elapsed := Time.get_ticks_usec() - start
				print("ACTIVITY count=", count, " backend=", mode, " us=", elapsed / 12.0)
		print("ACTIVITY workers=", workers)
		_late_delivery(batch, points)
		if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
			_check("parallel_workers", workers > 1)
	quit(0 if passed else 1)


func _view_delivery() -> void:
	var batch := preload("res://scripts/activity/view_batch.gd").new()
	batch.bind([4, 12, 8, 30])
	batch.begin(120, 60)
	batch.offer(0, 17, 118, 0, 30, false)
	batch.offer(1, 21, 114, 0, 10, false)
	batch.offer(1, 21, 114, 0, 10, true)
	batch.offer(2, 33, 60, 1, 1, false)
	batch.offer(2, 33, 60, 1, 1, true)
	batch.offer(3, 42, 120, 0, 60, true)
	_check("coalesce", batch.count == 3 and batch.slots.slice(0, 3) == PackedInt32Array([0, 1, 2]))
	_check("own_time", is_equal_approx(batch.elapsed[0], 2.0 / 60) and is_equal_approx(batch.elapsed[1], 0.1)
			and batch.elapsed[2] == 1.0 and batch.resumed[0] == 0 and batch.resumed[2] == 1)
	batch.begin(120, 60)
	batch.offer(2, 33, 60, 0, 1, true)
	_check("same_tick", batch.count == 0)
	batch.begin(121, 60)
	batch.offer(2, 33, 120, 0, 1, false)
	_check("empty_next", batch.count == 0)
	for hz in [1, 5, 10, 15, 30, 60]:
		var peak := 0
		var gap := 0
		var last := PackedInt64Array()
		last.resize(600)
		var members := []
		members.resize(600)
		batch.bind(members)
		for tick in range(1, 121):
			batch.begin(tick, 60)
			for slot in 600:
				batch.offer(slot, 1, last[slot], Schedule.phase(slot), hz, false)
			peak = maxi(peak, batch.count)
			for i in batch.count:
				var slot := batch.slots[i]
				gap = maxi(gap, tick - last[slot])
				last[slot] = tick
		_check("distribution_%d" % hz, peak == hz * 10 and gap == 60 / hz)


func _late_delivery(batch: Batch, positions: PackedVector3Array) -> void:
	# Hold an actual worker at the old snapshot, then replace the population
	# or complete the same tick by another path before letting it finish.
	for reason in ["unload", "fallback", "reorder", "cancel"]:
		batch.backend = Batch.Backend.PARALLEL
		batch.reset(positions)
		var old := batch.request(Vector3.ZERO, Vector3.ONE)
		_check(reason + "_not_ready", not batch.publish(old))
		var release := Semaphore.new()
		var entered := Semaphore.new()
		var waiting := func():
			entered.post()
			release.wait()
			old.compute()
		var worker := Thread.new()
		var started := worker.start(waiting)
		_check(reason + "_thread", started == OK)
		if started != OK:
			return
		entered.wait()
		var before := batch.evaluations
		match reason:
			"unload":
				batch.reset(PackedVector3Array([Vector3.ZERO]))
				batch.evaluate(Vector3.ZERO, Vector3.ONE)
			"fallback":
				batch.backend = Batch.Backend.NATIVE
				batch.evaluate(Vector3.ONE, Vector3.RIGHT)
				batch.backend = Batch.Backend.PARALLEL
			"reorder":
				var fresh := batch.request(Vector3.RIGHT, Vector3.LEFT)
				fresh.compute()
				_check("publish_once", batch.publish(fresh) and not batch.publish(fresh))
			"cancel":
				batch.reset(PackedVector3Array())
		var expected := batch.levels
		release.post()
		worker.wait_to_finish()
		_check(reason + "_late", old.result.size() == positions.size()
				and not batch.publish(old) and batch.levels == expected
				and batch.evaluations == before + int(reason != "cancel"))
		if reason == "unload":
			_check("unloaded_population", batch.levels == PackedByteArray([0]))
