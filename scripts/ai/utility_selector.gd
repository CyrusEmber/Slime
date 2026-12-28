extends RefCounted

## Scores read the same actor state. Only the winner may change it.
var selected: Action
var current: StringName:
	set(value):
		if current != value:
			current = value
			selected = _actions.get(value) if value != &"" else null
var reuse_once := false
var _actions: Dictionary[StringName, Action] = {}


class Action:
	var condition: Callable
	var score: Callable
	var act: Callable
	var target: RefCounted


func register(name: StringName, score: Callable, act: Callable, condition := Callable(),
		target: RefCounted = null) -> void:
	var action := Action.new()
	action.score = score
	action.condition = condition
	action.act = act
	action.target = target
	_actions[name] = action
	if current == name and name != &"":
		selected = action


## Preview the next action without changing the last action or advancing the actor.
func evaluate() -> StringName:
	var best := 0.0
	var winner: StringName = &""
	for name in _actions:
		var action := _actions[name]
		var condition: Callable = action.condition
		if not condition.is_null() and not condition.call():
			continue
		var value: float = action.score.call()
		if is_finite(value) and value > best:
			best = value
			winner = name
	return winner


func choose() -> Action:
	if not reuse_once or current == &"":
		current = evaluate()
	reuse_once = false
	return selected


func step(delta: float) -> void:
	var action := choose()
	if action:
		action.act.call(delta)


## Only repeat when the owner has checked that the routine still applies.
func execute(delta: float) -> void:
	if selected:
		selected.act.call(delta)
