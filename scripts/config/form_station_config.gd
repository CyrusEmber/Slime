@tool
extends "res://scripts/config/definition.gd"
@export var offset: Vector3
@export_range(0, 20, 0.01, "suffix:m") var reach_m: float
@export_range(0, 60, 0.1, "suffix:s") var rebuild: float
@export var recipes: Dictionary
