extends Node

var water: Dictionary = {}

func _ready() -> void:
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	water = environment.get("water", {})
