@tool
extends "res://scripts/config/definition.gd"

@export var capacity_ratio: float
@export var base_capacity_m3: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var reach_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var spit_speed_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var release_clearance_m: float
@export var carry_slots: int
@export var cargo_sway: float
@export var default_volume: float
@export var minimum_volume: float
@export var maximum_volume: float
@export var growth_per_item: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var fall_threshold_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var fall_damage_per_mps: float
