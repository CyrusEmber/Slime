@tool
extends "res://scripts/world/species_def.gd"


const Model := preload("res://scripts/environment/meadow_model.gd")

const Gait := preload("res://scripts/config/gait.gd")

const Hunt := preload("res://scripts/config/hunt.gd")

@export_group("模型与体型")
## 使用兼容草地动物身体部件与关节的模型。
@export var model: Model
@export_range(0.01, 10, 0.01, "or_greater", "suffix:m") var height_m: float
@export_range(0.01, 10, 0.01, "or_greater", "suffix:m") var radius_m: float
@export_range(0, 0.5, 0.01) var scale_jitter: float

@export_group("行走动画")
@export_range(0.01, 20, 0.01, "suffix:m/s") var speed: float
@export_range(0.01, 10, 0.01, "suffix:m") var stride: float
## Keep both turns when a pose interval includes a reversal.
@export var accumulate_turns := false

@export_group("动作参数")
@export var rest := "graze"
@export var reaction := "flee"
@export var gait_settings: Gait
@export var seed := 613
@export var variant_count := 3
@export_group("行为")
@export var has_habitat := true
@export var habitat: Vector2
@export var predator: String
@export var alert_m: float
@export var safe_m: float
@export var hunt_settings: Hunt
@export var forest_actions: Array

var gait: Dictionary:
	get:
		return gait_settings.to_row() if gait_settings else {}

var hunt: Dictionary:
	get:
		return hunt_settings.to_row() if hunt_settings else {}


func resolve_recipe(variant: StringName = &"") -> Dictionary:
	var result := {
		"model": model, "shape": {"height": height_m, "scale_jitter": scale_jitter},
		"radius": radius_m, "speed": speed, "stride": stride,
		"seed": seed, "variant_count": variant_count, "rest": rest, "reaction": reaction,
		"alert_m": alert_m, "safe_m": safe_m,
	}
	if accumulate_turns:
		result.accumulate_turns = true
	if not gait.is_empty():
		result["quadruped" if id == &"red_fox" else "gait"] = gait.duplicate(true)
	if has_habitat:
		result.habitat = [habitat.x, habitat.y]
	if not predator.is_empty():
		result.predator = predator
	if not hunt.is_empty():
		result.hunt = hunt.duplicate(true)
	if not variant.is_empty() and variant != id:
		var index := variant_ids().find(String(variant))
		if index < 0:
			return {}
		var entry := variants[index]
		if entry.height_m != 0.0:
			result.shape.height = entry.height_m
		if entry.radius_m != 0.0:
			result.radius = entry.radius_m
	return result
