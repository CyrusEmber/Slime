@tool
extends "res://scripts/config/definition.gd"

const Entry := preload("res://scripts/config/course_pickup.gd")

@export var spawn: Vector3

@export_group("地面", "floor__")
@export var floor__center: Vector3
@export var floor__size: Vector3

@export_group("", "")
@export var carry_slots: int
@export var forms: Array[String]

@export_group("换形", "switch__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var switch__support_clearance_m: float

@export_group("训练路线", "route__")
@export var route__spawn: Vector3

@export_group("训练路线 · 地面", "route__floor__")
@export var route__floor__center: Vector3
@export var route__floor__size: Vector3

@export_group("训练路线", "route__")
@export var route__side_x: float
@export var route__side_bottom: float
@export var route__side_top: float
@export var route__side_length: float
@export var route__side_center_z: float
@export var route__end_stops_z: Vector2

@export_group("训练路线 · 墙体", "route__wall__")
@export var route__wall__center: Vector3
@export var route__wall__size: Vector3
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m/s") var route__wall__ram_speed_mps: float
@export var route__wall__drops: Array[Vector3]

@export_group("训练路线 · Exit", "route__exit__")
@export var route__exit__center: Vector3
@export var route__exit__size: Vector3

@export_group("训练路线 · 湖泊", "route__lake__")
@export var route__lake__level: float
@export var route__lake__depth: float
@export var route__lake__entry_z: float
@export var route__lake__flat_end_z: float
@export var route__lake__ramp_end_z: float
@export var route__lake__width: float
@export var route__lake__buoyancy_gain: float
@export var route__lake__flat_water_drag: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var route__lake__bottom_objective_clearance_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var route__lake__surface_objective_depth_m: float

@export_group("训练路线 · 颜色", "route__colors__")
@export var route__colors__floor: Color
@export var route__colors__wall: Color
@export var route__colors__brittle: Color
@export var route__colors__water: Color
@export var route__colors__exit: Color

@export_group("训练路线", "route__")
@export var route__checkpoints: Array[Vector3]
@export var route__resources: Array[Entry]

@export_group("窄缝", "slot__")
@export var slot__entrance_z: float
@export var slot__length: float
@export var slot__width: float
@export var slot__wall_height: float
@export var slot__wall_thickness: float
@export var slot__lead_length: float
@export var slot__approach_width: float
