@tool
extends "res://scripts/config/definition.gd"

@export var id: int
@export var x: float
@export var z: float
@export var rx: float
@export var rz: float
@export var mode: String
@export var kind: String
@export var edge: float = NAN
@export var other: String
@export var chance: float = NAN
@export var weight: float = NAN
@export var full_size: bool
@export var courtyard: bool


func _omit(key: String, value: Variant) -> bool:
	match key:
		"edge", "chance", "weight":
			return is_nan(value)
		"full_size", "courtyard":
			return not value
		"other":
			return value.is_empty()
	return false
