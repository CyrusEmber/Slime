@tool
extends "res://scripts/config/definition.gd"

@export var id: String
@export var near: String
@export var land: Array[String]
@export var pair: Array[String]
@export var prefer_high: bool


func _omit(key: String, value: Variant) -> bool:
	match key:
		"prefer_high":
			return not value
		"near":
			return value.is_empty()
	return false
