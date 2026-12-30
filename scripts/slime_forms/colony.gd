extends Node3D

signal resident_added(child: Node3D)
signal meal_eaten(item: RigidBody3D)

const LoadTimes := preload("res://scripts/gen/load_times.gd")

const Sounds := preload("res://data/GameAudio.tres")

const ColonyMotion := preload("res://scripts/slime_forms/colony_motion.gd")
const Companion := preload("res://scripts/slime_forms/companion.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Brain := preload("res://scripts/ai/island_brain.gd")
const COMPANION_TREE := preload("res://scripts/ai/companion.tres")
const ColonyView := preload("res://scripts/slime_forms/colony_view.gd")
const Foraging := preload("res://scripts/slime_forms/foraging.gd")
const HeatPass := preload("res://scripts/slime_forms/family_heat.gd")
const Campfire := preload("res://scripts/slime_forms/campfire.gd")
const FirstFire := preload("res://scripts/slime_forms/first_fire.gd")
const Garden := preload("res://scripts/slime_forms/homestead.gd")
const Station := preload("res://scripts/slime_forms/form_station.gd")

var settings: Dictionary
var player: Node3D
var resources: Node3D
var home: Companion
var residents: Array[Companion] = []
var crowd: ColonyMotion
var nursery := preload("res://scripts/slime_forms/nursery.gd").new()
var diner: Companion
var _meal_target: Vector3
var heat_pass: HeatPass
var campfire: Campfire
var first_fire: FirstFire
var foraging: Foraging
var care := preload("res://scripts/slime_forms/home_care.gd").new()
var outing := preload("res://scripts/slime_forms/companion_outing.gd").new()
var garden: Garden
var station: Station
var hud: CanvasLayer
var mature := false
var preview := false
var bowl_ready := false
var bowl_full := false
var _den: Vector3
var kingdom_bounds := Rect2()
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
var _plot: RefCounted
var _serving: RigidBody3D
var _serving_entity := 0
var _eating := false
var _body_frame := -1


func _init(nursery_only := false) -> void:
	if nursery_only:
		return
	heat_pass = HeatPass.new()
	campfire = Campfire.new()
	foraging = Foraging.new()
	garden = Garden.new()
	station = Station.new()


func setup(state: Node3D, inventory: Node3D, origin: Vector3, spawn: Vector3,
		definitions: Dictionary, config: Dictionary) -> void:
	catalog = definitions
	var tick := Time.get_ticks_usec()
	settings = config
	player = state
	player.form_changed.connect(_body_changed)
	resources = inventory
	resources.colony = self
	resources.food_override = "berry"
	settings.growth_per_berry = catalog.items.berry.nutrition / 100.0
	for source: Dictionary in catalog.habitats.values():
		if source.renewal == "contested":
			settings.foraging.bush = source.anchors[0]
			settings.foraging.regrow_s = source.regrow_seconds
		elif source.renewal == "shared_quota":
			settings.regrow_seconds = source.regrow_seconds
	resources.settings.minimum_volume = 0.0
	resources.settings.maximum_volume = _split_volume()
	resources.settings.growth_per_item = settings.growth_per_berry
	_den = origin + Vector3(spawn.x, 0.0, spawn.z)
	var offset: Array = settings.bowl_offset
	_bowl = _den + Vector3(offset[0], offset[1], offset[2])
	_view = ColonyView.new()
	add_child(_view)
	_view.setup(_bowl, resources)
	hud = _view.hud
	tick = LoadTimes.mark("colony.view", tick)
	station.name = "FormStation"
	add_child(station)
	station.setup(self)
	tick = LoadTimes.mark("colony.station", tick)
	add_child(foraging)
	foraging.setup(resources, settings.foraging, origin, _den)
	tick = LoadTimes.mark("colony.foraging", tick)
	campfire.name = "Campfire"
	add_child(campfire)
	campfire.setup(self)
	tick = LoadTimes.mark("colony.campfire", tick)
	add_child(heat_pass)
	add_child(garden)
	garden.setup(self, origin, _den, _bowl)
	tick = LoadTimes.mark("colony.garden", tick)
	add_child(nursery)
	outing.setup(self)
	care.setup(self)
	var mode := OS.get_environment("SLIME_ECS_CROWD")
	if mode in ["mixed", "full"]:
		crowd = ColonyMotion.new()
		if not crowd.setup(self, 3 if mode == "mixed" else 64, 3.0 if mode == "mixed" else 1000.0, 2):
			crowd = null
			push_error("Cannot initialize companion movement")
	tick = LoadTimes.mark("colony.care", tick)
	_update_view()


func request_control(child: Companion) -> bool:
	return crowd != null and crowd.request(child)


func return_control() -> bool:
	return crowd != null and crowd.give_back()


func _body_changed(_id: String, _body: Node3D) -> void:
	# Jolt publishes the new soft body's vertices on the following tick.
	_body_frame = Engine.get_physics_frames()


func _regrow_food() -> void:
	garden.crops.refill()


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_remaining = maxf(0.0, _remaining - delta)
	if not player.accepts_actions():
		preview = false
	elif preview and (not at_den() or not is_equal_approx(_preview_volume, player.volume_ratio)):
		preview = false
	elif preview and Input.is_action_just_pressed("split_later"):
		preview = false
	elif Input.is_action_just_pressed("core_interact"):
		_use_core()
	elif not preview and Input.is_action_just_pressed("bowl_interact"):
		_use_bowl()
	garden.step(delta)
	if not preview and player.accepts_actions() and Input.is_action_just_pressed("companion_cycle", true):
		outing.cycle()
	var adult := _home_grown()
	foraging.refresh_fruit(delta)
	if is_instance_valid(home):
		visit_cooldown = maxf(0.0, visit_cooldown - delta)
		for i in range(leftovers.size() - 1, -1, -1):
			if not _available(leftovers[i]):
				leftovers.remove_at(i)
		if visit != Visit.IDLE and not campfire.lit and dinner_cargo.is_empty():
			_end_visit()
		var island: Node3D = resources.terrain
		var temperature := 20.0
		if island and island.get("weather") != null:
			temperature = island.weather.state.air.get("temperature", 20.0)
		step_residents(delta, temperature)
	var center: Vector3 = player.body.body_center()
	foraging.step_rabbit(delta, center, adult)
	foraging.step_animals(delta, center)
	_update_view()


func step_residents(delta: float, temperature: float) -> void:
	if crowd:
		crowd.begin()
	# Finish sensing before moving any residents, just like the meadow group.
	var observers := residents[0].encounter.begin_batch() if player and residents.size() > 1 else null
	for child in residents:
		child.thermal.step(temperature, child.oil_reaction.burning, delta)
		child.encounter.dangerous = child.oil_reaction.burning
		if player:
			child.encounter.sense(delta, true, not child.lod.near, observers)
		child.advance_hunger(delta)
	if diner == null or diner.adult or diner.chewing <= 0.0:
		diner = next_diner() if bowl_full else null
	if garden:
		care.prepare()
	nursery.prepare(self, delta, temperature)
	var center: Vector3 = player.body.body_center() if player and is_instance_valid(player.body) else Vector3.INF
	var view := Schedule.capture(get_viewport()) if residents.size() > 1 else null
	for child in residents:
		if child != outing.adult:
			child.ground_y = _den.y
		if child.motor and child.motor.controlled():
			continue
		child.step_ai(delta, center, in_nursery(child), view)
	if crowd and not crowd.step(delta):
		push_error("Invalid companion motion step")


func next_diner() -> Companion:
	var hungry: Companion
	for child in residents:
		if not child.adult and (hungry == null or child.satiety < hungry.satiety):
			hungry = child
	return hungry


func all_grown() -> bool:
	for child in residents:
		if not child.adult:
			return false
	return not residents.is_empty()


func in_nursery(child: Companion) -> bool:
	if child == diner or child == outing.adult or care.assigned(child) or child.thermal.ai.current == &"flee_fire":
		return false
	return child != home or not child.adult or care.home_plays


func approach_meal(child: Companion, delta: float) -> void:
	if child != diner or child.adult:
		return
	if child.chewing > 0.0:
		child.tend_den(_meal_target, delta)
		return
	var site := {} if garden.nutrition > 0 else garden.sites.meal()
	var target: Vector3 = _bowl if site.is_empty() else site.at + Vector3.UP * 0.12
	_meal_target = target
	child.tend_den(target, delta)
	if child == diner and child.position.distance_squared_to(target) < 0.65 * 0.65 \
			and garden.feed(child, settings.initial_limit, site):
		child.finish_bite(bowl_full)


func at_den() -> bool:
	var center: Vector3 = player.body.body_center()
	return center.distance_to(_den) <= float(settings.den_reach_m) or not garden.sites.nearest(["gel_nest"], center, settings.den_reach_m).is_empty()


func _use_core() -> void:
	if residents.size() >= settings.home_limit:
		_notify("No space   ·   The nursery is full")
		return
	if not at_den():
		_notify("Out of reach")
		return
	if player.volume_ratio < _split_volume() - 0.00001:
		_notify(tr("Volume required   ·   %d") % roundi(_split_volume() * 100))
		return
	if not mature:
		mature = true
		resources.settings.maximum_volume = settings.mature_limit
		resources.capacity_changed.emit()
		return
	if not preview:
		preview = true
		_preview_volume = player.volume_ratio
		return
	preview = false
	var birth_center: Vector3 = player.body.body_center()
	if not player.resize(player.volume_ratio - settings.child_volume):
		_notify("Not enough space")
		return
	add_resident(birth_center)
	Sounds.play_at(self, "birth", birth_center)


func add_resident(birth_center: Vector3) -> Companion:
	var first := residents.is_empty()
	var baby := Companion.new()
	baby.name = "HomeSlime" if first else "HomeSlime%d" % (residents.size() + 1)
	add_child(baby)
	if crowd:
		# Return the device before ActorLOD retires the resident row.
		baby.tree_exiting.connect(crowd.retire.bind(baby), CONNECT_ONE_SHOT)
	baby.setup(birth_center, settings.child_volume, residents.size(), settings.initial_limit)
	residents.append(baby)
	resident_added.emit(baby)
	baby.oil_reaction = Companion.OilReaction.new(catalog.oil_reaction)
	baby.brain = Brain.attach(baby, COMPANION_TREE, self)
	if first:
		home = baby
		if not garden:
			return baby
		for plot: RefCounted in garden.crops.plots:
			if plot.id == catalog.oil_reaction.habitat_id:
				_plot = plot
				break
	return baby


func _split_volume() -> float:
	return settings.child_volume + settings.parent_reserve


func _home_grown() -> bool:
	return is_instance_valid(home) and home.adult


func _available(item: RigidBody3D) -> bool:
	return resources.can_take_loose(item) and item.freeze and item.kind == catalog.oil_reaction.item_id


func can_visit() -> bool:
	if not campfire.lit or visit_cooldown > 0.0 or foraging._retry > 0.0:
		return false
	return visit != Visit.IDLE or not _warmed or (home.oil_reaction.can_eat() and (
			not leftovers.is_empty() or (_plot != null and _plot.items.any(_available))))


func _end_visit() -> void:
	visit = Visit.IDLE
	_visit_time = 0.0
	_absent = 0.0
	_serving = null
	_serving_entity = 0
	visit_cooldown = catalog.oil_reaction.visit_cooldown_s


func _approach(target: Vector3, delta: float) -> bool:
	if foraging.route_blocked(home, target):
		if not dinner_cargo.is_empty() and not resources.return_dinner(dinner_cargo, self):
			return false
		for item in dinner_cargo:
			resources.thaw_loose(item)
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
	if not resources.return_dinner(dinner_cargo, self):
		return
	for i in dinner_cargo.size():
		var item := dinner_cargo[i]
		item.position = campfire.dinner + Vector3(-0.24, item.radius, -0.58 - i * 0.42)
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
					if _available(item) and resources.hold_loose(item, self):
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
	if _eating or visit != Visit.PRESENT or leftovers.is_empty():
		return
	if not _serving:
		_serving = leftovers.front()
		if not is_instance_valid(_serving):
			_end_visit()
			return
		_serving_entity = _serving.entity
	if not _introduced:
		var center: Vector3 = player.body.body_center()
		var ray := PhysicsRayQueryParameters3D.create(home.position, center, PhysicsLayers.WORLD, [player.body.body_rid()])
		if center.distance_to(home.position) > 4.0 or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_absent += delta
			_visit_time = 0.0
			if _absent >= catalog.oil_reaction.presentation_s:
				_end_visit()
			return
		_visit_time += delta
		if _visit_time < catalog.oil_reaction.presentation_s:
			return
	# Keep the original turn. Losing this serving must never select the
	# next one or change either reaction clock.
	_eating = true
	var item := _serving
	var oil := home.oil_reaction
	if not _available(item) or not oil.can_eat() or leftovers.is_empty() or leftovers.front() != item \
			or not _available(item) or not resources.consume_loose(item, _serving_entity):
		_eating = false
		_end_visit()
		return
	# No callbacks or fallible checks between the claim and the local effect.
	oil.commit_meal()
	leftovers.pop_front()
	var nutrition: float = catalog.items[item.kind].nutrition / 100.0
	home.grow(minf(nutrition, settings.initial_limit - home.volume))
	_serving = null
	_serving_entity = 0
	_introduced = true
	_visit_time = 0.0
	visit = Visit.DIGEST
	meal_eaten.emit(item)
	_eating = false


func step_companion_heat(child: Companion, delta: float, point: Vector3, power: float) -> void:
	var oil := child.oil_reaction
	var burning := oil.burning
	var loss := oil.step_in_field(delta, point, power, not oil.rinse_pending)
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


func evade(child: Companion, delta: float) -> void:
	var away := child.thermal.retreat
	if child == outing.adult:
		outing.evade(away, delta)
		return
	if child == home and child.oil_reaction.burning:
		escape_heat(delta)
	elif not away.is_zero_approx():
		var target := child.position + away
		if not foraging._blocked(child.position, target):
			target.y = _den.y
			child.forage(target, 2.6, delta)
	if foraging.cargo and (child == care.picker or (not care.enabled and child == home)):
		foraging.cargo.position = child.position + Vector3.UP * 0.68
	if child == home and not dinner_cargo.is_empty():
		_carry_dinner()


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
		_notify("Out of reach")
	elif not bowl_ready:
		bowl_ready = resources.consume_carried("fired_shell", 1)
		if bowl_ready:
			garden.sites.facility_built()
			Sounds.play_at(self, "build", _bowl)
		else:
			_notify("Fired shell required")
	elif all_grown():
		_notify("Home slime is fully grown")
	else:
		garden.pour()


func _notify(message: String, seconds := 2.8) -> void:
	_notification = message
	_remaining = seconds


func setup_first_fire(room: Transform3D, camera: Camera3D) -> void:
	first_fire = FirstFire.new()
	first_fire.name = "FirstFire"
	add_child(first_fire)
	first_fire.prepare(self, room, camera)


func _hint() -> String:
	if player.controlled_resident:
		return outing.summary().strip_edges()
	if preview:
		var destination := tr("Stay at home   ·   %d/%d") % [residents.size() + 1, settings.home_limit]
		var cost := roundi(settings.child_volume * 100)
		var before := roundi(_preview_volume * 100)
		return tr("Your volume   %d → %d      New slime   %d\n%s     {key.cargo_collect}  Split     {key.split_later}  Later") % [
				before, before - cost, cost, destination]
	if _remaining > 0.0:
		return _notification
	return ""


func _update_view() -> void:
	_view.draw_water(player, resources.touches_water(player.body))
	_view.clear_faces(residents)
	if player.form_id in ["primitive", "water"]:
		var body: Node3D = player.body
		_view.draw_core(body.body_surface_material(), body.body_center(), player.body_volume_ratio, mature, player.water_pulse)
	if first_fire:
		first_fire.refresh_prompt(player.body.body_center(), preview)
	var hint := _hint()
	if hint.is_empty() and not resources.processing.message.is_empty():
		hint = tr(resources.processing.message)
	_view.refresh(hint, preview, bowl_ready, bowl_full, all_grown())
	garden.refresh()


func bag_summary() -> String:
	var counts: Dictionary = resources.inventory_summary().counts
	var summary := tr("Core %s    ·    Home %d/%d\nSunberry  %d     Clay  %d     Shell  %d") % [
			"II" if mature else "I", residents.size(), settings.home_limit,
			counts.get("berry", 0), counts.get("clay", 0), counts.get("fired_shell", 0)]
	summary += "\n" + tr("Water %.1f") % player.water_amount
	if player.gel_time_left > 0.0:
		summary += tr("   ·   Gel %.1f s") % player.gel_time_left
	return summary + outing.summary()
