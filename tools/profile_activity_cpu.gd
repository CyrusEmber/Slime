extends SceneTree

## Focused CPU comparisons. Each pair uses the same live inputs, alternating order.
const Entry := preload("res://scenes/play_test.tscn")
const Clock := preload("res://scripts/activity/deadlines.gd")
const EnvironmentSample := preload("res://scripts/activity/environment.gd")
var _ok := true
var _bag: Node3D
var _positions := []
var _out := PackedInt64Array()
var _center := Vector3.ZERO
var _clock := Clock.new()
var _times := PackedFloat64Array()
var _observations := EnvironmentSample.new()
var _mobile := []
var _seated := []
var _query: RefCounted
var _plots: RefCounted
var _old_seats: Array[RigidBody3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	for i in 30:
		await physics_frame
	_bag = island.course.resources
	var index: RefCounted = _bag._pickup_index
	for i in index.handles.size():
		_positions.append({"at": index.positions[i], "handle": index.handles[i]})
	_center = _bag.to_local(island.course.player_state.body.body_center())
	_mobile = _bag.loose
	_plots = island.course.colony.garden.crops
	_seated = _plots._seated
	_plots._sync_seats()
	var plots: int = island.course.colony.garden.crops.plots.size()
	print("WORLD items=", _positions.size(), " loose=", _mobile.size(), " seats=", _seated.size(),
			" plots=", plots, " center=", _center)
	_pair("pickup_candidates", _scan, _grid, 200)
	_pair("unrelated_edit", _sync_full, _sync_changed, 100)
	_plots._sync_seats()
	_pair("environment", _observe.bind(false), _observe.bind(true), 500)
	# No timers are due. Include both a single timer and a denser region.
	for count in [1, maxi(2, plots), 1024]:
		for i in range(_times.size(), count):
			_times.append(1000.0 + i)
			_clock.schedule(i, _times[i])
		_pair("deadlines_%d" % count, _poll, _peek, 300)
	if ClassDB.class_exists(&"SlimeActivityQuery"):
		_query = ClassDB.instantiate(&"SlimeActivityQuery")
		if _query.has_method(&"mobile_indices"):
			_pair("mobile", _mobile_script, _mobile_native, 200)
			_pair("seats", _seats_script, _seats_native, 200)
	unload_current_scene()
	for i in 4:
		await process_frame
	print("PASS_ACTIVITY_CPU=", _ok)
	quit(0 if _ok else 1)


# Both routes pay for the same release and end with every seat occupied.
func _reorder() -> void:
	var item: RigidBody3D = _mobile.front()
	if not _bag.hold_loose(item, self) or not _bag.return_held(item, self):
		_ok = false
		push_error("Pickup reordering rejected")


func _sync_full() -> int:
	_reorder()
	_old_seats.clear()
	for plot in _plots.plots:
		if not plot.items.is_empty():
			_plots._check_seats(plot)
			_old_seats.append_array(plot.items)
	return _old_seats.size()


func _sync_changed() -> int:
	_reorder()
	_plots._sync_seats()
	return _seated.size()


func _pair(label: String, a: Callable, b: Callable, count: int) -> void:
	var samples := [[], []]
	var methods := [a, b]
	var expected: Variant = a.call()
	for n in 8:
		for mode in [n % 2, 1 - n % 2]:
			var method: Callable = methods[mode]
			var value: Variant
			var start := Time.get_ticks_usec()
			for i in count:
				value = method.call()
			var elapsed := Time.get_ticks_usec() - start
			if value != expected:
				_ok = false
				push_error(label + " result mismatch")
				return
			if n > 0:
				samples[mode].append(float(elapsed) / count)
	for series in samples:
		series.sort()
	print("CPU ", label, " reference_us=", samples[0][3], " candidate_us=", samples[1][3],
			" result=", expected.size() if expected is PackedInt32Array else expected)


func _scan() -> int:
	var count := 0
	for row: Dictionary in _positions:
		if _center.distance_squared_to(row.at) < 36.0:
			count += 1
	return count


func _grid() -> int:
	var index: RefCounted = _bag._pickup_index
	index.collect(_center, Vector3(6, 0, 6), _out)
	var count := 0
	var positions: PackedVector3Array = index.positions
	for handle in _out:
		if _center.distance_squared_to(positions[index.slot(handle)]) < 36.0:
			count += 1
	return count


func _observe(share: bool) -> int:
	_observations.invalidate()
	var sample := _observations.observe(_bag, _bag.player.body, _center, 0.0)
	if not share:
		_observations.invalidate()
	var second := _observations.observe(_bag, _bag.player.body, _center, 0.0)
	return int(second.region == sample.region and sample.tick == second.tick)


func _poll() -> int:
	for i in _times.size():
		if _times[i] <= _clock.now:
			return i
	return -1


func _peek() -> int:
	return _clock.pop_due()


func _mobile_script() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for i in _mobile.size():
		var item: RigidBody3D = _mobile[i]
		if not item.freeze:
			ids.append(i)
	return ids


func _mobile_native() -> PackedInt32Array:
	return _query.mobile_indices(_mobile)


func _seats_script() -> bool:
	for item: RigidBody3D in _seated:
		if not is_instance_valid(item) or not item.freeze:
			return false
	return true


func _seats_native() -> bool:
	return _query.all_frozen(_seated)
