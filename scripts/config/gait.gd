@tool
extends "res://scripts/config/definition.gd"

@export var pattern: String
@export var toe: float
@export var ankle: float
@export var front_bend: float = NAN
@export var rear_bend: float
@export var lift: float = NAN
@export var pivot_rate: float = NAN
@export var front_toe: float = NAN
@export var rear_out: float = NAN
@export var front_ankle: float = NAN
@export var front_out: float = NAN


func _omit(key: String, value: Variant) -> bool:
	match key:
		"front_bend", "lift", "pivot_rate", "front_toe", "rear_out", "front_ankle", "front_out":
			return is_nan(value)
		"pattern":
			return value.is_empty()
	return false
