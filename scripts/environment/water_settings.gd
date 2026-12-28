extends Node

var water: Dictionary = {}

func _ready() -> void:
	var environment: Dictionary = preload("res://data/environment/environment.tres").to_row()
	water = environment.get("water", {})
