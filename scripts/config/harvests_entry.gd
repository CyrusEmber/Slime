@tool
extends "res://scripts/config/definition.gd"

@export var id: String
@export var collection: String
@export var outputs: Dictionary
@export var primary_item_id: String


func _omit(key: String, value: Variant) -> bool:
	return key in ["primary_item_id"] and (value == "" if value is String else value == 0.0)
