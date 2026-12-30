extends "res://tests/batch_case.gd"

## -- --profile with Forward+ also measures the live individual and batch paths.
const Schedule := preload("res://scripts/activity/schedule.gd")
const Crops := preload("res://scripts/slime_forms/survival_crops.gd")
const Plot := Crops.Plot
const Garden := preload("res://scripts/slime_forms/garden_view.gd")
const STEPS := 120
var _passed := true
var _garden := Garden.new()
var _crops := Crops.new()


class Trace extends Node3D:
	var calls: Array = []
	var hook: Callable

	func patch(_plant: Dictionary, at: Vector3, _title: String, _wild: bool) -> Node3D:
		var visual := Node3D.new()
		add_child(visual)
		visual.position = at
		visual.set_meta("order", int(at.x))
		var heads := Node3D.new()
		heads.name = "Heads"
		visual.add_child(heads)
		var label := Label3D.new()
		label.name = "Harvest"
		visual.add_child(label)
		return visual

	func growth(visual: Node3D, fraction: float, cluster: bool) -> void:
		calls.append([visual.get_meta("order"), fraction, cluster])
		if hook.is_valid():
			hook.call()


class QueryCounter extends RefCounted:
	var visits := 0

	func waking_points(points: PackedVector3Array, frame: Transform3D, center: Vector3,
			_eye: Vector3, _camera: Camera3D, far_sq: float, _margin: float) -> PackedInt32Array:
		visits += points.size()
		var result := PackedInt32Array()
		for i in points.size():
			if center.distance_squared_to(frame * points[i]) <= far_sq:
				result.append(i)
		return result


class Bag extends Node3D:
	var loose: Array = []
	var sample := {"camera_id": 1, "visibility_known": true, "tick": 0, "center": Vector3.ZERO, "eye": Vector3.ZERO}

	func observe_environment() -> Dictionary:
		return sample


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool) -> void:
	if not ok:
		push_error(name)
		_passed = false


func _populate(size: int, active: int) -> void:
	for plot in _crops.plots:
		if is_instance_valid(plot.visual):
			plot.visual.free()
	_crops = Crops.new()
	_crops._bag = _garden.get_node("Bag")
	_crops._sample = _crops._bag.sample
	_crops._view = _garden
	_crops.resident = true
	for i in size:
		var plot := Plot.new()
		plot.order = i
		plot.identity = str(i)
		plot.phase = Schedule.phase(17 * i)
		plot.clock = _crops._clock
		plot.wait = 100.0
		plot.duration = 100.0
		plot.visual = Node3D.new()
		_garden.add_child(plot.visual)
		plot.visual.position.x = 12.0 if i < active else 120.0
		plot.visual.set_meta("order", i)
		var crop := Garden.Harvest.new()
		crop.name = "Heads"
		plot.visual.add_child(crop)
		plot.visibility = VisibleOnScreenNotifier3D.new()
		plot.visual.add_child(plot.visibility)
		_crops.plots.append(plot)
		_crops._growing[plot.order] = plot


func _dormant() -> void:
	var remote := Crops.Remote.new()
	var counter := QueryCounter.new()
	remote.native = counter
	for count in [128, 4096]:
		var sites := {0: {"at": Vector3.LEFT * 64.0}}
		for i in count:
			sites[i + 1] = {"at": Vector3.BACK * (256 + i * 8)}
		remote.invalidate()
		remote.prepare(sites)
		for step in 2:
			counter.visits = 0
			var center := Vector3.LEFT * step
			var result := remote.waking(Transform3D.IDENTITY, center, Vector3.INF, null)
			_check("near boundary retained", result == PackedInt32Array([0]))
			print("DORMANT count=", count, " visits=", counter.visits)
			_check("bounded exact visits", counter.visits <= 32)


func _recovery(trace: Trace, bag: Bag) -> void:
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native view queries available", _crops._views._native != null)
	_populate(4, 4)
	_crops._view = trace
	for plot in _crops.plots:
		_check("release for swap", _crops.unload_growth(plot))
	_check("swap out", _crops.resume_growth("1", _crops.plots[1].generation, false))
	_check("departure order after migration", _crops._remote_plots().map(func(p): return p.order) == [0, 2, 3])
	_check("second departure", _crops.unload_growth(_crops.plots[1]))
	_check("second departure last", _crops._remote_plots().map(func(p): return p.order) == [0, 2, 3, 1])
	for mode in 3:
		_populate(4, 4)
		_crops._view = trace
		_crops.resident = mode == 0
		_crops.batch_growth = mode > 0
		if mode == 2:
			_crops._views._native = null
		trace.calls.clear()
		bag.sample.tick = 60
		for plot in _crops.plots:
			plot.at = Vector3(plot.order, 0, 0)
			_check("release", _crops.unload_growth(plot))
		_check("dormant query", _crops.dormant_count() == 4)
		_crops.step(1.0 / 60.0)
		_check("one growth per return mode %d" % mode,
				trace.calls.map(func(call): return call[0]) == [0, 1, 2, 3])
		for call in trace.calls:
			_check("current fraction on return", is_equal_approx(call[1], 1.0 / 6000.0))
		var far := _crops.plots[0]
		far.visual.position.x = 120.0
		for tick in [61, 62]:
			bag.sample.tick = tick
			if RenderingServer.get_rendering_device():
				_crops.step(1.0 / 60.0)
			else:
				_crops._collect_growth()
			_check("new notifier before draw mode %d tick %d" % [mode, tick],
					far.view_level == Schedule.Level.FAR and far.hidden_since < 0)
		if RenderingServer.get_rendering_device():
			await RenderingServer.frame_post_draw
			await process_frame
			bag.sample.tick = 63
			_crops.step(1.0 / 60.0)
			_check("offscreen after draw mode %d" % mode,
					far.view_level == Schedule.Level.BACKGROUND and far.hidden_since == 63)


func _run() -> void:
	root.add_child(_garden)
	for node in [_garden._pool, _garden._nest, _garden._bed, _garden._sac]:
		_garden.add_child(node)
	var bag := Bag.new()
	bag.name = "Bag"
	_garden.add_child(bag)
	_dormant()
	var trace := Trace.new()
	_garden.add_child(trace)
	await _recovery(trace, bag)
	_populate(6, 6)
	trace.calls.clear()
	_crops._view = trace
	_reset(60)
	var removed := _crops.plots[2]
	var replacement := Plot.new()
	replacement.order = removed.order
	replacement.generation = removed.generation + 1
	var once := func():
		trace.hook = Callable()
		_check("remove while handling", _crops.unload_growth(removed))
		_crops._growing[removed.order] = replacement
	trace.hook = once
	_crops._collect_growth()
	_crops._apply_growth(_crops._views)
	_crops._apply_growth(_crops._views)
	var order := trace.calls.map(func(record): return record[0])
	_check("replacement cannot inherit work", order == [0, 1, 3, 4, 5])
	_check("not delivered", removed.last_growth == -1 and replacement.last_growth == -1)
	_populate(40, 24)
	_crops._view = trace
	var reference: Array = []
	var rendered := RenderingServer.get_rendering_device() != null
	for mode in [0, 1, 2]:
		_reset(1)
		_crops.batch_growth = mode > 0
		if mode == 2:
			_crops._views._native = null
		var seen := []
		for tick in range(1, STEPS + 1):
			trace.calls.clear()
			bag.sample.tick = tick
			bag.sample.visibility_known = tick < 20 or tick > 21
			bag.sample.eye = Vector3(120, 0, 0) if tick >= 46 and tick < 90 else Vector3.ZERO
			_crops.plots[1].visual.visible = tick < 7 or tick > 30
			_crops.step(1.0 / 60.0)
			seen.append(trace.calls.duplicate())
		if mode == 0:
			reference = seen
		else:
			for i in STEPS:
				if seen[i] != reference[i]:
					print("MISMATCH mode=", mode, " tick=", i + 1, " expected=", reference[i].size(),
							" actual=", seen[i].size())
					break
			_check("same order, progress and timestamps", seen == reference)
	_check("cut promotes immediately", not rendered or reference[19].size() >= 16)
	_check("no repeated promotion", not rendered or reference[20].size() < 16)
	bag.sample.visibility_known = true
	_check("same-tick wake", not rendered or reference[45].size() >= 16)
	if "--profile" in OS.get_cmdline_user_args():
		_check("profile needs Forward+", rendered)
		if rendered:
			_bench()
	print("PASS_growth_dispatch=", _passed)
	_case_done(0 if _passed else 1)


func _reset(tick: int) -> void:
	_crops._clock.now = 0.0
	_crops._sample.tick = tick
	_crops._views.dirty = true
	for plot in _crops.plots:
		plot.view_level = Schedule.Level.DORMANT
		plot.hidden_since = -1
		plot.last_growth = -1


func _bench() -> void:
	for size in [1, 4, 16, 64, 256]:
		for active in [size, maxi(size / 4, 1), 0]:
			if size == 1 and active == 1 and _crops.plots.size() == 1:
				continue
			_populate(size, active)
			var series := [[], [], [], []]
			var peaks := [[], [], [], []]
			for repeat_index in 7:
				for j in 4:
					var mode := 3 - j if repeat_index % 2 else j
					_reset(1)
					_crops.batch_growth = mode == 3
					var per_step := PackedInt64Array()
					var total := 0
					for tick in range(1, STEPS + 1):
						_crops._sample.tick = tick
						var start := Time.get_ticks_usec()
						if mode < 2:
							_crops._clock.now += 1.0 / 60.0
							_crops._sync_seats()
							if mode == 1:
								_crops._collect_growth()
							for plot: Plot in _crops._growing.values():
								if plot.visual.is_visible_in_tree():
									_garden.growth(plot.visual, 1.0 - plot.wait / plot.duration, plot.cluster)
						else:
							_crops.step(1.0 / 60.0)
						var spent := Time.get_ticks_usec() - start
						per_step.append(spent)
						total += spent
					if repeat_index:
						per_step.sort()
						series[mode].append(total / float(STEPS))
						peaks[mode].append(per_step[113])
			var times := []
			var p95 := []
			for i in 4:
				series[i].sort()
				peaks[i].sort()
				times.append(snappedf((series[i][2] + series[i][3]) / 2.0, 0.001))
				p95.append((peaks[i][2] + peaks[i][3]) * 0.5)
			print("DISPATCH n=", size, " active=", active, " us=", times, " p95=", p95,
					" payload=", _crops._views.payload_bytes(), " breakdown=", _breakdown())


## Time phases independently of the whole-loop measurements. Per-item time
## comes from the authoritative crop clock. Only the first tick is a wake.
func _breakdown() -> Array:
	var fractions := PackedFloat64Array()
	fractions.resize(_crops.plots.size())
	_reset(1)
	var batch := _crops._views
	var prep := 0
	var execute := 0
	var commit := 0
	var delivered := 0
	var peak := 0
	var longest := 0.0
	for tick in range(1, STEPS + 1):
		_crops._sample.tick = tick
		_crops._clock.now += 1.0 / 60.0
		var start := Time.get_ticks_usec()
		_crops._collect_growth()
		var ready := Time.get_ticks_usec()
		for i in batch.count:
			var plot: Plot = batch.members[batch.slots[i]]
			fractions[i] = 1.0 - plot.wait / plot.duration
		var computed := Time.get_ticks_usec()
		for i in batch.count:
			var plot: Plot = batch.members[batch.slots[i]]
			if plot.generation == batch.generations[i] and _crops._growing.get(plot.order) == plot:
				plot.last_growth = tick
				_garden.growth(plot.visual, fractions[i], plot.cluster)
		commit += Time.get_ticks_usec() - computed
		execute += computed - ready
		prep += ready - start
		delivered += batch.count
		peak = maxi(peak, batch.count)
		for i in batch.count:
			longest = maxf(longest, batch.elapsed[i])
	return [prep, execute, commit, delivered, peak, longest]
