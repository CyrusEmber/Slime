extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

signal food_deposited(item: RigidBody3D)

const Processing := preload("res://scripts/slime_forms/body_processing.gd")
const GardenView := preload("res://scripts/slime_forms/garden_view.gd")
const Crops := preload("res://scripts/slime_forms/survival_crops.gd")

var sites := preload("res://scripts/slime_forms/build_sites.gd").new()
var installed := {}
var nutrition := 0
var meal_kind := ""
var storage: Array = []
var crops := Crops.new()
var bed: Crops.Plot
var _colony: Node3D
var _bag: Node3D
var _pouring := false
var _structures: Dictionary
var _view := GardenView.new()
var _bed: Vector3
var _tint := Color.WHITE
var _meal_mesh: Mesh
var _shown_home := []
var storage_menu := preload("res://scripts/slime_forms/storage_menu.gd").new()


func setup(colony: Node3D, origin: Vector3, den: Vector3, bowl: Vector3) -> void:
	_colony = colony
	_bag = colony.resources
	_structures = colony.catalog.structures
	_bag.show_backpack = false
	_bag.processing = Processing.new()
	_bag.processing.setup(_bag, colony.catalog.recipes)
	add_child(_view)
	_bed = den + Vector3(-2.7, 0, 1.24)
	_view.setup(den, bowl, _bed, _structures)
	crops.setup(colony.catalog, _bag, _view, colony.foraging, origin)
	add_child(sites)
	add_child(storage_menu)


func build(id: String) -> bool:
	if id in installed or not _at_original_den() or _colony.preview or id not in _structures:
		return false
	var rule: Dictionary = _structures[id]
	for need in rule.prerequisites:
		if not (_colony.bowl_ready if need == "bowl" else installed.has(need)):
			_colony._notify("Fired shell required" if need == "bowl" else "Gel nest required")
			return false
	if rule.behavior == "pool" and nutrition > rule.capacity:
		_colony._notify("Bowl not empty")
		return false
	var payment: Array = _bag.select_items(rule.costs)
	if payment.is_empty():
		_colony._notify(tr("%s   ·   Need %s") % [tr(id.capitalize()), _cost(rule)])
		return false
	installed[id] = true
	if not _bag.consume_items(payment):
		installed.erase(id)
		return false
	if rule.behavior == "bed":
		bed = crops.plant_plot(rule, _bed, false)
	sites.facility_built()
	_colony._notify(id.capitalize() + "   ·   Ready")
	Sounds.play_at(self, "build", _bed if rule.behavior == "bed" else _colony._den)
	return true


func _cost(rule: Dictionary) -> String:
	var needs := PackedStringArray()
	for kind in rule.costs:
		needs.append("%d %s" % [rule.costs[kind], tr(_bag.item_label(kind))])
	return " + ".join(needs)


func pour(site := {}) -> bool:
	if _pouring:
		return false
	var pool: bool = installed.has("nutrient_pool") if site.is_empty() else site.id == "nutrient_pool"
	var amount: int = nutrition if site.is_empty() else site.nutrition
	if (site.is_empty() and not _colony.bowl_ready) or _colony.all_grown():
		return false
	if not pool and amount > 0:
		_colony._notify("The bowl is full")
		return false
	for i in range(_bag.carried.size() - 1, -1, -1):
		var item: RigidBody3D = _bag.carried[i]
		var spec: Dictionary = _bag.settings.types[item.kind]
		if spec.get("nutrition", 0) <= 0 or (not pool and "bowl" not in spec.tags):
			continue
		var points := int(spec.nutrition)
		if pool and amount + points > _structures.nutrient_pool.capacity:
			_colony._notify("Not enough room in the pool   ·   Food kept")
			return false
		_pouring = true
		var accepted: bool = _bag.consume_items([item], _commit_serving.bind(item, site))
		if accepted:
			food_deposited.emit(item)
		_pouring = false
		if not accepted:
			return false
		_colony._notify(tr("Food added   ·   %d points") % points)
		return true
	_colony._notify("Food required" if pool else "Sunberry or pulp required")
	return false


func serve_stored(item: RigidBody3D, storage: Array, entity: int, site: Dictionary) -> bool:
	if _pouring or _colony.bowl_full or _colony.all_grown() or not _bag.consume_stored(item, storage, entity):
		return false
	_pouring = true
	_commit_serving(item, site)
	food_deposited.emit(item)
	_pouring = false
	return true


func _commit_serving(item: RigidBody3D, site: Dictionary) -> void:
	var points := int(_bag.settings.types[item.kind].nutrition)
	var amount: int = nutrition if site.is_empty() else site.nutrition
	var color: Color = _tint if site.is_empty() else site.tint
	var tint := color.lerp(item.color, float(points) / (amount + points))
	var mesh: Mesh = _bag.pickup_mesh(item.kind)
	if site.is_empty():
		meal_kind = item.kind
		_tint = tint
		_meal_mesh = mesh
		nutrition += points
	else:
		site.meal = item.kind
		site.tint = tint
		site.mesh = mesh
		site.nutrition += points
		sites.show_food(site)
	_colony.bowl_full = true
	if is_instance_valid(_bag.resonance):
		_bag.resonance._deliver(item)


func restore_bed(at: Vector3, state: Dictionary) -> Crops.Plot:
	return crops.plant_plot(_structures.mycelium_bed, at, false, state)


func feed(home: Node3D, limit: float, site := {}) -> bool:
	if home.adult:
		return false
	var amount: int = nutrition if site.is_empty() else site.nutrition
	var pool: bool = installed.has("nutrient_pool") if site.is_empty() else site.id == "nutrient_pool"
	var needed := maxi(0, roundi((limit - home.volume) * 100.0))
	var eaten := mini(needed, mini(amount, int(_colony.catalog.items.berry.nutrition)))
	if eaten <= 0:
		return false
	home.grow(limit - home.volume if eaten == needed else eaten / 100.0)
	amount = 0 if eaten == needed and not pool else amount - eaten
	if site.is_empty():
		nutrition = amount
		_colony.bowl_full = nutrition > 0 or not sites.meal().is_empty()
	else:
		site.nutrition = amount
		sites.show_food(site)
	return true


func _at_original_den() -> bool:
	return _colony.player.body.body_center().distance_to(_colony._den) <= _colony.settings.den_reach_m


func interact(nearest := INF) -> bool:
	var candidates := sites.placed.duplicate()
	if _at_original_den():
		candidates.append({"id": "gel_nest", "at": _colony._den})
	if installed.has("storage_sac"):
		candidates.append({"id": "storage_sac", "at": _view._sac.global_position, "storage": storage})
	if _colony.bowl_ready or _bag.carried.any(func(item): return item.kind == "fired_shell"):
		candidates.append({"id": "bowl", "at": _colony._bowl})
	var fire: Node3D = _colony.campfire
	if fire:
		candidates.append({"id": "campfire", "at": fire.global_position, "node": fire})
	var center: Vector3 = _colony.player.body.body_center()
	var target := {}
	for site in candidates:
		var distance := center.distance_to(site.at)
		if distance >= nearest:
			continue
		match site.id:
			"gel_nest", "storage_sac":
				if distance > _colony.settings.den_reach_m:
					continue
			"bowl", "nutrient_pool":
				if distance > _colony.settings.bowl_reach_m:
					continue
			"campfire":
				if not site.node.in_reach(center):
					continue
			_:
				continue
		nearest = distance
		target = site
	if target.is_empty():
		return false
	match target.id:
		"storage_sac":
			storage_menu.open(target)
		"gel_nest":
			_colony._use_core()
		"campfire":
			target.node.toggle()
		_:
			_colony._use_bowl()
	return true


func _transfer(sac: Dictionary, take: bool) -> void:
	if take:
		if not _bag.retrieve_last(sac.storage):
			_colony._notify("Sac empty or bag full")
	elif not _bag.store_last(sac.storage, _structures.storage_sac.capacity):
		_colony._notify("Bag empty or sac full")
	if sac.has("node"):
		sac.node.scale = Vector3.ONE * (0.85 + sac.storage.size() * 0.08)


func step(delta: float) -> void:
	if not crops.mill_culture and has_sample() and _colony.at_den():
		crops.mill_culture = true
	crops.step(delta)
	if not _colony.player.accepts_actions() or _colony.preview or storage_menu.visible:
		return
	var center: Vector3 = _colony.player.body.body_center()
	if Input.is_action_just_pressed("campfire_toggle"):
		var fire := closest_fire(center)
		if fire.in_reach(center):
			fire.toggle()
	if not (Input.is_action_just_pressed("nest_use") or Input.is_action_just_pressed("nest_take")
			or Input.is_action_just_pressed("pool_build") or Input.is_action_just_pressed("bed_plant")):
		return
	var near := _at_original_den()
	var sac := sites.nearest(["storage_sac"], center, _colony.settings.den_reach_m)
	if near and installed.has("storage_sac") and not sac.is_empty() and center.distance_to(_view._sac.global_position) < center.distance_to(sac.at):
		sac = {}
	if not sac.is_empty() and (Input.is_action_just_pressed("nest_use") or Input.is_action_just_pressed("nest_take")):
		_transfer(sac, Input.is_action_just_pressed("nest_take"))
	elif near:
		if Input.is_action_just_pressed("nest_use"):
			if not installed.has("gel_nest"):
				build("gel_nest")
			elif not installed.has("storage_sac"):
				build("storage_sac")
			elif not _bag.store_last(storage, _structures.storage_sac.capacity):
				_colony._notify("Storage sac full" if not _bag.carried.is_empty() else "Bag empty")
		elif Input.is_action_just_pressed("nest_take") and installed.has("storage_sac"):
			if not _bag.retrieve_last(storage):
				_colony._notify("Storage sac empty" if storage.is_empty() else "Backpack full")
		elif Input.is_action_just_pressed("pool_build"):
			build("nutrient_pool")
		elif Input.is_action_just_pressed("bed_plant"):
			build("mycelium_bed")


func has_sample() -> bool:
	for item in _bag.carried:
		if item.mill_culture:
			return true
	return false


func closest_fire(center: Vector3) -> Node3D:
	var original: Node3D = _colony.campfire
	var other := sites.nearest(["campfire"], center, center.distance_to(original.global_position))
	return original if other.is_empty() else other.node


func refresh() -> void:
	var state := [installed.has("gel_nest"), installed.has("mycelium_bed"), installed.has("nutrient_pool"),
			installed.has("storage_sac"), nutrition, _tint]
	for item in storage:
		state.append(item.get_child(1).mesh)
		state.append(item.visible)
	if state != _shown_home:
		_shown_home = state
		_view.update_home(installed, storage, nutrition, _structures.nutrient_pool.capacity, _tint)
	_colony._view.show_meal(installed.has("nutrient_pool"), nutrition, _meal_mesh)
