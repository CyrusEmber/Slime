extends "res://tools/profile_spawn.gd"

## Diagnostics only. Interpose on the existing ordered call without advancing it twice.
const Queries := preload("res://scripts/activity/physics_batch.gd")
const BLOCK := 8


class LastCallback extends Node:
	var stamp := 0

	func _physics_process(_delta: float) -> void:
		stamp = Time.get_ticks_usec()


class Probe extends RefCounted:
	var backend: RefCounted
	var elapsed := 0
	var active := 0
	var calls := 0

	func pickup_step(items: Array, indices: PackedInt32Array, view: RefCounted, delta: float, special: Callable) -> void:
		var start := Time.get_ticks_usec()
		backend.pickup_step(items, indices, view, delta, special)
		elapsed += Time.get_ticks_usec() - start
		active += indices.size()
		calls += 1

	func ordered_pickup(space, ranks, items, indices, distances, center, limit, mask, exclude) -> Vector2i:
		return backend.ordered_pickup(space, ranks, items, indices, distances, center, limit, mask, exclude)

	func ordered_food(owner, index, center, radius, local, output) -> Vector3i:
		return backend.ordered_food(owner, index, center, radius, local, output)


var _last := LastCallback.new()
var _probe := Probe.new()
var _rows := []
var _hulls: RefCounted
var _paired := false
var _reverse := false


func _begin() -> void:
	_finish()
	_last.stamp = 0
	_probe.elapsed = 0
	_probe.active = 0
	_probe.calls = 0
	var block := (_rows.size() / BLOCK) % 4
	var native := _paired and ((block in [1, 2]) != _reverse)
	Queries.hulls = _hulls if native else null
	_start = Time.get_ticks_usec()


func _finish() -> void:
	if _start:
		var now := Time.get_ticks_usec()
		_rows.append([int(Queries.hulls != null), _probe.active, _probe.elapsed, now - _last.stamp,
				now - _start, _probe.calls])
		_steps.append((now - _start) * 0.001)
		_start = 0


func measure(tree: SceneTree, body: Node3D) -> bool:
	_last.process_physics_priority = 2147483647
	tree.root.add_child(_last)
	_paired = "--paired" in OS.get_cmdline_user_args()
	_reverse = "--reverse" in OS.get_cmdline_user_args()
	_hulls = Queries.hulls
	if not Queries.pickups or (_paired and not _hulls):
		_last.free()
		return false
	_probe.backend = Queries.pickups
	Queries.pickups = _probe
	var ok := await super.measure(tree, body)
	Queries.pickups = _probe.backend
	Queries.hulls = _hulls
	_last.queue_free()
	if not ok or _rows.size() < BLOCK * 4 or Engine.physics_ticks_per_second != 60:
		return false
	for row in _rows:
		if row[5] != 1 or row[1] <= 0 or row[3] < 0 or row[3] > row[4] or row[2] > row[4] - row[3]:
			return false
	print("BATCH ", JSON.stringify({"block": BLOCK, "paired": _paired, "target": "hulls",
			"reverse": _reverse, "rows": _rows}))
	print("PASS_SPAWN_BATCHES=true")
	return true
