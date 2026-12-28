extends "res://tests/batch_case.gd"

const Index := preload("res://scripts/activity/spatial_index.gd")
const Clock := preload("res://scripts/activity/deadlines.gd")
const EnvironmentSample := preload("res://scripts/activity/environment.gd")
const Plot := preload("res://scripts/slime_forms/crop_plot.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _run() -> void:
	_spatial()
	_events()
	_snapshots()
	_case_done(0 if passed else 1)


func _spatial() -> void:
	var index := Index.new(4.0)
	var a := Node3D.new()
	var b := Node3D.new()
	var first := index.insert(a, Vector3.ZERO, 1.0)
	var second := index.insert(b, Vector3.ONE, 0.5)
	index.levels[1] = 2
	index.due_ticks[1] = 83
	index.relocate(second, Vector3(-0.01, 0, -4.1))
	index.remove(first)
	var replacement := index.insert(a, Vector3.ZERO, 2.0)
	index.relocate(first, Vector3.INF)
	index.remove(first)
	_check("swap", index.slot(second) == 0 and index.members[0] == b and index.radii[0] == 0.5
			and index.levels[0] == 2 and index.due_ticks[0] == 83 and index.handles[0] == second)
	_check("reuse", index.slot(first) == -1 and index.slot(replacement) == 1 and first != replacement)
	var out := PackedInt64Array()
	index.collect(Vector3(-1, 0, -5), Vector3.ZERO, out)
	_check("negative_cell", out == PackedInt64Array([second]))
	var other := Index.new(4.0)
	other.insert(a, Vector3.ZERO, 0.5)
	_check("generation", other.slot(first) == -1 and other.slot(replacement) == -1)
	index.remove(second)
	index.remove(replacement)
	_check("empty", index._cells.is_empty() and index.handles.is_empty() and index.members.is_empty())
	var begin := Time.get_ticks_usec()
	var ids := PackedInt64Array()
	for i in 1000:
		ids.append(index.insert(a, Vector3(i, 0, 0), 0.2))
	var moved := Time.get_ticks_usec()
	for i in 1000:
		index.relocate(ids[i], Vector3(i, 0, 8))
	var read_start := Time.get_ticks_usec()
	var checksum := 0.0
	for i in index.positions.size():
		checksum += index.positions[i].x + index.radii[i]
	var removed := Time.get_ticks_usec()
	for id in ids:
		index.remove(id)
	print("INDEX 1000 insert_us=", moved - begin, " migrate_us=", read_start - moved, " read_us=", removed - read_start,
			" remove_us=", Time.get_ticks_usec() - removed, " swaps=", index.swaps)
	_check("packed_fields", is_equal_approx(checksum, 499700.0))
	_check("unloaded", index._slots.is_empty() and index._cells.is_empty())
	a.free()
	b.free()


func _events() -> void:
	var clock := Clock.new()
	for id in [8, 4, 6, 1, 2, 9]:
		clock.schedule(id, 5.0)
	clock.cancel(1)
	clock.cancel(2)
	clock.cancel(6)
	for i in 100:
		clock.schedule(9, 100.0 + i)
	var clean := true
	for tick in 120:
		clean = clean and clock.pop_due() == -1
	_check("pause", clean and clock.size() == 3)
	clock.now = 5.0
	_check("ordered", clock.pop_due() == 4 and clock.pop_due() == 8 and clock.pop_due() == -1)
	clock.cancel(9)
	var bed := Plot.new()
	bed.clock = clock
	bed.cultivated = true
	bed.duration = 20.0
	bed.wait = 20.0
	clock.now += 4.0
	bed.change_rate(2.0)
	_check("rate", bed.wait == 16.0 and clock.size() == 1)
	clock.now += 2.9
	_check("no_early_event", clock.pop_due() == -1)
	clock.now += 0.1
	_check("halfway", clock.pop_due() == bed.order and is_equal_approx(bed.wait, 10.0))
	bed.wait = 2.0
	clock.now += 1.0
	_check("reschedule", clock.pop_due() == bed.order and clock.pop_due() == -1 and bed.wait == 0.0)


func _snapshots() -> void:
	var source := EnvironmentSample.new()
	var player := Node3D.new()
	root.add_child(player)
	var view := Camera3D.new()
	root.add_child(view)
	view.make_current()
	var initial := source.observe(root, player, Vector3.ZERO, 0.5)
	var second := source.observe(root, player, Vector3.ZERO, 0.5)
	_check("reuse_snapshot", is_same(initial, second) and second.is_read_only() and source.reuses == 1)
	var moved := source.observe(root, player, Vector3.LEFT, 0.5)
	_check("region", initial.region == Vector2i.ZERO and moved.region == Vector2i(-1, 0))
	var changed := source.observe(root, player, Vector3.LEFT, 0.6)
	var phase := source.observe(root, player, Vector3.LEFT, 0.6, &"presentation")
	_check("phase", phase.version == changed.version + 1 and moved.water_level == 0.5)
	view.rotate_y(0.1)
	var rotated := source.observe(root, player, Vector3.LEFT, 0.6, &"presentation")
	_check("view", rotated.view_version != phase.view_version)
	paused = true
	_check("paused", source.observe(root, player, Vector3.LEFT, 0.6, &"presentation").paused)
	paused = false
	source.invalidate()
	var fresh := source.observe(player, player, Vector3.ZERO, 0.5)
	_check("new_owner", fresh.owner_id != initial.owner_id and fresh.version > rotated.version)
	print("SNAPSHOT captures=", source.captures, " reuses=", source.reuses)
	view.free()
	player.free()
