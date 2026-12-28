@tool
extends "res://scripts/config/definition.gd"

@export var id: String
@export var plant_id: String
@export var anchors: Array[Vector3]
@export var renewal: String
@export var harvest_id: String
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var regrow_seconds: float


func _omit(key: String, value: Variant) -> bool:
	return key in ["harvest_id", "regrow_seconds"] and (value == "" if value is String else value == 0.0)
