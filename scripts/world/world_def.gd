@tool
extends Resource

const Region := preload("res://scripts/config/region.gd")

const WildlifeRule := preload("res://scripts/config/wildlife_rule.gd")

@export_group("Layout")
@export var seed: int
@export var terrain_seed: int
@export var regions_settings: Array[Region]
@export_group("Wildlife")
@export var wildlife_settings: Array[WildlifeRule]
@export var pairs: Dictionary
@export_group("Valley")
@export_range(0.001, 0.2, 0.001) var coast_frequency := 0.013
@export_range(0.001, 0.2, 0.001) var detail_frequency := 0.049
@export_range(0.001, 0.2, 0.001) var ridge_frequency := 0.016
@export_group("Hinterland")
@export_range(0.001, 0.2, 0.001) var relief_frequency := 0.003
@export_range(1, 8) var relief_octaves := 3
@export_range(0, 100) var relief_m := 34.0
## Metres above the local foothills. Zero keeps the original relief.
@export_range(0, 32, 1, "suffix:m") var snow_rise_m := 18.0
@export_range(0, 32, 1, "suffix:m") var volcanic_rise_m := 17.0
@export_group("Capital")
@export var center_x_jitter_m := 176
@export var center_z_range_m := Vector2i(1940, 2240)
@export var elevation_range_m := Vector2(24, 48)

var regions: Array[Dictionary]:
	get:
		var rows: Array[Dictionary] = []
		for entry in regions_settings:
			if entry:
				rows.append(entry.to_row())
		return rows

var wildlife: Array[Dictionary]:
	get:
		var rows: Array[Dictionary] = []
		for entry in wildlife_settings:
			if entry:
				rows.append(entry.to_row())
		return rows


func layout() -> Dictionary:
	return {"seed": seed, "valley": {"version": 1, "terrain_seed": terrain_seed},
			"regions": regions.duplicate(true)}
