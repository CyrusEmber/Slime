@tool
extends "res://scripts/config/definition.gd"


@export_group("觅食", "foraging__")
@export var foraging__burrow: Vector3
@export var foraging__leaf_offset: Vector3
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var foraging__home_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var foraging__rabbit_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var foraging__late_start_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var foraging__bite_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var foraging__scare_m: float

@export_group("", "")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var follow_distance_m: float

@export_group("共鸣", "resonance__")
@export var resonance__pod: Vector3
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var resonance__regrow_s: float
