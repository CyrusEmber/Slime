extends RefCounted

## Stage and validate an isolated copy. Only a complete catalog reaches the island.
const TABLES := ["models", "items", "harvests", "plants", "habitats", "recipes", "structures"]
const SHAPES := {
	"items": ["sphere", "blob", "clay", "fired_shell", "branch"],
	"plants": ["bush", "stalk", "flower", "cluster"],
	"structures": ["lining", "pool", "sac", "bed"],
}
const SHARED := "res://data/gameplay/carry.tres"
const ItemTable := preload("res://scripts/slime_forms/item_table.gd")
const Harvest := preload("res://scripts/environment/harvest_lod.gd")

var error := ""
var data: Dictionary = {}
var _rows: Dictionary
var _carry_slots: int


static func read_tables() -> Dictionary:
	var tables := {}
	for name in TABLES:
		if name == "items":
			tables.items = ItemTable.read_rows()
			continue
		if name == "models":
			var path := "res://data/visuals/models.json"
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(path)) != OK:
				tables[name] = "line %d %s" % [json.get_error_line(), json.get_error_message()]
			else:
				tables[name] = json.data
			continue
		var table := load("res://data/tables/%s.tres" % name)
		tables[name] = table.to_row().entries if table else []
	tables.settings = preload("res://data/gameplay/growth.tres").to_row()
	tables.settings.merge(preload("res://data/gameplay/companions.tres").to_row())
	tables.settings.merge(preload("res://data/gameplay/combat.tres").to_row())
	var den := preload("res://data/gameplay/den.tres").to_row()
	for key in ["den_reach_m", "bowl_offset", "bowl_reach_m", "form_station"]:
		tables.settings[key] = den[key]
	tables.settings.oil_reaction = {}
	preload("res://data/oil_settings.tres").apply_to(tables.settings.oil_reaction)
	return tables


func build(tables: Dictionary) -> bool:
	error = ""
	_rows = {}
	var shared: Variant = preload(SHARED).to_row()
	if not shared is Dictionary:
		return _bad("slime_resources", "-", "settings", SHARED)
	if not _count(shared.get("carry_slots")):
		return _bad("slime_resources", "-", "carry_slots", shared.get("carry_slots"))
	_carry_slots = int(shared.carry_slots)
	for name in TABLES:
		var rows: Variant = tables.get(name)
		if not rows is Array or rows.is_empty():
			return _bad(name, "-", "rows", rows)
		_rows[name] = {}
		for i in rows.size():
			var row: Variant = rows[i]
			if not row is Dictionary or not _id(row.get("id")) or _rows[name].has(row.id):
				return _bad(name, i, "id", row.get("id") if row is Dictionary else row)
			_rows[name][row.id] = row.duplicate(true)
	if not _models() or not _items() or not _plants() or not _recipes() or not _structures():
		return false
	if not tables.get("settings") is Dictionary or not tables.settings.get("oil_reaction") is Dictionary:
		return _bad("phase_three", "-", "oil_reaction", null)
	if not _oil_reaction(tables.settings.oil_reaction):
		return false
	_rows.oil_reaction = tables.settings.oil_reaction.duplicate(true)
	var evolution: Variant = tables.settings.get("water_evolution")
	if not evolution is Dictionary:
		return _bad("phase_three", "-", "water_evolution", evolution)
	for key in ["capacity", "absorb_per_s", "loss_per_s", "gel_loss_per_s", "water_loss_per_s",
			"digestion_s"]:
		if not _positive(evolution.get(key)):
			return _bad("phase_three", "water_evolution", key, evolution.get(key))
	var station: Variant = tables.settings.get("form_station")
	if not station is Dictionary or not _positive(station.get("reach_m")) or not _count(station.get("rebuild")) \
			or not station.get("recipes") is Dictionary or not station.get("offset") is Array \
			or station.offset.size() != 3 or not station.offset.all(func(n): return n is float or n is int):
		return _bad("phase_three", "-", "form_station", station)
	for id in ["water", "stone", "rock", "fire"]:
		var rule: Variant = station.recipes.get(id)
		if not rule is Dictionary or not _count(rule.get("volume")) or not _rows.items.has(rule.get("item")) \
				or rule.get("requires", "") != ("stone" if id == "rock" else ""):
			return _bad("phase_three", "form_station", id, rule)
	if evolution.loss_per_s <= evolution.gel_loss_per_s or evolution.gel_loss_per_s <= evolution.water_loss_per_s:
		return _bad("phase_three", "water_evolution", "gel_loss_per_s", evolution.gel_loss_per_s)
	var soak: Dictionary = _rows.recipes.get("hydrate", {})
	if soak.get("process") != "soak" or soak.inputs.size() != 1 or soak.inputs.get("chia_seed") != 1 or soak.output != "gel":
		return _bad("recipes", "hydrate", "inputs", soak.get("inputs"))
	if _rows.items.gel.nutrition != 0 or "edible" not in _rows.items.gel.tags or "material" not in _rows.items.gel.tags:
		return _invalid("items", _rows.items.gel, "tags")
	_rows.water_evolution = evolution.duplicate(true)
	_freeze(_rows)
	data = _rows
	return true


func _bad(table: String, row: Variant, field: String, value: Variant) -> bool:
	error = "%s[%s].%s = %s" % [table, row, field, str(value)]
	return false


func _invalid(table: String, row: Dictionary, field: String) -> bool:
	return _bad(table, row.id, field, row.get(field))


func _id(value: Variant) -> bool:
	return value is String and value.is_valid_ascii_identifier()


func _positive(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value > 0


func _count(value: Variant) -> bool:
	return _positive(value) and value == floor(value) and value <= 2147483647


func _freeze(value: Variant) -> void:
	if value is Dictionary or value is Array:
		for child in value:
			_freeze(value[child] if value is Dictionary else child)
		value.make_read_only()


func _models() -> bool:
	for model: Dictionary in _rows.models.values():
		for key in model:
			if key == "meshes" and model.get("representation") == "pickup":
				continue
			if key not in ["id", "representation", "shape", "color", "item_id"]:
				return _invalid("models", model, key)
		match model.get("representation"):
			"shared":
				if model.get("item_id") not in ItemTable.COURSE_ITEMS or (
						not _rows.items.has(model.item_id) or model.has("shape") or model.has("color")):
					return _invalid("models", model, "item_id")
				model.color = _rows.items[model.item_id].get("tint")
				model.shape = "sphere" if model.item_id in ["stone", "water"] else model.item_id
			"pickup":
				if model.has("shape") or model.has("item_id") or (
						not model.get("meshes") is Dictionary or model.meshes.is_empty()):
					return _invalid("models", model, "meshes")
				for kind in model.meshes:
					if not _rows.items.has(kind):
						return _invalid("models", model, "meshes")
					var asset: Variant = model.meshes[kind]
					if not _id(asset):
						return _invalid("models", model, "meshes")
					var path := "res://assets/models/pickups/%s.res" % asset
					if not ResourceLoader.exists(path, "ArrayMesh"):
						return _invalid("models", model, "meshes")
					var mesh := load(path) as ArrayMesh
					if mesh == null or mesh.resource_name != asset or not mesh.has_meta("cargo_tile"):
						return _invalid("models", model, "meshes")
					model.meshes[kind] = mesh
				model.shape = "sphere"
			"harvest":
				if model.has("item_id") or model.get("shape") not in SHAPES.plants:
					return _invalid("models", model, "shape")
				var path := Harvest.HIGH % model.id
				if not ResourceLoader.exists(path):
					return _invalid("models", model, "id")
				var asset := load(path) as Harvest.Model
				if asset == null or asset.bases.size() != 1 or asset.bases[0] == null or (
						not asset.anchors.is_empty() and (asset.items.size() != 1 or asset.items[0] == null)):
					return _invalid("models", model, "id")
				if model.shape in ["bush", "cluster"] and asset.anchors.is_empty():
					return _invalid("models", model, "shape")
				# Keep the original near mesh and physical sockets. Berry sockets
				# anchor loose bodies, so their local bounds must never change.
				var reduced := load(Harvest.DATA % model.id) as Harvest.Model
				if reduced == null or reduced.bases.size() != 4 or (
						not asset.anchors.is_empty() and reduced.items.size() != 4):
					return _invalid("models", model, "id")
				var runtime := Harvest.Model.new()
				runtime.anchors = asset.anchors
				runtime.bases = [asset.bases[0]]
				runtime.items.assign(asset.items)
				for level in range(1, 4):
					runtime.bases.append(reduced.bases[level])
					if not asset.anchors.is_empty():
						runtime.items.append(asset.items[0] if model.shape == "bush" else reduced.items[level])
				model.plant_model = runtime
			"primitive":
				if model.has("item_id") or not _id(model.get("shape")) or (
						model.shape not in SHAPES.items and model.shape not in SHAPES.plants
						and model.shape not in SHAPES.structures):
					return _invalid("models", model, "shape")
			_:
				return _invalid("models", model, "representation")
		if not model.get("color") is String or not model.color.is_valid_html_color():
			return _invalid("models", model, "color")
	for table in SHAPES:
		for row: Dictionary in _rows[table].values():
			for key in row:
				if key in ["color", "shape", "pickup_mesh", "plant_model"] or (
						key.begins_with("model") and key != "model_id"):
					return _invalid(table, row, key)
			if not _rows.models.has(row.get("model_id")):
				return _invalid(table, row, "model_id")
			var model: Dictionary = _rows.models[row.model_id]
			if model.shape not in SHAPES[table]:
				return _invalid(table, row, "model_id")
			if table == "plants":
				if model.representation != "harvest":
					return _invalid(table, row, "model_id")
				row.plant_model = model.plant_model
			if model.representation == "pickup":
				if not model.meshes.has(row.get("mesh_key")):
					return _invalid("models", model, "meshes")
				row.pickup_mesh = model.meshes[row.mesh_key]
			row.shape = model.shape
			row.color = model.color
	return true


func _items() -> bool:
	for key in ["berry", "stone", "clay", "fired_shell"]:
		if not _rows.items.has(key):
			return _bad("items", key, "id", null)
	for row: Dictionary in _rows.items.values():
		if row.id in ItemTable.COURSE_ITEMS:
			if _rows.models[row.model_id].get("item_id") != row.id:
				return _invalid("items", row, "model_id")
		for field in ["label", "category", "description"]:
			if not row.get(field) is String or row[field].strip_edges().is_empty():
				return _invalid("items", row, field)
		row.uses = []
		if not row.get("tags") is Array or not row.tags.all(_id):
			return _invalid("items", row, "tags")
		if row.has("tint"):
			if not row.tint is String or not row.tint.is_valid_html_color():
				return _invalid("items", row, "tint")
			row.color = row.tint
		for field in ["mass_kg", "radius_m", "buoyancy_density"]:
			if not _positive(row.get(field)):
				return _invalid("items", row, field)
		if not _count(row.get("nutrition")) and not (
				typeof(row.get("nutrition")) in [TYPE_INT, TYPE_FLOAT] and row.nutrition == 0):
			return _invalid("items", row, "nutrition")
		if row.id in ItemTable.COURSE_ITEMS and row.nutrition != 0:
			return _invalid("items", row, "nutrition")
		if row.id == "berry" and row.nutrition == 0:
			return _invalid("items", row, "nutrition")
	return true


func _counts(table: String, row: Dictionary, field: String, optional := false) -> bool:
	var amounts: Variant = row.get(field)
	if not amounts is Dictionary or (not optional and amounts.is_empty()):
		return _invalid(table, row, field)
	for kind in amounts:
		if not _rows.items.has(kind) or not _count(amounts[kind]):
			return _bad(table, row.id, field + "." + str(kind), amounts[kind])
	return true


func _fits_carried(table: String, row: Dictionary, fields: Array) -> bool:
	var required := 0
	for field in fields:
		if not _counts(table, row, field, field == "tools"):
			return false
		for count in row[field].values():
			required += int(count)
		if required > _carry_slots:
			return _bad(table, row.id, field, "%s (%d slots required, %d available)" % [
					row[field], required, _carry_slots])
	return true


func _source(table: String, row: Dictionary) -> bool:
	if not _rows.plants.has(row.get("plant_id")):
		return _invalid(table, row, "plant_id")
	var plant: Dictionary = _rows.plants[row.plant_id]
	row.harvest_id = row.get("harvest_id", plant.harvest_id)
	if not _rows.harvests.has(row.harvest_id):
		return _invalid(table, row, "harvest_id")
	row.regrow_seconds = row.get("regrow_seconds", plant.regrow_seconds)
	if not _positive(row.regrow_seconds):
		return _invalid(table, row, "regrow_seconds")
	return true


func _plants() -> bool:
	for row: Dictionary in _rows.harvests.values():
		if not _counts("harvests", row, "outputs"):
			return false
		if row.outputs.size() == 1 and not row.has("primary_item_id"):
			row.primary_item_id = row.outputs.keys()[0]
		if not row.outputs.has(row.get("primary_item_id")):
			return _invalid("harvests", row, "primary_item_id")
		if row.get("collection") != "single":
			return _invalid("harvests", row, "collection")
	for row: Dictionary in _rows.plants.values():
		if not _rows.harvests.has(row.get("harvest_id")):
			return _invalid("plants", row, "harvest_id")
		for field in ["growth_seconds", "regrow_seconds"]:
			if not _positive(row.get(field)):
				return _invalid("plants", row, field)
	var contested := 0
	var shared := 0
	for row: Dictionary in _rows.habitats.values():
		if not _source("habitats", row):
			return false
		if not row.get("anchors") is Array or row.anchors.is_empty():
			return _invalid("habitats", row, "anchors")
		for at in row.anchors:
			if not at is Array or at.size() != 3:
				return _invalid("habitats", row, "anchors")
			for n in at:
				if not (n is float or n is int) or not is_finite(n):
					return _invalid("habitats", row, "anchors")
		var outputs: Dictionary = _rows.harvests[row.harvest_id].outputs
		match row.get("renewal"):
			"contested":
				contested += 1
				if row.anchors.size() != 1 or outputs.size() != 1 or outputs.get("berry") != 1:
					return _invalid("habitats", row, "harvest_id")
			"shared_quota":
				shared += 1
				if _rows.plants[row.plant_id].shape != "bush":
					return _invalid("habitats", row, "plant_id")
				if outputs.size() != 1 or not outputs.has("berry"):
					return _invalid("habitats", row, "harvest_id")
			"individual":
				pass
			_:
				return _invalid("habitats", row, "renewal")
	if contested != 1:
		return _bad("habitats", "-", "contested", contested)
	if shared != 1:
		return _bad("habitats", "-", "shared_quota", shared)
	return true


func _oil_reaction(oil: Dictionary) -> bool:
	if oil.get("item_id") != "oil_fruit" or not _rows.items.has(oil.item_id):
		return _bad("phase_three", "oil_reaction", "item_id", oil.get("item_id"))
	var fruit: Dictionary = _rows.items[oil.item_id]
	if fruit.nutrition <= 0:
		return _invalid("items", fruit, "nutrition")
	if fruit.model_id != "item_oil_fruit" or fruit.shape != "sphere":
		return _invalid("items", fruit, "model_id")
	if not _rows.habitats.has(oil.get("habitat_id")):
		return _bad("phase_three", "oil_reaction", "habitat_id", oil.get("habitat_id"))
	var plot: Dictionary = _rows.habitats[oil.habitat_id]
	if plot.renewal != "individual":
		return _invalid("habitats", plot, "renewal")
	if plot.plant_id != "oil_fruit":
		return _invalid("habitats", plot, "plant_id")
	var plant: Dictionary = _rows.plants[plot.plant_id]
	if plant.shape == "bush":
		return _invalid("plants", plant, "model_id")
	if plot.harvest_id != plant.harvest_id:
		return _invalid("habitats", plot, "harvest_id")
	var harvest: Dictionary = _rows.harvests[plot.harvest_id]
	if harvest.outputs.size() != 1 or harvest.outputs.get(oil.item_id) != 2:
		return _invalid("harvests", harvest, "outputs")
	for key in ["digestion_s", "film_onset_s", "presentation_s", "visit_cooldown_s",
			"intervention_s", "burn_s", "damage_tick_s", "loss_per_tick"]:
		if not _positive(oil.get(key)):
			return _bad("phase_three", "oil_reaction", key, oil.get(key))
	if oil.film_onset_s >= oil.digestion_s:
		return _bad("phase_three", "oil_reaction", "film_onset_s", oil.film_onset_s)
	if oil.intervention_s < 3 or oil.intervention_s >= oil.digestion_s - oil.film_onset_s:
		return _bad("phase_three", "oil_reaction", "intervention_s", oil.intervention_s)
	var ticks := floorf(float(oil.burn_s) / oil.damage_tick_s)
	if ticks < 1 or ticks > 4:
		return _bad("phase_three", "oil_reaction", "damage_tick_s", oil.damage_tick_s)
	if ticks * oil.loss_per_tick > 0.08:
		return _bad("phase_three", "oil_reaction", "loss_per_tick", oil.loss_per_tick)
	return true


func _recipes() -> bool:
	var priorities := {}
	for row: Dictionary in _rows.recipes.values():
		if not _fits_carried("recipes", row, ["inputs", "tools"]):
			return false
		if row.get("process") not in ["grind", "soak", "mix"]:
			return _invalid("recipes", row, "process")
		if row.get("medium") != "water":
			return _invalid("recipes", row, "medium")
		if not _positive(row.get("required_work")):
			return _invalid("recipes", row, "required_work")
		if not _count(row.get("priority")) or priorities.has(int(row.priority)):
			return _invalid("recipes", row, "priority")
		priorities[int(row.priority)] = true
		if not _rows.items.has(row.get("output")) or row.inputs.has(row.output):
			return _invalid("recipes", row, "output")
		if (row.process == "grind") != (not row.tools.is_empty()):
			return _invalid("recipes", row, "tools")
		var points := 0
		for kind in row.inputs:
			if row.tools.has(kind):
				return _invalid("recipes", row, "tools")
			points += int(row.inputs[kind]) * int(_rows.items[kind].nutrition)
		if row.process == "mix" and row.inputs.size() < 2:
			return _invalid("recipes", row, "inputs")
		if points != _rows.items[row.output].nutrition:
			return _bad("recipes", row.id, "output", "%s needs %d points" % [row.output, points])
		for kind in row.inputs.keys() + row.tools.keys():
			_rows.items[kind].uses.append(_rows.items[row.output].label)
	return true


func _structures() -> bool:
	var roles := {"gel_nest":"lining", "storage_sac":"storage", "nutrient_pool":"pool", "mycelium_bed":"bed"}
	for key in roles:
		if not _rows.structures.has(key):
			return _bad("structures", key, "id", null)
	for row: Dictionary in _rows.structures.values():
		if not roles.has(row.id) or roles[row.id] != row.get("behavior"):
			return _invalid("structures", row, "behavior")
		if not _fits_carried("structures", row, ["costs"]):
			return false
		if not row.get("prerequisites") is Array:
			return _invalid("structures", row, "prerequisites")
		for key in row.prerequisites:
			if key != "bowl" and not _rows.structures.has(key):
				return _invalid("structures", row, "prerequisites")
		if row.behavior in ["pool", "storage"] and not _count(row.get("capacity")):
			return _invalid("structures", row, "capacity")
		if row.behavior == "bed":
			if not row.has("harvest_id"):
				return _invalid("structures", row, "harvest_id")
			if not _source("structures", row):
				return false
		if row.behavior == "pool" and not row.prerequisites.has("bowl"):
			return _invalid("structures", row, "prerequisites")
		if row.behavior != "lining" and not row.prerequisites.has("gel_nest"):
			return _invalid("structures", row, "prerequisites")
	for row: Dictionary in _rows.structures.values():
		if _cycle(row.id, []):
			return _invalid("structures", row, "prerequisites")
	return true


func _cycle(key: String, path: Array) -> bool:
	if key in path:
		return true
	for need in _rows.structures[key].prerequisites:
		if need != "bowl" and _cycle(need, path + [key]):
			return true
	return false
