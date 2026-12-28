@tool
extends "res://scripts/config/definition.gd"

const KilnConfig := preload("res://scripts/config/kiln_config.gd")
const FormStationConfig := preload("res://scripts/config/form_station_config.gd")

@export_group("出生点与黏土")
@export var spawn: Vector3
@export var clay: Array[Vector3]
@export_group("窑炉")
@export var kiln: KilnConfig
@export_group("巢穴与食盆")
@export var den_reach_m: float
@export var bowl_offset: Vector3
@export var bowl_reach_m: float
@export_group("换形台")
@export var form_station: FormStationConfig
