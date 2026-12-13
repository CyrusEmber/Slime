extends Node3D

## Phase 3A lives on the west terrace. The player owns the only controllable body.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const Brain := preload("res://scripts/ai/island_brain.gd")
const COMPANION_TREE := preload("res://scripts/ai/companion.tres")
const ColonyView := preload("res://scripts/slime_forms/colony_view.gd")
const Foraging := preload("res://scripts/slime_forms/foraging.gd")
const CONFIG := "res://data/phase_three.json"

var settings: Dictionary
var player: Node3D
var resources: Node3D
var home: Companion
var follower: Companion
var foraging := Foraging.new()
var garden := preload("res://scripts/slime_forms/homestead.gd").new()
var hud: CanvasLayer
var mature := false
var preview := false
var bowl_ready := false
var bowl_full := false
var _den: Vector3
var _bowl: Vector3
var _view: ColonyView
var catalog: Dictionary
var _notification := ""
var _remaining := 0.0
var _preview_volume := 0.0
var _body_frame := -1


func setup(state: Node3D, inventory: Node3D, origin: Vector3, spawn: Vector3,
		definitions: Dictionary, config: Dictionary) -> void:
	catalog = definitions
	settings = config
	player = state
	player.form_changed.connect(_body_changed)
	resources = inventory
	resources.food_override = "berry"
	settings.growth_per_berry = catalog.items.berry.nutrition / 100.0
	for source: Dictionary in catalog.habitats.values():
		if source.renewal == "contested":
			settings.foraging.bush = source.anchors[0]
			settings.foraging.regrow_s = source.regrow_seconds
		elif source.renewal == "shared_quota":
			settings.regrow_seconds = source.regrow_seconds
	resources.settings.maximum_volume = settings.initial_limit
	resources.settings.growth_per_item = settings.growth_per_berry
	_den = origin + Vector3(spawn.x, 0.0, spawn.z)
	var offset: Array = settings.bowl_offset
	_bowl = _den + Vector3(offset[0], offset[1], offset[2])
	_view = ColonyView.new()
	add_child(_view)
	_view.setup(_bowl, resources)
	hud = _view.hud
	add_child(foraging)
	foraging.setup(resources, settings.foraging, origin, _den)
	add_child(garden)
	garden.setup(self, origin, _den, _bowl)
	_update_view()


func _body_changed(_id: String, _body: Node3D) -> void:
	# Jolt publishes the new soft body's vertices on the following tick.
	_body_frame = Engine.get_physics_frames()


func _regrow_food() -> void:
	garden.crops.refill()


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_remaining = maxf(0.0, _remaining - delta)
	if preview and (not at_den() or not is_equal_approx(_preview_volume, player.volume_ratio)):
		preview = false
		_notify("Split cancelled   ·   Check the core again")
	elif preview and Input.is_action_just_pressed("split_later"):
		preview = false
		_notify("Split postponed   ·   X to reopen the core")
	elif Input.is_action_just_pressed("core_interact"):
		_use_core()
	elif not preview and Input.is_action_just_pressed("bowl_interact"):
		_use_bowl()
	garden.step(delta)
	var adult := _home_grown()
	foraging.refresh_fruit(delta)
	if is_instance_valid(home):
		home.brain.update(delta)
	foraging.step_rabbit(delta, player.body.body_center(), adult)
	if is_instance_valid(follower) and _body_frame != Engine.get_physics_frames():
		follower.brain.update(delta)
	_update_view()


func approach_meal(delta: float) -> void:
	home.tend_den(_bowl, true, delta)
	if (home.position - _bowl).length_squared() < 0.65 * 0.65:
		garden.feed(home, settings.initial_limit)
		_notify("Fed    ·    Home slime grew to %d" % roundi(home.volume * 100))
		if _home_grown():
			_notify("Fully grown   ·   Your home slime can now gather sunberries", 5.0)


func at_den() -> bool:
	return player.body.body_center().distance_to(_den) <= float(settings.den_reach_m)


func _use_core() -> void:
	if is_instance_valid(home) and is_instance_valid(follower):
		_notify("No space   ·   Home and follow slots are full")
		return
	if not at_den():
		_notify("Core   ·   Return to the den to use it")
		return
	if not mature:
		if player.volume_ratio < float(settings.initial_limit) - 0.00001:
			_notify("Grow to %d volume first" % roundi(settings.initial_limit * 100))
			return
		mature = true
		resources.settings.maximum_volume = settings.mature_limit
		resources.capacity_changed.emit()
		_notify("Core awakened   ·   X to preview your first split")
		return
	var after: float = player.volume_ratio - settings.child_volume
	if after < float(settings.parent_reserve) - 0.00001:
		_notify("Eat more   ·   Need %d volume to split" % _required())
		return
	if not preview:
		preview = true
		_preview_volume = player.volume_ratio
		return
	preview = false
	var birth_center: Vector3 = player.body.body_center()
	if not player.resize(after):
		_notify("Not enough space   ·   Try open ground")
		return
	var stays := not is_instance_valid(home)
	var baby := Companion.new()
	baby.name = "HomeSlime" if stays else "Follower"
	add_child(baby)
	baby.setup(birth_center, settings.child_volume, stays)
	baby.brain = Brain.attach(baby, COMPANION_TREE, self)
	if stays:
		home = baby
		_notify("Home slime born   ·   It eats from a fired shell. Use V at the nest.", 7.0)
	else:
		follower = baby
		_notify("Companion born   ·   It will follow you")


func _required() -> int:
	return roundi((settings.child_volume + settings.parent_reserve) * 100)


func _home_grown() -> bool:
	return is_instance_valid(home) and home.volume >= float(settings.initial_limit)


func _use_bowl() -> void:
	if player.body.body_center().distance_to(_bowl) > float(settings.bowl_reach_m):
		_notify("Move closer to the nest")
	elif not bowl_ready:
		bowl_ready = resources.consume_carried("fired_shell", 1)
		if bowl_ready:
			_notify("Bowl placed   ·   V to leave a sunberry or pulp")
		else:
			_notify("Bowl   ·   Fire lake clay in the kiln and bring the shell")
	elif _home_grown():
		_notify("Home slime is fully grown")
	else:
		garden.pour()


func _notify(message: String, seconds := 2.8) -> void:
	_notification = message
	_remaining = seconds


func _hint() -> String:
	if preview:
		var destination := "It will follow you." if is_instance_valid(home) else "It will stay at home."
		var cost := roundi(settings.child_volume * 100)
		var before := roundi(_preview_volume * 100)
		return "Your volume   %d → %d      New slime   %d\n%s     X  Split     N  Later" % [
				before, before - cost, cost, destination]
	if _remaining > 0.0:
		return _notification
	if is_instance_valid(foraging.reserve):
		var distance: float = player.body.body_center().distance_to(foraging.reserve.position)
		if distance <= float(resources.settings.reach_m):
			if resources.carried.size() >= resources.carry_slot_limit():
				return "Backpack full   ·   The sunberry will stay on the leaf"
			return "E   Take the sunberry your home slime brought back"
	if not mature:
		if player.volume_ratio < float(settings.initial_limit) - 0.00001:
			return "Hold Ctrl through the gap   ·   C to eat sunberries   ·   E to take clay"
		return "X   Awaken the core" if at_den() else "Core ready   ·   Return to the den"
	# Only the first split is guided. X still opens the optional follower preview.
	if not is_instance_valid(home):
		if player.volume_ratio < float(settings.parent_reserve) + float(settings.child_volume) - 0.00001:
			return "Split requires %d volume" % _required()
		return "X   Preview split" if at_den() else "Split available at the den"
	return ""


func _update_view() -> void:
	if player.form_id == "water":
		var body: Node3D = player.body
		_view.draw_core(body.body_surface_material(), body.body_center(), player.volume_ratio, mature)
	_view.refresh(_hint(), preview, mature, is_instance_valid(home), is_instance_valid(follower),
			bowl_ready, bowl_full, _home_grown(), resources.inventory_summary().counts)
	garden.refresh()
