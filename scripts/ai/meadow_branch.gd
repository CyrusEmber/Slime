@tool
extends "res://scripts/ai/utility_branch.gd"

const Leaf := preload("res://scripts/ai/meadow_action.gd")

var _leaves: Dictionary[StringName, Leaf] = {}


func _setup() -> void:
	ai = Selector.new()
	for index in get_child_count():
		var leaf := get_child(index)
		_leaves[leaf.action] = leaf
	blackboard.get_var(&"system").bind_behaviors(self)
	for leaf: Leaf in _leaves.values():
		# The terrace fox alone has a hunt. Valley animals never claim its prey.
		if leaf.act.is_null():
			continue
		var action := leaf.action if leaf.species_action == &"" else leaf.species_action
		ai.register(action, leaf.value, _run.bind(leaf), leaf.condition, leaf)
	_leaves.clear()


func bind_action(slot: StringName, act: Callable, condition := Callable(),
		species_action: StringName = &"", bonus := Callable()) -> void:
	var leaf := _leaves[slot]
	leaf.act = act
	leaf.condition = condition
	leaf.bonus = bonus
	if species_action != &"":
		leaf.species_action = species_action
		leaf.custom_name = species_action
