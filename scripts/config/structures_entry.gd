@tool
extends "res://scripts/config/definition.gd"

@export var id: String
@export var behavior: String
@export var costs: Dictionary
@export var prerequisites: Array[String]
@export var model_id: String
@export var capacity: float
@export var plant_id: String
@export var harvest_id: String
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var regrow_seconds: float


func _omit(key: String, value: Variant) -> bool:
	return key in ["capacity", "plant_id", "harvest_id", "regrow_seconds"] and (value == "" if value is String else value == 0.0)
