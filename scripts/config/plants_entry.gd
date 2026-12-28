@tool
extends "res://scripts/config/definition.gd"

@export var id: String
@export var model_id: String
@export var harvest_id: String
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var growth_seconds: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var regrow_seconds: float
