extends Node3D

const Island := preload("res://scripts/gen/islet.gd")


func _init() -> void:
	var island := Island.new()
	island.name = "Islet"
	island.playable = true
	add_child(island)
