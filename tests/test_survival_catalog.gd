extends "res://tests/batch_case.gd"

const Catalog := preload("res://scripts/slime_forms/survival_catalog.gd")
var _passed := true


func _initialize() -> void:
	var catalog := Catalog.new()
	var tables := Catalog.read_tables()
	if not catalog.build(tables):
		printerr(catalog.error)
		_case_done(1)
		return
	var berry: Dictionary = catalog.data.items.berry
	var item_table := preload("res://scripts/slime_forms/item_table.gd")
	var shared := item_table.course_items()
	_check("shared_items", shared.size() == 4 and shared.stone.mass_kg == catalog.data.items.stone.mass_kg
			and shared.water.color == catalog.data.items.water.color)
	_check("item_card", berry.category == "Fruit" and not berry.description.is_empty()
			and berry.uses == ["Berry pulp"] and berry.uses.is_read_only()
			and catalog.data.items.stone.uses == ["Berry pulp", "Flour"])
	var extra := tables.duplicate(true)
	var fruit := load("res://data/items/berry.tres").duplicate()
	fruit.id = "test_fruit"
	fruit.label = "Test fruit"
	extra.items.append(fruit.to_row())
	_check("duplicate_asset_new_id", catalog.build(extra) and catalog.data.items.test_fruit.label == "Test fruit"
			and catalog.data.items.test_fruit.pickup_mesh == berry.pickup_mesh
			and catalog.data.items.test_fruit.uses.is_empty())
	_check("restore", catalog.build(tables))
	berry = catalog.data.items.berry
	# Full Blender collections including ground and every detachable instance.
	var source_triangles := {"berry_bush": 197824, "wheat": 88676, "chia": 197916, "fungi": 62132}
	for id: String in source_triangles:
		var model: Resource = catalog.data.plants[id].plant_model
		var indices: int = model.bases[0].surface_get_array_index_len(0)
		if not model.anchors.is_empty():
			indices += model.items[0].surface_get_array_index_len(0) * model.anchors.size()
		_check("source_mesh_" + id, model.bases.size() == 4 and indices == source_triangles[id] * 3)
	_check("sunberry", berry.label == "Sunberry" and berry.mass_kg == 0.05
			and berry.radius_m == 0.145 and berry.buoyancy_density == 0.72
			and berry.color == "#ff953d" and berry.nutrition == 10)
	_check("readonly", berry.is_read_only() and berry.tags.is_read_only()
			and catalog.data.habitats.patches.anchors[0].is_read_only())
	_check("source", catalog.data.habitats.patches.regrow_seconds == 12
			and catalog.data.habitats.near.regrow_seconds == 30
			and catalog.data.harvests.berry_cluster.outputs.berry == 3
			and catalog.data.harvests.berry_cluster.primary_item_id == "berry")
	var evolution: Dictionary = catalog.data.water_evolution
	for bad in [["digestion_s", 0], ["absorb_per_s", INF], ["water_loss_per_s", NAN],
			["gel_loss_per_s", evolution.loss_per_s]]:
		var invalid := tables.duplicate(true)
		invalid.settings.water_evolution[bad[0]] = bad[1]
		_check("reject_water_" + bad[0], not catalog.build(invalid) and is_same(evolution, catalog.data.water_evolution))
	for bad in [["requires", "water"], ["item", "missing"], ["volume", -1]]:
		var invalid := tables.duplicate(true)
		invalid.settings.form_station.recipes.rock[bad[0]] = bad[1]
		_check("reject_station_" + bad[0], not catalog.build(invalid))
	var oil: Dictionary = catalog.data.oil_reaction
	_check("oil_settings", oil.is_read_only() and oil.item_id == "oil_fruit"
			and catalog.data.habitats[oil.habitat_id].renewal == "individual")
	for bad in [
		["item_id", "berry"], ["habitat_id", "missing"], ["habitat_id", "chia"],
		["digestion_s", INF], ["film_onset_s", oil.digestion_s], ["film_onset_s", 0],
		["intervention_s", oil.digestion_s - oil.film_onset_s], ["intervention_s", 2],
		["damage_tick_s", oil.burn_s + 1], ["damage_tick_s", oil.burn_s / 5.0],
		["loss_per_tick", 0.5], ["burn_s", -1], ["presentation_s", false], ["visit_cooldown_s", NAN],
	]:
		var invalid := tables.duplicate(true)
		invalid.settings.oil_reaction[bad[0]] = bad[1]
		_check("reject_oil_" + bad[0], not catalog.build(invalid) and is_same(oil, catalog.data.oil_reaction))
	for bad in [
		["items", "oil_fruit", "nutrition", 0], ["items", "oil_fruit", "model_id", "item_flour"],
		["harvests", "oil_pair", "outputs", {"oil_fruit": 1}],
		["harvests", "oil_pair", "outputs", {"oil_fruit": 3}],
		["harvests", "oil_pair", "outputs", {"berry": 2}],
		["habitats", "oil_fruit", "harvest_id", "single_fruit"],
		["plants", "oil_fruit", "regrow_seconds", 0],
		["items", "berry", "radius_m", 0], ["items", "berry", "mass_kg", "1"],
		["items", "berry", "description", ""], ["items", "stone", "category", ""],
		["items", "berry", "nutrition", -1], ["plants", "wheat", "model_id", ["a", "b"]],
		["items", "stone", "nutrition", 10], ["items", "pulp", "nutrition", false],
		["items", "berry", "model_id", "missing"], ["habitats", "near", "renewal", "missing"],
		["plants", "chia", "model_ids", ["a", "b"]], ["models", "item_seed", "asset", "res://missing.glb"],
		["models", "item_seed", "meshes", {"grain":"missing", "chia_seed":"chia_seed"}],
		["models", "item_seed", "meshes", {"grain":"grain"}],
		["models", "plant_wheat", "shape", "bush"],
		["habitats", "patches", "plant_id", "wheat"],
		["harvests", "wild_fungi", "outputs", {"mycelium": 1.5}],
		["harvests", "wild_fungi", "primary_item_id", "berry"],
		["habitats", "near", "harvest_id", "absent"], ["habitats", "near", "anchors", [[1, 2]]],
		["recipes", "mill_berries", "output", "mash"], ["recipes", "mill_grain", "priority", 40],
		["recipes", "hydrate", "process", "missing"], ["recipes", "hydrate", "required_work", 0],
		["recipes", "mill_berries", "tools", {"stone": 6}],
		["recipes", "hydrate", "inputs", {"chia_seed": 9}],
		["structures", "gel_nest", "costs", {"gel": 3, "stone": 6}],
		["structures", "gel_nest", "prerequisites", ["mycelium_bed"]],
		["structures", "mycelium_bed", "plant_id", "absent"],
		["structures", "nutrient_pool", "prerequisites", ["gel_nest"]],
	]:
		var copy := tables.duplicate(true)
		_find(copy[bad[0]], bad[1])[bad[2]] = bad[3]
		var rejected := not catalog.build(copy)
		print(catalog.error)
		_check(bad[1] + "_" + bad[2], rejected and catalog.error.contains(bad[0])
				and catalog.error.contains(bad[2]) and is_same(berry, catalog.data.items.berry))
	var missing := tables.duplicate(true)
	_find(missing.harvests, "wild_fungi").erase("primary_item_id")
	_check("ambiguous_harvest", not catalog.build(missing)
			and catalog.error.contains("harvests[wild_fungi].primary_item_id"))
	var exact := tables.duplicate(true)
	_find(exact.recipes, "mill_berries").tools.stone = 5
	_find(exact.structures, "gel_nest").costs = {"gel": 3, "stone": 5}
	_check("exact_slots", catalog.build(exact))
	tables.items.append(tables.items[0])
	_check("duplicate", not catalog.build(tables) and catalog.error.contains(".id"))
	tables.items.pop_back()
	_find(tables.items, "berry").mass_kg = 0.08
	_find(tables.models, "item_berry").color = "#ffa242"
	_check("changes", catalog.build(tables) and catalog.data.items.berry.mass_kg == 0.08
			and catalog.data.items.berry.color == "#ffa242" and berry.mass_kg == 0.05)
	_case_done(0 if _passed else 1)


func _find(rows: Array, id: String) -> Dictionary:
	for row in rows:
		if row.id == id:
			return row
	return {}


func _check(label: String, result: bool) -> void:
	print("PASS_", label, "=", result)
	_passed = _passed and result
