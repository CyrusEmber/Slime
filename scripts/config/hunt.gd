@tool
extends "res://scripts/config/definition.gd"

@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var sight_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var speed_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var max_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var retry_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var fed_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var hide_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var repopulate_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var stalk_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var search_s: float
