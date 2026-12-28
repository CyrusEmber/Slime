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

@export_group("Visual · Armor", "visual__armor__")
@export var visual__armor__seam_inset: float
@export var visual__armor__corner_cut: float
@export var visual__armor__bevel_inset: float
@export var visual__armor__bevel_depth: float
@export var visual__armor__thickness: float
@export var visual__armor__lower_inset: float
@export var visual__armor__face_irregularity: float
@export var visual__armor__crown_recess: float
@export var visual__armor__bevel_lightness: float
@export var visual__armor__edge_lightness: float
@export var visual__armor__plates: Array[Dictionary]
@export var visual__armor__openings: Array[Vector3]

@export_group("Visual · Armor · Material", "visual__armor__material__")
@export var visual__armor__material__shader: String
@export var visual__armor__material__color: Color
@export var visual__armor__material__roughness: float
@export var visual__armor__material__texture_scale: float
@export var visual__armor__material__grain_scale: float
@export var visual__armor__material__contrast: float
@export var visual__armor__material__stone_specular: float

@export_group("Visual · Core", "visual__core__")
@export var visual__core__shader: String
@export var visual__core__radius_ratio: float
@export var visual__core__color: Color
@export var visual__core__rim_color: Color
@export var visual__core__roughness: float
@export var visual__core__rim_strength: float
@export var visual__core__rim_power: float
@export var visual__core__scatter_strength: float
@export var visual__core__cloud_scale: float
@export var visual__core__cloud_strength: float
@export var visual__core__sheen_strength: float
@export var visual__core__sheen_sharpness: float

@export_group("Visual · Core · Eyes", "visual__core__eyes__")
@export var visual__core__eyes__center_x_ratio: float
@export var visual__core__eyes__center_y_ratio: float
@export var visual__core__eyes__half_width_ratio: float
@export var visual__core__eyes__half_height_ratio: float
@export var visual__core__eyes__color: Color
@export var visual__core__eyes__catchlight_color: Color
@export var visual__core__eyes__catchlight_x: float
@export var visual__core__eyes__catchlight_y: float
@export var visual__core__eyes__catchlight_ratio: float

@export_group("Visual · Blink", "visual__blink__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__blink__interval_min_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__blink__interval_max_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__blink__close_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__blink__hold_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__blink__open_s: float
@export var visual__blink__closed_height_ratio: float

@export_group("Visual · Impact", "visual__impact__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var visual__impact__threshold_mps: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var visual__impact__full_speed_mps: float
@export var visual__impact__min_compression: float
@export var visual__impact__max_compression: float
@export var visual__impact__rebound_fraction: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__impact__compress_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__impact__release_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__impact__settle_s: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var visual__impact__cooldown_s: float
