@tool
extends BTAction

@export var action: StringName
@export var score := 10.0

var act: Callable
var condition: Callable
var bonus: Callable
var species_action: StringName


func value() -> float:
	return score if bonus.is_null() else score + float(bonus.call())


func _tick(delta: float) -> Status:
	act.call(delta)
	return SUCCESS
