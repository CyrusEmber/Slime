extends Node

const BINDINGS := preload("res://data/PlayerBindings.tres")


func _enter_tree() -> void:
	BINDINGS.apply()
