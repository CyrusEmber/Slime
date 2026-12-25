extends "res://tools/measure_island_water.gd"

## Fixed-pose A/B test. Vary the force point layout only, keeping the
## 60 Hz force loop, 30 Hz observations and full island simulation identical.
const Floating := preload("res://scripts/environment/crest_floating.gd")
const Contacts := preload("res://scripts/environment/crest_contacts.gd")
const SIZE := Vector3(0.18, 0.7, 0.18)
const CENTER := Vector2(26, -46)
# Keep the centre submerged even at wave troughs in the 8 x 8 fixture.
const FIXTURE_Y := -0.45
const WARMUP := 16
const FRAMES := 30
const PAIRS := 4


class TestHost extends "res://scripts/environment/crest_host.gd":
	func buoyancy_period(_body: RigidBody3D, _sample: Dictionary, _size: Vector3) -> float:
		return Preview.REMOTE_SECONDS


class MeasuredPreview extends "res://scripts/environment/crest_preview.gd":
	var decode_us := []
	var accept_us := []
	var reply_bytes := []
	var detailed := false

	func _query_batch() -> Dictionary:
		# Match the observation rate of the centre-only path in the control.
		if detailed and not batch_due(_last_batch_time, _time, REMOTE_SECONDS):
			return {}
		return super._query_batch()

	func _receive(bytes: PackedByteArray, batch: Dictionary, tick: int, serial: int, positions: int) -> void:
		var start := Time.get_ticks_usec()
		super._receive(bytes, batch, tick, serial, positions)
		_record.call_deferred(Time.get_ticks_usec() - start, bytes.size())

	func _record(elapsed: int, count: int) -> void:
		decode_us.append(elapsed)
		reply_bytes.append(count)

	func _accept(fields: Dictionary) -> void:
		var start := Time.get_ticks_usec()
		super._accept(fields)
		accept_us.append(Time.get_ticks_usec() - start)


var _host := TestHost.new()
var _preview := MeasuredPreview.new()
var _field := Contacts.new()
var _bodies: Array[RigidBody3D] = []
var _shapes: Array[CollisionShape3D] = []
var _forces: Array[Floating] = []


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in ["", ".", ".."]:
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	root.add_child(entry)
	current_scene = entry
	var sea := island.get_node("Water/Sea")
	for frame in 180:
		await process_frame
		if sea.crest_preview.ready and sea._camera:
			break
	if not sea.crest_preview.ready or not sea._camera:
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	# The benchmark alone submits to the existing solver. Unrelated gameplay
	# registrants stay on the original preview and cannot change the query count.
	sea.set_process(false)
	_host.crest_preview = _preview
	_host.contacts = _field
	_field.sea = _host
	_preview.ready = true
	_preview._sim = sea.crest_preview._sim
	_preview.tuning = sea.crest_preview.tuning
	_preview.view_center = CENTER
	_preview._texel = 1.0 / 24.0
	_preview._max_slice = 7
	RenderingServer.call_on_render_thread(_preview._sim.set.bind("profile_gpu", true))
	var original: Dictionary = sea.crest_preview.floating
	_preview.floating = original
	var report := {}
	if original._Probes.size() != 12:
		push_error("Expected twelve source points")
		quit(1)
		return
	for count in [1, 16, 64]:
		_grow(count)
		var rows := {}
		for points in [12, 1]:
			rows[points] = {"forces_us": [], "submit_us": [], "decode_us": [], "accept_us": [],
					"queries_ms": [], "total_ms": [], "refresh_ms": []}
		for pair in PAIRS:
			for points in ([12, 1] if pair % 2 == 0 else [1, 12]):
				if not await _measure(points, rows[points]):
					push_error("Invalid buoyancy benchmark at %d bodies and %d points" % [count, points])
					quit(1)
					return
		for points in [12, 1]:
			var row: Dictionary = rows[points]
			for key in row:
				if key != "reply_bytes_per_body":
					row[key] = _series(row[key])
			print("PROBES ", count, " x ", points, " cpu_us=", row.forces_us.p50,
					" submit_us=", row.submit_us.mean, " decode_us=", row.decode_us.p50,
					" accept_us=", row.accept_us.p50, " final_query_ms=", row.queries_ms.p50,
					" refresh_ms=", row.refresh_ms.p50, " total_ms=", row.total_ms.mean)
		report[str(count)] = {"twelve": rows[12], "one": rows[1]}
	var saved := _save_run(args[0], {"kind": "buoyancy_points", "seed": 2485, "force_hz": 60,
			"cpu": OS.get_processor_name(), "debug_build": OS.is_debug_build(),
			"fixture_y": FIXTURE_Y, "query_hz": 30, "pairs": PAIRS, "frames_per_block": FRAMES, "warmup_per_block": WARMUP,
			"resolution": [root.size.x, root.size.y], "results": report,
			"floating_sha256": FileAccess.get_sha256("res://scripts/environment/crest_floating.gd"),
			"preview_sha256": FileAccess.get_sha256("res://scripts/environment/crest_preview.gd")})
	_field.free()
	_host.free()
	quit(int(not saved))


func _grow(count: int) -> void:
	while _bodies.size() < count:
		var body := RigidBody3D.new()
		body.mass = 0.4
		body.gravity_scale = 0
		body.collision_layer = PhysicsLayers.NONE
		body.collision_mask = PhysicsLayers.NONE
		var collider := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = SIZE.x * 0.5
		shape.height = SIZE.y
		collider.shape = shape
		collider.rotation_degrees.x = 90
		body.add_child(collider)
		root.add_child(body)
		_bodies.append(body)
		_shapes.append(collider)
		_forces.append(Floating.new())


func _measure(points: int, row: Dictionary) -> bool:
	_preview.detailed = points == 12
	for body in _bodies:
		_preview.forget_body(body)
	var count := _bodies.size()
	var expected := count if points == 1 else count * (points + 1)
	var positions := expected if points == 1 else expected * 3
	var rejected := _preview.rejected
	var first := 0
	var replies := 0
	var accepted := 0
	for frame in WARMUP + FRAMES:
		await process_frame
		for i in count:
			var point := Vector3(CENTER.x + i % 8 - 3.5, FIXTURE_Y, CENTER.y + i / 8 - 3.5)
			_bodies[i].global_transform = Transform3D(Basis.IDENTITY, point)
			_bodies[i].linear_velocity = Vector3.ZERO
			_bodies[i].angular_velocity = Vector3.ZERO
		var start := Time.get_ticks_usec()
		for i in count:
			_forces[i].step(_bodies[i], _shapes[i], SIZE, PI * 0.09 * 0.09 * 0.7, 0.46, _field, 9.81, points == 1)
		var end := Time.get_ticks_usec()
		_preview.step(1.0 / 60.0, null)
		var submitted := Time.get_ticks_usec()
		RenderingServer.call_on_render_thread(_read_gpu_frame)
		if frame == WARMUP - 1:
			rejected = _preview.rejected
			first = _gpu_frames.size()
			replies = _preview.decode_us.size()
			accepted = _preview.accept_us.size()
		if frame >= WARMUP:
			for i in count:
				if _forces[i].using_local_samples != (points == 1) or not is_finite(_forces[i].fraction) \
						or _forces[i].fraction <= 0.0:
					push_error("Expected active buoyancy for fixture %d, local=%s, immersion=%s, lift=%s, y=%s" % [
							i, _forces[i].using_local_samples, _forces[i].fraction,
							_forces[i].surface_lift, _shapes[i].global_position.y])
					return false
			if _preview._requests.size() != expected or _preview._local_bodies.size() != (count if points == 1 else 0):
				push_error("Query layout changed: %d vs %d" % [_preview._requests.size(), expected])
				return false
			row.forces_us.append(end - start)
			row.submit_us.append(submitted - end)
	var frames := _gpu_frames.slice(first)
	if frames.size() != FRAMES or _preview.decode_us.size() - replies != FRAMES / 2 \
			or _preview.accept_us.size() - accepted != FRAMES / 2:
		print("COUNTS ", frames.size(), " ", _preview.decode_us.size() - replies, " ", _preview.accept_us.size() - accepted)
		return false
	var refreshes := 0
	for sample in frames:
		if not is_finite(sample.Total) or sample.Total <= 0:
			return false
		row.total_ms.append(sample.Total)
		if sample.has("Queries"):
			refreshes += 1
			row.queries_ms.append(sample.Queries)
			row.refresh_ms.append(sample.Total)
	for i in range(replies, _preview.reply_bytes.size()):
		if _preview.reply_bytes[i] != positions * MeasuredPreview.Solver.NATIVE_BYTES:
			return false
	row.reply_bytes_per_body = _preview.reply_bytes.back() / count
	row.decode_us.append_array(_preview.decode_us.slice(replies))
	row.accept_us.append_array(_preview.accept_us.slice(accepted))
	return refreshes == FRAMES / 2 and _preview.dropped == 0 and _preview.rejected == rejected
