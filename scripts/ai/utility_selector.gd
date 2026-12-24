extends RefCounted

## Scores read the same actor state. Only the winner may change it.
var current: StringName
var _actions: Dictionary = {}


func register(name: StringName, score: Callable, act: Callable) -> void:
	_actions[name] = { "score": score, "act": act }


func step(delta: float) -> void:
	var best := 0.0
	var winner: StringName = &""
	for name in _actions:
		var value: float = _actions[name].score.call()
		if value > best:
			best = value
			winner = name
	current = winner
	if best > 0.0:
		_actions[winner].act.call(delta)
