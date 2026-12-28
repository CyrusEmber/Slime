@tool
class_name SlimeItemData
extends Resource

## Shared authoring data. Per-pickup motion and recipe progress live on Pickup.
@export var id: String
@export var label: String
@export var category := "Material"
@export_multiline var description: String
@export var tags: PackedStringArray

@export_group("Physical properties")
@export var mass_kg := 0.1
@export var radius_m: float
@export var buoyancy_density := 1.0
@export var nutrition := 0

@export_group("Appearance")
## Reference to the shared visual catalog.
@export var model_id := "material_blob"
## For pickup models, select a mesh in the model's meshes dictionary.
@export var mesh_key: String
## Transparent keeps the model's color.
@export var tint := Color.TRANSPARENT
## Optional replacement for the generated inventory icon.
@export var icon: Texture2D


func to_row() -> Dictionary:
	var row := {
		"id": id, "label": label, "category": category, "description": description,
		"tags": Array(tags), "mass_kg": mass_kg, "radius_m": radius_m,
		"buoyancy_density": buoyancy_density, "nutrition": nutrition,
		"model_id": model_id, "mesh_key": mesh_key, "icon": icon,
	}
	if tint.a > 0.0:
		row.tint = "#" + tint.to_html(false)
	return row
