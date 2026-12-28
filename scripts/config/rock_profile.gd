@tool
extends "res://scripts/slime_forms/form_preset.gd"


@export_group("身体", "body__")
@export var body__collision_layer: int
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var body__radius_m: float
@export var body__friction: float
@export var body__bounce: float
@export var body__linear_damp: float
@export var body__angular_damp: float
@export var body__water_drag: float

@export_group("移动", "control__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var control__speed_mps: float
@export var control__acceleration_mps2: float
@export var control__braking_mps2: float
@export var control__steering_mps2: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var control__jump_speed_mps: float
@export var control__underwater_speed_ratio: float
@export var control__underwater_acceleration_mps2: float

@export_group("镜头", "camera__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var camera__distance_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__pitch_deg: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__fov_deg: float
@export var camera__follow_rate: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var camera__transition_s: float

@export_group("Visual · Solid", "visual__solid__")
@export var visual__solid__model: String

@export_group("Visual · Solid · Material", "visual__solid__material__")
@export var visual__solid__material__tint: Color
@export var visual__solid__material__roughness: float
