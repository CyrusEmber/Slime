extends RefCounted

## Immutable 2D BVH for crowded, settled cells. Leaf indices refer to the
## original bucket order, never a mutable dense row of the owning index.
const LEAF := 16
var uses := 0
var _handles := PackedInt64Array()
var _points := PackedVector2Array()
var _low := PackedVector2Array()
var _high := PackedVector2Array()
var _end := PackedInt32Array()
var _first := PackedInt32Array()
var _order := PackedInt32Array()
var _result := PackedInt32Array()


func build(bucket: Dictionary, slots: Dictionary, positions: PackedVector3Array) -> void:
	for handle in bucket:
		var point := positions[slots[handle]]
		_points.append(Vector2(point.x, point.z))
		_handles.append(handle)
	_split(range(_handles.size()))


func _split(indices: Array) -> void:
	var low := Vector2.INF
	var high := -Vector2.INF
	for index in indices:
		low = low.min(_points[index])
		high = high.max(_points[index])
	var node := _end.size()
	_low.append(low)
	_high.append(high)
	_first.append(-1)
	_end.append(0)
	var axis := (high - low).max_axis_index()
	var mid := (high[axis] + low[axis]) * 0.5
	if indices.size() <= LEAF or mid <= low[axis] or mid >= high[axis]:
		_first[node] = _order.size()
		_order.append_array(PackedInt32Array(indices))
		_end[node] = _order.size()
		return
	var left := []
	var right := []
	for index in indices:
		if _points[index][axis] < mid:
			left.append(index)
		else:
			right.append(index)
	_split(left)
	_split(right)
	# Internal nodes store the first node beyond their subtree.
	_end[node] = _end.size()


func collect(low: Vector2, high: Vector2, out: PackedInt64Array) -> void:
	_result.clear()
	var node := 0
	while node < _end.size():
		var leaf := _first[node] >= 0
		if _high[node].x < low.x or _low[node].x > high.x or _high[node].y < low.y or _low[node].y > high.y:
			node = node + 1 if leaf else _end[node]
			continue
		if leaf:
			for i in range(_first[node], _end[node]):
				var index := _order[i]
				var at := _points[index]
				if at.x >= low.x and at.x <= high.x and at.y >= low.y and at.y <= high.y:
					_result.append(index)
		node += 1
	_result.sort()
	for index in _result:
		out.append(_handles[index])


func payload_bytes() -> int:
	return 16 * _handles.size() + 24 * _end.size() + 4 * (_order.size() + _result.size())
