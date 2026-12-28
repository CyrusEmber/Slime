@tool
extends "res://scripts/config/definition.gd"
@export var origin: Vector3
@export_range(0, 20, 0.01, "suffix:m") var reach_m: float
@export_range(0.01, 60, 0.01, "suffix:s") var firing_seconds: float
@export var ingredient: String
@export var output: String
@export var output_offset: Vector3
@export var clay_tint: Color
@export var lip_tint: Color
@export var stone_tint: Color
@export var fire_outer: Color
@export var fire_inner: Color
