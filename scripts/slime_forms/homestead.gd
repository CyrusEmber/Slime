extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

signal food_deposited(item: RigidBody3D)

const Processing := preload("res://scripts/slime_forms/body_processing.gd")
const GardenView := preload("res://scripts/slime_forms/garden_view.gd")
const Crops := preload("res://scripts/slime_forms/survival_crops.gd")

var sites := preload("res://scripts/slime_forms/build_sites.gd").new()
var installed := {}
var nutrition := 0
var storage: Array = []
var crops := Crops.new()
var bed: Dictionary = {}
var _colony: Node3D
var _bag: Node3D
var _structures: Dictionary
var _view := GardenView.new()
var _bed: Vector3
var _hint := Label.new()
var _tint := Color.WHITE
var _meal_mesh: Mesh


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
	_colony._view._card(_hint, Control.PRESET_BOTTOM_RIGHT, Vector2(-20, -22), 16)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.hide()
	add_child(sites)


func build(id: String) -> bool:
	if id in installed or not _at_original_den() or _colony.preview or id not in _structures:
		return false
	var rule: Dictionary = _structures[id]
	for need in rule.prerequisites:
		if not (_colony.bowl_ready if need == "bowl" else installed.has(need)):
			_colony._notify("Install the shell first" if need == "bowl" else "Line the nest first")
			return false
	if rule.behavior == "pool" and nutrition > rule.capacity:
		_colony._notify("Wait for the bowl to empty")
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
	_colony._notify(id.capitalize() + "   ·   Ready")
	Sounds.play_at(self, "build", _bed if rule.behavior == "bed" else _colony._den)
	return true


func _cost(rule: Dictionary) -> String:
	var needs := PackedStringArray()
	for kind in rule.costs:
		needs.append("%d %s" % [rule.costs[kind], tr(_bag.item_label(kind))])
	return " + ".join(needs)


func pour(site := {}) -> bool:
	var pool: bool = installed.has("nutrient_pool") if site.is_empty() else site.id == "nutrient_pool"
	var amount: int = nutrition if site.is_empty() else site.nutrition
	var color: Color = _tint if site.is_empty() else site.tint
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
		var tint := color.lerp(item.color, float(points) / (amount + points))
		var mesh: Mesh = _bag.pickup_mesh(item.kind)
		if not _bag.consume_items([item]):
			return false
		if site.is_empty():
			_tint = tint
			_meal_mesh = mesh
			nutrition += points
		else:
			site.tint = tint
			site.mesh = mesh
			site.nutrition += points
			sites.show_food(site)
		_colony.bowl_full = true
		food_deposited.emit(item)
		_colony._notify(tr("Food added   ·   %d points") % points)
		return true
	_colony._notify("Bring food to the pool" if pool else "Bring a sunberry or berry pulp")
	return false


func feed(home: Node3D, limit: float, site := {}) -> void:
	var amount: int = nutrition if site.is_empty() else site.nutrition
	var pool: bool = installed.has("nutrient_pool") if site.is_empty() else site.id == "nutrient_pool"
	var needed := maxi(0, roundi((limit - home.volume) * 100.0))
	var eaten := mini(needed, mini(amount, int(_colony.catalog.items.berry.nutrition)))
	if eaten <= 0:
		return
	home.grow(limit - home.volume if eaten == needed else eaten / 100.0)
	amount = 0 if eaten == needed and not pool else amount - eaten
	if site.is_empty():
		nutrition = amount
		_colony.bowl_full = nutrition > 0 or not sites.meal().is_empty()
	else:
		site.nutrition = amount
		sites.show_food(site)


func _at_original_den() -> bool:
	return _colony.player.body.body_center().distance_to(_colony._den) <= _colony.settings.den_reach_m


func step(delta: float) -> void:
	crops.step(delta)
	var near := _at_original_den()
	var center: Vector3 = _colony.player.body.body_center()
	var fire := closest_fire(center)
	var can_toggle: bool = not _colony.preview and fire.in_reach(_colony.player.body.body_center())
	if can_toggle and Input.is_action_just_pressed("campfire_toggle"):
		fire.toggle()
	var sac := sites.nearest(["storage_sac"], center, _colony.settings.den_reach_m)
	if near and installed.has("storage_sac") and not sac.is_empty() and center.distance_to(_view._sac.global_position) < center.distance_to(sac.at):
		sac = {}
	if not _colony.preview and not sac.is_empty() and (Input.is_action_just_pressed("nest_use") or Input.is_action_just_pressed("nest_take")):
		if Input.is_action_just_pressed("nest_use"):
			if not _bag.store_last(sac.storage, _structures.storage_sac.capacity):
				_colony._notify("Bag empty or sac full")
		elif not _bag.retrieve_last(sac.storage):
			_colony._notify("Sac empty or bag full")
		sac.node.scale = Vector3.ONE * (0.85 + sac.storage.size() * 0.08)
	elif near and not _colony.preview:
		if Input.is_action_just_pressed("nest_use"):
			if not installed.has("gel_nest"):
				build("gel_nest")
			elif not installed.has("storage_sac"):
				build("storage_sac")
			elif not _bag.store_last(storage, _structures.storage_sac.capacity):
				_colony._notify("Storage sac full" if not _bag.carried.is_empty() else "Bring an item to store")
		elif Input.is_action_just_pressed("nest_take") and installed.has("storage_sac"):
			if not _bag.retrieve_last(storage):
				_colony._notify("Storage sac empty" if storage.is_empty() else "Make room in your bag")
		elif Input.is_action_just_pressed("pool_build"):
			build("nutrient_pool")
		elif Input.is_action_just_pressed("bed_plant"):
			build("mycelium_bed")
	_guidance(near, can_toggle, sac)


func closest_fire(center: Vector3) -> Node3D:
	var original: Node3D = _colony.campfire
	var other := sites.nearest(["campfire"], center, center.distance_to(original.global_position))
	return original if other.is_empty() else other.node


func refresh() -> void:
	_view.update_home(installed, storage, nutrition, _structures.nutrient_pool.capacity, _tint)
	_colony._view.show_meal(installed.has("nutrient_pool"), nutrition, _meal_mesh)


func _guidance(near: bool, can_toggle: bool, sac: Dictionary) -> void:
	var lines := PackedStringArray([tr("M   Build")])
	var center: Vector3 = _colony.player.body.body_center()
	if not sac.is_empty():
		lines.append(tr("Sac   %d / %d    H   Store    Y   Take") % [sac.storage.size(), _structures.storage_sac.capacity])
	var dish := sites.nearest(["bowl", "nutrient_pool"], center, _colony.settings.bowl_reach_m)
	if not dish.is_empty():
		lines.append(tr("%s   %d   ·   V   Feed") % [tr(dish.id.capitalize()), dish.nutrition])
	if can_toggle:
		var fire := closest_fire(center)
		var verb := tr("Put out") if fire.lit else (tr("Relight") if fire.built else tr("Build and light"))
		for event in InputMap.action_get_events("campfire_toggle"):
			var key := event.as_text()
			if event is InputEventKey and event.physical_keycode != 0:
				key = OS.get_keycode_string(event.get_physical_keycode_with_modifiers())
			lines.append(tr("%s   %s campfire") % [key, verb])
			break
	var note: String = _bag.processing.message
	if not note.is_empty():
		lines.append(tr(note))
	if near and sac.is_empty() and installed.has("gel_nest"):
		if installed.has("storage_sac"):
			var top := tr("Empty") if storage.is_empty() else tr(_bag.item_label(storage.back().kind))
			lines.append(tr("Sac   %d / %d   ·   %s     H   Store    Y   Take") % [
					storage.size(), _structures.storage_sac.capacity, top])
		else:
			lines.append(tr("H   Build sac   ·   ") + _cost(_structures.storage_sac))
		if installed.has("nutrient_pool"):
			var action := tr("Fully grown") if _colony.all_grown() else tr("V   Pour")
			lines.append(tr("Pool   %d / %d     %s") % [nutrition, _structures.nutrient_pool.capacity, action])
		else:
			lines.append(tr("U   Upgrade bowl   ·   ") + _cost(_structures.nutrient_pool))
		if bed.is_empty():
			lines.append(tr("K   Plant bed   ·   ") + _cost(_structures.mycelium_bed))
		else:
			lines.append(tr("Mushroom bed   ·   %d s") % ceili(bed.wait) if bed.wait > 0 else tr("E   Pick mushrooms"))
	elif near and sac.is_empty():
		lines.append(tr("H   Line nest   ·   ") + _cost(_structures.gel_nest))
	_hint.visible = not lines.is_empty() and not _colony.preview
	_hint.text = "\n".join(lines)
