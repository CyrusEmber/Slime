extends Resource

@export_group("油果反应")
@export var item_id := "oil_fruit"
@export var habitat_id := "oil_fruit"
@export var presentation_s := 3.0
@export var visit_cooldown_s := 30.0
@export var intervention_s := 3.0

@export_group("Oil film")
@export_range(0.01, 1.0) var carried_film := 0.42
@export_range(0.01, 1.0) var meal_film := 1.0
@export_range(0.01, 1.0) var film_opacity := 0.40
@export_range(0.1, 120, 0.1, "suffix:s") var recover_s := 5.0
@export_range(0.1, 120, 0.1, "suffix:s") var residue_s := 6.0
@export_range(0.1, 300, 0.1, "suffix:s") var digestion_s := 18.0
@export_range(0.1, 60, 0.1, "suffix:s") var film_onset_s := 3.0

@export_group("Heat per second")
@export_range(0, 100, 0.1) var campfire_heat := 15.0
@export_range(0, 100, 0.1) var spark_heat := 8.0
@export_range(0, 100, 0.1) var kiln_heat := 4.0
@export_range(0, 100, 0.1) var slime_heat := 5.0
@export_range(0.1, 100, 0.1) var cooling := 2.0
@export_range(0.01, 100, 0.01) var ignition_threshold := 1.0
@export_range(0.01, 100, 0.01) var injury_threshold := 2.0
@export_range(0, 1, 0.001) var contact_loss := 0.01

@export_group("Burn")
@export_range(0.1, 60, 0.1, "suffix:s") var burn_s := 4.0
@export_range(0.1, 60, 0.1, "suffix:s") var damage_tick_s := 1.0
@export_range(0.001, 0.08, 0.001) var loss_per_tick := 0.02
@export_range(0, 1) var flame_strength := 0.85

func apply_to(oil: Dictionary) -> void:
	for property in get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_EDITOR:
			oil[property.name] = get(property.name)
