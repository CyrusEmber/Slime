extends RefCounted

## One queue per simulation clock. Equal deadlines use stable owner order.
## Indexed removal means rescheduling never leaves stale events to drain.
var now := 0.0
var delivered := 0
var _heap := PackedInt64Array()
var _index: Dictionary[int, int] = {}
var _times: Dictionary[int, float] = {}


func schedule(key: int, at: float) -> void:
	cancel(key)
	_times[key] = at
	_index[key] = _heap.size()
	_heap.append(key)
	_up(_heap.size() - 1)


func cancel(key: int) -> void:
	if not _index.has(key):
		return
	var i := _index[key]
	var last := _heap[_heap.size() - 1]
	_index.erase(key)
	_times.erase(key)
	_heap.resize(_heap.size() - 1)
	if i == _heap.size():
		return
	_heap[i] = last
	_index[last] = i
	if i > 0 and _less(i, (i - 1) >> 1):
		_up(i)
		return
	while i * 2 + 1 < _heap.size():
		var child := i * 2 + 1
		if child + 1 < _heap.size() and _less(child + 1, child):
			child += 1
		if not _less(child, i):
			break
		_swap(i, child)
		i = child


func pop_due() -> int:
	if _heap.is_empty() or _times[_heap[0]] > now + 1e-9:
		return -1
	var key := _heap[0]
	cancel(key)
	delivered += 1
	return key


func size() -> int:
	return _heap.size()


func _less(a: int, b: int) -> bool:
	var x := _heap[a]
	var y := _heap[b]
	return x < y if _times[x] == _times[y] else _times[x] < _times[y]


func _up(i: int) -> void:
	while i > 0:
		var parent := (i - 1) >> 1
		if not _less(i, parent):
			break
		_swap(i, parent)
		i = parent


func _swap(a: int, b: int) -> void:
	var x := _heap[a]
	_heap[a] = _heap[b]
	_heap[b] = x
	_index[x] = b
	_index[_heap[a]] = a
