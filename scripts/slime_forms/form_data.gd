class_name SlimeFormData
extends Resource

const Item := preload("res://scripts/slime_forms/item_data.gd")

@export var id: String
@export var display_name: String
@export_multiline var description: String
@export var icon: Texture2D

@export_group("Body")
@export_enum("soft", "rigid") var body_type: String
@export_file("*.json") var preset_path: String
@export var base_mass_kg := 1.0
@export var base_relative_density := 1.0

@export_group("Inventory")
@export var inventory_color: Color
@export_range(1, 8) var inventory_slots := 8
@export var growth_item: Item
@export var internal_environment: String


func to_row() -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(preset_path)) != OK or not json.data is Dictionary:
		push_error("Invalid slime form preset: " + preset_path)
		return {}
	var row: Dictionary = json.data
	row.id = id
	row.body_type = body_type
	row.display_name = display_name
	row.description = description
	row.icon = icon
	row.inventory_color = inventory_color
	row.inventory_slots = inventory_slots
	row.internal_environment = internal_environment
	if row.get("body") is Dictionary:
		row.body.mass_kg = base_mass_kg
		row.body.relative_density = base_relative_density
	if growth_item != null:
		row.food_kind = growth_item.id
	return row
