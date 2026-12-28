@tool
extends "res://scripts/world/animal_def.gd"

@export_group("高级设置 · 四足关节")
@export var toe: float
@export var ankle: float
@export var front_bend: float
@export var rear_bend: float
@export_range(0, 1, 0.01) var lift := 0.17

@export_group("吃草动画")
@export_range(0, 180, 0.01, "radians_as_degrees") var neck_angle := 1.94
@export_range(0, 180, 0.01, "radians_as_degrees") var head_angle := 0.98
@export_range(0.1, 10, 0.1) var lower_speed := 1.9

@export_group("受惊动画")
@export_range(0.1, 20, 0.1) var raise_speed := 6.0
@export_range(0, 180, 0.01, "radians_as_degrees") var tail_angle := 0.78



func resolve_recipe(variant: StringName = &"") -> Dictionary:
	var result := super.resolve_recipe(variant)
	if result.is_empty():
		return {}
	result.merge({
		"model_id": "fawn",
		"quadruped": {"toe": toe, "ankle": ankle, "front_bend": front_bend,
				"rear_bend": rear_bend, "lift": lift},
		"animation": self,
	})
	return result
