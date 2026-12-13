extends Node3D

signal food_deposited(item: RigidBody3D)

const Processing := preload("res://scripts/slime_forms/body_processing.gd")
const GardenView := preload("res://scripts/slime_forms/garden_view.gd")
const Crops := preload("res://scripts/slime_forms/survival_crops.gd")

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


func build(id: String) -> bool:
	if id in installed or not _colony.at_den() or _colony.preview or id not in _structures:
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
		_colony._notify("%s   ·   Need %s" % [id.capitalize(), _cost(rule)])
		return false
	installed[id] = true
	if not _bag.consume_items(payment):
		installed.erase(id)
		return false
	if rule.behavior == "bed":
		bed = crops.plant_plot(rule, _bed, false)
	_colony._notify(id.capitalize() + "   ·   Ready")
	return true


func _cost(rule: Dictionary) -> String:
	var needs := PackedStringArray()
	for kind in rule.costs:
		needs.append("%d %s" % [rule.costs[kind], _bag.item_label(kind)])
	return " + ".join(needs)


func pour() -> bool:
	var pool := installed.has("nutrient_pool")
	if not _colony.bowl_ready or _colony._home_grown():
		return false
	if not pool and nutrition > 0:
		_colony._notify("The bowl is full")
		return false
	for i in range(_bag.carried.size() - 1, -1, -1):
		var item: RigidBody3D = _bag.carried[i]
		var spec: Dictionary = _bag.settings.types[item.kind]
		if spec.get("nutrition", 0) <= 0 or (not pool and "bowl" not in spec.tags):
			continue
		var points := int(spec.nutrition)
		if pool and nutrition + points > _structures.nutrient_pool.capacity:
			_colony._notify("Not enough room in the pool   ·   Food kept")
			return false
		var tint := _tint.lerp(item.color, float(points) / (nutrition + points))
		var mesh: Mesh = _bag.pickup_mesh(item.kind)
		if not _bag.consume_items([item]):
			return false
		_tint = tint
		_meal_mesh = mesh
		nutrition += points
		_colony.bowl_full = true
		food_deposited.emit(item)
		_colony._notify("Food added   ·   %d points" % points)
		return true
	_colony._notify("Bring food to the pool" if pool else "Bring a sunberry or berry pulp")
	return false


func feed(home: Node3D, limit: float) -> void:
	var needed := maxi(0, roundi((limit - home.volume) * 100.0))
	var eaten := mini(needed, mini(nutrition, int(_colony.catalog.items.berry.nutrition)))
	if eaten <= 0:
		return
	home.grow(limit - home.volume if eaten == needed else eaten / 100.0)
	nutrition -= eaten
	if eaten == needed and not installed.has("nutrient_pool"):
		nutrition = 0
	_colony.bowl_full = nutrition > 0


func step(delta: float) -> void:
	crops.step(delta)
	var near: bool = _colony.at_den()
	if near and not _colony.preview:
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
	_guidance(near)


func refresh() -> void:
	_view.update_home(installed, storage, nutrition, _structures.nutrient_pool.capacity, _tint)
	_colony._view.show_meal(installed.has("nutrient_pool"), nutrition, _meal_mesh)


func _guidance(near: bool) -> void:
	var lines := PackedStringArray()
	var note: String = _bag.processing.message
	if not note.is_empty():
		lines.append(note)
	if near and installed.has("gel_nest"):
		if installed.has("storage_sac"):
			var top := "Empty" if storage.is_empty() else str(_bag.item_label(storage.back().kind))
			lines.append("Sac   %d / %d   ·   %s     H   Store    Y   Take" % [
					storage.size(), _structures.storage_sac.capacity, top])
		else:
			lines.append("H   Build sac   ·   " + _cost(_structures.storage_sac))
		if installed.has("nutrient_pool"):
			var action := "Fully grown" if _colony._home_grown() else "V   Pour"
			lines.append("Pool   %d / %d     %s" % [nutrition, _structures.nutrient_pool.capacity, action])
		else:
			lines.append("U   Upgrade bowl   ·   " + _cost(_structures.nutrient_pool))
		if bed.is_empty():
			lines.append("K   Plant bed   ·   " + _cost(_structures.mycelium_bed))
		else:
			lines.append("Mushroom bed   ·   %d s" % ceili(bed.wait) if bed.wait > 0 else "E   Pick mushrooms")
	elif near:
		lines.append("H   Line nest   ·   " + _cost(_structures.gel_nest))
	_hint.visible = not lines.is_empty() and not _colony.preview
	_hint.text = "\n".join(lines)
