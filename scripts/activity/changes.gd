extends RefCounted
## Each simulation phase owns its own set. A commit takes only current marks,
## in the same stable order as the full pass. New edits wait for the next one.
var _keys: Dictionary[int, bool] = {}
var notifications := 0
var committed := 0


func mark(key: int) -> void:
	_keys[key] = true
	notifications += 1


func cancel(key: int) -> void:
	_keys.erase(key)


func pending() -> bool:
	return not _keys.is_empty()


func take() -> Array:
	var keys := _keys.keys()
	_keys.clear()
	keys.sort()
	committed += keys.size()
	return keys
