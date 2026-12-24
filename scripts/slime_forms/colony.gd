extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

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
var residents: Array[Companion] = []
var nursery := preload("res://scripts/slime_forms/nursery.gd").new()
var diner: Companion
var _meal_target: Vector3
var heat_pass := preload("res://scripts/slime_forms/family_heat.gd").new()
var campfire := preload("res://scripts/slime_forms/campfire.gd").new()
var foraging := Foraging.new()
var garden := preload("res://scripts/slime_forms/homestead.gd").new()
var hud: CanvasLayer
var mature := false
var preview := false
var bowl_ready := false
var bowl_full := false
var _den: Vector3
var kingdom_bounds := Rect2()
var mainland_area := Rect2()
var kingdom: Node3D
var _bowl: Vector3
var _view: ColonyView
var catalog: Dictionary
var _notification := ""
var _remaining := 0.0
var _preview_volume := 0.0
enum Visit { IDLE, WARM, HARVEST, PRESENT, DIGEST }

var visit := Visit.IDLE
var dinner_cargo: Array[RigidBody3D] = []
var leftovers: Array[RigidBody3D] = []
var visit_cooldown := 0.0
var reunion := 0.0
var _warmed := false
var _introduced := false
var _visit_time := 0.0
var _absent := 0.0
var _plot: Dictionary
var _serving: RigidBody3D
var _body_frame := -1


func setup(state: Node3D, inventory: Node3D, origin: Vector3, spawn: Vector3,
		definitions: Dictionary, config: Dictionary) -> void:
	catalog = definitions
	settings = config
	player = state
	player.form_changed.connect(_body_changed)
	player.water_blocked.connect(_notify)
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
	campfire.name = "Campfire"
	add_child(campfire)
	campfire.setup(self)
	add_child(heat_pass)
	add_child(garden)
	garden.setup(self, origin, _den, _bowl)
	add_child(nursery)
	_update_view()


func _body_changed(id: String, _body: Node3D) -> void:
	if id == "water" and player.water_pulse == 1.0:
		_notify("Water ready   ·   Hold Ctrl to squeeze through the gap")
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
		visit_cooldown = maxf(0.0, visit_cooldown - delta)
		for i in range(leftovers.size() - 1, -1, -1):
			if not _available(leftovers[i]):
				leftovers.remove_at(i)
		if visit != Visit.IDLE and not campfire.lit and dinner_cargo.is_empty():
			_end_visit()
		for child in residents:
			child.chewing = maxf(0.0, child.chewing - delta)
			child.satiety = maxf(0.0, child.satiety - delta)
		if diner == null or diner.adult or diner.chewing <= 0.0:
			diner = next_diner() if bowl_full else null
		nursery.prepare(self, delta)
		for child in residents:
			child.brain.update(delta)
	foraging.step_rabbit(delta, player.body.body_center(), adult)
	_update_view()


func next_diner() -> Companion:
	var hungry: Companion
	for child in residents:
		child.adult = child.adult or child.volume >= float(settings.initial_limit)
		if not child.adult and (hungry == null or child.satiety < hungry.satiety):
			hungry = child
	return hungry


func all_grown() -> bool:
	return not residents.is_empty() and next_diner() == null


func approach_meal(delta: float) -> void:
	if diner.chewing > 0.0:
		diner.tend_den(_meal_target, delta)
		return
	var site := {} if garden.nutrition > 0 else garden.sites.meal()
	var target: Vector3 = _bowl if site.is_empty() else site.at + Vector3.UP * 0.12
	_meal_target = target
	diner.tend_den(target, delta)
	if (diner.position - target).length_squared() < 0.65 * 0.65:
		garden.feed(diner, settings.initial_limit, site)
		diner.chewing = 0.18 if bowl_full else 0.72
		if not bowl_full:
			diner.satiety = 10.0
		_notify(tr("Fed    ·    Home slime grew to %d") % roundi(diner.volume * 100))
		if diner == home and _home_grown():
			_notify("Fully grown   ·   Your home slime can now gather sunberries", 5.0)


func at_den() -> bool:
	var center: Vector3 = player.body.body_center()
	return center.distance_to(_den) <= float(settings.den_reach_m) or not garden.sites.nearest(["gel_nest"], center, settings.den_reach_m).is_empty()


func _use_core() -> void:
	if residents.size() >= settings.home_limit:
		_notify("No space   ·   The nursery is full")
		return
	if not at_den():
		_notify("Core   ·   Return to the den to use it")
		return
	if not mature:
		if player.volume_ratio < float(settings.initial_limit) - 0.00001:
			_notify(tr("Grow to %d volume first") % roundi(settings.initial_limit * 100))
			return
		mature = true
		resources.settings.maximum_volume = settings.mature_limit
		resources.capacity_changed.emit()
		_notify("Core awakened   ·   X to preview your first split")
		return
	var after: float = player.volume_ratio - settings.child_volume
	if after < float(settings.parent_reserve) - 0.00001:
		_notify(tr("Eat more   ·   Need %d volume to split") % _required())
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
	var first := residents.is_empty()
	var baby := Companion.new()
	baby.name = "HomeSlime" if first else "HomeSlime%d" % (residents.size() + 1)
	add_child(baby)
	baby.setup(birth_center, settings.child_volume, residents.size(), settings.initial_limit)
	residents.append(baby)
	baby.oil_reaction = Companion.OilReaction.new(catalog.oil_reaction)
	Sounds.play_at(self, "birth", birth_center)
	baby.brain = Brain.attach(baby, COMPANION_TREE, self)
	if first:
		home = baby
		for plot: Dictionary in garden.crops.plots:
			if plot.id == catalog.oil_reaction.habitat_id:
				_plot = plot
				break
		_notify("Home slime born   ·   It eats from a fired shell. Use V at the nest.", 7.0)
	else:
		_notify(tr("New playmate at home   ·   %d/%d") % [residents.size(), settings.home_limit])


func _required() -> int:
	return roundi((settings.child_volume + settings.parent_reserve) * 100)


func _home_grown() -> bool:
	if not is_instance_valid(home):
		return false
	home.adult = home.adult or home.volume >= float(settings.initial_limit)
	return home.adult


func _available(item: RigidBody3D) -> bool:
	return is_instance_valid(item) and item in resources.loose and item.freeze and item.kind == catalog.oil_reaction.item_id


func can_visit() -> bool:
	if not campfire.lit or visit_cooldown > 0.0 or foraging._retry > 0.0:
		return false
	return visit != Visit.IDLE or not _warmed or (home.oil_reaction.can_eat() and (
			not leftovers.is_empty() or (not _plot.is_empty() and _plot.items.any(_available))))


func _end_visit() -> void:
	visit = Visit.IDLE
	_visit_time = 0.0
	_absent = 0.0
	_serving = null
	visit_cooldown = catalog.oil_reaction.visit_cooldown_s


func _approach(target: Vector3, delta: float) -> bool:
	if foraging.route_blocked(home, target):
		for item in dinner_cargo:
			item.freeze = false
			resources.loose.append(item)
		dinner_cargo.clear()
		_end_visit()
		visit_cooldown = foraging._retry
		return false
	return home.forage(target, settings.foraging.home_mps, delta)


func _carry_dinner() -> void:
	for i in dinner_cargo.size():
		dinner_cargo[i].position = home.position + Vector3(0, 0.68, (i - 0.5) * 0.42)


func deliver(delta: float) -> void:
	if dinner_cargo.is_empty():
		foraging.travel(home, false, delta)
		return
	if not _approach(campfire.dinner, delta):
		_carry_dinner()
		return
	for i in dinner_cargo.size():
		var item := dinner_cargo[i]
		item.position = campfire.dinner + Vector3(-0.24, item.radius, -0.58 - i * 0.42)
		resources.loose.append(item)
		leftovers.append(item)
	dinner_cargo.clear()
	visit = Visit.PRESENT


func visit_fire(delta: float) -> void:
	var config: Dictionary = catalog.oil_reaction
	if visit == Visit.IDLE:
		if not _warmed:
			visit = Visit.WARM
		else:
			visit = Visit.HARVEST if leftovers.is_empty() else Visit.PRESENT
	match visit:
		Visit.HARVEST:
			if not _plot.items.any(_available):
				_end_visit()
			elif _approach(_plot.at, delta):
				for item in _plot.items:
					if _available(item):
						resources.loose.erase(item)
						item.get_child(1).transform = Transform3D.IDENTITY
						dinner_cargo.append(item)
						if dinner_cargo.size() == 2:
							break
				_carry_dinner()
		Visit.PRESENT:
			if leftovers.is_empty() or (_serving != null and _serving not in leftovers):
				_end_visit()
			elif _approach(campfire.dinner, delta):
				_present(delta)
		Visit.DIGEST, Visit.WARM:
			if visit == Visit.DIGEST and home.oil_reaction.elapsed < config.film_onset_s + config.intervention_s:
				_approach(campfire.dinner, delta)
			elif _approach(campfire.warming, delta) and campfire.warm_at(home.position):
				_visit_time += delta
				if _visit_time >= maxf(config.presentation_s, campfire.PERIOD + campfire.FLIGHT):
					_warmed = true
					_end_visit()


func _present(delta: float) -> void:
	_serving = leftovers.front()
	if not _introduced:
		var center: Vector3 = player.body.body_center()
		var ray := PhysicsRayQueryParameters3D.create(home.position, center, 1, [player.body.body_rid()])
		if center.distance_to(home.position) > 4.0 or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_absent += delta
			_visit_time = 0.0
			if _absent >= catalog.oil_reaction.presentation_s:
				_end_visit()
			return
		_visit_time += delta
		if _visit_time < catalog.oil_reaction.presentation_s:
			return
	if not _available(_serving) or not home.oil_reaction.start_meal():
		_end_visit()
		return
	resources.loose.erase(_serving)
	leftovers.erase(_serving)
	var nutrition: float = catalog.items[_serving.kind].nutrition / 100.0
	home.grow(minf(nutrition, settings.initial_limit - home.volume))
	_serving.queue_free()
	_serving = null
	_introduced = true
	_visit_time = 0.0
	visit = Visit.DIGEST


func step_companion_heat(child: Companion, delta: float, point: Vector3, power: float) -> void:
	var oil := child.oil_reaction
	var burning := oil.burning
	var rinsing := oil.rinse_pending
	var loss := oil.step(delta)
	if not burning and not rinsing:
		loss += oil.receive_heat(delta, point, power)
	Sounds.fire_loop(child.blaze, child._body.global_position, float(oil.burning), delta)
	if loss > 0.0:
		var actual := minf(loss, maxf(0.0, child.volume - settings.child_volume))
		child.grow(-actual)
		if actual > 0.0:
			Sounds.play_at(self, "companion_hurt", child._body.global_position)
	if child != home:
		return
	if burning and not oil.burning:
		reunion = catalog.oil_reaction.presentation_s
	elif not burning and oil.burning:
		_end_visit()


func escape_heat(delta: float) -> void:
	var target := campfire.escape
	var away := (home.position - campfire.global_position) * Vector3(1, 0, 1)
	var goal := Vector3(target.x, home.position.y, target.z)
	if away.dot(goal - home.position) < -0.001 or foraging._blocked(home.position, goal):
		var side := Vector3.FORWARD if away.z <= 0.0 else Vector3.BACK
		target = home.position + (away.normalized() + side).normalized()
		target.y = _den.y
		if foraging._blocked(home.position, Vector3(target.x, home.position.y, target.z)):
			return
	home.forage(target, settings.foraging.home_mps * 2.0, delta)


func reunite(delta: float) -> void:
	reunion = maxf(0.0, reunion - delta)
	var parent: Vector3 = player.body.body_center()
	var target := parent if parent.distance_to(_den) <= 4.0 else _den
	target.y = _den.y
	target += ((home.position - target) * Vector3(1, 0, 1)).normalized() * settings.follow_distance_m
	if not foraging._blocked(home.position, Vector3(target.x, home.position.y, target.z)):
		home.forage(target, settings.foraging.home_mps * 2.0, delta)


func _use_bowl() -> void:
	var center: Vector3 = player.body.body_center()
	var site := garden.sites.nearest(["bowl", "nutrient_pool"], center, settings.bowl_reach_m)
	if not site.is_empty() and (not bowl_ready or center.distance_to(site.at) <= center.distance_to(_bowl)):
		garden.pour(site)
	elif center.distance_to(_bowl) > float(settings.bowl_reach_m):
		_notify("Move closer to the nest")
	elif not bowl_ready:
		bowl_ready = resources.consume_carried("fired_shell", 1)
		if bowl_ready:
			Sounds.play_at(self, "build", _bowl)
			_notify("Bowl placed   ·   V to leave a sunberry or pulp")
		else:
			_notify("Bowl   ·   Fire lake clay in the kiln and bring the shell")
	elif all_grown():
		_notify("Home slime is fully grown")
	else:
		garden.pour()


func _notify(message: String, seconds := 2.8) -> void:
	_notification = message
	_remaining = seconds


func _hint() -> String:
	if preview:
		var destination := tr("Stay at home   ·   %d/%d") % [residents.size() + 1, settings.home_limit]
		var cost := roundi(settings.child_volume * 100)
		var before := roundi(_preview_volume * 100)
		return tr("Your volume   %d → %d      New slime   %d\n%s     X  Split     N  Later") % [
				before, before - cost, cost, destination]
	if _remaining > 0.0:
		return _notification
	if resources.in_settlement:
		return ""
	if kingdom and kingdom.encounters:
		var objective: String = kingdom.encounters.prompt()
		if not objective.is_empty():
			return objective
	if is_instance_valid(foraging.reserve):
		var distance: float = player.body.body_center().distance_to(foraging.reserve.position)
		if distance <= float(resources.settings.reach_m):
			if resources.carried.size() >= resources.carry_slot_limit():
				return "Backpack full   ·   The sunberry will stay on the leaf"
			return "E   Take the sunberry your home slime brought back"
	if not mature:
		if player.volume_ratio < float(settings.initial_limit) - 0.00001:
			if not player.water_learned:
				if player.gel_time_left > 0.0:
					return "B  Inspect life core   ·   Refill in shallows and carry a Sunberry"
				var at: Vector3 = player.body.body_center()
				if kingdom and kingdom_bounds.has_point(Vector2(at.x, at.z)):
					var local := kingdom.to_local(at)
					var abbey: String = kingdom.abbey_hint(local)
					if not abbey.is_empty():
						return abbey
					if local.y < -1.0:
						if resources.inventory_summary().counts.get("clay", 0) > 0:
							return "Clay   ·   Return up the ramp to the market smithy   ·   G  Fire"
						return "Under the keep   ·   Clay beside the canal bridges   ·   E  Take"
					if local.z < 9.1:
						return "Market   ·   West ramp to abbey   ·   Arch to canal"
					return "Kingdom   ·   Cross the south bridge and head east to the village"
				if mainland_area.has_point(Vector2(at.x, at.z)):
					return ""
				return "Water locked   ·   Soak chia in the lake to the right   ·   C  Eat gel"
			if player.form_id != "water":
				return "F3  Rebuild Water   ·   Hold Ctrl to squeeze through the gap"
			return "Hold Ctrl through the gap   ·   C to eat sunberries   ·   E to take clay"
		return "X   Awaken the core" if at_den() else "Core ready   ·   Return to the den"
	# Only the first split is guided. X still opens the next home birth preview.
	if not is_instance_valid(home):
		if player.volume_ratio < float(settings.parent_reserve) + float(settings.child_volume) - 0.00001:
			return tr("Split requires %d volume") % _required()
		return "X   Preview split" if at_den() else "Split available at the den"
	return ""


func _update_view() -> void:
	_view.draw_water(player, resources.touches_water(player.body))
	_view.clear_faces(residents)
	if player.form_id in ["primitive", "water"]:
		var body: Node3D = player.body
		_view.draw_core(body.body_surface_material(), body.body_center(), player.volume_ratio, mature, player.water_pulse)
	var status := tr("Water %.1f") % player.water_amount
	if player.gel_time_left > 0.0:
		status += tr("   ·   Gel %.1f s") % player.gel_time_left
	_view._help.visible = not resources.in_settlement
	if not resources.in_settlement and is_instance_valid(resources.eat_target):
		status += tr("   ·   C  Eat ") + tr(resources.item_label(resources.eat_target.kind))
	_view.refresh(_hint(), preview, mature, residents.size(), settings.home_limit,
			bowl_ready, bowl_full, all_grown(), resources.inventory_summary().counts)
	_view._summary.text += "\n" + status
	garden.refresh()
