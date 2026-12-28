@tool
extends "res://scripts/config/definition.gd"

const Entry := preload("res://scripts/config/cargo_ball.gd")


@export_group("水体", "water__")
@export var water__level: float
@export var water__density: float
@export var water__buoyancy_gain: float
@export var water__drag: float
@export var water__pressure: float

@export_group("水体 · Rain", "water__rain__")
@export var water__rain__streak_speed: float

@export_group("", "")
@export var sand_facet: float
@export var palm_xz: Vector2
@export var beach_seed: int
@export var player_spawn_xz: Vector2
@export var grass_patches: Array[Vector4]
@export var flower_groups_xz: Array[Vector2]
@export var land_stones_xz: Array[Vector2]

@export_group("西岸", "west__")
@export var west__stretch: Vector2
@export var west__den_origin: Vector3
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var west__drop_height_m: float

@export_group("训练场", "playground__")
@export var playground__water_station_xz: Vector2
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var playground__log_drop_clearance_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var playground__slime_drop_height_m: float
@export var playground__test_densities: Vector3

@export_group("携带物", "slime_cargo__")
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var slime_cargo__radius_m: float
@export_range(-10000, 10000, 0.0001, "or_less", "or_greater", "hide_slider", "suffix:m") var slime_cargo__dry_drop_clearance_m: float
@export var slime_cargo__balls: Array[Entry]

@export_group("", "")
@export var driftwood_xz: Vector2

@export_group("浮木", "driftwood__")
@export var driftwood__relative_density: float
@export var driftwood__drag: float
