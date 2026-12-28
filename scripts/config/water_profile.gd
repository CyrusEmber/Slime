@tool
extends "res://scripts/slime_forms/form_preset.gd"


@export_group("身体", "body__")
@export var body__collision_layer: int
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var body__radius_m: float
@export var body__simulation_precision: float
@export var body__linear_stiffness: float
@export var body__pressure: float
@export var body__damping: float
@export var body__drag: float
@export var body__water_drag: float
@export var body__buoyancy_gain: float
@export var body__landing_restitution: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var body__landing_absorb_s: float

@export_group("移动", "control__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var control__target_speed_mps: float
@export var control__accel_mps2: float
@export var control__brake_mps2: float
@export var control__turn_accel_mps2: float
@export var control__squeeze_enabled: bool
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var control__squeeze_speed_mps: float
@export var control__squeeze_ground_accel_mps2: float
@export var control__squeeze_blend_rate: float
@export var control__dive_accel_mps2: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var control__jump_charge_s: float
@export var control__jump_charge_exponent: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var control__ground_margin_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var control__jump_support_margin_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var control__jump_max_rising_speed_mps: float

@export_group("镜头", "camera__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var camera__distance_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__pitch_deg: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:°") var camera__fov_deg: float
@export var camera__follow_rate: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:s") var camera__transition_s: float

@export_group("Material", "material__")
@export var material__shader: String
@export var material__color: Color
@export var material__roughness: float
