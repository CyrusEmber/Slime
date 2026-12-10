extends Node3D

## F6 on the old playground opens the same generated island as F5.
const ISLAND := preload("res://scenes/islet.tscn")


func _ready() -> void:
	_open_island.call_deferred()


func _open_island() -> void:
	for legacy_node in get_children():
		remove_child(legacy_node)
		legacy_node.queue_free()
	add_child(ISLAND.instantiate())
	if DisplayServer.get_name() != "headless":
		get_window().title = "Slime Playground"
