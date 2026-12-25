extends RefCounted

## Scores read the same actor state. Only the winner may change it.
var current: StringName
var reuse_once := false
var _actions: Dictionary = {}


func register(name: StringName, score: Callable, act: Callable, condition := Callable()) -> void:
	_actions[name] = { "condition": condition, "score": score, "act": act }


## Preview the next action without changing the last action or advancing the actor.
func evaluate() -> StringName:
	var best := 0.0
	var winner: StringName = &""
	for name in _actions:
		var action: Dictionary = _actions[name]
		var condition: Callable = action.condition
		if not condition.is_null() and not condition.call():
			continue
		var value: float = action.score.call()
		if is_finite(value) and value > best:
			best = value
			winner = name
	return winner


func step(delta: float) -> void:
	if not reuse_once or current == &"":
		current = evaluate()
	reuse_once = false
	execute(delta)


## Only repeat when the owner has checked that the routine still applies.
func execute(delta: float) -> void:
	if current != &"":
		_actions[current].act.call(delta)
