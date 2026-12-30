extends RefCounted

## Main-thread, owner-local coordinates. A handle combines a reusable ID with
## a generation unique across worlds. Dense row numbers never escape a query.
const DenseCell := preload("res://scripts/activity/dense_cell.gd")
const DENSE_MIN := 96
const STABLE_QUERIES := 12

static var _generation := 0
var use_bvh := true
var _dense: Dictionary[Vector2i, DenseCell] = {}
var positions := PackedVector3Array()
var radii := PackedFloat32Array()
var levels := PackedByteArray()
var due_ticks := PackedInt64Array()
var handles := PackedInt64Array()
var members: Array[Node3D] = []
var revision := 0
var migrations := 0
var swaps := 0
var _entities: SlimeECS
var _size: float
var _slots: Dictionary[int, int] = {}
var _cells: Dictionary[Vector2i, Dictionary] = {}
var _free: Array[int] = []


func _init(cell_size: float, entities: SlimeECS = null) -> void:
	_size = cell_size
	_entities = entities


func cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / _size), floori(at.z / _size))


func insert(node: Node3D, at: Vector3, radius: float, entity := 0) -> int:
	var handle := entity
	if _entities:
		if not _entities.alive(handle) or _slots.has(handle):
			return 0
	else:
		if entity:
			return 0
		var id: int = _free.pop_back() if not _free.is_empty() else handles.size()
		_generation += 1
		handle = (_generation << 32) | id
	_slots[handle] = handles.size()
	handles.append(handle)
	members.append(node)
	positions.append(at)
	radii.append(radius)
	levels.append(4)
	due_ticks.append(-1)
	var key := cell(at)
	_cells.get_or_add(key, {})[handle] = true
	if not _dense.is_empty():
		_dense.erase(key)
	revision += 1
	return handle


func slot(handle: int) -> int:
	return _slots.get(handle, -1)


func relocate(handle: int, at: Vector3) -> void:
	var row := slot(handle)
	if row < 0 or positions[row] == at:
		return
	var old := cell(positions[row])
	var next := cell(at)
	if not _dense.is_empty():
		_dense.erase(next)
	if old != next:
		_unlink(old, handle)
		_cells.get_or_add(next, {})[handle] = true
		migrations += 1
	positions[row] = at
	revision += 1


func _unlink(key: Vector2i, handle: int) -> void:
	if not _dense.is_empty():
		_dense.erase(key)
	var bucket := _cells[key]
	bucket.erase(handle)
	if bucket.is_empty():
		_cells.erase(key)


func remove(handle: int) -> void:
	var row := slot(handle)
	if row < 0:
		return
	_unlink(cell(positions[row]), handle)
	_slots.erase(handle)
	if not _entities:
		_free.append(handle & 0xffffffff)
	var last := handles.size() - 1
	if row != last:
		handles[row] = handles[last]
		members[row] = members[last]
		positions[row] = positions[last]
		radii[row] = radii[last]
		levels[row] = levels[last]
		due_ticks[row] = due_ticks[last]
		_slots[handles[row]] = row
		swaps += 1
	members.pop_back()
	handles.resize(last)
	positions.resize(last)
	radii.resize(last)
	levels.resize(last)
	due_ticks.resize(last)
	revision += 1


## Broad phase only. Owners retain exact radii, priority and ownership checks.
func collect(at: Vector3, extent: Vector3, out: PackedInt64Array) -> void:
	out.clear()
	var first := cell(at - extent)
	var last := cell(at + extent)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if not _cells.has(key):
				continue
			var bucket := _cells[key]
			if use_bvh and bucket.size() >= DENSE_MIN and (x == first.x or x == last.x or z == first.y or z == last.y):
				if not _dense.has(key):
					_dense[key] = DenseCell.new()
				var tree := _dense[key]
				tree.uses += 1
				if tree.uses == STABLE_QUERIES:
					tree.build(bucket, _slots, positions)
				if tree.uses >= STABLE_QUERIES:
					var low := at - extent
					var high := at + extent
					tree.collect(Vector2(low.x, low.z), Vector2(high.x, high.z), out)
					continue
			for handle in bucket:
				out.append(handle)
