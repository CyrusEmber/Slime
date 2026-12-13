extends "res://scripts/gen/islet.gd"

## Isolate the original shore collisions and controls from the playable PCG island.
func _init() -> void:
	name = "Islet"
	playable = true
	shore_trials = true
