@tool
extends "res://scripts/config/definition.gd"

@export var biome: String
@export var tree_source: String
@export var creature_source: String
@export var motion: String
@export var source: String
@export var cover: Array[String]


func _omit(key: String, value: Variant) -> bool:
	match key:
		"cover":
			return value.is_empty()
		"biome", "tree_source", "creature_source", "motion", "source":
			return value.is_empty()
	return false
