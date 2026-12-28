@tool
extends "res://scripts/config/definition.gd"
const WaterEvolutionConfig := preload("res://scripts/config/water_evolution_config.gd")
@export_group("身体与复活")
@export var player_body_volume_scale: float
@export var soft_stiffness_change_per_volume: float
@export var player_start_volume: float
@export var player_revive_volume: float
@export_group("成长与分裂")
@export var initial_limit: float
@export var mature_limit: float
@export var home_limit: float
@export var child_volume: float
@export var parent_reserve: float
@export_group("水形态演化")
@export var water_evolution: WaterEvolutionConfig
